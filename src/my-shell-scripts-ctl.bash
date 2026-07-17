#!/usr/bin/env bash

# Script description.
# In the beginning of the file for ease of access.
# Will be used with options `-h, --help`
_SCRIPT_DESCRIPTION="
Install, uninstall, and update the \"my-shell-scripts\" suite.
"

# Define directory of a script file.
# Ensures the script finds libraries relative to itself, not the user's current folder.
_SCRIPT_FILE_DIR=$(dirname "$(realpath "${BASH_SOURCE[0]}")")
readonly _SCRIPT_FILE_DIR

# Absolute path to the repository root directory.
_SCRIPT_PROJECT_DIR=$(dirname "${_SCRIPT_FILE_DIR}")
readonly _SCRIPT_PROJECT_DIR

# Source modules loader and import required modules
source "${_SCRIPT_FILE_DIR}/modules/loader.bash" || {
    printf 'CRITICAL ERROR: Failed to source loader module: %s/modules/loader.bash\n' "${_SCRIPT_FILE_DIR}" >&2
    exit 1
}

_script-init() {
    _loader-import-modules \
        "${_SCRIPT_FILE_DIR}/modules/init.bash" \
        "${_SCRIPT_FILE_DIR}/modules/flow.bash" \
        || return 1
    _init-require-commands \
        "bash" \
        "chmod" \
        "cp" \
        "find" \
        "getopt" \
        "ln" \
        "mkdir" \
        "readlink" \
        "rm" \
        || return 1
    _init-sanitize-description "_SCRIPT_DESCRIPTION" \
        || return 1
    _init-terminate-if-calling-script-is-sourced \
        || return 1
    _init-terminate-if-calling-script-is-privileged \
        || return 1
}
# shellcheck disable=SC2317
_script-init || { return 1 2>/dev/null || exit 1; }

readonly _SCRIPT_DESCRIPTION
declare -ra _SCRIPT_SHELL_EXTENSIONS=("sh" "bash" "zsh" "fish" "ksh" "csh" "tcsh" "dash")
declare -gr _SCRIPT_CONTROL_RELATIVE_PATH="src/my-shell-scripts-ctl.bash"
declare -gr _SCRIPT_CONTROL_FILE_NAME="my-shell-scripts-ctl.bash"
declare -gr _SCRIPT_CONTROL_COMMAND_NAME="my-shell-scripts-ctl"

print_usage() {
    cat <<EOF
${_SCRIPT_INVOKED_BASENAME}:
${_SCRIPT_DESCRIPTION}

Usage:
  ${_SCRIPT_INVOKED_BASENAME} COMMAND [OPTIONS]

Commands:
  install       Install the shell scripts collection
  uninstall     Uninstall the shell scripts collection
  update        Reinstall the suite from the development checkout

Options:
  --no-color    Disable colored output
  -y, --yes     Answer "yes" to prompts and overwrite managed links
  -h, --help    Show this help message and exit
  -v, --version Show version information and exit

Examples:
  ${_SCRIPT_INVOKED_BASENAME} install
  ${_SCRIPT_INVOKED_BASENAME} install --yes
  ${_SCRIPT_INVOKED_BASENAME} uninstall
  ${_SCRIPT_INVOKED_BASENAME} update --yes

EOF
}

_script-confirm() {
    local -r question="$1"

    if [[ "${_SCRIPT_PARAMETER_FORCE}" == 'true' ]]; then
        return 0
    fi

    _ask-yes-no "${question}"
}

_script-remove-installed-links() {
    if [[ ! -d "${_SUITE_BIN_DIR}" ]]; then
        return 0
    fi

    local link
    local target

    while IFS= read -r -d '' link; do
        if [[ ! -L "${link}" ]]; then
            continue
        fi

        target="$(readlink -f "${link}" 2>/dev/null || true)"
        if [[ -n "${target}" && "${target}" == "${_SUITE_INSTALLATION_DIR}"* ]]; then
            _echo-info "Removing link: ${link}"
            rm -f "${link}"
        fi
    done < <(find "${_SUITE_BIN_DIR}" -maxdepth 1 -type l -print0)
}

_script-install() {
    local script
    local script_name

    if [[ "$(realpath "${_SCRIPT_PROJECT_DIR}")" == "$(realpath "${_SUITE_INSTALLATION_DIR}")" ]]; then
        _echo-critical "Already installed. Use 'update' to update."
        return 1
    fi

    if [[ -e "${_SUITE_INSTALLATION_DIR}" ]]; then
        _echo-critical "Installation directory already exists: ${_SUITE_INSTALLATION_DIR}"
        printf "Use '%s update' or remove '%s' and try again.\n" "${_SCRIPT_INVOKED_BASENAME}" "${_SUITE_INSTALLATION_DIR}" >&2
        return 1
    fi

    if [[ ":${PATH}:" != *":${_SUITE_BIN_DIR}:"* ]]; then
        _echo-critical "${_SUITE_BIN_DIR} is not in \$PATH"
        printf 'Please add it to your PATH before installing.\n' >&2
        return 1
    fi

    if ! _script-confirm "Install my-shell-scripts into ${_SUITE_INSTALLATION_DIR}?"; then
        _echo-warning 'Installation cancelled.'
        return 1
    fi

    _echo-info "Installing into ${_SUITE_INSTALLATION_DIR}"
    mkdir -p "${_SUITE_INSTALLATION_DIR}"
    mkdir -p "${_SUITE_BIN_DIR}"
    cp -aT "${_SCRIPT_PROJECT_DIR}/src" "${_SUITE_INSTALLATION_DIR}"
    find "${_SUITE_INSTALLATION_DIR}" -type f -name 'my-*' -exec chmod ug+x {} \;

    while IFS= read -r -d '' script; do
        # Normalize the installed script path to the command name exposed in bin/.
        script_name="${script##*/}"
        for ext in "${_SCRIPT_SHELL_EXTENSIONS[@]}"; do
            script_name="${script_name%.${ext}}"
        done

        if [[ "${_SCRIPT_PARAMETER_FORCE}" == 'true' ]] || [[ ! -e "${_SUITE_BIN_DIR}/${script_name}" ]]; then
            ln -sf "${script}" "${_SUITE_BIN_DIR}/${script_name}"
            _echo-success "Created link: ${_SUITE_BIN_DIR}/${script_name} -> ${script}"
        else
            _echo-warning "Skipping ${_SUITE_BIN_DIR}/${script_name} (already exists, use --yes/-y to overwrite)"
        fi
    done < <(find "${_SUITE_INSTALLATION_DIR}" -mindepth 2 -type f -name 'my-*' -print0)

    # Keep the control command linked alongside the installed suite commands.
    local -r installed_control_script="${_SUITE_INSTALLATION_DIR}/${_SCRIPT_CONTROL_FILE_NAME}"
    local -r suite_command_link="${_SUITE_BIN_DIR}/${_SCRIPT_CONTROL_COMMAND_NAME}"

    if [[ ! -f "${installed_control_script}" ]]; then
        _echo-critical "Installed control script not found: ${installed_control_script}"
        return 1
    fi

    if [[ "${_SCRIPT_PARAMETER_FORCE}" == 'true' ]] || [[ ! -e "${suite_command_link}" ]]; then
        ln -sf "${installed_control_script}" "${suite_command_link}"
        _echo-success "Created link: ${suite_command_link} -> ${installed_control_script}"
    else
        _echo-warning "Skipping ${suite_command_link} (already exists, use --yes/-y to overwrite)"
    fi

    _echo-success 'Installation complete.'
}

_script-uninstall() {
    if [[ ! -d "${_SUITE_INSTALLATION_DIR}" ]]; then
        if [[ "${_SCRIPT_PARAMETER_FORCE}" != 'true' ]]; then
            _echo-critical "Installation directory does not exist: ${_SUITE_INSTALLATION_DIR}"
            printf 'Nothing to uninstall.\n' >&2
            return 1
        fi

        _echo-warning "Installation directory does not exist: ${_SUITE_INSTALLATION_DIR}"
    fi

    if ! _script-confirm "Uninstall my-shell-scripts from ${_SUITE_INSTALLATION_DIR}?"; then
        _echo-warning 'Uninstallation cancelled.'
        return 1
    fi

    _echo-info 'Uninstalling suite'
    _script-remove-installed-links

    if [[ -d "${_SUITE_INSTALLATION_DIR}" ]]; then
        _echo-info "Removing installation directory: ${_SUITE_INSTALLATION_DIR}"
        rm -rf "${_SUITE_INSTALLATION_DIR}"
    fi

    _echo-success 'Uninstallation complete.'
}

_script-update() {
    local -r source_control_script="${_SUITE_PROJECT_DIR}/${_SCRIPT_CONTROL_RELATIVE_PATH}"
    local -a reinstall_command=(bash "${source_control_script}" install)

    if [[ ! -f "${source_control_script}" ]]; then
        _echo-critical "Update source script not found: ${source_control_script}"
        return 1
    fi

    if [[ "${_SCRIPT_PARAMETER_FORCE}" == 'true' ]]; then
        reinstall_command+=(--yes)
    fi

    if [[ -n "${NO_COLOR:-}" ]]; then
        reinstall_command+=(--no-color)
    fi

    if ! _script-confirm "Update my-shell-scripts using ${source_control_script}?"; then
        _echo-warning 'Update cancelled.'
        return 1
    fi

    _echo-info 'Updating suite'
    _script-remove-installed-links

    if [[ -d "${_SUITE_INSTALLATION_DIR}" ]]; then
        _echo-info "Removing installation directory: ${_SUITE_INSTALLATION_DIR}"
        rm -rf "${_SUITE_INSTALLATION_DIR}"
    else
        _echo-warning "Installation directory does not exist: ${_SUITE_INSTALLATION_DIR}. Continuing with a fresh install."
    fi

    _echo-info "Reinstalling from ${source_control_script}"
    "${reinstall_command[@]}"
}

_script-parse-args() (
    # ----------------------------------------
    # Boiler plate for every `_script-parse-args` function definition
    _init-set-execution-flags
    _init-set-locale

    local -r _script_short_parameters='hvy'
    local -r _script_long_parameters='help,version,yes,no-color'

    # shellcheck disable=SC2030
    local _SCRIPT_PARAMETER_FORCE='false'

    local parsed
    parsed=$(
        getopt \
        --options "${_script_short_parameters}" \
        --longoptions "${_script_long_parameters}" \
        --name "${_SCRIPT_INVOKED_BASENAME}" -- "$@"
    ) || {
        _echo-critical 'Parsing Error'
        return 1
    }

    # `set --` replaces script's received arguments with parsed ones
    eval set -- "${parsed}"

    while true; do
        case "$1" in
        -h | --help)
            print_usage
            return 0
            ;;
        -v | --version)
            _init-print-version
            return 0
            ;;
        --no-color)
            _init-disable-colors
            shift
            ;;
        -y | --yes)
            _init-assume-yes
            _SCRIPT_PARAMETER_FORCE='true'
            shift
            ;;
        --)
            shift
            break
            ;;
        *)
            _echo-critical 'Unexpected error parsing arguments'
            return 1
            ;;
        esac
    done

    if [[ $# -ne 1 ]]; then
        _echo-critical 'Exactly one command must be provided.'
        printf "Try '%s --help' for more information.\n" "${_SCRIPT_INVOKED_BASENAME}" >&2
        return 1
    fi

    # Dispatch the requested command directly here instead of through a one-use wrapper.
    case "$1" in
    install)
        _script-install
        ;;
    uninstall)
        _script-uninstall
        ;;
    update)
        _script-update
        ;;
    *)
        _echo-critical "Unknown command: '$1'"
        printf "Try '%s --help' for more information.\n" "${_SCRIPT_INVOKED_BASENAME}" >&2
        return 1
        ;;
    esac
)

_script-parse-args "$@"
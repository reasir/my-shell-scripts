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

# Bin directory that in the $PATH with symlinks
_SUITE_BIN_DIR="${HOME}/.local/bin"
declare -r _SUITE_BIN_DIR

# Local development directory of `my-shell-scripts` suite.
# Resolve the checkout root from the control script's src/ directory.
_SUITE_DEV_DIR="$(realpath -m "${_SCRIPT_FILE_DIR}/..")"
declare -r _SUITE_DEV_DIR

_SUITE_SHELL_EXTENSIONS=("sh" "bash" "zsh" "fish" "ksh" "csh" "tcsh" "dash")
declare -ra _SUITE_SHELL_EXTENSIONS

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


_script-is-running-from-installed-copy() {
    [[ "${_SCRIPT_FILE_ABSOLUTE_PATH}" == "$(realpath -m "${_SUITE_INSTALLATION_DIR}")"/* ]]
}

_script-has-valid-suite-dev-dir() {
    [[ "${_SUITE_DEV_DIR}" != "${_SUITE_BIN_DIR}" ]] && [[ "${_SUITE_DEV_DIR}" != "${_SUITE_BIN_DIR}"/* ]] && [[ -d "${_SUITE_DEV_DIR}/src" ]]
}

_script-install() {
    local script
    local script_name

    if _script-is-running-from-installed-copy; then
        _echo-critical "Already installed. Use 'update' to update."
        return 1
    fi

    if ! _script-has-valid-suite-dev-dir; then
        _echo-critical "Development checkout must resolve outside ${_SUITE_BIN_DIR}: ${_SUITE_DEV_DIR}"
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

    if ! _ask-yes-no "Install my-shell-scripts into ${_SUITE_INSTALLATION_DIR}/ ?"; then
        _echo-warning 'Installation cancelled.'
        return 1
    fi

    _echo-info 'Installing suite...'

    _echo-info "Copying installation directory: ${_SUITE_INSTALLATION_DIR}"
    mkdir -p "${_SUITE_INSTALLATION_DIR}"
    mkdir -p "${_SUITE_BIN_DIR}"
    cp -aT "${_SUITE_DEV_DIR}/src" "${_SUITE_INSTALLATION_DIR}"
    find "${_SUITE_INSTALLATION_DIR}" -type f -name 'my-*' -exec chmod ug+x {} \;

    while IFS= read -r -d '' script; do
        # Normalize the installed script path to the command name exposed in bin/.
        script_name="${script##*/}"
        for ext in "${_SUITE_SHELL_EXTENSIONS[@]}"; do
            script_name="${script_name%."${ext}"}"
        done

        if [[ -n "${_ASSUME_YES:-}" ]] || [[ ! -e "${_SUITE_BIN_DIR}/${script_name}" ]]; then
            _echo-info "Creating link: ${_SUITE_BIN_DIR}/${script_name} -> ${script}"
            ln -sf "${script}" "${_SUITE_BIN_DIR}/${script_name}"
        else
            _echo-warning "Skipping ${_SUITE_BIN_DIR}/${script_name} (already exists, use --yes/-y to overwrite)"
        fi
    done < <(find "${_SUITE_INSTALLATION_DIR}" -type f -name 'my-*' -print0)


    _echo-success 'Installation complete.'
}

_script-uninstall() {
    if [[ ! -d "${_SUITE_INSTALLATION_DIR}" ]]; then
        if [[ -z "${_ASSUME_YES:-}" ]]; then
            _echo-critical "Installation directory does not exist: ${_SUITE_INSTALLATION_DIR}"
            printf 'Nothing to uninstall.\n' >&2
            return 1
        fi

        _echo-warning "Installation directory does not exist: ${_SUITE_INSTALLATION_DIR}"
    fi

    if ! _ask-yes-no "Uninstall my-shell-scripts from ${_SUITE_INSTALLATION_DIR}?"; then
        _echo-warning 'Uninstallation cancelled.'
        return 1
    fi

    _echo-info 'Uninstalling suite...'


    # Removing installed links:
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

    # Remove installation directory:
    if [[ -d "${_SUITE_INSTALLATION_DIR}" ]]; then
        _echo-info "Removing installation directory: ${_SUITE_INSTALLATION_DIR}"
        rm -rf "${_SUITE_INSTALLATION_DIR}"
    fi

    _echo-success 'Uninstallation complete.'
}

_script-update() {
    if _script-is-running-from-installed-copy; then
        _echo-critical 'Update must be run from a development checkout, not from the installed copy.'
        return 1
    fi

    if ! _script-has-valid-suite-dev-dir; then
        _echo-critical "Development checkout must resolve outside ${_SUITE_BIN_DIR}: ${_SUITE_DEV_DIR}"
        return 1
    fi

    if [[ ! -d "${_SUITE_INSTALLATION_DIR}" ]]; then
        _echo-critical "Installation directory does not exist: ${_SUITE_INSTALLATION_DIR}"
        printf 'Nothing to update. Install the suite first.\n' >&2
        return 1
    fi

    if ! _ask-yes-no "Update my-shell-scripts by uninstalling and reinstalling from ${_SUITE_DEV_DIR}?"; then
        _echo-warning 'Update cancelled.'
        return 1
    fi

    _echo-info 'Updating suite...'
    echo

    _ASSUME_YES=1
    _script-uninstall
    echo
    _script-install
}

_script-parse-args() (
    # ----------------------------------------
    # Boiler plate for every `_script-parse-args` function definition
    _init-set-execution-flags
    _init-set-locale

    local -r _script_short_parameters='hvy'
    local -r _script_long_parameters='help,version,yes,no-color'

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
            _flow-assume-yes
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
        _script-install || return 1
        ;;
    uninstall)
        _script-uninstall || return 1
        ;;
    update)
        _script-update || return 1
        ;;
    *)
        _echo-critical "Unknown command: '$1'"
        printf "Try '%s --help' for more information.\n" "${_SCRIPT_INVOKED_BASENAME}" >&2
        return 1
        ;;
    esac
)

_script-parse-args "$@"
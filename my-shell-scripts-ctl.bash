#!/usr/bin/env bash

_SCRIPT_DESCRIPTION="
Install, Uninstall and Update \"my-shell-scripts\" suite.
"

_SCRIPT_FILE_DIR=$(dirname "$(realpath "${BASH_SOURCE[0]}")")
readonly _SCRIPT_FILE_DIR

source "${_SCRIPT_FILE_DIR}/modules/loader.bash" || {
	printf "CRITICAL ERROR: Failed to source loader module: %s/../lib/loader.bash\n" "${_SCRIPT_FILE_DIR}" >&2
	exit 1
}

_script-init() {
	_loader-import-modules \
		"${_SCRIPT_FILE_DIR}/modules/init.bash" \
		"${_SCRIPT_FILE_DIR}/modules/flow.bash" \
        || return 1
    _init-require-commands \
        "getopt" \
		"find" \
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

print_usage() {
	cat <<EOF
${_SCRIPT_INVOKED_BASENAME}:
${_SCRIPT_DESCRIPTION}

Usage:
  ${_SCRIPT_INVOKED_BASENAME} COMMAND [options]

Commands:
  install     Install the shell scripts collection
  uninstall   Uninstall the shell scripts collection
  update      Update the shell scripts collection

Options:
  -y, --yes       Force the operation without prompts
  -h, --help      Show this help message and exit
  -v, --version   Show version information and exit

Examples:
    ${_SCRIPT_INVOKED_BASENAME} install
    ${_SCRIPT_INVOKED_BASENAME} install --yes
    ${_SCRIPT_INVOKED_BASENAME} uninstall -y
    ${_SCRIPT_INVOKED_BASENAME} update
EOF
}


set -euo pipefail

readonly SHELL_EXTENSIONS=("sh" "bash" "zsh" "fish" "ksh" "csh" "tcsh" "dash")


declare SRC_DIR
SRC_DIR="$(dirname "$(realpath "${_SCRIPT_FILE_ABSOLUTE_PATH}")")"



do_install() {
    local script_name link_name

    # Check if already installed (running from installation directory)
    if [[ "$(realpath "${SRC_DIR}")" == "$(realpath "${_SUITE_INSTALLATION_DIR}")" ]]; then
        echo "Error: Already installed. Use 'update' to update." >&2
        exit 1
    fi

    # Check if installation directory already exists (prevent accidental overwrite)
    if [[ -d ${_SUITE_INSTALLATION_DIR} ]]; then
        echo "Error: Installation directory '${_SUITE_INSTALLATION_DIR}' already exists." >&2
        echo "Use 'update' or remove '${_SUITE_INSTALLATION_DIR}' and try again." >&2
        exit 1
    fi

    # Check if ~/.local/bin/ is in PATH
    if [[ ":${PATH}:" != *":${_SUITE_BIN_DIR}:"* ]]; then
        echo "Error: ${_SUITE_BIN_DIR} is not in \$PATH" >&2
        echo "Please add it to your PATH before installing." >&2
        exit 1
    fi

    echo "Installing... (force=${FORCE})"

    # Create installation directory
    mkdir -p "${_SUITE_INSTALLATION_DIR}"
    mkdir -p "${_SUITE_BIN_DIR}"

    # Copy content of src directory to target
    cp -aT "${SRC_DIR}" "${_SUITE_INSTALLATION_DIR}"

    # Add ug+x to all scripts matching `my-*` pattern recursively
    find "${_SUITE_INSTALLATION_DIR}" -type f -name "my-*" -exec chmod ug+x {} \;

    # Create symlinks for ~/.local/bash/my-shell-scripts/*/my-*
    while IFS= read -r -d '' script; do
        script_name="$(basename "${script}")"
        link_name="${script_name}"
        # Strip known shell extensions
        for ext in "${SHELL_EXTENSIONS[@]}"; do
            link_name="${link_name%."${ext}"}"
        done
        if [[ ${FORCE} == true ]] || [[ ! -e "${_SUITE_BIN_DIR}/${link_name}" ]]; then
            ln -sf "${script}" "${_SUITE_BIN_DIR}/${link_name}"
            echo "Created link: ${_SUITE_BIN_DIR}/${link_name} -> ${script}"
        else
            echo "Skipping ${link_name} (already exists, use --yes/-y to overwrite)"
        fi
    done < <(find "${_SUITE_INSTALLATION_DIR}" -mindepth 2 -type f -name "my-*" -print0)

    # Create symlink for the main script (my-shell-scripts.*)
    local main_script=""
    for ext in "${SHELL_EXTENSIONS[@]}"; do
        if [[ -f "${_SUITE_INSTALLATION_DIR}/my-shell-scripts.${ext}" ]]; then
            main_script="${_SUITE_INSTALLATION_DIR}/my-shell-scripts.${ext}"
            break
        fi
    done

    if [[ -n ${main_script} ]]; then
        link_name="my-shell-scripts"
        if [[ ${FORCE} == true ]] || [[ ! -e "${_SUITE_BIN_DIR}/${link_name}" ]]; then
            ln -sf "${main_script}" "${_SUITE_BIN_DIR}/${link_name}"
            echo "Created link: ${_SUITE_BIN_DIR}/${link_name} -> ${main_script}"
        else
            echo "Skipping ${link_name} (already exists, use --yes/-y to overwrite)"
        fi
    fi

    echo "Installation complete."
}

do_uninstall() {
    echo "Uninstalling... (force=${FORCE})"

    # If installation dir missing: error out unless forced
    if [[ ! -d ${_SUITE_INSTALLATION_DIR} ]]; then
        if [[ ${FORCE} != true ]]; then
            echo "Error: Installation directory '${_SUITE_INSTALLATION_DIR}' does not exist." >&2
            echo "Nothing to uninstall." >&2
            exit 1
        else
            echo "Warning: Installation directory '${_SUITE_INSTALLATION_DIR}' does not exist. Proceeding due to -yes/-y."
        fi
    fi

    # Remove symlinks in _SUITE_BIN_DIR that point to _SUITE_INSTALLATION_DIR or nested paths
    if [[ -d ${_SUITE_BIN_DIR} ]]; then
        local link target
        while IFS= read -r -d '' link; do
            if [[ -L ${link} ]]; then
                target="$(readlink -f "${link}" 2>/dev/null || true)"
                if [[ -n ${target} && ${target} == "${_SUITE_INSTALLATION_DIR}"* ]]; then
                    echo "Removing link: ${link}"
                    rm -f "${link}"
                fi
            fi
        done < <(find "${_SUITE_BIN_DIR}" -maxdepth 1 -type l -print0)
    fi

    # Remove installation directory if it exists
    if [[ -d ${_SUITE_INSTALLATION_DIR} ]]; then
        echo "Removing installation directory: ${_SUITE_INSTALLATION_DIR}"
        rm -rf "${_SUITE_INSTALLATION_DIR}" && echo "Uninstallation complete." && exit 0
    else
        echo "Uninstallation complete."
    fi
}

do_update() {
    echo "Updating... (force=${FORCE})"

    # Remove symlinks in _SUITE_BIN_DIR that point to _SUITE_INSTALLATION_DIR or nested paths.
    # This must be implemented here (this script manages how to uninstall itself).
    if [[ -d ${_SUITE_BIN_DIR} ]]; then
        local link target
        while IFS= read -r -d '' link; do
            if [[ -L ${link} ]]; then
                target="$(readlink -f "${link}" 2>/dev/null || true)"
                if [[ -n ${target} && ${target} == "${_SUITE_INSTALLATION_DIR}"* ]]; then
                    echo "Removing link: ${link}"
                    rm -f "${link}"
                fi
            fi
        done < <(find "${_SUITE_BIN_DIR}" -maxdepth 1 -type l -print0)
    fi

    # Remove installation directory if it exists,
    # and on the same line of code (to avoid reading lines of the missing file),
    # call newer version of `my-shell-scripts.bash`
    # (it should manage how to install new version).
    if [[ -d ${_SUITE_INSTALLATION_DIR} ]]; then
        echo "Removing installation directory: ${_SUITE_INSTALLATION_DIR}"
        rm -rf "${_SUITE_INSTALLATION_DIR}" && echo "Uninstallation complete." && echo && bash -c "${_SUITE_PROJECT_DIR}/src/my-shell-scripts.bash install"
    else
        echo "Uninstallation complete." && echo && bash -c "${_SUITE_PROJECT_DIR}/src/my-shell-scripts.bash install"
    fi

}

_script-parse-args() (
	_init-set-execution-flags
	_init-set-locale

	local -r _script_short_parameters="hvy"
	local -r _script_long_parameters="help,version,yes,no-color"

	local parsed
	parsed=$(
		getopt \
		--options "$_script_short_parameters" \
		--longoptions "$_script_long_parameters" \
		--name "${_SCRIPT_INVOKED_BASENAME}" -- "$@") || \
		{
			_echo-critical "Parsing Error";
			return 1
		}

	# `set --` replaces script's received arguments with parsed ones
	eval set -- "$parsed"

    FORCE=false
    
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help)
                print_usage
                exit 0
                ;;
            -v | --version)
                _init-print-version
                exit 0
                ;;
            --no-color)
                _init-disable-colors
                shift
                ;;
            -y | --yes)
                _init-assume-yes
                FORCE=true
                shift
                ;;
	    	--)
                shift
                break
		    	;;
            *)
                _echo-critical "Unknown option: $1"
                echo "Try '${_SCRIPT_INVOKED_BASENAME} --help' for more information." >&2
                exit 1
                ;;
        esac
    done


    # Validate that exactly one non-option argument (the command) remains
    if [[ $# -ne 1 ]]; then
        _echo-critical "Exactly one command must be provided."
        echo "Try '${_SCRIPT_INVOKED_BASENAME} --help' for more information." >&2
        return 1
    fi

    COMMAND="$1"

    case "${COMMAND}" in
        install | uninstall | update)
            ;;
        *)
            _echo-critical "Unknown command: '${COMMAND}'"
            echo "Try '${_SCRIPT_INVOKED_BASENAME} --help' for more information." >&2
            return 1
            ;;
    esac

    case "${COMMAND}" in
        install)
            do_install
            ;;
        uninstall)
            do_uninstall
            ;;
        update)
            do_update
            ;;
    esac
)

_script-parse-args "$@"
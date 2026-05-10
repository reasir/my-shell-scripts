#!/usr/bin/env bash

set -euo pipefail

readonly SCRIPT_NAME="my-shell-scripts"
readonly SHELL_EXTENSIONS=("sh" "bash" "zsh" "fish" "ksh" "csh" "tcsh" "dash")
readonly _SUITE_BIN_DIR="${HOME}/.local/bin"
readonly _SUITE_INSTALLATION_DIR="${HOME}/.local/bin/my-shell-scripts"

# Directory where I keep my projects to update from there
readonly _SUITE_PROJECT_DIR="${HOME}/Projects/my-shell-scripts"

declare SRC_DIR
SRC_DIR="$(dirname "$(realpath "$0")")"

# Determine script version
if [[ -r "${SRC_DIR}/VERSION" ]]; then
    VERSION="$(<"${SRC_DIR}/VERSION")"
else
    VERSION="0.0.0"
fi
VERSION="${VERSION%%$'\r'}" # remove possible CR from Windows-formatted files

FORCE=false
COMMAND=""

show_help() {
    cat <<EOF
Usage: ${SCRIPT_NAME} <command> [options]

Commands:
    install     Install the shell scripts collection
    uninstall   Uninstall the shell scripts collection
    update      Update the shell scripts collection

Options:
    -f, --force     Force the operation without prompts
    -h, --help      Show this help message and exit
    -v, --version   Show version information and exit

Examples:
    ${SCRIPT_NAME} install
    ${SCRIPT_NAME} install --force
    ${SCRIPT_NAME} uninstall -f
    ${SCRIPT_NAME} update
EOF
}

show_version() {
    echo "${SCRIPT_NAME}"
    echo "Version: ${VERSION}"
}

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
            echo "Skipping ${link_name} (already exists, use --force to overwrite)"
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
            echo "Skipping ${link_name} (already exists, use --force to overwrite)"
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
            echo "Warning: Installation directory '${_SUITE_INSTALLATION_DIR}' does not exist. Proceeding due to --force."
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
    local project_version installed_version

    # Check if project directory exists
    if [[ ! -d "${_SUITE_PROJECT_DIR}/src" ]]; then
        echo "Error: Project source directory '${_SUITE_PROJECT_DIR}/src' does not exist." >&2
        exit 1
    fi

    # Read project version
    if [[ -r "${_SUITE_PROJECT_DIR}/src/VERSION" ]]; then
        project_version="$(<"${_SUITE_PROJECT_DIR}/src/VERSION")"
        project_version="${project_version%%$'\r'}"
    else
        echo "Error: Could not determine version of the project to install." >&2
        exit 1
    fi
    # Trim leading/trailing whitespace
    project_version="${project_version#"${project_version%%[![:space:]]*}"}"
    project_version="${project_version%"${project_version##*[![:space:]]}"}"

    # Read installed version (if installed)
    if [[ -r "${_SUITE_INSTALLATION_DIR}/VERSION" ]]; then
        installed_version="$(<"${_SUITE_INSTALLATION_DIR}/VERSION")"
        installed_version="${installed_version%%$'\r'}"
    else
        echo "Error: Could not determine version of the installed project." >&2
        exit 1
    fi
    # Trim leading/trailing whitespace
    installed_version="${installed_version#"${installed_version%%[![:space:]]*}"}"
    installed_version="${installed_version%"${installed_version##*[![:space:]]}"}"

    # Compare versions (simple string comparison)
    if [[ ${project_version} == "${installed_version}"   ]] && [[ ${FORCE} != true ]]; then
        echo "Project version is the same as installed version. Nothing to update."
        echo "Use --force to update anyway."
        echo
        echo "Installed version: ${installed_version}"
        echo "Project version:   ${project_version}"
        exit 0
    fi

    echo "Updating: ${installed_version} -> ${project_version}"
    echo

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

parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help)
                show_help
                exit 0
                ;;
            -v | --version)
                show_version
                exit 0
                ;;
            -f | --force)
                FORCE=true
                shift
                ;;
            install | uninstall | update)
                if [[ -n ${COMMAND} ]]; then
                    echo "Error: Only one command can be specified" >&2
                    exit 1
            fi
                COMMAND="$1"
                shift
                ;;
            *)
                echo "Error: Unknown option or command: $1" >&2
                echo "Try '${SCRIPT_NAME} --help' for more information." >&2
                exit 1
                ;;
        esac
    done
}

main() {
    parse_args "$@"

    if [[ -z ${COMMAND} ]]; then
        echo "Error: No command specified" >&2
        echo "Try '${SCRIPT_NAME} --help' for more information." >&2
        exit 1
    fi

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
}

main "$@"

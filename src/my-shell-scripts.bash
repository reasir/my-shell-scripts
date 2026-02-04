#!/usr/bin/env bash

set -euo pipefail

readonly SCRIPT_NAME="my-shell-scripts"
readonly SHELL_EXTENSIONS=("sh" "bash" "zsh" "fish" "ksh" "csh" "tcsh" "dash")
readonly BIN_DIR="${HOME}/.local/bin"
readonly INSTALLATION_DIR="${HOME}/.local/bash/my-shell-scripts"

# Directory where I keep my projects to update from there
readonly PROJECT_DIR="${HOME}/Projects/my-shell-scripts"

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

# Compare two semantic versions. Returns:
# 0 if v1 == v2, 1 if v1 > v2, 2 if v1 < v2
version_compare() {
    local v1="$1" v2="$2"
    if [[ ${v1} == "${v2}"   ]]; then
        return 0
    fi
    local IFS='.'
    # shellcheck disable=SC2206
    local v1_parts=(${v1})
    # shellcheck disable=SC2206
    local v2_parts=(${v2})
    local i
    # Fill empty positions with zeros
    for ((i = ${#v1_parts[@]}; i < ${#v2_parts[@]}; i++)); do
        v1_parts[i]=0
    done
    for ((i = ${#v2_parts[@]}; i < ${#v1_parts[@]}; i++)); do
        v2_parts[i]=0
    done
    for ((i = 0; i < ${#v1_parts[@]}; i++)); do
        if ((10#${v1_parts[i]} > 10#${v2_parts[i]})); then
            return 1
        fi
        if ((10#${v1_parts[i]} < 10#${v2_parts[i]})); then
            return 2
        fi
    done
    return 0
}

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
    if [[ "$(realpath "${SRC_DIR}")" == "$(realpath "${INSTALLATION_DIR}")" ]]; then
        echo "Error: Already installed. Use 'update' to update." >&2
        exit 1
    fi

    # Check if installation directory already exists (prevent accidental overwrite)
    if [[ -d ${INSTALLATION_DIR} ]]; then
        echo "Error: Installation directory '${INSTALLATION_DIR}' already exists." >&2
        echo "Use 'update' or remove '${INSTALLATION_DIR}' and try again." >&2
        exit 1
    fi

    # Check if ~/.local/bin/ is in PATH
    if [[ ":${PATH}:" != *":${BIN_DIR}:"* ]]; then
        echo "Error: ${BIN_DIR} is not in \$PATH" >&2
        echo "Please add it to your PATH before installing." >&2
        exit 1
    fi

    echo "Installing... (force=${FORCE})"

    # Create installation directory
    mkdir -p "${INSTALLATION_DIR}"
    mkdir -p "${BIN_DIR}"

    # Copy content of src directory to target
    cp -aT "${SRC_DIR}" "${INSTALLATION_DIR}"

    # Add ug+x to all scripts matching `my-*` pattern recursively
    find "${INSTALLATION_DIR}" -type f -name "my-*" -exec chmod ug+x {} \;

    # Create symlinks for ~/.local/bash/my-shell-scripts/*/my-*
    while IFS= read -r -d '' script; do
        script_name="$(basename "${script}")"
        link_name="${script_name}"
        # Strip known shell extensions
        for ext in "${SHELL_EXTENSIONS[@]}"; do
            link_name="${link_name%."${ext}"}"
        done
        if [[ ${FORCE} == true ]] || [[ ! -e "${BIN_DIR}/${link_name}" ]]; then
            ln -sf "${script}" "${BIN_DIR}/${link_name}"
            echo "Created link: ${BIN_DIR}/${link_name} -> ${script}"
        else
            echo "Skipping ${link_name} (already exists, use --force to overwrite)"
        fi
    done < <(find "${INSTALLATION_DIR}" -mindepth 2 -type f -name "my-*" -print0)

    # Create symlink for the main script (my-shell-scripts.*)
    local main_script=""
    for ext in "${SHELL_EXTENSIONS[@]}"; do
        if [[ -f "${INSTALLATION_DIR}/my-shell-scripts.${ext}" ]]; then
            main_script="${INSTALLATION_DIR}/my-shell-scripts.${ext}"
            break
        fi
    done

    if [[ -n ${main_script} ]]; then
        link_name="my-shell-scripts"
        if [[ ${FORCE} == true ]] || [[ ! -e "${BIN_DIR}/${link_name}" ]]; then
            ln -sf "${main_script}" "${BIN_DIR}/${link_name}"
            echo "Created link: ${BIN_DIR}/${link_name} -> ${main_script}"
        else
            echo "Skipping ${link_name} (already exists, use --force to overwrite)"
        fi
    fi

    echo "Installation complete."
}

do_uninstall() {
    echo "Uninstalling... (force=${FORCE})"

    # If installation dir missing: error out unless forced
    if [[ ! -d ${INSTALLATION_DIR} ]]; then
        if [[ ${FORCE} != true ]]; then
            echo "Error: Installation directory '${INSTALLATION_DIR}' does not exist." >&2
            echo "Nothing to uninstall." >&2
            exit 1
        else
            echo "Warning: Installation directory '${INSTALLATION_DIR}' does not exist. Proceeding due to --force."
        fi
    fi

    # Remove symlinks in BIN_DIR that point to INSTALLATION_DIR or nested paths
    if [[ -d ${BIN_DIR} ]]; then
        local link target
        while IFS= read -r -d '' link; do
            if [[ -L ${link} ]]; then
                target="$(readlink -f "${link}" 2>/dev/null || true)"
                if [[ -n ${target} && ${target} == "${INSTALLATION_DIR}"* ]]; then
                    echo "Removing link: ${link}"
                    rm -f "${link}"
                fi
            fi
        done < <(find "${BIN_DIR}" -maxdepth 1 -type l -print0)
    fi

    # Remove installation directory if it exists
    if [[ -d ${INSTALLATION_DIR} ]]; then
        echo "Removing installation directory: ${INSTALLATION_DIR}"
        rm -rf "${INSTALLATION_DIR}" && echo "Uninstallation complete." && exit 0
    else
        echo "Uninstallation complete."
    fi
}

do_update() {
    local project_src="${PROJECT_DIR}/src"
    local project_version installed_version

    # Check if project directory exists
    if [[ ! -d ${project_src} ]]; then
        echo "Error: Project source directory '${project_src}' does not exist." >&2
        exit 1
    fi

    # Read project version
    if [[ -r "${project_src}/VERSION" ]]; then
        project_version="$(<"${project_src}/VERSION")"
        project_version="${project_version%%$'\r'}"
    else
        project_version="0.0.0"
    fi

    # Read installed version (if installed)
    if [[ -r "${INSTALLATION_DIR}/VERSION" ]]; then
        installed_version="$(<"${INSTALLATION_DIR}/VERSION")"
        installed_version="${installed_version%%$'\r'}"
    else
        installed_version="0.0.0"
    fi

    # Compare versions
    version_compare "${project_version}" "${installed_version}"
    local cmp_result=$?

    if [[ ${cmp_result} -ne 1 ]] && [[ ${FORCE} != true ]]; then
        echo "Project version is not newer than installed version. Nothing to update."
        echo "Use --force to update anyway."
        echo
        echo "Installed version: ${installed_version}"
        echo "Project version:   ${project_version}"
        exit 0
    fi

    echo "Updating: ${installed_version} -> ${project_version}"
    echo

    # Remove symlinks in BIN_DIR that point to INSTALLATION_DIR or nested paths.
    # This must be implemented here (this script manages how to uninstall itself).
    if [[ -d ${BIN_DIR} ]]; then
        local link target
        while IFS= read -r -d '' link; do
            if [[ -L ${link} ]]; then
                target="$(readlink -f "${link}" 2>/dev/null || true)"
                if [[ -n ${target} && ${target} == "${INSTALLATION_DIR}"* ]]; then
                    echo "Removing link: ${link}"
                    rm -f "${link}"
                fi
            fi
        done < <(find "${BIN_DIR}" -maxdepth 1 -type l -print0)
    fi

    # Remove installation directory if it exists,
    # and on the same line of code (to avoid reading lines of the missing file),
    # call newer version of `my-shell-scripts.bash`
    # (it should manage how to install new version).
    if [[ -d ${INSTALLATION_DIR} ]]; then
        echo "Removing installation directory: ${INSTALLATION_DIR}"
        rm -rf "${INSTALLATION_DIR}" && echo "Uninstallation complete." && echo && bash -c "${PROJECT_DIR}/src/my-shell-scripts.bash install"
    else
        echo "Uninstallation complete." && echo && bash -c "${PROJECT_DIR}/src/my-shell-scripts.bash install"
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

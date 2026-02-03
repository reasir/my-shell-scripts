#!/usr/bin/env bash

set -euo pipefail

readonly SCRIPT_NAME="my-shell-scripts"
readonly VERSION="0.1.0"
readonly SHELL_EXTENSIONS=("sh" "bash" "zsh" "fish" "ksh" "csh" "tcsh" "dash")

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
    echo "${SCRIPT_NAME} version ${VERSION}"
}

do_install() {
    local src_dir target_dir bin_dir script_name link_name

    bin_dir="${HOME}/.local/bin"
    target_dir="${HOME}/.local/bash/my-shell-scripts"

    # Check if ~/.local/bin/ is in PATH
    if [[ ":${PATH}:" != *":${bin_dir}:"* ]]; then
        echo "Error: ${bin_dir} is not in \$PATH" >&2
        echo "Please add it to your PATH before installing." >&2
        exit 1
    fi

    # Determine source directory (where this script is located)
    src_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

    echo "Installing... (force=${FORCE})"

    # Create target directory
    mkdir -p "${target_dir}"
    mkdir -p "${bin_dir}"

    # Copy content of src directory to target
    cp -aT "${src_dir}"* "${target_dir}"

    # Add ug+x to all scripts matching `my-*` pattern recursively
    find "${target_dir}" -type f -name "my-*" -exec chmod ug+x {} \;

    # Create symlinks for ~/.local/bash/my-shell-scripts/*/my-*
    while IFS= read -r -d '' script; do
        script_name="$(basename "${script}")"
        link_name="${script_name}"
        # Strip known shell extensions
        for ext in "${SHELL_EXTENSIONS[@]}"; do
            link_name="${link_name%."${ext}"}"
        done
        if [[ ${FORCE} == true ]] || [[ ! -e "${bin_dir}/${link_name}" ]]; then
            ln -sf "${script}" "${bin_dir}/${link_name}"
            echo "Created link: ${bin_dir}/${link_name} -> ${script}"
        else
            echo "Skipping ${link_name} (already exists, use --force to overwrite)"
        fi
    done < <(find "${target_dir}" -mindepth 2 -type f -name "my-*" -print0)

    # Create symlink for the main script (my-shell-scripts.*)
    local main_script=""
    for ext in "${SHELL_EXTENSIONS[@]}"; do
        if [[ -f "${target_dir}/my-shell-scripts.${ext}" ]]; then
            main_script="${target_dir}/my-shell-scripts.${ext}"
            break
        fi
    done

    if [[ -n ${main_script} ]]; then
        link_name="my-shell-scripts"
        if [[ ${FORCE} == true ]] || [[ ! -e "${bin_dir}/${link_name}" ]]; then
            ln -sf "${main_script}" "${bin_dir}/${link_name}"
            echo "Created link: ${bin_dir}/${link_name} -> ${main_script}"
        else
            echo "Skipping ${link_name} (already exists, use --force to overwrite)"
        fi
    fi

    echo "Installation complete."
}

do_uninstall() {
    # TODO: Implement uninstall logic
    echo "Uninstalling... (force=${FORCE})"
}

do_update() {
    # TODO: Implement update logic
    echo "Updating... (force=${FORCE})"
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

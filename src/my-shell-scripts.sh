#!/usr/bin/env bash

set -euo pipefail

readonly SCRIPT_NAME="my-shell-scripts"
readonly VERSION="0.1.0"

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
    # TODO: Implement install logic
    echo "Installing... (force=${FORCE})"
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
                if [[ -n ${COMMAND}   ]]; then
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

    if [[ -z ${COMMAND}   ]]; then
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

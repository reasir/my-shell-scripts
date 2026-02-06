#!/usr/bin/env bash

SCRIPT_DESCRIPTION="
A simple \"Hello World\".
Also, example for other scripts.
"

SCRIPT_VERSION="2.0.0"

# Preparation
#
# `-e`: "Exit on Error".
#    Quit the script immediately if any of commands fails.
#
# `-u`: "Unset variables".
#    Treat unset variables (variables that have not been defined)
#    as an error when expanding them.
#
# `-o pipefail`: "Pipe Failure"
#    Change how the exit status of a pipeline is determined.
#    Ensures the pipeline returns a failure status if any command within it fails
#    (by default exit status is the exit status of the last command).
set -euo pipefail


# Set script name
readonly SCRIPT_NAME="${0##*/}"

# Trim new lines on the sides of the descriptions
shopt -s extglob # Set "Extended Globbing" for pattern `+($'\n')` to work
SCRIPT_DESCRIPTION="${SCRIPT_DESCRIPTION##+($'\n')}" # Trim beginning of the string
readonly SCRIPT_DESCRIPTION="${SCRIPT_DESCRIPTION%%+($'\n')}" # Trim the end of the string
shopt -u extglob # Unset "Extended Globbing"

readonly SCRIPT_VERSION="$SCRIPT_VERSION"


print_usage() {
    cat <<EOF
Usage: ${SCRIPT_NAME} [OPTIONS]

${SCRIPT_DESCRIPTION}

Options:
  -h, --help      Show this help message and exit
  -v, --version   Show version information and exit

Examples:
  ${SCRIPT_NAME}
  ${SCRIPT_NAME} --help

EOF
}

print_version() {
    printf '%s v.%s\n' "${SCRIPT_NAME}" "${SCRIPT_VERSION}"
}

die() {
    printf '%s: error: %s\n' "${SCRIPT_NAME}" "$1" >&2
    exit 1
}

main() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h|--help)
                print_usage
                exit 0
                ;;
            -v|--version)
                print_version
                exit 0
                ;;
            --)
                shift
                break
                ;;
            -*)
                die "unknown option: $1"
                ;;
            *)
                break
                ;;
        esac
        shift
    done

    echo "Hello, World!"
}

main "$@"

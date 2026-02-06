#!/usr/bin/env bash

SCRIPT_FILE_DIR=$(dirname "$(realpath "${BASH_SOURCE[0]}")")
source "${SCRIPT_FILE_DIR}/../lib/args.bash"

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


# Trim new lines on the sides of the descriptions
shopt -s extglob # Set "Extended Globbing" for pattern `+($'\n')` to work
SCRIPT_DESCRIPTION="${SCRIPT_DESCRIPTION##+($'\n')}" # Trim beginning of the string
readonly SCRIPT_DESCRIPTION="${SCRIPT_DESCRIPTION%%+($'\n')}" # Trim the end of the string
shopt -u extglob # Unset "Extended Globbing"

readonly SCRIPT_VERSION="$SCRIPT_VERSION"


print_usage() {
    cat <<EOF
Usage: ${_S_INVOKED_NAME} [OPTIONS]

${SCRIPT_DESCRIPTION}

Options:
  -h, --help      Show this help message and exit
  -v, --version   Show version information and exit

Examples:
  ${_S_INVOKED_NAME}
  ${_S_INVOKED_NAME} --help

EOF
}

print_version() {
    printf '%s v.%s' "${_S_INVOKED_NAME%%.*}" "${SCRIPT_VERSION}"

    if [[ "$_S_FILE_ABSOLUTE_PATH" == "$INSTALLATION_DIR"/* ]]; then
        printf " (installed version"
    else
        printf " (not installed version"
    fi

    if [[ "$_S_INVOKED_ABSOLUTE_PATH" == "$BIN_DIR"/* ]]; then
        printf ", bin directory)\n"
    else
        printf ")\n"
    fi

    echo "_S_INVOKED_PATH =           " "$_S_INVOKED_PATH"
    echo "_S_INVOKED_ABSOLUTE_PATH =  " "$_S_INVOKED_ABSOLUTE_PATH"
    echo "_S_INVOKED_NAME =           " "$_S_INVOKED_NAME"
    echo "_S_FILE_PATH =              " "$_S_FILE_PATH"
    echo "_S_FILE_ABSOLUTE_PATH =     " "$_S_FILE_ABSOLUTE_PATH"
    echo "_S_FILE_NAME =              " "$_S_FILE_NAME"

}

die() {
    printf '%s: error: %s\n' "${$_S_INVOKED_NAME}" "$1" >&2
    exit 1
}

parse_args() {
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

    main "$@"
}

main() {
    echo "Hello, World!"
}


parse_args "$@"

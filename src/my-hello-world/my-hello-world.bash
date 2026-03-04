#!/usr/bin/env bash

# Script description.
# In the beginning of the file for ease of access.
# Will be used with options `-h, --help`
#
_S_DESCRIPTION="
A simple \"Hello World\".
Also, example for other scripts.
"

# Script version.
# Will be used to calculate the version of a whole
# `my-shell-scripts` suite (TODO).
#
_S_VERSION="2.0.1"

# Load dependency libraries.
# (relative paths,
# specific order of loading matters if libs depend on each other)
#
_DEPENDENCIES=(
    "../lib/args.bash"
    "../lib/init.bash"
    "../lib/colors.bash"
)


# Trim new lines on the sides of the descriptions
shopt -s extglob # Set "Extended Globbing" for pattern `+($'\n')` to work
_S_DESCRIPTION="${_S_DESCRIPTION##+($'\n')}" # Trim beginning of the string
_S_DESCRIPTION="${_S_DESCRIPTION%%+($'\n')}" # Trim the end of the string
shopt -u extglob # Unset "Extended Globbing"
readonly _S_DESCRIPTION="${_S_DESCRIPTION}"

# Make internal variables unchangeable
readonly _S_VERSION="${_S_VERSION}"

# Define directory of a script file.
# Ensures the script finds libraries relative to itself, not the user's current folder.
#
# Use `realpath ` because it returns an absolute canonical path,
# (resolving symlinks), the surrounding `cd`` and `pwd` subshell is redundant in the
# construction `_S_FILE_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )`
readonly _S_FILE_DIR=$(dirname "$(realpath "${BASH_SOURCE[0]}")")

# Load all declared libraries
for _lib in "${_DEPENDENCIES[@]}"; do
    _lib_path="$_S_FILE_DIR/$_lib"

     # Check if file exists AND is readable
    if [ -f "$_lib_path" ] && [ -r "$_lib_path" ]; then
        source "$_lib_path"
    else
        # Redirect error message to Standard Error (stderr)
        echo "ERROR: Unable to load dependency:" >&2
        echo "    $_lib_path" >&2
        exit 1
    fi
done
unset _lib _lib_path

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


# Terminate if this script sourced.
# If `_terminate_if_sourced` returns 1 - terminate the execution of the script
# '2>/dev/null' - suppress errors if 'return' is attempted in a context where it is invalid.
# 'exit 1' serves as a final fallback to ensure termination.
_terminate_if_sourced || (return 1 2>/dev/null || exit 1)

# Terminate if running as `root` or with `sudo`:
_terminate_if_privileged


print_usage() {
    cat <<EOF
Usage: ${_S_INVOKED_NAME} [OPTIONS]

${_S_DESCRIPTION}

Options:
  -n, --name NAME  Greet the specified name instead of "World"

  --no-color       Disable colored output
  -h, --help       Show this help message and exit
  -v, --version    Show version information and exit

Examples:
  ${_S_INVOKED_NAME}
  ${_S_INVOKED_NAME} --name Alice
  ${_S_INVOKED_NAME} --no-color
  ${_S_INVOKED_NAME} --help

EOF
}

print_version() {
    printf '%s v.%s' "${_S_INVOKED_NAME%%.*}" "${_S_VERSION}"

    if [[ "$_S_FILE_ABSOLUTE_PATH" == "$INSTALLATION_DIR"/* ]]; then
        printf " (installed version"
    else
        printf " (not installed version"
    fi

    if [[ "$_S_INVOKED_ABSOLUTE_PATH" == "$BIN_DIR"/* ]]; then
        printf ", \$PATH)\n"
    else
        printf ")\n"
    fi
}

die() {
    printf '%s: error: %s\n' "${_S_INVOKED_NAME}" "$1" >&2
    exit 1
}

parse_args() {
    _NAME="World"

    # Ensure GNU getopt is available
    # GNU `getopt --test` exits with code 4 on success.
    # Capture the exit code in a way that doesn't trip `set -e`.
    local getopt_test_rc=0
    getopt --test > /dev/null 2>&1 && getopt_test_rc=$? || getopt_test_rc=$?
    if [[ $getopt_test_rc -ne 4 ]]; then
        die "GNU getopt is required but not found"
    fi

    local -r SHORT_OPTS="hvn:"
    local -r LONG_OPTS="help,version,no-color,name:"

    local parsed
    parsed=$(getopt --options "$SHORT_OPTS" --longoptions "$LONG_OPTS" --name "${_S_INVOKED_NAME}" -- "$@") \
        || exit 1

    eval set -- "$parsed" # `set --` replaces script's arguments with parsed

    while true; do
        case "$1" in
            -h|--help)
                print_usage
                exit 0
                ;;
            -v|--version)
                print_version
                exit 0
                ;;
            --no-color)
                _disable_colors
                shift
                ;;
            -n|--name)
                _NAME="$2"
                shift 2 # first - past argument, second - past value
                ;;
            --)
                shift
                break
                ;;
            *)
                die "Unexpected error parsing arguments"
                ;;
        esac
    done

    main "$@"
}

main() {
    echo "${_C_GREEN}Hello, ${_NAME}!${_C_RESET}"
}


parse_args "$@"

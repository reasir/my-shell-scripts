#!/usr/bin/env bash

#
# Script description.
# In the beginning of the file for ease of access.
# Will be used with options `-h, --help`
#

_S_DESCRIPTION="
A simple \"Hello World\".
Also, example for other scripts.
"


#
# Script version.
# Will be used to calculate the version of a whole
# `my-shell-scripts` suite (TODO).
#

_S_VERSION="2.0.1"


#
# Load dependency libraries.
#

_DEPENDENCIES=(
    "../lib/args.bash"
    "../lib/init.bash"
    "../lib/colors.bash"
)

# Define directory of a script file.
# Ensures the script finds libraries relative to itself, not the user's current folder.
# (because `realpath `returns an absolute canonical path,
# (resolving symlinks), the surrounding `cd`` and `pwd` subshell is redundant in the
# construction `_S_FILE_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )`
_S_FILE_DIR=$(dirname "$(realpath "${BASH_SOURCE[0]}")")

# Dependencies Definition - relative paths
# (specific order of loading matters if libs depend on each other)/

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

# Remove variables after the loop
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


# Trim new lines on the sides of the descriptions
shopt -s extglob # Set "Extended Globbing" for pattern `+($'\n')` to work
_S_DESCRIPTION="${_S_DESCRIPTION##+($'\n')}" # Trim beginning of the string
readonly _S_DESCRIPTION="${_S_DESCRIPTION%%+($'\n')}" # Trim the end of the string
shopt -u extglob # Unset "Extended Globbing"

# Make script version variable unchangeable
readonly _S_VERSION="$_S_VERSION"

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
  -h, --help      Show this help message and exit
  -n, --name NAME Greet the specified name instead of "World"
      --no-color  Disable colored output
  -v, --version   Show version information and exit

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

    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h|--help)
                print_usage
                exit 0
                ;;
            -n|--name)
                [[ $# -lt 2 ]] && die "option '$1' requires an argument"
                _NAME="$2"
                shift
                ;;
            --no-color)
                _disable_colors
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
    echo "${_C_GREEN}Hello, ${_NAME}!${_C_RESET}"
}


parse_args "$@"

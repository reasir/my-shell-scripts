#!/usr/bin/env bash

_SCRIPT_DESCRIPTION="
Clone a remote git repository and its companion '.wiki' repository (if it exists)
into a parent projects directory using a normalized 'host_-_user_-_repo' directory name.
"

# Default parent directory for cloned repositories.
__DEFAULT_OUTPUT_DIRECTORY="${HOME}/Projects_Public"
readonly __DEFAULT_OUTPUT_DIRECTORY

_SCRIPT_FILE_DIR=$(dirname "$(realpath "${BASH_SOURCE[0]}")")
readonly _SCRIPT_FILE_DIR

source "${_SCRIPT_FILE_DIR}/../modules/loader.bash" || {
    printf "CRITICAL ERROR: Failed to source loader module: %s/../modules/loader.bash\n" "${_SCRIPT_FILE_DIR}" >&2
    exit 1
}

__init() {
    _loader-import-modules \
        "${_SCRIPT_FILE_DIR}/../modules/init.bash" \
        "${_SCRIPT_FILE_DIR}/main.bash" ||
        return 1
    _init-require-commands \
        "getopt" \
        "git" \
        "mkdir" \
        "realpath" \
        "sed" ||
        return 1
    _init-sanitize-description "_SCRIPT_DESCRIPTION" ||
        return 1
    _init-terminate-if-calling-script-is-sourced ||
        return 1
    _init-terminate-if-calling-script-is-privileged ||
        return 1
}
# shellcheck disable=SC2317
__init || { return 1 2>/dev/null || exit 1; }

readonly _SCRIPT_DESCRIPTION

__print-usage() {
    cat <<EOF
${_SCRIPT_INVOKED_BASENAME}:
${_SCRIPT_DESCRIPTION}

Usage:
  ${_SCRIPT_INVOKED_BASENAME} [OPTIONS] REPOSITORY

Options:
  -d, --directory DIRECTORY  Parent directory where repositories are cloned
                             (Default: '${__DEFAULT_OUTPUT_DIRECTORY}')

  --no-color                 Disable colored output
  -h, --help                 Show this help message and exit
  -v, --version              Show version information and exit

Notes:
  Cloned directories are named like 'host.com_-_username_-_project'.
  When REPOSITORY does not end with '.wiki', '${_SCRIPT_INVOKED_BASENAME}' also attempts
  to clone '<REPOSITORY>.wiki' into '<DIR>.wiki'; a missing wiki is non-fatal.

Examples:
  ${_SCRIPT_INVOKED_BASENAME} 'https://github.com/user/project'
  ${_SCRIPT_INVOKED_BASENAME} --directory ~/Projects 'https://github.com/user/project'
  ${_SCRIPT_INVOKED_BASENAME} 'https://github.com/user/project.wiki'
  ${_SCRIPT_INVOKED_BASENAME} --help

EOF
}

__parse-args() (
    # ----------------------------------------
    # Boiler plate for every `__parse-args` function definition
    _init-set-execution-flags
    _init-set-locale

    # define parameters for `GNU Getopt` to parse.
    local -r __short_parameters="hvd:"
    local -r __long_parameters="help,version,no-color,directory:"

    # Set default values for arguments
    # shellcheck disable=SC2030
    local __PARAMETER_REPOSITORY=""
    # shellcheck disable=SC2030
    local __PARAMETER_DIRECTORY="${__DEFAULT_OUTPUT_DIRECTORY}"

    local parsed
    parsed=$(
        getopt \
            --options "${__short_parameters}" \
            --longoptions "${__long_parameters}" \
            --name "${_SCRIPT_INVOKED_BASENAME}" -- "$@"
    ) || {
        _echo-critical "Parsing Error"
        return 1
    }

    # `set --` replaces script's received arguments with parsed ones
    eval set -- "${parsed}"

    while true; do
        case "$1" in
        -h | --help)
            __print-usage
            return 0
            ;;
        -v | --version)
            _init-print-version
            return 0
            ;;
        -d | --directory)
            __PARAMETER_DIRECTORY="$2"
            shift 2
            ;;
        --no-color)
            _init-disable-colors
            shift
            ;;
        --)
            # End of options delimiter reached
            shift
            break
            ;;
        *)
            _echo-critical "Unexpected error parsing arguments"
            return 1
            ;;
        esac
    done

    if [[ -z "${__PARAMETER_DIRECTORY}" ]]; then
        _echo-critical "Output directory must not be empty."
        return 1
    fi

    if [[ -e "${__PARAMETER_DIRECTORY}" && ! -d "${__PARAMETER_DIRECTORY}" ]]; then
        _echo-critical "Output path is not a directory: ${__PARAMETER_DIRECTORY}"
        return 1
    fi

    if [[ $# -eq 0 ]]; then
        _echo-critical "Repository argument is required."
        printf "Try '%s --help' for more information.\n" "${_SCRIPT_INVOKED_BASENAME}" >&2
        return 1
    fi

    __PARAMETER_REPOSITORY="$1"
    shift

    if [[ $# -ne 0 ]]; then
        _echo-critical "Unexpected argument(s): $*"
        printf "Try '%s --help' for more information.\n" "${_SCRIPT_INVOKED_BASENAME}" >&2
        return 1
    fi

    _main
)

__parse-args "$@"

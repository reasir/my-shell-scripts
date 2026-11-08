#!/usr/bin/env bash

_SCRIPT_DESCRIPTION="
Check and fix filenames that are invalid on Windows.
"

_SCRIPT_FILE_DIR=$(dirname "$(realpath "${BASH_SOURCE[0]}")")
readonly _SCRIPT_FILE_DIR

source "${_SCRIPT_FILE_DIR}/../modules/loader.bash" || {
    printf 'CRITICAL ERROR: Failed to source loader module: %s/../modules/loader.bash\n' "${_SCRIPT_FILE_DIR}" >&2
    exit 1
}

__init() {
    _loader-import-modules \
        "${_SCRIPT_FILE_DIR}/../modules/init.bash" \
        "${_SCRIPT_FILE_DIR}/../modules/flow.bash" \
        "${_SCRIPT_FILE_DIR}/main.bash" ||
        return 1
    _init-require-commands \
        "dirname" \
        "getopt" \
        "mv" \
        "realpath" ||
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
  ${_SCRIPT_INVOKED_BASENAME} [OPTIONS] [DIRECTORY]

Options:
  --fix            Rename entries with Windows-invalid filenames
    -r, --recursive  Also check entries inside subdirectories
  -y, --yes        Rename without asking (requires --fix)
  --no-color       Disable colored output
  -h, --help       Show this help message and exit
  -v, --version    Show version information and exit

Notes:
    Without --fix, only show the proposed renames. By default, only entries
    immediately inside DIRECTORY are checked; --recursive includes subdirectories.
    Hidden entries are included, and symlinked directories are not followed. Invalid Windows
  characters and control characters are replaced with underscores, trailing
    spaces and dots are removed, and exact reserved device names without a
    suffix are prefixed with an underscore. Existing destinations are never
    overwritten.

Examples:
  ${_SCRIPT_INVOKED_BASENAME}
  ${_SCRIPT_INVOKED_BASENAME} /path/to/check
  ${_SCRIPT_INVOKED_BASENAME} --fix /path/to/check
  ${_SCRIPT_INVOKED_BASENAME} --fix --yes /path/to/check

EOF
}

__parse-args() (
    _init-set-execution-flags
    _init-set-locale

    local -r __short_parameters='hvyr'
    local -r __long_parameters='help,version,yes,fix,recursive,no-color'
    local parsed
    local fix='false'
    local recursive='false'

    parsed=$(
        getopt \
            --options "${__short_parameters}" \
            --longoptions "${__long_parameters}" \
            --name "${_SCRIPT_INVOKED_BASENAME}" -- "$@"
    ) || {
        _echo-critical 'Parsing Error'
        return 1
    }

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
        --no-color)
            _init-disable-colors
            shift
            ;;
        --fix)
            fix='true'
            shift
            ;;
        -r | --recursive)
            recursive='true'
            shift
            ;;
        -y | --yes)
            _flow-assume-yes
            shift
            ;;
        --)
            shift
            break
            ;;
        *)
            _echo-critical 'Unexpected error parsing arguments'
            return 1
            ;;
        esac
    done

    if [[ -n "${_ASSUME_YES:-}" && "${fix}" != 'true' ]]; then
        _echo-critical "'-y/--yes' requires '--fix'."
        return 1
    fi

    if (($# > 1)); then
        _echo-critical 'Expected at most one directory argument.'
        return 1
    fi

    local directory="${1:-.}"
    __WINDOWS_FILENAMES_FIX="${fix}"
    __WINDOWS_FILENAMES_RECURSIVE="${recursive}"
    _main "${directory}"
)

__parse-args "$@"

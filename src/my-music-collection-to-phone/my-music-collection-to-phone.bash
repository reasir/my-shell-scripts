#!/usr/bin/env bash

_SCRIPT_DESCRIPTION="
Copy a music collection for a phone, converting FLAC files to Ogg Vorbis
and preserving all other files and the directory structure.
"

__DEFAULT_JOBS=24
readonly __DEFAULT_JOBS

_SCRIPT_FILE_DIR=$(dirname "$(realpath "${BASH_SOURCE[0]}")")
readonly _SCRIPT_FILE_DIR

# shellcheck disable=SC1091
source "${_SCRIPT_FILE_DIR}/../modules/loader.bash" || {
    printf 'CRITICAL ERROR: Failed to source loader module: %s/../modules/loader.bash\n' "${_SCRIPT_FILE_DIR}" >&2
    exit 1
}

__init() {
    _loader-import-modules \
        "${_SCRIPT_FILE_DIR}/../modules/init.bash" \
        "${_SCRIPT_FILE_DIR}/main.bash" ||
        return 1
    _init-require-commands \
        "bash" \
        "cp" \
        "find" \
        "getopt" \
        "mkdir" \
        "mktemp" \
        "mv" \
        "oggenc" \
        "parallel" \
        "realpath" \
        "rm" \
        "sed" \
        "sort" ||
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
  ${_SCRIPT_INVOKED_BASENAME} [OPTIONS] SOURCE_DIRECTORY DESTINATION_DIRECTORY

Options:
  -j, --jobs JOBS  Number of FLAC conversions to run in parallel
                   (Default: '${__DEFAULT_JOBS}')

  --no-color       Disable colored output
  -h, --help       Show this help message and exit
  -v, --version    Show version information and exit

Notes:
  DESTINATION_DIRECTORY must exist, be empty, and not overlap SOURCE_DIRECTORY.
  FLAC extensions are matched case-insensitively and encoded as Ogg Vorbis
  at quality 5. All non-FLAC files are copied unchanged.
  Filename extensions ending in '.flac' are changed to '.ogg' in copied
  '.m3u8' playlists; matching is case-insensitive and CRLF is preserved.

Examples:
  ${_SCRIPT_INVOKED_BASENAME} ~/Music /run/media/${USER}/Phone/Music
  ${_SCRIPT_INVOKED_BASENAME} --jobs 8 ~/Music /run/media/${USER}/Phone/Music
  ${_SCRIPT_INVOKED_BASENAME} --help

EOF
}

__parse-args() (
    _init-set-execution-flags
    _init-set-locale

    local -r __short_parameters='hvj:'
    local -r __long_parameters='help,version,no-color,jobs:'

    # shellcheck disable=SC2030
    local __PARAMETER_SOURCE_DIRECTORY=''
    # shellcheck disable=SC2030
    local __PARAMETER_DESTINATION_DIRECTORY=''
    # shellcheck disable=SC2030
    local __PARAMETER_JOBS="${__DEFAULT_JOBS}"

    local parsed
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
        -j | --jobs)
            __PARAMETER_JOBS="$2"
            shift 2
            ;;
        --no-color)
            _init-disable-colors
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

    if [[ ! "${__PARAMETER_JOBS}" =~ ^[1-9][0-9]*$ ]]; then
        _echo-critical "Jobs must be a positive integer: ${__PARAMETER_JOBS}"
        return 1
    fi

    if [[ $# -ne 2 ]]; then
        _echo-critical 'Exactly one source directory and one destination directory are required.'
        printf "Try '%s --help' for more information.\n" "${_SCRIPT_INVOKED_BASENAME}" >&2
        return 1
    fi

    __PARAMETER_SOURCE_DIRECTORY="$1"
    __PARAMETER_DESTINATION_DIRECTORY="$2"

    if [[ -z "${__PARAMETER_SOURCE_DIRECTORY}" || -z "${__PARAMETER_DESTINATION_DIRECTORY}" ]]; then
        _echo-critical 'Source and destination directory paths must not be empty.'
        return 1
    fi

    _main
)

__parse-args "$@"

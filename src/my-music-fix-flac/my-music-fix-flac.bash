#!/usr/bin/env bash

_SCRIPT_DESCRIPTION="
Repair FLAC files in place:
- Remove ID3v1 and ID3v2 tags, including tags with unsynchronized frames.
- Remove the four standard ReplayGain tags.
- Remove LENGTH tags.
- Change DATE=YYYY-01-01 to DATE=YYYY.
- Change uppercase FLAC filename extensions to lowercase.
Preserve all other Vorbis comments, embedded artwork, and audio data.
"

# Add future operations here. Each operation supplies needs-change, describe,
# and apply functions in operations/<operation>.bash.
__MUSIC_FIX_FLAC_OPERATIONS=(
    'id3'
    'replaygain'
    'length'
    'date'
    'extension'
)
readonly -a __MUSIC_FIX_FLAC_OPERATIONS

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
        "${_SCRIPT_FILE_DIR}/../modules/flow.bash" \
        "${_SCRIPT_FILE_DIR}/../modules/workspace.bash" \
        "${_SCRIPT_FILE_DIR}/operations/id3.bash" \
        "${_SCRIPT_FILE_DIR}/operations/replaygain.bash" \
        "${_SCRIPT_FILE_DIR}/operations/length.bash" \
        "${_SCRIPT_FILE_DIR}/operations/date.bash" \
        "${_SCRIPT_FILE_DIR}/operations/extension.bash" \
        "${_SCRIPT_FILE_DIR}/main.bash" ||
        return 1
    _init-require-commands \
        "cp" \
        "dirname" \
        "find" \
        "getopt" \
        "id3v2" \
        "metaflac" \
        "mv" \
        "realpath" \
        "rm" \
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
  ${_SCRIPT_INVOKED_BASENAME} [OPTIONS] [DIRECTORY ...]

Options:
  --no-color       Disable colored output
  -y, --yes        Apply every operation and replace conflicting rename targets
                   without asking
  -h, --help       Show this help message and exit
  -v, --version    Show version information and exit

Notes:
  With no DIRECTORY, process the current directory. Directories are searched
  recursively for regular files with a '.flac' extension, case-insensitively.
  Unchanged files are not reported individually.

  Each needed operation is described and approved separately with one of:
    yes                          Apply this operation only.
    no (skip)                    Skip this operation.
    yes (all in current directory)
                                 Apply later operations in this exact directory
                                 without asking, but not in its subdirectories.
  Pressing Enter selects no. In a non-interactive shell, every prompt defaults
  to no. The short answers y, n, and a are also accepted.

  ID3 removal applies whenever ID3 data is present, not only when unsynchronized
  frames are detected. This repairs the common unsynchronized-frame problem.
  ReplayGain cleanup removes exactly REPLAYGAIN_TRACK_GAIN,
  REPLAYGAIN_TRACK_PEAK, REPLAYGAIN_ALBUM_GAIN, and REPLAYGAIN_ALBUM_PEAK.
  Lyrics and all other tags are preserved. Only an exact DATE value matching
  YYYY-01-01 is shortened; other date formats are left unchanged.

  Metadata edits are made on a private copy, validated, and then moved over the
  original. Embedded album art and unrelated metadata are not rebuilt.
  Renaming 'name.FLAC' to 'name.flac' prompts before replacing an existing
  destination; --yes approves replacement. Declining skips only the rename.

Examples:
  ${_SCRIPT_INVOKED_BASENAME}
  ${_SCRIPT_INVOKED_BASENAME} ~/Music
  ${_SCRIPT_INVOKED_BASENAME} --yes ~/Music/A ~/Music/B
  ${_SCRIPT_INVOKED_BASENAME} --help

EOF
}

__parse-args() (
    _init-set-execution-flags
    _init-set-locale

    local -r __short_parameters='hvy'
    local -r __long_parameters='help,version,yes,no-color'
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
        --no-color)
            _init-disable-colors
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

    local directory
    for directory in "$@"; do
        if [[ -z "${directory}" ]]; then
            _echo-critical 'Directory paths must not be empty.'
            return 1
        fi
    done

    if [[ $# -eq 0 ]]; then
        set -- '.'
    fi

    _main "$@"
)

__parse-args "$@"

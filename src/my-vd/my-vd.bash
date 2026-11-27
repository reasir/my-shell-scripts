#!/usr/bin/env bash

_SCRIPT_DESCRIPTION="
Download video or audio with yt-dlp using simple quality presets.
The default video preset is 1080p.
"

__VD_DEFAULT_OUTPUT_DIRECTORY="${XDG_VIDEOS_DIR:-${HOME}/Videos}/YouTube"
readonly __VD_DEFAULT_OUTPUT_DIRECTORY

__VD_DEFAULT_COOKIES_FILE="${HOME}/.local/share/yt-dlp/cookies/cookies.txt"
readonly __VD_DEFAULT_COOKIES_FILE

_SCRIPT_FILE_DIR=$(dirname "$(realpath "${BASH_SOURCE[0]}")")
readonly _SCRIPT_FILE_DIR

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
        "getopt" \
        "mkdir" \
        "yt-dlp" ||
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
  ${_SCRIPT_INVOKED_BASENAME} [OPTIONS] URL [URL ...]
  ${_SCRIPT_INVOKED_BASENAME} [OPTIONS] --144p|--240p|--360p|--480p|--720p|--1080p|--2k|--4k|--highest URL [URL ...]

Options:
  -d, --directory DIRECTORY       Save downloads in DIRECTORY
                                  (Default: '${__VD_DEFAULT_OUTPUT_DIRECTORY}')
  --cookies FILE                  Read cookies from FILE
                                  (Default: '${__VD_DEFAULT_COOKIES_FILE}')
  --no-cookies                    Run yt-dlp without cookies
  --create-author-directory       Create an author/channel subdirectory (Default)
  --no-create-author-directory    Put downloads directly in the output directory
  --audio                         Download only the audio track for following URLs
  --playlist                      Download playlists with playlist metadata files
  --continue-on-error             Continue with remaining URLs when a download fails
  --formats                       List available formats instead of downloading
  --144p                          Select 144p for following URLs
  --240p                          Select 240p for following URLs
  --360p                          Select 360p for following URLs
  --480p                          Select 480p for following URLs
  --720p                          Select 720p for following URLs
  --1080p                         Select 1080p for following URLs (Default)
  --2k                            Select 2K (1440p) for following URLs
  --4k                            Select 4K (2160p) for following URLs
  --highest                       Select highest possible quality for following URLs

  --no-color                      Disable colored output
  -h, --help                      Show this help message and exit
  -v, --version                   Show version information and exit

Notes:
  A video or audio preset applies to all following URLs until another preset
  is selected. --formats applies to the complete invocation and lists formats
  for all URLs without applying preset or output-template options.
  --playlist applies to the complete invocation and uses playlist-specific
  metadata options and an indexed playlist output template.
  Each URL argument may instead be a quoted, whitespace-separated URL list.
  Cookies are read from --cookies FILE, or '${__VD_DEFAULT_COOKIES_FILE}' if not specified,
  unless --no-cookies is used.
  Audio downloads keep the source audio codec where possible.

Examples:
  ${_SCRIPT_INVOKED_BASENAME} 'https://example.com/video'
  ${_SCRIPT_INVOKED_BASENAME} --audio --directory ~/Music 'https://example.com/video'
  ${_SCRIPT_INVOKED_BASENAME} --playlist 'https://example.com/playlist'
  ${_SCRIPT_INVOKED_BASENAME} --no-create-author-directory --720p 'https://example.com/video'
  ${_SCRIPT_INVOKED_BASENAME} --720p 'URL1 URL2' --1080p URL3
  ${_SCRIPT_INVOKED_BASENAME} --formats URL1 URL2

EOF
}

__parse-args() (
    _init-set-execution-flags
    _init-set-locale
    trap 'exit 130' INT

    # GNU getopt's leading '-' returns non-options in place instead of moving
    # them after all options. This is required for per-URL preset selection.
    local -r __short_parameters='-hvd:'
    local -r __long_parameters='help,version,no-color,directory:,cookies:,no-cookies,create-author-directory,no-create-author-directory,audio,playlist,continue-on-error,formats,144p,240p,360p,480p,720p,1080p,2k,4k,highest'
    local parsed

    # These arrays deliberately live in this subshell. A job snapshot is needed
    # because a later preset must not change jobs that were already collected.
    local -a __VD_JOB_MODES=()
    local -a __VD_JOB_HEIGHTS=()
    local -a __VD_JOB_URLS=()
    local __VD_CURRENT_MODE='video'
    local __VD_CURRENT_HEIGHT='1080'
    local __VD_CREATE_AUTHOR_DIRECTORY='true'
    local __VD_OUTPUT_DIRECTORY="${__VD_DEFAULT_OUTPUT_DIRECTORY}"
    local __VD_USE_COOKIES='true'
    local __VD_COOKIES_FILE=''
    local __VD_ACTION='download'
    local __VD_AUDIO_BITRATE='32'
    local __VD_PLAYLIST='false'
    local __VD_CONTINUE_ON_ERROR='false'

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
        -d | --directory)
            __VD_OUTPUT_DIRECTORY="$2"
            shift 2
            ;;
        --cookies)
            __VD_USE_COOKIES='true'
            __VD_COOKIES_FILE="$2"
            if [[ -z "${__VD_COOKIES_FILE}" ]]; then
                _echo-critical 'Cookies file must not be empty.'
                return 1
            fi
            shift 2
            ;;
        --no-cookies)
            __VD_USE_COOKIES='false'
            __VD_COOKIES_FILE=''
            shift
            ;;
        --create-author-directory)
            __VD_CREATE_AUTHOR_DIRECTORY='true'
            shift
            ;;
        --no-create-author-directory)
            __VD_CREATE_AUTHOR_DIRECTORY='false'
            shift
            ;;
        --audio)
            __VD_CURRENT_MODE='audio'
            shift
            ;;
        --playlist)
            __VD_PLAYLIST='true'
            shift
            ;;
        --continue-on-error)
            __VD_CONTINUE_ON_ERROR='true'
            shift
            ;;
        --formats)
            __VD_ACTION='formats'
            shift
            ;;
        --144p | --240p | --360p | --480p | --720p | --1080p)
            __VD_CURRENT_MODE='video'
            __VD_CURRENT_HEIGHT="${1#--}"
            __VD_CURRENT_HEIGHT="${__VD_CURRENT_HEIGHT%p}"
            shift
            ;;
        --2k)
            __VD_CURRENT_MODE='video'
            __VD_CURRENT_HEIGHT='1440'
            shift
            ;;
        --4k)
            __VD_CURRENT_MODE='video'
            __VD_CURRENT_HEIGHT='2160'
            shift
            ;;
        --highest)
            __VD_CURRENT_MODE='video'
            __VD_CURRENT_HEIGHT='highest'
            shift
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
            # With a leading '-' in the short options, getopt returns an
            # in-place non-option directly rather than prefixing it with '1'.
            __vd-add-job "$1" || return 1
            shift
            ;;
        esac
    done

    if [[ -z "${__VD_OUTPUT_DIRECTORY}" ]]; then
        _echo-critical 'Output directory must not be empty.'
        return 1
    fi

    if [[ -e "${__VD_OUTPUT_DIRECTORY}" && ! -d "${__VD_OUTPUT_DIRECTORY}" ]]; then
        _echo-critical "Output path is not a directory: ${__VD_OUTPUT_DIRECTORY}"
        return 1
    fi

    if [[ "${__VD_USE_COOKIES}" == 'true' ]]; then
        if [[ -z "${__VD_COOKIES_FILE}" ]]; then
            __VD_COOKIES_FILE="${__VD_DEFAULT_COOKIES_FILE}"
        fi

        if [[ ! -f "${__VD_COOKIES_FILE}" || ! -r "${__VD_COOKIES_FILE}" ]]; then
            _echo-critical "Cookies file not found or not readable: ${__VD_COOKIES_FILE}"
            return 1
        fi
    fi

    # Preserve the conventional '-- URL' form as well as interleaved URLs.
    local url
    for url in "$@"; do
        __vd-add-job "${url}" || return 1
    done

    if [[ ${#__VD_JOB_URLS[@]} -eq 0 ]]; then
        _echo-critical 'At least one URL is required.'
        printf "Try '%s --help' for more information.\n" "${_SCRIPT_INVOKED_BASENAME}" >&2
        return 1
    fi

    _main "${__VD_JOB_URLS[@]}"
)

__parse-args "$@"

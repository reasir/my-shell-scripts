#!/usr/bin/env bash

_SCRIPT_DESCRIPTION="
Prepare audio (music) file to be shared over the internet:
- Convert to one of the preset formats.
- Embed the cover image if necessary.
- Don't change the source file in any way.
"

# Default output directory for prepared files.
__DEFAULT_OUTPUT_DIRECTORY="${HOME}/Public"
readonly __DEFAULT_OUTPUT_DIRECTORY

# Default output format preset.
__DEFAULT_PRESET="OPUS"
readonly __DEFAULT_PRESET

_SCRIPT_FILE_DIR=$(dirname "$(realpath "${BASH_SOURCE[0]}")")
readonly _SCRIPT_FILE_DIR

source "${_SCRIPT_FILE_DIR}/../modules/loader.bash" || {
	printf "CRITICAL ERROR: Failed to source loader module: %s/../modules/loader.bash\n" "${_SCRIPT_FILE_DIR}" >&2
	exit 1
}

__init() {
	_loader-import-modules \
		"${_SCRIPT_FILE_DIR}/../modules/init.bash" \
		"${_SCRIPT_FILE_DIR}/../modules/flow.bash" \
		"${_SCRIPT_FILE_DIR}/../modules/workspace.bash" \
		"${_SCRIPT_FILE_DIR}/../modules/media.bash" \
		"${_SCRIPT_FILE_DIR}/main.bash" \
        || return 1
    _init-require-commands \
		"getopt" \
		"chmod" \
		"mkdir" \
		"opusenc" \
		|| return 1
    _init-sanitize-description "_SCRIPT_DESCRIPTION" \
		|| return 1
    _init-terminate-if-calling-script-is-sourced \
		|| return 1
    _init-terminate-if-calling-script-is-privileged \
		|| return 1
}
# shellcheck disable=SC2317
__init || { return 1 2>/dev/null || exit 1; }

readonly _SCRIPT_DESCRIPTION

__print-usage() {
	cat <<EOF
${_SCRIPT_INVOKED_BASENAME}:
${_SCRIPT_DESCRIPTION}

Usage:
  ${_SCRIPT_INVOKED_BASENAME} [OPTIONS] AUDIO_FILE

Options:
  -d, --directory DIRECTORY         Output directory where file shall be saved
                                    (Default: '${__DEFAULT_OUTPUT_DIRECTORY}')
  -p, --preset MP3|VORBIS|OPUS|KEEP Output format preset (Default: '${__DEFAULT_PRESET}')
		MP3     - 'libmp3lame', VBR quality 2 (~190 kbit/s)
		VORBIS  - 'libvorbis', quality 5 (~160 kbit/s)
		OPUS    - 'opusenc', VBR 128 kbit/s
		KEEP    - keep the original format, copy as-is

  --no-color       Disable colored output
  -y, --yes        Answer "yes" to all questions
  -h, --help       Show this help message and exit
  -v, --version    Show version information and exit

Notes:
  The source file is never modified.
  Cover art is embedded only when the prepared file has none yet.
  The cover image is downscaled to ${__COVER_MAX_SIZE}px on the largest side and re-encoded as JPEG.
  When AUDIO_FILE carries no embedded picture, an album cover is looked up in
  the directory of AUDIO_FILE, in this order (case-insensitively):
    'folder.*', 'cover.*', 'albumart.*', 'image.*', then any other image file.

Examples:
  ${_SCRIPT_INVOKED_BASENAME} ./song.flac
  ${_SCRIPT_INVOKED_BASENAME} --preset MP3 ./song.flac
  ${_SCRIPT_INVOKED_BASENAME} --preset KEEP ./song.mp3
  ${_SCRIPT_INVOKED_BASENAME} --directory ~/Downloads ./song.wav
  ${_SCRIPT_INVOKED_BASENAME} --help

EOF
}

__parse-args() (
	# ----------------------------------------
	# Boiler plate for every `__parse-args` function definition
	_init-set-execution-flags
	_init-set-locale

	# define parameters for `GNU Getopt` to parse.
	local -r __short_parameters="hvyd:p:"
	local -r __long_parameters="help,version,yes,no-color,directory:,preset:"

	# Set default values for arguments
	# shellcheck disable=SC2030
	local __PARAMETER_AUDIO_FILE=""
	# shellcheck disable=SC2030
	local __PARAMETER_DIRECTORY="${__DEFAULT_OUTPUT_DIRECTORY}"
	# shellcheck disable=SC2030
	local __PARAMETER_PRESET="${__DEFAULT_PRESET}"

	local parsed
	parsed=$(
		getopt \
		--options "$__short_parameters" \
		--longoptions "$__long_parameters" \
		--name "${_SCRIPT_INVOKED_BASENAME}" -- "$@") || \
		{
			_echo-critical "Parsing Error"
			return 1
		}


	# `set --` replaces script's received arguments with parsed ones
	eval set -- "$parsed"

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
		-p | --preset)
			__PARAMETER_PRESET="${2^^}"
			shift 2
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

	case "${__PARAMETER_PRESET}" in
	MP3 | VORBIS | OPUS | KEEP) ;;
	*)
		_echo-critical "Unknown preset: ${__PARAMETER_PRESET}"
		printf "Try '%s --help' for more information.\n" "${_SCRIPT_INVOKED_BASENAME}" >&2
		return 1
		;;
	esac

	if [[ -z "${__PARAMETER_DIRECTORY}" ]]; then
		_echo-critical "Output directory must not be empty."
		return 1
	fi

	if [[ $# -eq 0 ]]; then
		_echo-critical "Audio file argument is required."
		printf "Try '%s --help' for more information.\n" "${_SCRIPT_INVOKED_BASENAME}" >&2
		return 1
	fi

	__PARAMETER_AUDIO_FILE="$1"
	shift

	if [[ $# -ne 0 ]]; then
		_echo-critical "Unexpected argument(s): $*"
		printf "Try '%s --help' for more information.\n" "${_SCRIPT_INVOKED_BASENAME}" >&2
		return 1
	fi

	_main "$@"
)

__parse-args "$@"

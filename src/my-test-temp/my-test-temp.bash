#!/usr/bin/env bash

# Script description.
# In the beginning of the file for ease of access.
# Will be used with options `-h, --help`
_SCRIPT_DESCRIPTION="
Temporary helper to try out '_media-embed-album-art' from the media module.
Embeds the given image into the music file as cover art, but only when the music file has no embedded picture yet.
Music files that already contain cover art are left untouched.
"

# Define directory of a script file.
# Ensures the script finds libraries relative to itself, not the user's current folder.
#
# Use `realpath ` because it returns an absolute canonical path, (resolving symlinks).
# Note: The surrounding `cd` and `pwd` subshell is redundant in the construction:
# `_SCRIPT_FILE_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )`
_SCRIPT_FILE_DIR=$(dirname "$(realpath "${BASH_SOURCE[0]}")")
readonly _SCRIPT_FILE_DIR

# Source modules loader and import required modules
source "${_SCRIPT_FILE_DIR}/../modules/loader.bash" || {
	printf "CRITICAL ERROR: Failed to source loader module: %s/../modules/loader.bash\n" "${_SCRIPT_FILE_DIR}" >&2
	exit 1
}

__init() {
	_loader-import-modules \
		"${_SCRIPT_FILE_DIR}/../modules/init.bash" \
		"${_SCRIPT_FILE_DIR}/../modules/media.bash" \
		"${_SCRIPT_FILE_DIR}/main.bash" \
		|| return 1
	_init-require-commands \
		"getopt" \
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
  ${_SCRIPT_INVOKED_BASENAME} [OPTIONS] -m MUSIC -i IMAGE
  ${_SCRIPT_INVOKED_BASENAME} [OPTIONS] MUSIC IMAGE

Options:
  -m, --music FILE   Music file to embed cover art into (modified in place)
  -i, --image FILE   Image file to embed as cover art

  --no-color         Disable colored output
  -h, --help         Show this help message and exit
  -v, --version      Show version information and exit

Examples:
  ${_SCRIPT_INVOKED_BASENAME} ./song.mp3 ./cover.jpg
  ${_SCRIPT_INVOKED_BASENAME} -m ./song.flac -i ./cover.png
  ${_SCRIPT_INVOKED_BASENAME} --help

EOF
}

__parse-args() (
	# ----------------------------------------
	# Boiler plate for every `__parse-args` function definition
	_init-set-execution-flags
	_init-set-locale

	# define parameters for `GNU Getopt` to parse.
	local -r __short_parameters="hvm:i:"
	local -r __long_parameters="help,version,no-color,music:,image:"

	# Set default values for arguments
	# shellcheck disable=SC2030
	local __PARAMETER_MUSIC=""
	# shellcheck disable=SC2030
	local __PARAMETER_IMAGE=""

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
		-m | --music)
			__PARAMETER_MUSIC="$2"
			shift 2
			;;
		-i | --image)
			__PARAMETER_IMAGE="$2"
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

	# Allow positional MUSIC IMAGE when flags were not provided.
	if [[ -z "${__PARAMETER_MUSIC}" && $# -ge 1 ]]; then
		__PARAMETER_MUSIC="$1"
		shift
	fi
	if [[ -z "${__PARAMETER_IMAGE}" && $# -ge 1 ]]; then
		__PARAMETER_IMAGE="$1"
		shift
	fi

	if [[ $# -ne 0 ]]; then
		_echo-critical "Unexpected argument(s): $*"
		printf "Try '%s --help' for more information.\n" "${_SCRIPT_INVOKED_BASENAME}" >&2
		return 1
	fi

	if [[ -z "${__PARAMETER_MUSIC}" || -z "${__PARAMETER_IMAGE}" ]]; then
		_echo-critical "Both music and image paths are required."
		printf "Try '%s --help' for more information.\n" "${_SCRIPT_INVOKED_BASENAME}" >&2
		return 1
	fi

	_main "$@"
)

__parse-args "$@"

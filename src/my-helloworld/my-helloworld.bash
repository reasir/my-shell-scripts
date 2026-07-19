#!/usr/bin/env bash

# Script description.
# In the beginning of the file for ease of access.
# Will be used with options `-h, --help`
_SCRIPT_DESCRIPTION="
A simple \"Hello World\".
Also, example for other scripts.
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
		"${_SCRIPT_FILE_DIR}/../modules/flow.bash" \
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

__print-help() {
	cat <<EOF
${_SCRIPT_INVOKED_BASENAME}:
${_SCRIPT_DESCRIPTION}

Usage:
  ${_SCRIPT_INVOKED_BASENAME} [OPTIONS]

Options:
  -n, --name NAME  Greet the specified name instead of "World"

  --no-color       Disable colored output
  -y, --yes        Answer "yes" to all questions
  -h, --help       Show this help message and exit
  -v, --version    Show version information and exit

Examples:
  ${_SCRIPT_INVOKED_BASENAME}
  ${_SCRIPT_INVOKED_BASENAME} --name Alice
  ${_SCRIPT_INVOKED_BASENAME} --no-color
  ${_SCRIPT_INVOKED_BASENAME} --help

EOF
}

__parse-args() (
	# ----------------------------------------
	# Boiler plate for every `__parse-args` function definition
	_init-set-execution-flags
	_init-set-locale

	# define parameters for `GNU Getopt` to parse.
	local -r __short_parameters="hvyn:"
	local -r __long_parameters="help,version,yes,no-color,name:"

	# Set default values for arguments
	# shellcheck disable=SC2030
	local _SCRIPT_PARAMETER_NAME="World"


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
			__print-help
			return 0
			;;
		-v | --version)
			_init-print-version
			return 0
			;;
		-n | --name)
			_SCRIPT_PARAMETER_NAME="$2"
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

	_main "$@"
)

__parse-args "$@"

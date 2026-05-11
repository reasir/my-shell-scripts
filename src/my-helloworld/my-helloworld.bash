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
	printf "CRITICAL ERROR: Failed to source loader module: %s/../lib/loader.bash\n" "${_SCRIPT_FILE_DIR}" >&2
	exit 1
}

_script_init() {
	_loader-import-modules \
		"${_SCRIPT_FILE_DIR}/../modules/init.bash" \
		"${_SCRIPT_FILE_DIR}/../modules/flow.bash" \
        || return 1
    _init_require_commands \
		"getopt" \
		|| return 1
    _init_sanitize_description "_SCRIPT_DESCRIPTION" \
		|| return 1
    _init_terminate_if_calling_script_is_sourced \
		|| return 1
    _init_terminate_if_calling_script_is_privileged \
		|| return 1
}
# shellcheck disable=SC2317
_script_init || { return 1 2>/dev/null || exit 1; }

readonly _SCRIPT_DESCRIPTION

print_usage() {
	cat <<EOF
Usage: ${_SCRIPT_INVOKED_BASENAME} [OPTIONS]

${_SCRIPT_DESCRIPTION}

Options:
  -n, --name NAME  Greet the specified name instead of "World"

  --no-color       Disable colored output
  -h, --help       Show this help message and exit
  -v, --version    Show version information and exit

Examples:
  ${_SCRIPT_INVOKED_BASENAME}
  ${_SCRIPT_INVOKED_BASENAME} --name Alice
  ${_SCRIPT_INVOKED_BASENAME} --no-color
  ${_SCRIPT_INVOKED_BASENAME} --help

EOF
}

_script-parse-args() (

	# define parameters for `GNU Getopt` to parse.
	local -r _script_short_parameters="hvn:"
	local -r _script_long_parameters="help,version,no-color,name:"

	# Set default values for arguments
	# shellcheck disable=SC2030
	local _script_parameter_name="World"

	# ----------------------------------------
	# Boiler plate for every `_script-parse-args` function definition
	_init_set_execution_flags
	_init_set_locale

	local parsed
	parsed=$(getopt --options "$_script_short_parameters" --longoptions "$_script_long_parameters" --name "${_SCRIPT_INVOKED_BASENAME}" -- "$@") ||
		exit 1

	# `set --` replaces script's received arguments with parsed ones
	eval set -- "$parsed"

	while true; do
		case "$1" in
		-h | --help)
			print_usage
			exit 0
			;;
		-v | --version)
			_init_print_version
			exit 0
			;;
		--no-color)
			_init_disable_colors
			shift
			;;
		-n | --name)
			_script_parameter_name="$2"
			shift 2 # first - past argument, second - past value
			;;
		--)
			shift
			break
			;;
		*)
			_echo-critical "Unexpected error parsing arguments"
			;;
		esac
	done

	main "$@"
)

main() {
	# shellcheck disable=SC2031
	local -r username="${_script_parameter_name}"

	if _ask-yes-no "Greet User?"; then
		_echo-info "Hello, ${username}!"
	fi
}

_script-parse-args "$@"

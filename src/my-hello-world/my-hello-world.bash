#!/usr/bin/env bash

# Define directory of a script file.
# Ensures the script finds libraries relative to itself, not the user's current folder.
#
# Use `realpath ` because it returns an absolute canonical path,
# (resolving symlinks), the surrounding `cd`` and `pwd` subshell is redundant in the
# construction `_SCRIPT_FILE_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )`
_SCRIPT_FILE_DIR=$(dirname "$(realpath "${BASH_SOURCE[0]}")")
readonly _SCRIPT_FILE_DIR

# Source loader
source "${_SCRIPT_FILE_DIR}/../modules/loader.bash" || {
	printf "CRITICAL ERROR: Failed to source loader module: %s/../lib/loader.bash\n" "${_SCRIPT_FILE_DIR}" >&2
	exit 1
}

_loader-import-modules "${_SCRIPT_FILE_DIR}/../modules/init.bash"

set -Eeu -o pipefail -o noclobber
shopt -s inherit_errexit
LC_ALL="C.UTF-8"

_require_commands "getopt"

# Script description.
# In the beginning of the file for ease of access.
# Will be used with options `-h, --help`
#
_SCRIPT_DESCRIPTION="
A simple \"Hello World\".
Also, example for other scripts.
"

# Script version.
# Will be used to calculate the version of a whole
# `my-shell-scripts` suite (TODO).
#
_SCRIPT_VERSION="2.0.1"
readonly _SCRIPT_VERSION="${_SCRIPT_VERSION}"

# Trim new lines on the sides of the descriptions
shopt -s extglob                                       # Set "Extended Globbing" for pattern `+($'\n')` to work
_SCRIPT_DESCRIPTION="${_SCRIPT_DESCRIPTION##+($'\n')}" # Trim beginning of the string
_SCRIPT_DESCRIPTION="${_SCRIPT_DESCRIPTION%%+($'\n')}" # Trim the end of the string
shopt -u extglob                                       # Unset "Extended Globbing"
readonly _SCRIPT_DESCRIPTION="${_SCRIPT_DESCRIPTION}"

# Terminate if this script sourced.
# If `_terminate_if_sourced` returns 1 - terminate the execution of the script
# '2>/dev/null' - suppress errors if 'return' is attempted in a context where it is invalid.
# 'exit 1' serves as a final fallback to ensure termination.
_terminate_if_calling_script_is_sourced || (return 1 2>/dev/null)

_terminate_if_calling_script_is_privileged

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

print_version() {
	printf '%s v.%s' "${_SCRIPT_INVOKED_BASENAME%%.*}" "${_SCRIPT_VERSION}"

	if [[ "${_SCRIPT_FILE_ABSOLUTE_PATH}" == "${_SCRIPT_INSTALLATION_DIR}"/* ]]; then
		printf " (installed version"
	else
		printf " (non-installed version"
	fi

	if [[ "${_SCRIPT_INVOKED_ABSOLUTE_PATH}" == "${_SCRIPT_BIN_DIR}"/* ]]; then
		printf ", in \$PATH)\n"
	else
		printf ")\n"
	fi
}

_script-parse-args() {

	# define parameters for `GNU Getopt` to parse.
	local -r _script_short_parameters="hvn:"
	local -r _script_long_parameters="help,version,no-color,name:"

	# Set default values for arguments
	local _script_parameter_name="World"

	# ----------------------------------------
	# Boiler plate for every `_script-parse-args` function definition

	# Isolate `set` options to the scope of the current function.
	# `local -` restores set options on function return (Bash 5+).
	local -
	set -Eeu -o pipefail -o noclobber

	# Capture full shopt state and schedule its restoration on function return.
	# Using a temp variable avoids quoting/escaping hazards with eval.
	local _saved_shopt
	_saved_shopt=$(shopt -p)

	# Enable inherit_errexit so command substitutions in sourced modules
	# inherit the errexit (set -e) setting.
	shopt -s inherit_errexit

	# Save and override LC_ALL
	local _loader_lc_all_was_set=0
	[[ -v LC_ALL ]] && _loader_lc_all_was_set=1
	local _saved_lc="${LC_ALL:-}"
	LC_ALL="C.UTF-8"

	if ((_loader_lc_all_was_set)); then
		trap "eval $(printf '%q' "${_saved_shopt}"); LC_ALL=$(printf '%q' "${_saved_lc}")" RETURN
	else
		trap "eval $(printf '%q' "${_saved_shopt}"); unset LC_ALL" RETURN
	fi

	_require_commands "getopt"

	local parsed
	parsed=$(getopt --options "$_script_short_parameters" --longoptions "$_script_long_parameters" --name "${_SCRIPT_INVOKED_BASENAME}" -- "$@") ||
		exit 1

	eval set -- "$parsed" # `set --` replaces script's received arguments with parsed ones

	while true; do
		case "$1" in
		-h | --help)
			print_usage
			exit 0
			;;
		-v | --version)
			print_version
			exit 0
			;;
		--no-color)
			_disable_colors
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
}

main() {
	# TODO # echo "$_my_hello_world_bash_LIBS_LOADED"
	_echo-info "Hello, ${_script_parameter_name}!"
}

_script-parse-args "$@"

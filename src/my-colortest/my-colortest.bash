#!/usr/bin/env bash

_SCRIPT_DESCRIPTION="
Preview ANSI text styles, 16-color combinations, and 256-color palettes.
Useful for checking terminal color support and validating the shared color variables.
"

_SCRIPT_FILE_DIR=$(dirname "$(realpath "${BASH_SOURCE[0]}")")
readonly _SCRIPT_FILE_DIR

source "${_SCRIPT_FILE_DIR}/../modules/loader.bash" || {
	printf "CRITICAL ERROR: Failed to source loader module: %s/../lib/loader.bash\n" "${_SCRIPT_FILE_DIR}" >&2
	exit 1
}

_script_init() {
	_loader-import-modules \
		"${_SCRIPT_FILE_DIR}/../modules/init.bash" \
		"${_SCRIPT_FILE_DIR}/main.bash" \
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
  --no-color       Disable colored output
  -h, --help       Show this help message and exit
  -v, --version    Show version information and exit

Examples:
  ${_SCRIPT_INVOKED_BASENAME}
  ${_SCRIPT_INVOKED_BASENAME} --no-color
  ${_SCRIPT_INVOKED_BASENAME} --help

EOF
}

_script-parse-args() (
	local -r _script_short_parameters='hv'
	local -r _script_long_parameters='help,version'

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
		--)
			shift
			break
			;;
		*)
			_echo-critical "Unexpected error parsing arguments"
			;;
		esac
	done

	_main "$@"
)

_script-parse-args "$@"
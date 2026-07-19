#!/usr/bin/env bash

_SCRIPT_DESCRIPTION="
Preview ANSI text styles, 16-color combinations, and 256-color palettes.
Useful for checking terminal color support and validating the shared color variables.
"

_SCRIPT_FILE_DIR=$(dirname "$(realpath "${BASH_SOURCE[0]}")")
readonly _SCRIPT_FILE_DIR

source "${_SCRIPT_FILE_DIR}/../modules/loader.bash" || {
	printf "CRITICAL ERROR: Failed to source loader module: %s/../modules/loader.bash\n" "${_SCRIPT_FILE_DIR}" >&2
	exit 1
}

_script-init() {
	_loader-import-modules \
		"${_SCRIPT_FILE_DIR}/../modules/init.bash" \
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
_script-init || { return 1 2>/dev/null || exit 1; }

readonly _SCRIPT_DESCRIPTION

print_usage() {
	cat <<EOF
${_SCRIPT_INVOKED_BASENAME}:
${_SCRIPT_DESCRIPTION}

Usage:
  ${_SCRIPT_INVOKED_BASENAME} [OPTIONS]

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
	_init-set-execution-flags
	_init-set-locale

	local -r _script_short_parameters='hv'
	local -r _script_long_parameters='help,version,no-color'

	local parsed
	parsed=$(
		getopt \
		--options "$_script_short_parameters" \
		--longoptions "$_script_long_parameters" \
		--name "${_SCRIPT_INVOKED_BASENAME}" -- "$@") || \
		{
			_echo-critical "Parsing Error";
			return 1
		}

	eval set -- "$parsed"

	while true; do
		case "$1" in
		-h | --help)
			print_usage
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
		--)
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

_script-parse-args "$@"
#!/usr/bin/env bash

_SCRIPT_DESCRIPTION="
Advance or retard the local clock by one hour by changing between Etc/GMT timezones.
The current timezone must already match the pattern \"Etc/GMT*\".
Use convert-to-utc to switch any current timezone to the nearest equivalent Etc/GMT timezone.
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
		"${_SCRIPT_FILE_DIR}/../modules/flow.bash" \
		"${_SCRIPT_FILE_DIR}/main.bash" \
		|| return 1
	_init-require-commands \
		"date" \
		"getopt" \
		"sudo" \
		"timedatectl" \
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
  ${_SCRIPT_INVOKED_BASENAME} COMMAND [OPTIONS]

Commands:
  one-hour-retard   Move the local clock one hour backward
  one-hour-advance  Move the local clock one hour forward
	convert-to-utc    Change to the nearest equivalent Etc/GMT timezone

Options:
  --no-color        Disable colored output
  -y, --yes         Answer "yes" to confirmation prompts
  -h, --help        Show this help message and exit
  -v, --version     Show version information and exit

Examples:
  ${_SCRIPT_INVOKED_BASENAME} one-hour-retard
  ${_SCRIPT_INVOKED_BASENAME} one-hour-advance --yes
	${_SCRIPT_INVOKED_BASENAME} convert-to-utc
  ${_SCRIPT_INVOKED_BASENAME} --help

EOF
}

_script-parse-args() (
	_init-set-execution-flags
	_init-set-locale

	local -r _script_short_parameters='hvy'
	local -r _script_long_parameters='help,version,yes,no-color'

	local parsed
	parsed=$(
		getopt \
		--options "${_script_short_parameters}" \
		--longoptions "${_script_long_parameters}" \
		--name "${_SCRIPT_INVOKED_BASENAME}" -- "$@"
	) || {
		_echo-critical "Parsing Error"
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
		-y | --yes)
			_flow-assume-yes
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

    if [[ $# -ne 1 ]]; then
        _echo-critical 'Exactly one command must be provided.'
        printf "Try '%s --help' for more information.\n" "${_SCRIPT_INVOKED_BASENAME}" >&2
        return 1
    fi

    case "$1" in
    one-hour-advance)
		_script-advance-one-hour || return 1
		;;
    one-hour-retard)
		_script-retard-one-hour || return 1
		;;
    convert-to-utc)
		_script-convert-to-utc || return 1
		;;
    *)
        _echo-critical "Unknown command: '$1'"
        printf "Try '%s --help' for more information.\n" "${_SCRIPT_INVOKED_BASENAME}" >&2
        return 1
        ;;
    esac
)

_script-parse-args "$@"
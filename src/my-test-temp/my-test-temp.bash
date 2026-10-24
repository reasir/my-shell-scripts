#!/usr/bin/env bash

_SCRIPT_DESCRIPTION="
Temporary helper to try out new functions
"
_SCRIPT_FILE_DIR=$(dirname "$(realpath "${BASH_SOURCE[0]}")")
readonly _SCRIPT_FILE_DIR

# Source modules loader and import required modules
source "${_SCRIPT_FILE_DIR}/../modules/loader.bash" || {
	printf "CRITICAL ERROR: Failed to source loader module: %s/../modules/loader.bash\n" "${_SCRIPT_FILE_DIR}" >&2
	exit 1
}

__init() {
	_loader-import-modules \
		"${_SCRIPT_FILE_DIR}/../modules/flow.bash" \
		"${_SCRIPT_FILE_DIR}/../modules/init.bash" \
		"${_SCRIPT_FILE_DIR}/../modules/media.bash" \
		"${_SCRIPT_FILE_DIR}/../modules/sysinfo.bash" \
		"${_SCRIPT_FILE_DIR}/../modules/workspace.bash" \
		|| return 1
	_init-require-commands \
		"getopt" \
		|| return 1
	_init-sanitize-description "_SCRIPT_DESCRIPTION" \
		|| return 1
	_init-terminate-if-calling-script-is-sourced \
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
  ${_SCRIPT_INVOKED_BASENAME}

Options:
  --no-color         Disable colored output
  -h, --help         Show this help message and exit
  -v, --version      Show version information and exit
EOF
}

__parse-args() (
	# ----------------------------------------
	# Boiler plate for every `__parse-args` function definition
	_init-set-execution-flags
	_init-set-locale

	# define parameters for `GNU Getopt` to parse.
	local -r __short_parameters="hvm"
	local -r __long_parameters="help,version,no-color"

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

	_main "$@"
)

_main() {
	# local hostname=$(_sysinfo-os-name)
	# _echo-info ${hostname}

	echo "Local time:" $(_sysinfo_current_time_local)
	echo "UTC time:" $(_sysinfo_current_time_utc)
	echo "OS install time:" $(_sysinfo_os_install_date)
	echo "Initramfs time:" $(_sysinfo_latest_initramfs_date)
	echo "Kernel build date:" $(_sysinfo_kernel_build_date)

}

__parse-args "$@"

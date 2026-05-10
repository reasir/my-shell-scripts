#!/usr/bin/env bash

#
# Functions, flags, etc. for setting-up.
# Must be sourced in every script and library.
# Also, sets example for all other libraries.
#

# -------------------------------------
# Hardening and initialisation

# Locale and IFS hardening
# Prefer a UTF-8 safe locale when available; otherwise fall back to plain C.
_init_set_locale() {
	local _has_c_utf8='false'
	local _locale_name
	if command -v locale >/dev/null 2>&1; then
		while IFS= read -r _locale_name; do
			case "${_locale_name}" in
			C.UTF-8 | C.utf8)
				_has_c_utf8='true'
				break
				;;
			esac
		done < <(locale -a 2>/dev/null || true)
	fi

	# Override user's locale to ensure consistency.
	# no need to use `"${LC_ALL:=C.UTF-8}"`` / `"${LC_ALL:=C}"``.

	if [[ "${_has_c_utf8}" == 'true' ]]; then
		export LC_ALL=C.UTF-8
		export LANG=C.UTF-8
	else
		export LC_ALL=C
		export LANG=C
	fi
}

# IFS hardening
_init_set_ifs() {
	IFS=$' \t\n'
}

# Umask hardening — owner read/write/execute only by default
_init_set_umask() {
	umask 077
}

# Execution flags
_init_set_execution_flags() {
	# "Exit on Error"
	# Quit the script immediately if any command fails.
	set -o errexit # or `-e`

	# "Unset variables"
	# Error when expanding unset variables.
	set -o nounset # or `-u`

	# "Pipe Failure"
	# Make a pipeline return a failure status if any command within it fails.
	# (by default the exit status is the exit status of the last command)
	set -o pipefail

	# "ERR Traps"
	# Make `ERR` trap inherited by shell functions, command substitutions, and subshells.
	# (by default only the main script body)
	set -o errtrace # or `-E`

	# "Noclobber"
	# Do not overwrite existing files when using the standard `>` redirection operator.
	# To explicitly override, use `>|`
	set -o noclobber

	# Force command substitutions to inherit the -e setting from the parent shell.
	shopt -s inherit_errexit

}

# Trim leading and trailing blank lines from a description variable in place.
# Usage: _init_sanitize_description VARIABLE_NAME
# Requires exactly one existing shell variable name.
_init_sanitize_description() {
    local target_var
    local description
    local extglob_was_enabled='false'

    if [[ $# -ne 1 ]]; then
        _echo-critical "_init_sanitize_description expects exactly one argument."
        return 1
    fi

    target_var="$1"

    if ! [[ "${target_var}" =~ ^[a-zA-Z_][a-zA-Z0-9_]*$ ]]; then
        _echo-critical "_init_sanitize_description expects a valid variable name."
        return 1
    fi

    if [[ -z "${!target_var+x}" ]]; then
        _echo-critical "_init_sanitize_description requires an existing variable: ${target_var}"
        return 1
    fi

    description="${!target_var}"
    description="${description//$'\r'/$'\n'}"

    if shopt -q extglob; then
        extglob_was_enabled='true'
    else
        shopt -s extglob
    fi

    description="${description##+($'\n')}"
    description="${description%%+($'\n')}"

    if [[ "${extglob_was_enabled}" != 'true' ]]; then
        shopt -u extglob
    fi

    printf -v "${target_var}" '%s' "${description}"
}


# -------------------------------------
# Colors

# Disable all colors at runtime.
# Also set `NO_COLOR` for all subsequent sourcings
_init_disable_colors() {
	export NO_COLOR=1

	_C_RESET=''
	_C_BOLD=''
	_C_DIM=''
	_C_ITALIC=''
	_C_UNDERLINE=''
	_C_BLINK=''
	_C_REVERSE=''
	_C_STRIKETHROUGH=''
	_C_BLACK=''
	_C_RED=''
	_C_GREEN=''
	_C_YELLOW=''
	_C_BLUE=''
	_C_MAGENTA=''
	_C_CYAN=''
	_C_WHITE=''
	_C_DEFAULT=''
	_C_BG_BLACK=''
	_C_BG_RED=''
	_C_BG_GREEN=''
	_C_BG_YELLOW=''
	_C_BG_BLUE=''
	_C_BG_MAGENTA=''
	_C_BG_CYAN=''
	_C_BG_WHITE=''
	_C_BG_DEFAULT=''
	_C_BRBLACK=''
	_C_BRRED=''
	_C_BRGREEN=''
	_C_BRYELLOW=''
	_C_BRBLUE=''
	_C_BRMAGENTA=''
	_C_BRCYAN=''
	_C_BRWHITE=''
	_C_BG_BRBLACK=''
	_C_BG_BRRED=''
	_C_BG_BRGREEN=''
	_C_BG_BRYELLOW=''
	_C_BG_BRBLUE=''
	_C_BG_BRMAGENTA=''
	_C_BG_BRCYAN=''
	_C_BG_BRWHITE=''
	_C_B_BLACK=''
	_C_B_RED=''
	_C_B_GREEN=''
	_C_B_YELLOW=''
	_C_B_BLUE=''
	_C_B_MAGENTA=''
	_C_B_CYAN=''
	_C_B_WHITE=''
}

# Define colors
# Respect NO_COLOR convention (https://no-color.org)
if [[ -n "${NO_COLOR:-}" || "${TERM:-dumb}" == "dumb" || (! -t 1 || ! -t 2) ]]; then
	_init_disable_colors
else
	# Reset
	_C_RESET=$'\033[0m' # Reset all
	_C_RESET_FG=$'\033[39m'
	_C_RESET_BG=$'\033[49m'

	# Regular Styles
	_C_BOLD=$'\033[1m'
	_C_DIM=$'\033[2m'
	_C_ITALIC=$'\033[3m'
	_C_UNDERLINE=$'\033[4m'
	_C_BLINK=$'\033[5m'
	_C_REVERSE=$'\033[7m'
	_C_STRIKETHROUGH=$'\033[9m'

	# Standard Foreground
	_C_BLACK=$'\033[30m'
	_C_RED=$'\033[31m'
	_C_GREEN=$'\033[32m'
	_C_YELLOW=$'\033[33m'
	_C_BLUE=$'\033[34m'
	_C_MAGENTA=$'\033[35m'
	_C_CYAN=$'\033[36m'
	_C_WHITE=$'\033[37m'
	_C_DEFAULT=$'\033[39m'

	# Standard Background
	_C_BG_BLACK=$'\033[40m'
	_C_BG_RED=$'\033[41m'
	_C_BG_GREEN=$'\033[42m'
	_C_BG_YELLOW=$'\033[43m'
	_C_BG_BLUE=$'\033[44m'
	_C_BG_MAGENTA=$'\033[45m'
	_C_BG_CYAN=$'\033[46m'
	_C_BG_WHITE=$'\033[47m'
	_C_BG_DEFAULT=$'\033[49m'

	# High Intensity Foreground
	_C_BRBLACK=$'\033[90m'
	_C_BRRED=$'\033[91m'
	_C_BRGREEN=$'\033[92m'
	_C_BRYELLOW=$'\033[93m'
	_C_BRBLUE=$'\033[94m'
	_C_BRMAGENTA=$'\033[95m'
	_C_BRCYAN=$'\033[96m'
	_C_BRWHITE=$'\033[97m'

	# High Intensity Background
	_C_BG_BRBLACK=$'\033[100m'
	_C_BG_BRRED=$'\033[101m'
	_C_BG_BRGREEN=$'\033[102m'
	_C_BG_BRYELLOW=$'\033[103m'
	_C_BG_BRBLUE=$'\033[104m'
	_C_BG_BRMAGENTA=$'\033[105m'
	_C_BG_BRCYAN=$'\033[106m'
	_C_BG_BRWHITE=$'\033[107m'

	# Bold Foreground
	_C_B_BLACK=$'\033[1;30m'
	_C_B_RED=$'\033[1;31m'
	_C_B_GREEN=$'\033[1;32m'
	_C_B_YELLOW=$'\033[1;33m'
	_C_B_BLUE=$'\033[1;34m'
	_C_B_MAGENTA=$'\033[1;35m'
	_C_B_CYAN=$'\033[1;36m'
	_C_B_WHITE=$'\033[1;37m'
fi

# -------------------------------------
# Echo functions

# Informational message
_echo-info() {
	printf '%s%sInfo:%s %s\n' "${_C_BOLD-}" "${_C_BLUE-}" "${_C_RESET-}" "$*"
}

# Success message
_echo-success() {
	printf '%s%sSuccess:%s %s\n' "${_C_BOLD-}" "${_C_GREEN-}" "${_C_RESET-}" "$*"
}

# Warning message
_echo-warning() {
	printf '%s%sWarning:%s %s\n' "${_C_BOLD-}" "${_C_YELLOW-}" "${_C_RESET-}" "$*"
}

# Error message
_echo-error() {
	printf '%s%sError:%s %s\n' "${_C_BOLD-}" "${_C_RED-}" "${_C_RESET-}" "$*" >&2
}

# Critical error message (with return in sourced context, exit in executed context)
# IMPORTANT: Callers in scripts should follow with ` || return 1` / ` || exit 1`
# if `errexit` is not enabled.
_echo-critical() {
	printf '%s%sCritical Error:%s %s\n' "${_C_BOLD}" "${_C_RED}" "${_C_RESET}" "$*" >&2
}

# -------------------------------------
# Control functions

_init_check-kernel() {
	if [[ "$(uname -s)" != "Linux" ]]; then
		_echo-critical 'Linux kernel is required.\n'
		return 1
	fi
}

# Terminate if the top-level script is being sourced rather than executed.
_init_terminate_if_calling_script_is_sourced() {
    local top_caller="${BASH_SOURCE[${#BASH_SOURCE[@]} - 1]}"

    if ! [[ "${top_caller}" -ef "$0" ]]; then
        _echo-critical "\`${top_caller##*/}\` must be executed, not sourced."
        return 1
    fi
}

# Terminate if user is `root` or run with `sudo`.
_init_terminate_if_calling_script_is_privileged() {
    if ((EUID == 0)); then
        _echo-critical "This script must not be run as root or with sudo."
        return 1
    fi
}
# Terminate if user is not `root` nor run with `sudo`.
_init_terminate_if_calling_script_is_unprivileged() {
    if ((EUID != 0)); then
        _echo-critical "This script must be run as root or with sudo."
		 return 1
    fi
}

# Verify that all required executables are available in PATH.
# Usage: _init_require_commands cmd1 cmd2 cmd3 ...
_init_require_commands() {
	if [[ $# -eq 0 ]]; then
		_echo-error "\'_init_require_commands\': no arguments provided."
		return 1
	fi

	local -a missing=()
	local cmd

	for cmd in "$@"; do
		case "${cmd}" in
		getopt)
			if ! command -v getopt >/dev/null 2>&1; then
				_echo-error "Required command not found: \'${cmd}\'"
				missing+=("${cmd}")
			else
				# Ensure GNU getopt is available
				# GNU `getopt --test` exits with code 4 on success.
				# Capture the exit code in a way that doesn't trip `set -e`.
				local getopt_test_rc=0
				getopt --test >/dev/null 2>&1 && getopt_test_rc=$? || getopt_test_rc=$?
				if [[ $getopt_test_rc -ne 4 ]]; then
					_echo-error "GNU getopt is required but not found (non-GNU getopt detected)"
					missing+=("${cmd}")
				fi
			fi
			;;
		*)
			if ! command -v "${cmd}" >/dev/null 2>&1; then
				_echo-error "Required command not found: \'${cmd}\'"
				missing+=("${cmd}")
			fi
			;;
		esac
	done

	if [[ ${#missing[@]} -gt 0 ]]; then
		_echo-critical "Missing ${#missing[@]} required command(s): ${missing[*]}"
		return 1
	fi
}

# Prints version of the script, stored in the $_SCRIPT_VERSION
_init_print_version() {
	printf '%s v.%s' "${_SCRIPT_INVOKED_BASENAME%%.*}" "${_SCRIPT_VERSION}"

	if [[ "${_SCRIPT_FILE_ABSOLUTE_PATH}" == "${_SUITE_INSTALLATION_DIR}"/* ]]; then
		printf " (installed version"
	else
		printf " (non-installed version"
	fi

	if [[ "${_SCRIPT_INVOKED_ABSOLUTE_PATH}" == "${_SUITE_BIN_DIR}"/* ]]; then
		printf ", in \$PATH)\n"
	else
		printf ")\n"
	fi
}

# Ask a yes/no question. Default answer is No.
# Usage: _ask-yes-no ["Custom question?"]
# Returns: 0 if yes, 1 if no
_ask-yes-no() {
	local question="${1:-Are you sure?}"
	local answer

	# Fail gracefully if not running interactively
	if [[ ! -t 0 ]]; then
		_echo-warning "Non-interactive shell detected. Defaulting to 'No'."
		return 1
	fi

	while true; do
		printf '%s%s%s [y/N]: ' "${_C_BOLD-}" "${question}" "${_C_RESET-}"
		if ! IFS= read -r answer; then
			_echo-warning "No input received (EOF). Defaulting to 'No'."
			return 1
		fi

		case "${answer,,}" in
		y | yes) return 0 ;;
		n | no | "") return 1 ;;
		*) _echo-warning "Please answer 'y' or 'n'." ;;
		esac
	done
}

readonly -f _init_set_locale
readonly -f _init_set_ifs
readonly -f _init_set_umask
readonly -f _init_set_execution_flags
readonly -f _init_sanitize_description
readonly -f _init_check-kernel
readonly -f _init_disable_colors
readonly -f _echo-info
readonly -f _echo-success
readonly -f _echo-warning
readonly -f _echo-error
readonly -f _echo-critical
readonly -f _init_terminate_if_calling_script_is_sourced
readonly -f _init_terminate_if_calling_script_is_privileged
readonly -f _init_terminate_if_calling_script_is_unprivileged
readonly -f _init_require_commands
readonly -f _init_print_version
readonly -f _ask-yes-no

# -------------------------------------
# Commands required by this init module
_init_require_commands \
	"realpath" \
	"uname"


# -------------------------------------
# Variables for script meta logic

# Installation directory of the `my-shell-scripts` suite
_SUITE_INSTALLATION_DIR="${HOME}/.local/bin/my-shell-scripts"
declare -gr _SUITE_INSTALLATION_DIR

# Local development directory of `my-shell-scripts` suite
_SUITE_PROJECT_DIR="${HOME}/Projects/my-shell-scripts"
declare -gr _SUITE_PROJECT_DIR

## Bin directory that in the $PATH with symlinks
_SUITE_BIN_DIR="${HOME}/.local/bin"
declare -gr _SUITE_BIN_DIR

# Raw value of `$0` (symlink, script)
_SCRIPT_INVOKED_PATH="$0"
declare -gr _SCRIPT_INVOKED_PATH

# Absolute path of the invoked script (symlinks are NOT resolved)
# -s: make path absolute without resolving symlinks (intentional)
_SCRIPT_INVOKED_ABSOLUTE_PATH="$(realpath -s -- "$0")"
declare -gr _SCRIPT_INVOKED_ABSOLUTE_PATH

# Note: `"${VAR##*/}"` is the same as `basename -- "${VAR}"`
_SCRIPT_INVOKED_BASENAME="${_SCRIPT_INVOKED_PATH##*/}"
declare -gr _SCRIPT_INVOKED_BASENAME

# Canonical file path after resolving symlinks
_SCRIPT_FILE_ABSOLUTE_PATH="$(realpath -- "${_SCRIPT_INVOKED_PATH}")"
declare -gr _SCRIPT_FILE_ABSOLUTE_PATH

_SCRIPT_FILE_BASENAME="${_SCRIPT_FILE_ABSOLUTE_PATH##*/}"
declare -gr _SCRIPT_FILE_BASENAME

# Script version: scrip file modification date
_SCRIPT_VERSION="$(date -r "${_SCRIPT_FILE_ABSOLUTE_PATH}" "+%Y-%m-%d %H:%M")"
declare -gr _SCRIPT_FILE_BASENAME
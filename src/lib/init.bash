#!/usr/bin/env bash

#
# Functions, flags, etc. for setting-up.
# Must be sourced in every script and library
# Also, example for all libraries
#

# -------------------------------------
# Boilerplate section for all `lib` scripts

# Check Bash version
if ((BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 4))); then
	echo "ERROR: Bash 4.4+ is required." >&2
	return 1
fi

# Check Kernel
if [[ "$(uname -s)" != "Linux" ]]; then
	echo "ERROR: Linux kernel is required." >&2
	return 1
fi

# Prevent Direct Execution
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
	echo "ERROR: \`${BASH_SOURCE[0]}\` is a library and must be sourced, not executed." >&2
	exit 1
fi

#
# Prevent Multiple Sourcing by introducing guard variable
# that is set to `true` when the script is first sourced.
#

# Constructing guard variable name
_guard_var_name="$(realpath -- "${BASH_SOURCE[0]}" 2>/dev/null)" || {
	echo "ERROR: Failed to resolve path of \`${BASH_SOURCE[0]}\`." >&2
	return 1
}
_guard_var_name="${_guard_var_name##*/}"          # Remove directories in path
_guard_var_name="${_guard_var_name%.*}"           # Remove extension
_guard_var_name="${_guard_var_name^^}"            # Convert to uppercase
_guard_var_name="${_guard_var_name//[^A-Z0-9]/_}" # Replace all non-alphanumeric characters with underscores
_guard_var_name="_LIB_${_guard_var_name}_LOADED"  # Final name: "_LIB_LIBNAME_LOADED"

# If variable is set to `true` - do nothing
if [[ -n "${!_guard_var_name:-}" ]]; then
	unset _guard_var_name
	return 0
fi

# Otherwise - set the dynamic variable to true
printf -v "$_guard_var_name" '%s' 'true'
readonly "$_guard_var_name"

unset _guard_var_name

# End boilerplate section
# -------------------------------------

# -------------------------------------
# Locale and IFS hardening

# Prefer a UTF-8 safe locale when available; otherwise fall back to plain C.
_has_c_utf8='false'
if builtin command -v locale >/dev/null 2>&1; then
	while IFS= read -r _locale_name; do
		case "${_locale_name}" in
		C.UTF-8 | C.utf8)
			_has_c_utf8='true'
			break
			;;
		esac
	done < <(locale -a 2>/dev/null || true)
fi

if [[ "${_has_c_utf8}" == 'true' ]]; then
	export LC_ALL=C.UTF-8
	export LANG=C.UTF-8
else
	export LC_ALL=C
	export LANG=C
fi

unset _has_c_utf8 _locale_name

IFS=$' \t\n'

# -------------------------------------
# Execution flags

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

# Force command substitutions to inherit the -e setting from the parent shell.
shopt -s inherit_errexit

# "Noclobber"
# Do not overwrite existing files when using the standard `>` redirection operator.
# To explicitly override, use `>|`
set -o noclobber

# -------------------------------------
# Variables for script meta logic

# Running script paths
# (`_S` means "Script")
# INVOKED_PATH - raw value of `$0`
# INVOKED_ABSOLUTE_PATH - absolute path of the invoked script or symlink
# FILE_PATH - canonical file path after resolving symlinks
_S_INVOKED_PATH="$0"
readonly _S_INVOKED_PATH

_S_INVOKED_ABSOLUTE_PATH="$(realpath -s "$0")"
readonly _S_INVOKED_ABSOLUTE_PATH

_S_INVOKED_NAME="$(basename -- "$_S_INVOKED_PATH")"
readonly _S_INVOKED_NAME

_S_FILE_ABSOLUTE_PATH="$(realpath "${_S_INVOKED_PATH}")"
readonly _S_FILE_PATH

_S_FILE_NAME="$(basename -- "${_S_FILE_ABSOLUTE_PATH}")"
readonly _S_FILE_NAME

# Set installation directories
_S_INSTALLATION_DIR="${HOME}/.local/bash/my-shell-scripts" # (TODO: temp)
readonly _S_INSTALLATION_DIR

_S_BIN_DIR="${HOME}/.local/bin"
readonly _S_BIN_DIR

# -------------------------------------
# Colors

# Disable all colors at runtime.
# Also set `NO_COLOR` for all subsequent sourcings
_disable_colors() {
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
if [[ -n "${NO_COLOR+set}" || "${TERM:-dumb}" == "dumb" || (! -t 1 || ! -t 2) ]]; then
	_disable_colors
else
	# Reset
	_C_RESET=$'\033[0m'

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

# Critical error message (with exit)
_echo-critical() {
	printf '%s%sCritical Error:%s %s\n' "${_C_BOLD-}" "${_C_RED-}" "${_C_RESET-}" "$*" >&2
	exit 1
}

# -------------------------------------
# Control functions

_terminate_if_sourced() {
	local _top_caller="${BASH_SOURCE[${#BASH_SOURCE[@]} - 1]}"

	if ! [[ "${_top_caller}" -ef "$0" ]]; then
		_echo-error "\`$(basename -- "${_top_caller}")\` must be executed, not sourced."
		return 1
	fi
}

_terminate_if_privileged() {
	if ((EUID == 0)); then
		_echo-critical "This script must not be run as root or with sudo."
	fi
}

_terminate_if_unprivileged() {
	if ((EUID != 0)); then
		_echo-critical "This script must be run as root or with sudo."
	fi
}

# Verify that all required executables are available in PATH.
# Usage: _require_commands cmd1 cmd2 cmd3 ...
_require_commands() {
	if [[ $# -eq 0 ]]; then
		_echo-error "_require_commands: no arguments provided."
		return 1
	fi

	local -a missing=()
	local cmd

	for cmd in "$@"; do
		if ! command -v "${cmd}" >/dev/null 2>&1; then
			_echo-error "Required command not found: \`${cmd}\`"
			missing+=("${cmd}")
		fi
	done

	if [[ ${#missing[@]} -gt 0 ]]; then
		_echo-critical "Missing ${#missing[@]} required command(s): ${missing[*]}"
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
		printf '%s%s%s [y/N]: ' "${_C_BOLD}" "${question}" "${_C_RESET}"
		if ! IFS= read -r answer; then
			_echo-warning "No input received. Defaulting to 'No'."
			return 1
		fi

		case "${answer,,}" in
		y | yes) return 0 ;;
		n | no | "") return 1 ;;
		*) _echo-warning "Please answer 'y' or 'n'." ;;
		esac
	done
}

_require_commands \
	"realpath" \
	"basename" \
	"locale" \
	"echo" \
	"printf" \
	"uname" \
	"set" \
	"unset" \
	"command"

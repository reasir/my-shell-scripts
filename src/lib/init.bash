#!/usr/bin/env bash

#
# Functions, flags, etc. for setting-up.
# Must be sourced in every script and library
# Also, example for all libraries
#

# -------------------------------------
# Boilerplate code for all `lib` scripts

#
# Prevent Direct Execution
#

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
	echo "ERROR: \`${BASH_SOURCE[0]}\` is a library and must be sourced, not executed." >&2
	exit 1
fi

#
# Prevent Multiple Sourcing by introducing guard variable
# that is set to `true` when the script first sourced.
#

# Constructing the variable name
_guard_var_name="$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null || realpath "${BASH_SOURCE[0]}")" # full path to the library
_guard_var_name="${BASH_SOURCE[0]##*/}"                                                          # Remove path
_guard_var_name="${_guard_var_name%.*}"                                                          # Replace all non-alphanumeric characters with underscores
_guard_var_name="${_guard_var_name^^}"                                                           # Convert to uppercase
_guard_var_name="${_guard_var_name//[^A-Z0-9]/_}"                                                # Remove all non-alphanumeric characters
_guard_var_name="_LIB_${_guard_var_name}_LOADED"                                                 # Final name: "_LIB_LIBNAME_LOADED"

# If variable is set to `true` - do nothing
if [[ -n "${!_guard_var_name:-}" ]]; then
	return 0
fi

# Otherwise - set the dynamic variable to true
printf -v "$_guard_var_name" true
readonly "$_guard_var_name"

unset _guard_var_name
# -------------------------------------

# -------------------------------------
# Variables for script meta logic

# Running script paths
# (`_S` means "Script")
_S_INVOKED_PATH="$0"
readonly _S_INVOKED_PATH

_S_INVOKED_ABSOLUTE_PATH="$(realpath -s "$0")"
readonly _S_INVOKED_ABSOLUTE_PATH

_S_INVOKED_NAME="$(basename "$_S_INVOKED_PATH")"
readonly _S_INVOKED_NAME

_S_FILE_PATH="$(readlink -f "$0")"
readonly _S_FILE_PATH

_S_FILE_ABSOLUTE_PATH=$(realpath -s "$_S_FILE_PATH")
readonly _S_FILE_ABSOLUTE_PATH

_S_FILE_NAME="$(basename "$_S_FILE_PATH")"
readonly _S_FILE_NAME=

# Set installation directories
# INSTALLATION_DIR="${HOME}/.local/bash/my-shell-scripts" # (TODO: temp)
# readonly INSTALLATION_DIR

# BIN_DIR="${HOME}/.local/bin"
# readonly BIN_DIR

# -------------------------------------
# Execution flags

# "Exit on Error"
# Quit the script immediately if any of commands fails
set -o errexit # or `-e`

# "Unset variables"
# Error when expanding unset variables
set -o nounset # or `-u`

# "Pipe Failure"
# Make pipeline retur a failure status if any command within it fails.
# (by default exit status is the exit status of the last command)
set -o pipefail

# "ERR Traps"
# Make `ERR` trap inherited by shell functions, command substitutions, and subshells.
# (by defalut - only main script body)
set -o errtrace # or `-E`

# Force command substitutions to inherit the -e setting from the parent shell
shopt -s inherit_errexit

# "Noclobber"
# Don't overwriting existing files when using the standard `>`` output redirection operator.
# To explicitly override, use `>|`
set -o noclobber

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
if [[ -n "${NO_COLOR+set}" ]]; then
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
# Control functions

_terminate_if_sourced() {
	# Check if the script path matches the execution context name

	# ${BASH_SOURCE[1]} is the file that CALLED this function
	# $0 is the name of the process (the script if run, or 'bash' if sourced)

	# Check if the caller file is the same valid file as the process $0
	# '-ef' verifies they point to the same device and inode numbers
	if ! [[ "${BASH_SOURCE[1]}" -ef "$0" ]]; then
		echo "ERROR: \`$(basename "${BASH_SOURCE[1]}")\` must be executed, not sourced." >&2
		return 1
	fi
}

_terminate_if_privileged() {
	# Check if the Effective User ID (EUID) is 0 (root)
	# Use 'id -u' as a fallback if the $EUID variable is not set
	if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
		echo "ERROR: This script must not be run as root or with sudo." >&2
		exit 1
	fi
}

_terminate_if_unprivileged() {
	# Check if the Effective User ID (EUID) is NOT 0
	# Use 'id -u' as a fallback if the $EUID variable is not set
	if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
		echo "ERROR: This script must be run as root or with sudo." >&2
		exit 1
	fi
}

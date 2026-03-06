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

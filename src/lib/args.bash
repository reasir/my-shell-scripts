#!/usr/bin/env bash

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
_guard_var_name="$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null || realpath "${BASH_SOURCE[0]}")"
_guard_var_name="${BASH_SOURCE[0]##*/}" # Remove path
_guard_var_name="${_guard_var_name%.*}" # Replace all non-alphanumeric characters with underscores
_guard_var_name="${_guard_var_name^^}" # Convert to uppercase
_guard_var_name="${_guard_var_name//[^A-Z0-9]/_}" # Remove all non-alphanumeric characters
_guard_var_name="_LIB_${_guard_var_name}_LOADED" # Final name: "_LIB_LIBNAME_LOADED"

# If variable is set to `true` - do nothing
if [[ -n "${!_guard_var_name:-}" ]]; then
  return 0
fi

# Otherwise - set the dynamic variable to true
printf -v "$_guard_var_name" true
readonly "$_guard_var_name"

unset _guard_var_name
# -------------------------------------

# Determine running script paths
# (`_S`- Script)
readonly _S_INVOKED_PATH="$0"
readonly _S_INVOKED_ABSOLUTE_PATH="$(realpath -s "$0")"
readonly _S_INVOKED_NAME="$(basename "$_S_INVOKED_PATH")"
readonly _S_FILE_PATH="$(readlink -f "$0")"
readonly _S_FILE_ABSOLUTE_PATH=$(realpath -s "$_S_FILE_PATH")
readonly _S_FILE_NAME="$(basename "$_S_FILE_PATH")"

# Set installation directories
readonly INSTALLATION_DIR="${HOME}/.local/bash/my-shell-scripts" # (temp)
readonly BIN_DIR="${HOME}/.local/bin"
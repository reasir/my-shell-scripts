#!/usr/bin/env bash

#
# Messages for user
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

# Load colors library (relative to this file)
_messages_dir="$(dirname "$(realpath "${BASH_SOURCE[0]}")")"
source "${_messages_dir}/colors.bash"
unset _messages_dir

# Print an informational message (blue "Info:" prefix)
_echo_info() {
    printf '%s%sInfo:%s %s\n' "${_C_BOLD}" "${_C_BLUE}" "${_C_RESET}" "$*"
}

# Print a warning message (yellow "Warning:" prefix)
_echo_warning() {
    printf '%s%sWarning:%s %s\n' "${_C_BOLD}" "${_C_YELLOW}" "${_C_RESET}" "$*"
}

# Print an error message to stderr (red "Error:" prefix)
_echo_error() {
    printf '%s%sError:%s %s\n' "${_C_BOLD}" "${_C_RED}" "${_C_RESET}" "$*" >&2
}

# Same as error, but terminate the script
_echo_critical() {
    printf '%s%sCritical Error:%s %s\n' "${_C_BOLD}" "${_C_RED}" "${_C_RESET}" "$*" >&2
    exit 1
}
#!/usr/bin/env bash

# Definitions of the colors and functions to work with them.
# It is better to use only these standard colors,
# and let user define the exact hues in their terminal emulator.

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

#
# Function to disable all colors at runtime.
# Also sets `NO_COLOR` so that any subsequent sourcing
# of this or other color-aware libraries respects the choice.
#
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

#
# Define colors
#

# Respect NO_COLOR convention (https://no-color.org):
# colors are disabled when the `NO_COLOR` environment variable is set (any value).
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
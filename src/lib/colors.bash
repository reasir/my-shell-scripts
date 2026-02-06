#!/usr/bin/env bash

# Definitions of the colors and functions to work with them.
# It is better to use only these standard colors,
# and let user define the exact hues in their terminal emulator.

# -------------------------------------
# Boilerplate code for all `lib` scripts

# Prevent Direct Execution
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Error: This script is a library and must be sourced, not executed." >&2
    echo "Usage: source ${BASH_SOURCE[0]}" >&2
    exit 1
fi

# Prevent Multiple Sourcing
if [[ -n "${_LIB_COLORS_LOADED:-}" ]]; then
    return 0
fi
readonly _LIB_COLORS_LOADED=true
# -------------------------------------

#
# Define colors
#

# Reset
_C_RESET='\033[0m'

# Regular Styles
_C_BOLD='\033[1m'
_C_DIM='\033[2m'
_C_ITALIC='\033[3m'
_C_UNDERLINE='\033[4m'
_C_BLINK='\033[5m'
_C_REVERSE='\033[7m'
_C_STRIKETHROUGH='\033[9m'

# Standard Foreground
_C_BLACK='\033[0;30m'
_C_RED='\033[0;31m'
_C_GREEN='\033[0;32m'
_C_YELLOW='\033[0;33m'
_C_BLUE='\033[0;34m'
_C_MAGENTA='\033[0;35m'
_C_CYAN='\033[0;36m'
_C_WHITE='\033[0;37m'
_C_DEFAULT='\033[0;39m'

# Standard Background
_C_BG_BLACK='\033[40m'
_C_BG_RED='\033[41m'
_C_BG_GREEN='\033[42m'
_C_BG_YELLOW='\033[43m'
_C_BG_BLUE='\033[44m'
_C_BG_MAGENTA='\033[45m'
_C_BG_CYAN='\033[46m'
_C_BG_WHITE='\033[47m'
_C_BG_DEFAULT='\033[49m'

# High Intensity Foreground
_C_BRBLACK='\033[0;90m'
_C_BRRED='\033[0;91m'
_C_BRGREEN='\033[0;92m'
_C_BRYELLOW='\033[0;93m'
_C_BRBLUE='\033[0;94m'
_C_BRMAGENTA='\033[0;95m'
_C_BRCYAN='\033[0;96m'
_C_BRWHITE='\033[0;97m'

# High Intensity Background
_C_BG_BRBLACK='\033[0;100m'
_C_BG_BRRED='\033[0;101m'
_C_BG_BRGREEN='\033[0;102m'
_C_BG_BRYELLOW='\033[0;103m'
_C_BG_BRBLUE='\033[0;104m'
_C_BG_BRMAGENTA='\033[0;105m'
_C_BG_BRCYAN='\033[0;106m'
_C_BG_BRWHITE='\033[0;107m'

# Bold Foreground
_C_B_BLACK='\033[1;30m'
_C_B_RED='\033[1;31m'
_C_B_GREEN='\033[1;32m'
_C_B_YELLOW='\033[1;33m'
_C_B_BLUE='\033[1;34m'
_C_B_MAGENTA='\033[1;35m'
_C_B_CYAN='\033[1;36m'
_C_B_WHITE='\033[1;37m'
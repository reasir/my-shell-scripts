#!/usr/bin/env bash

#
# Functions, flags, etc. for setting-up
# almost every script
#

# -------------------------------------
# Boilerplate code for all `lib` scripts

# Prevent Direct Execution
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "ERROR: \`${BASH_SOURCE[0]}\` is a library and must be sourced, not executed." >&2
    exit 1
fi

# Prevent Multiple Sourcing
if [[ -n "${_LIB_INIT_LOADED:-}" ]]; then
    return 0
fi
readonly _LIB_INIT_LOADED=true
# -------------------------------------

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
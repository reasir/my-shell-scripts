#!/usr/bin/env bash

# -------------------------------------
# Boilerplate code for all `lib` scripts

# Prevent Direct Execution
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Error: This script is a library and must be sourced, not executed." >&2
    echo "Usage: source ${BASH_SOURCE[0]}" >&2
    exit 1
fi

# Prevent Multiple Sourcing
if [[ -n "${_LIB_ARGS_LOADED:-}" ]]; then
    return 0
fi
readonly _LIB_ARGS_LOADED=true
# -------------------------------------



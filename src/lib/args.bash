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
if [[ -n "${_LIB_COLORS_LOADED:-}" ]]; then
    return 0
fi
readonly _LIB_COLORS_LOADED=true
# -------------------------------------

# Set script paths
readonly SCRIPT_INVOKED_PATH="$0"
readonly SCRIPT_INVOKED_ABSOLUTE_PATH="$(realpath -s "$0")"
readonly SCRIPT_INVOKED_NAME="$(basename "$SCRIPT_INVOKED_PATH")"
readonly SCRIPT_FILE_PATH="$(readlink -f "$0")"
readonly SCRIPT_FILE_ABSOLUTE_PATH=$(realpath -s "$SCRIPT_FILE_PATH")
readonly SCRIPT_FILE_NAME="$(basename "$SCRIPT_FILE_PATH")"

# Set installation directories
readonly INSTALLATION_DIR="${HOME}/.local/bash/my-shell-scripts" # (temp)
readonly BIN_DIR="${HOME}/.local/bin"
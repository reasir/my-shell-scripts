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
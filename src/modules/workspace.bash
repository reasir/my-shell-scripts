#!/usr/bin/env bash

#
# Private temporary directory for a script's intermediate files.
#

# Terminate this script if executed instead of sourcing
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
	printf 'CRITICAL ERROR: This script must be sourced from a file, not executed directly.\n' >&2
	exit 1
fi

# Source the loader
source "${_MODULES_DIR}/loader.bash" || {
	printf "CRITICAL ERROR: Failed to source loader module: %s/loader.bash\n" "${_MODULES_DIR}" >&2
	return 1
}

# Source required modules
_loader-import-modules \
	"${_MODULES_DIR}/init.bash" \
	|| return 1

_init-require-commands \
	"mktemp" \
	"rm" \
	|| return 1

# -------------------------------------
# Workspace state

# Path of the current temporary working directory.
# Empty until `_workspace-create-directory` succeeds.
_WORKSPACE_DIR=""

# -------------------------------------
# Workspace functions

# Create a private temporary directory for intermediate files
# and store its path in `_WORKSPACE_DIR`.
# The directory is named after the invoked script.
#
# Usage: _workspace-create-directory
_workspace-create-directory() {
	local script_name
	local template

	if [[ $# -ne 0 ]]; then
		_echo-critical "'_workspace-create-directory' does not accept arguments."
		return 1
	fi

	if [[ -n "${_WORKSPACE_DIR}" && -d "${_WORKSPACE_DIR}" ]]; then
		_echo-critical "Temporary working directory already exists: ${_WORKSPACE_DIR}"
		return 1
	fi

	# Strip the extension of the invoked script, as `_init-print-version` does.
	script_name="${_SCRIPT_INVOKED_BASENAME%%.*}"

	# Keep the name filesystem-safe; fall back to a generic one when empty.
	script_name="${script_name//[^[:alnum:]._-]/_}"
	if [[ -z "${script_name}" || "${script_name}" == '.' || "${script_name}" == '..' ]]; then
		script_name="my-shell-scripts"
	fi

	template="${TMPDIR:-/tmp}/.${script_name}.XXXXXXXXXX"

	_WORKSPACE_DIR="$(mktemp -d -- "${template}")" || {
		_WORKSPACE_DIR=""
		_echo-critical "Failed to create a temporary working directory: ${template}"
		return 1
	}
}

readonly -f _workspace-create-directory

# Remove the temporary working directory, if it exists,
# and clear `_WORKSPACE_DIR`.
#
# Usage: _workspace-remove-directory
_workspace-remove-directory() {
	if [[ $# -ne 0 ]]; then
		_echo-critical "'_workspace-remove-directory' does not accept arguments."
		return 1
	fi

	if [[ -n "${_WORKSPACE_DIR}" && -d "${_WORKSPACE_DIR}" ]]; then
		if ! rm -rf -- "${_WORKSPACE_DIR}"; then
			_echo-warning "Failed to remove the temporary working directory: ${_WORKSPACE_DIR}"
			return 1
		fi
	fi

	_WORKSPACE_DIR=""
}

readonly -f _workspace-remove-directory

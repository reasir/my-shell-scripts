#!/usr/bin/env bash

# Terminate this script if executed instead of sourcing
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
	printf 'CRITICAL ERROR: This script must be sourced from a file, not executed directly.\n' >&2
	exit 1
fi

if [[ "$-" == *i* ]]; then
	printf 'LOADER ERROR: This module loader must be sourced within a script, not used in an interactive shell.\n' >&2
	return 1
fi

# Check bash version
if [[ -z "${BASH_VERSION:-}" ]]; then
	printf 'LOADER ERROR: Bash 5+ is required.\n' >&2
	return 1
fi

if ((BASH_VERSINFO[0] < 5)); then
	printf 'LOADER ERROR: Bash 5+ is required (found %s).\n' "${BASH_VERSION}" >&2
	return 1
fi

# Verify external dependencies
if ! command -v realpath >/dev/null 2>&1; then
	printf 'LOADER ERROR: Required system dependency "realpath" is missing.\n' >&2
	return 1
fi

# Verify external dependencies
if ! command -v dirname >/dev/null 2>&1; then
	printf 'LOADER ERROR: Required system dependency "dirname" is missing.\n' >&2
	return 1
fi

# -------------------------------------

# Global associative array to track loaded files
[[ -v _LOADED_MODULES ]] || declare -g -A _LOADED_MODULES

# -------------------------------------
# Loader function

# Check if loader function was already defined and define it if it wasn't
if ! declare -F _loader-import-modules > /dev/null; then
	_loader-import-modules() {
		# Prevent calling the function without parameters
		if [[ $# -eq 0 ]]; then
			printf "LOADER ERROR: \'_loader-import-modules\' requires at least one file path argument.\n" >&2
			return 1
		fi

		# Save current `set` options (as restorable commands).
		local saved_setopts
		saved_setopts="$(set +o)"

		# Capture full shopt state and schedule its restoration on function return.
		local saved_shopt
		saved_shopt=$(shopt -p)

		# Save LC_ALL state.
		local lc_all_was_set=0
		[[ -v LC_ALL ]] && lc_all_was_set=1
		local saved_lc_all="${LC_ALL:-}"

		# Save any existing RETURN trap so nested calls don't clobber it
		local saved_return_trap
		saved_return_trap="$(trap -p RETURN)"

		# Create global variable with path to `modules` directory
		if [ -z "${_MODULES_DIR+x}" ]; then
			_MODULES_DIR="$(dirname "$(realpath "${BASH_SOURCE[0]}")")" || {
				printf "LOADER ERROR: Could not set variable _MODULES_DIR\n" >&2
				return 1
			}

			declare -gr _MODULES_DIR
		fi

		# Use a trap on RETURN of a named function to avoid
		# conflicts with nested `_loader-import-modules` calls.
		trap '
			eval "${saved_setopts}"
			eval "${saved_shopt}"
			if ((lc_all_was_set)); then
				LC_ALL="${_loader_saved_lc_all}"
			else
				unset LC_ALL
			fi
			# Restore the previous RETURN trap (or clear it)
			if [[ -n "${saved_return_trap}" ]]; then
				eval "${saved_return_trap}"
			fi
		' RETURN

		# Apply hardened settings — also persist into sourced modules.
		set -Eeu -o pipefail -o noclobber
		shopt -s inherit_errexit
		LC_ALL=C

		local module_path
		local module_absolute_path
		local module_source_status

		for module_path in "$@"; do

			# Guard against empty arguments
			if [[ -z "${module_path}" ]]; then
				printf "LOADER ERROR: Empty module path argument passed to \'_loader-import-modules\'.\n" >&2
				return 1
			fi

			# Resolve the canonical absolute path; fail if the file does not exist
			if ! module_absolute_path="$(realpath -e "${module_path}" 2>/dev/null)"; then
				printf 'LOADER ERROR: Module not found: %s\n' "${module_path}" >&2
				return 1
			fi

			# Verify it is a regular file (not a directory, device, etc.)
			if [[ ! -f "${module_absolute_path}" ]]; then
				printf 'LOADER ERROR: Module path is not a regular file: %s\n' "${module_absolute_path}" >&2
				return 1
			fi

			# Skip if the module is already loaded
			if [[ -v _LOADED_MODULES["${module_absolute_path}"] ]]; then
				continue
			fi

			# Register the module before sourcing to prevent circular dependency loops
			_LOADED_MODULES["${module_absolute_path}"]=1

			# Source the module; capture and propagate failures
			module_source_status=0
			# shellcheck disable=SC1090
			source "${module_absolute_path}" || {
				module_source_status=$?
				printf 'LOADER ERROR: Failed to source module (exit code %d): %s\n' "${module_source_status}" "${module_absolute_path}" >&2
				# Deliberately leaving the module registered as loaded to prevent dangerous partial-retry loops
				return "${module_source_status}"
			}
		done

		return 0
	}

	if ! declare -F _loader-import-modules > /dev/null; then
		printf "LOADER ERROR: Function \`_loader-import-modules()\` was not created.\n" >&2
		return 1
	else
		readonly -f _loader-import-modules
	fi
fi

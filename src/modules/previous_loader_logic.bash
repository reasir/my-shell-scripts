#!/usr/bin/env bash

[[ -v _LOADED_MODULES ]] || declare -g -A _LOADED_MODULES

# -------------------------------------
# Loader function

_module_import() {
	# Isolate `set` options to the scope of the current function.
	# `local -` restores set options on function return (Bash 5+).
	local -

	set -Eeu -o pipefail -o noclobber

	# Capture full shopt state and schedule its restoration on function return.
	# Using a temp variable avoids quoting/escaping hazards with eval.
	local _loader_saved_shopt
	_loader_saved_shopt=$(shopt -p)

	# Enable inherit_errexit so command substitutions in sourced modules
	# inherit the errexit (set -e) setting.
	shopt -s inherit_errexit

	# Save and override LC_ALL
	local _loader_lc_all_was_set=0
	[[ -v LC_ALL ]] && _loader_lc_all_was_set=1
	local _loader_saved_lc_all="${LC_ALL:-}"
	LC_ALL=C.UTF-8

	# Use a RETURN trap to unconditionally restore shopt state and LC_ALL upon function exit.
	# eval is necessary because `shopt -p` produces multiple statements.
	# The variable is expanded now and embedded safely via printf %q.
	# If LC_ALL was not set before, unset it rather than setting it to an empty string.
	if ((_loader_lc_all_was_set)); then
		trap "eval $(printf '%q' "${_loader_saved_shopt}"); LC_ALL=$(printf '%q' "${_loader_saved_lc_all}")" RETURN
	else
		trap "eval $(printf '%q' "${_loader_saved_shopt}"); unset LC_ALL" RETURN
	fi

	local _loader_module_path
	local _loader_module_absolute_path
	local _loader_module_source_status=0

	return 0
}

# Protect the function from being unset or redefined
readonly -f _module_import

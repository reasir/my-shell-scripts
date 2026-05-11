#!/usr/bin/env bash

# Terminate this script if executed instead of sourcing
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
	printf 'CRITICAL ERROR: This script must be sourced from a file, not executed directly.\n' >&2
	exit 1
fi

_main() {
	# shellcheck disable=SC2031
	local -r username="${_SCRIPT_PARAMETER_NAME}"

	if _ask-yes-no "Greet User?"; then
		_echo-info "Hello, ${username}!"
	fi
}
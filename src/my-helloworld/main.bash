#!/usr/bin/env bash

_main() {
	# shellcheck disable=SC2031
	local -r username="${_SCRIPT_PARAMETER_NAME}"

	if _ask-yes-no "Greet User?"; then
		_echo-info "Hello, ${username}!"
	fi
}
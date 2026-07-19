#!/usr/bin/env bash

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

# Enable non-interactive "yes" answers for subsequent prompts.
# Intended to be called by scripts after they parse `-y`.
_flow-assume-yes() {
	if [[ $# -ne 0 ]]; then
		_echo-critical "function '_flow-assume-yes' does not accept arguments."
		return 1
	fi

	export _ASSUME_YES=1
}

# Ask a yes/no question. Default answer is No.
# Usage: _ask-yes-no ["Custom question?"]
# Returns: `0` if yes, `1` if no.
# Returns `0` immediately when `assume-yes` mode is enabled.
_ask-yes-no() {
	local question="${1:-Are you sure?}"
	local answer

	if [[ -n "${_ASSUME_YES:-}" ]]; then
		return 0
	fi

	# Fail gracefully if not running interactively
	if [[ ! -t 0 ]]; then
		_echo-warning "Non-interactive shell detected. Defaulting to 'No'."
		return 1
	fi

	while true; do
		printf '%s%s%s [y/N]: ' "${_C_BOLD-}" "${question}" "${_C_RESET-}"
		if ! IFS= read -r answer; then
			_echo-warning "No input received (EOF). Defaulting to 'No'."
			return 1
		fi

		case "${answer,,}" in
		y | yes) return 0 ;;
		n | no | "") return 1 ;;
		*) _echo-warning "Please answer 'y' or 'n'." ;;
		esac
	done
}

readonly -f _flow-assume-yes
readonly -f _ask-yes-no

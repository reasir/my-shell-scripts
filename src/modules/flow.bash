#!/usr/bin/env bash

# Terminate this script if executed instead of sourcing
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
	printf "CRITICAL ERROR: \`%s\` must be sourced, not executed.\n" "${0##*/}" >&2
fi ||
{	
	# shellcheck disable=SC2317
	return 1 2>/dev/null || exit 1;
}

# Source the loader
source "${_MODULES_DIR}/loader.bash" || {
	printf "CRITICAL ERROR: Failed to source loader module: %s/../lib/loader.bash\n" "${_SCRIPT_FILE_DIR}" >&2
	return 1
}

# Source required modules
_loader-import-modules \
    "${_MODULES_DIR}/init.bash" \
    || return 1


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

readonly -f _ask-yes-no
#!/usr/bin/env bash

# Terminate this script if executed instead of sourcing
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
	printf 'CRITICAL ERROR: This script must be sourced from a file, not executed directly.\n' >&2
	exit 1
fi

_main() {
	# shellcheck disable=SC2031
	local -r music_file="${__PARAMETER_MUSIC}"
	# shellcheck disable=SC2031
	local -r image_file="${__PARAMETER_IMAGE}"

	_media-embed-album-art "${music_file}" "${image_file}"
}

#!/usr/bin/env bash

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    printf 'CRITICAL ERROR: This script must be sourced from a file, not executed directly.\n' >&2
    exit 1
fi

__music-fix-flac-length-needs-change() {
    local file

    if [[ $# -ne 1 ]]; then
        _echo-critical "'__music-fix-flac-length-needs-change' expects exactly one file argument."
        return 2
    fi

    file="$1"
    __music-fix-flac-read-tags "${file}" 'LENGTH' || return 2
    if [[ ${#__MUSIC_FIX_FLAC_TAGS[@]} -eq 0 ]]; then
        return 1
    fi
}

readonly -f __music-fix-flac-length-needs-change

__music-fix-flac-length-describe() {
    if [[ $# -ne 1 || -z "$1" ]]; then
        _echo-critical "'__music-fix-flac-length-describe' expects exactly one non-empty file argument."
        return 1
    fi

    printf '%s\n' 'Remove the LENGTH tag. All other tags, including lyrics, and embedded artwork will be preserved.'
}

readonly -f __music-fix-flac-length-describe

__music-fix-flac-length-apply() {
    local file

    if [[ $# -ne 1 ]]; then
        _echo-critical "'__music-fix-flac-length-apply' expects exactly one file argument."
        return 1
    fi

    file="$1"
    if ! metaflac --no-utf8-convert --remove-tag=LENGTH "${file}"; then
        _echo-error "Failed to remove LENGTH tag from: ${file}"
        return 1
    fi
}

readonly -f __music-fix-flac-length-apply

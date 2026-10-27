#!/usr/bin/env bash

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    printf 'CRITICAL ERROR: This script must be sourced from a file, not executed directly.\n' >&2
    exit 1
fi

__music-fix-flac-id3-needs-change() {
    local file
    local listing
    local status

    if [[ $# -ne 1 ]]; then
        _echo-critical "'__music-fix-flac-id3-needs-change' expects exactly one file argument."
        return 2
    fi

    file="$1"
    status=0
    listing="$(id3v2 --list "${file}" 2>&1)" || status=$?

    if [[ "${listing}" == *': No ID3 tag'* ]]; then
        return 1
    fi
    if ((status != 0)); then
        _echo-error "Failed to inspect ID3 tags in '${file}': ${listing}"
        return 2
    fi
}

readonly -f __music-fix-flac-id3-needs-change

__music-fix-flac-id3-describe() {
    if [[ $# -ne 1 || -z "$1" ]]; then
        _echo-critical "'__music-fix-flac-id3-describe' expects exactly one non-empty file argument."
        return 1
    fi

    printf '%s\n' 'ID3 data detected. Remove ID3v1 and ID3v2 tags to repair unsynchronized-frame compatibility problems. FLAC audio, Vorbis comments, and embedded artwork will be preserved.'
}

readonly -f __music-fix-flac-id3-describe

__music-fix-flac-id3-apply() {
    local file

    if [[ $# -ne 1 ]]; then
        _echo-critical "'__music-fix-flac-id3-apply' expects exactly one file argument."
        return 1
    fi

    file="$1"
    if ! id3v2 --delete-all "${file}"; then
        _echo-error "Failed to delete ID3 tags from: ${file}"
        return 1
    fi
}

readonly -f __music-fix-flac-id3-apply

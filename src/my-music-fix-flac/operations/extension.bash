#!/usr/bin/env bash

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    printf 'CRITICAL ERROR: This script must be sourced from a file, not executed directly.\n' >&2
    exit 1
fi

__music-fix-flac-extension-needs-change() {
    local file

    if [[ $# -ne 1 ]]; then
        _echo-critical "'__music-fix-flac-extension-needs-change' expects exactly one file argument."
        return 2
    fi

    file="$1"
    if [[ -z "${file}" || ! -f "${file}" ]]; then
        _echo-error "FLAC path is not a regular file: ${file}"
        return 2
    fi
    if [[ "${file##*.}" == 'flac' ]]; then
        return 1
    fi

    __MUSIC_FIX_FLAC_RENAME_TARGET="${file%.*}.flac"
}

readonly -f __music-fix-flac-extension-needs-change

__music-fix-flac-extension-describe() {
    if [[ $# -ne 1 || -z "$1" ]]; then
        _echo-critical "'__music-fix-flac-extension-describe' expects exactly one non-empty file argument."
        return 1
    fi

    printf 'Change the filename extension to lowercase: %s -> %s\n' "$1" "${__MUSIC_FIX_FLAC_RENAME_TARGET}"
    if [[ -e "${__MUSIC_FIX_FLAC_RENAME_TARGET}" || -L "${__MUSIC_FIX_FLAC_RENAME_TARGET}" ]]; then
        printf 'The destination already exists and will be replaced only if this operation is approved: %s\n' "${__MUSIC_FIX_FLAC_RENAME_TARGET}"
    fi
}

readonly -f __music-fix-flac-extension-describe

__music-fix-flac-extension-apply() {
    local file

    if [[ $# -ne 1 ]]; then
        _echo-critical "'__music-fix-flac-extension-apply' expects exactly one file argument."
        return 1
    fi

    file="$1"
    if ! mv -fT -- "${file}" "${__MUSIC_FIX_FLAC_RENAME_TARGET}"; then
        _echo-error "Failed to rename '${file}' to '${__MUSIC_FIX_FLAC_RENAME_TARGET}'."
        return 1
    fi
    __MUSIC_FIX_FLAC_CURRENT_FILE="${__MUSIC_FIX_FLAC_RENAME_TARGET}"
}

readonly -f __music-fix-flac-extension-apply

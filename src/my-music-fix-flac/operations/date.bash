#!/usr/bin/env bash

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    printf 'CRITICAL ERROR: This script must be sourced from a file, not executed directly.\n' >&2
    exit 1
fi

__music-fix-flac-date-needs-change() {
    local file
    local entry
    local value

    if [[ $# -ne 1 ]]; then
        _echo-critical "'__music-fix-flac-date-needs-change' expects exactly one file argument."
        return 2
    fi

    file="$1"
    __music-fix-flac-read-tags "${file}" 'DATE' || return 2
    __MUSIC_FIX_FLAC_DATE_ENTRIES=("${__MUSIC_FIX_FLAC_TAGS[@]}")
    __MUSIC_FIX_FLAC_PLACEHOLDER_DATES=()

    for entry in "${__MUSIC_FIX_FLAC_DATE_ENTRIES[@]}"; do
        if [[ ! "${entry}" =~ ^[Dd][Aa][Tt][Ee]= ]]; then
            _echo-error "Unexpected DATE tag output for '${file}': ${entry}"
            return 2
        fi
        value="${entry#*=}"
        if [[ "${value}" =~ ^[0-9]{4}-01-01$ ]]; then
            __MUSIC_FIX_FLAC_PLACEHOLDER_DATES+=("${value}")
        fi
    done

    if [[ ${#__MUSIC_FIX_FLAC_PLACEHOLDER_DATES[@]} -eq 0 ]]; then
        return 1
    fi
}

readonly -f __music-fix-flac-date-needs-change

__music-fix-flac-date-describe() {
    if [[ $# -ne 1 || -z "$1" ]]; then
        _echo-critical "'__music-fix-flac-date-describe' expects exactly one non-empty file argument."
        return 1
    fi

    printf 'Change placeholder DATE value(s) %s to the four-digit year only. Other DATE values, tags, and artwork will be preserved.\n' "${__MUSIC_FIX_FLAC_PLACEHOLDER_DATES[*]}"
}

readonly -f __music-fix-flac-date-describe

__music-fix-flac-date-apply() {
    local file
    local entry
    local value
    local -a arguments=(--remove-tag=DATE)

    if [[ $# -ne 1 ]]; then
        _echo-critical "'__music-fix-flac-date-apply' expects exactly one file argument."
        return 1
    fi

    file="$1"
    for entry in "${__MUSIC_FIX_FLAC_DATE_ENTRIES[@]}"; do
        value="${entry#*=}"
        if [[ "${value}" =~ ^[0-9]{4}-01-01$ ]]; then
            arguments+=(--set-tag="DATE=${value:0:4}")
        else
            arguments+=(--set-tag="${entry}")
        fi
    done

    if ! metaflac --no-utf8-convert "${arguments[@]}" "${file}"; then
        _echo-error "Failed to normalize DATE tags in: ${file}"
        return 1
    fi
}

readonly -f __music-fix-flac-date-apply

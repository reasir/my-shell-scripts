#!/usr/bin/env bash

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    printf 'CRITICAL ERROR: This script must be sourced from a file, not executed directly.\n' >&2
    exit 1
fi

__MUSIC_FIX_FLAC_REPLAYGAIN_TAGS=(
    'REPLAYGAIN_TRACK_GAIN'
    'REPLAYGAIN_TRACK_PEAK'
    'REPLAYGAIN_ALBUM_GAIN'
    'REPLAYGAIN_ALBUM_PEAK'
)
readonly -a __MUSIC_FIX_FLAC_REPLAYGAIN_TAGS

__music-fix-flac-replaygain-needs-change() {
    local file
    local entry
    local name

    if [[ $# -ne 1 ]]; then
        _echo-critical "'__music-fix-flac-replaygain-needs-change' expects exactly one file argument."
        return 2
    fi

    file="$1"
    __music-fix-flac-read-tags "${file}" || return 2
    __MUSIC_FIX_FLAC_PRESENT_REPLAYGAIN_TAGS=()

    for entry in "${__MUSIC_FIX_FLAC_TAGS[@]}"; do
        name="${entry%%=*}"
        case "${name^^}" in
        REPLAYGAIN_TRACK_GAIN | REPLAYGAIN_TRACK_PEAK | REPLAYGAIN_ALBUM_GAIN | REPLAYGAIN_ALBUM_PEAK)
            __MUSIC_FIX_FLAC_PRESENT_REPLAYGAIN_TAGS+=("${name}")
            ;;
        esac
    done

    if [[ ${#__MUSIC_FIX_FLAC_PRESENT_REPLAYGAIN_TAGS[@]} -eq 0 ]]; then
        return 1
    fi
}

readonly -f __music-fix-flac-replaygain-needs-change

__music-fix-flac-replaygain-describe() {
    if [[ $# -ne 1 || -z "$1" ]]; then
        _echo-critical "'__music-fix-flac-replaygain-describe' expects exactly one non-empty file argument."
        return 1
    fi

    printf 'Remove these standard ReplayGain tags: %s. All other tags and embedded artwork will be preserved.\n' "${__MUSIC_FIX_FLAC_PRESENT_REPLAYGAIN_TAGS[*]}"
}

readonly -f __music-fix-flac-replaygain-describe

__music-fix-flac-replaygain-apply() {
    local file
    local tag_name
    local -a arguments=()

    if [[ $# -ne 1 ]]; then
        _echo-critical "'__music-fix-flac-replaygain-apply' expects exactly one file argument."
        return 1
    fi

    file="$1"
    for tag_name in "${__MUSIC_FIX_FLAC_REPLAYGAIN_TAGS[@]}"; do
        arguments+=(--remove-tag="${tag_name}")
    done
    if ! metaflac --no-utf8-convert "${arguments[@]}" "${file}"; then
        _echo-error "Failed to remove ReplayGain tags from: ${file}"
        return 1
    fi
}

readonly -f __music-fix-flac-replaygain-apply

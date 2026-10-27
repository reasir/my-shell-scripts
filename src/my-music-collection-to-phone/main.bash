#!/usr/bin/env bash

# Terminate this script if executed instead of sourcing
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    printf 'CRITICAL ERROR: This script must be sourced from a file, not executed directly.\n' >&2
    exit 1
fi

# Print the destination path corresponding to a source path.
#
# Usage: __get-destination-path SOURCE_PATH
__get-destination-path() {
    local source_path
    local relative_path

    if [[ $# -ne 1 ]]; then
        _echo-critical "'__get-destination-path' expects exactly one path argument."
        return 1
    fi

    source_path="$1"
    relative_path="${source_path#"${__SOURCE_DIRECTORY%/}/"}"

    if [[ -z "${source_path}" || "${relative_path}" == "${source_path}" ]]; then
        _echo-critical "Path is outside the source directory: ${source_path}"
        return 1
    fi

    printf '%s/%s\n' "${__DESTINATION_DIRECTORY%/}" "${relative_path}"
}

readonly -f __get-destination-path

# Convert one FLAC file to Ogg Vorbis. This function is exported for GNU Parallel.
#
# Usage: __convert-flac FLAC_FILE
__convert-flac() {
    local flac_file
    local ogg_file

    if [[ $# -ne 1 ]]; then
        printf 'Error: __convert-flac expects exactly one file argument.\n' >&2
        return 1
    fi

    flac_file="$1"
    ogg_file="${flac_file#"${__SOURCE_DIRECTORY%/}/"}"
    ogg_file="${__DESTINATION_DIRECTORY%/}/${ogg_file%.*}.ogg"

    printf 'Encoding: %s\n      To: %s\n' "${flac_file}" "${ogg_file}"

    if ! oggenc --quiet --quality 5 --output "${ogg_file}" "${flac_file}"; then
        rm -f -- "${ogg_file}"
        printf 'Error: Failed to convert FLAC file: %s\n' "${flac_file}" >&2
        return 1
    fi
}

readonly -f __convert-flac
export -f __convert-flac

# Replace FLAC filename extensions at the ends of playlist entries.
#
# Usage: __rewrite-playlist PLAYLIST_FILE TEMP_DIRECTORY
__rewrite-playlist() {
    local playlist_file
    local temp_directory
    local temporary_playlist

    if [[ $# -ne 2 ]]; then
        _echo-critical "'__rewrite-playlist' expects playlist and temporary directory arguments."
        return 1
    fi

    playlist_file="$1"
    temp_directory="$2"
    temporary_playlist="$(mktemp -- "${temp_directory}/playlist.XXXXXXXXXX")" || {
        _echo-error "Failed to create a temporary playlist for: ${playlist_file}"
        return 1
    }

    if ! sed -E 's/\.flac(\r?)$/.ogg\1/I' "${playlist_file}" >|"${temporary_playlist}"; then
        _echo-error "Failed to rewrite playlist: ${playlist_file}"
        return 1
    fi

    if ! mv -fT -- "${temporary_playlist}" "${playlist_file}"; then
        _echo-error "Failed to replace playlist: ${playlist_file}"
        return 1
    fi

    _echo-info "Updated playlist: ${playlist_file}"
}

readonly -f __rewrite-playlist

# Create the directory tree and copy every file that is not a FLAC file.
__copy-collection() {
    local source_directory
    local source_file
    local destination_path

    while IFS= read -r -d '' source_directory; do
        destination_path="$(__get-destination-path "${source_directory}")" || return 1
        if ! mkdir -- "${destination_path}"; then
            _echo-error "Failed to create directory: ${destination_path}"
            return 1
        fi
    done < <(find "${__SOURCE_DIRECTORY}" -mindepth 1 -type d -print0 | sort -z)

    while IFS= read -r -d '' source_file; do
        destination_path="$(__get-destination-path "${source_file}")" || return 1
        _echo-info "Copying: ${source_file}"
        if ! cp -- "${source_file}" "${destination_path}"; then
            _echo-error "Failed to copy file: ${source_file}"
            return 1
        fi
    done < <(find "${__SOURCE_DIRECTORY}" -mindepth 1 -type f ! -iname '*.flac' -print0 | sort -z)
}

readonly -f __copy-collection

# Convert all FLAC files, keeping up to the configured number of encoders active.
__convert-collection() {
    local parallel_status=0

    PARALLEL_SHELL="$(command -v bash)" parallel \
        --will-cite \
        --jobs "${__PARAMETER_JOBS}" \
        --null \
        --halt soon,fail=1 \
        --line-buffer \
        __convert-flac {} \
        < <(find "${__SOURCE_DIRECTORY}" -mindepth 1 -type f -iname '*.flac' -print0 | sort -z) || parallel_status=$?

    if ((parallel_status != 0)); then
        _echo-error "One or more FLAC conversions failed (GNU Parallel exit code ${parallel_status})."
        return 1
    fi
}

readonly -f __convert-collection

# Update copied playlists after all FLAC conversions have succeeded.
__update-playlists() {
    local playlist_file
    local temp_directory

    temp_directory="$(mktemp -d -- "${TMPDIR:-/tmp}/.${_SCRIPT_INVOKED_BASENAME%%.*}.XXXXXXXXXX")" || {
        _echo-error 'Failed to create a temporary directory for playlists.'
        return 1
    }

    while IFS= read -r -d '' playlist_file; do
        if ! __rewrite-playlist "${playlist_file}" "${temp_directory}"; then
            rm -rf -- "${temp_directory}"
            return 1
        fi
    done < <(find "${__DESTINATION_DIRECTORY}" -mindepth 1 -type f -iname '*.m3u8' -print0 | sort -z)

    if ! rm -rf -- "${temp_directory}"; then
        _echo-warning "Failed to remove temporary directory: ${temp_directory}"
        return 1
    fi
}

readonly -f __update-playlists

# Validate source and destination directories before changing the destination.
__validate-directories() {
    local first_destination_entry

    __SOURCE_DIRECTORY="$(realpath -e -- "${__PARAMETER_SOURCE_DIRECTORY}")" || {
        _echo-error "Failed to resolve source directory: ${__PARAMETER_SOURCE_DIRECTORY}"
        return 1
    }
    __DESTINATION_DIRECTORY="$(realpath -e -- "${__PARAMETER_DESTINATION_DIRECTORY}")" || {
        _echo-error "Failed to resolve destination directory: ${__PARAMETER_DESTINATION_DIRECTORY}"
        return 1
    }

    if [[ ! -d "${__SOURCE_DIRECTORY}" || ! -r "${__SOURCE_DIRECTORY}" || ! -x "${__SOURCE_DIRECTORY}" ]]; then
        _echo-critical "Source path is not a readable directory: ${__SOURCE_DIRECTORY}"
        return 1
    fi

    if [[ ! -d "${__DESTINATION_DIRECTORY}" || ! -w "${__DESTINATION_DIRECTORY}" || ! -x "${__DESTINATION_DIRECTORY}" ]]; then
        _echo-critical "Destination path is not a writable directory: ${__DESTINATION_DIRECTORY}"
        return 1
    fi

    if [[ "${__DESTINATION_DIRECTORY}" == "${__SOURCE_DIRECTORY}" ||
        "${__DESTINATION_DIRECTORY}" == "${__SOURCE_DIRECTORY%/}/"* ||
        "${__SOURCE_DIRECTORY}" == "${__DESTINATION_DIRECTORY%/}/"* ]]; then
        _echo-critical 'Source and destination directories must not overlap.'
        return 1
    fi

    first_destination_entry="$(find "${__DESTINATION_DIRECTORY}" -mindepth 1 -maxdepth 1 -print -quit)" || {
        _echo-error "Failed to inspect destination directory: ${__DESTINATION_DIRECTORY}"
        return 1
    }

    if [[ -n "${first_destination_entry}" ]]; then
        _echo-critical "Destination directory must be empty: ${__DESTINATION_DIRECTORY}"
        return 1
    fi
}

readonly -f __validate-directories

_main() {
    __validate-directories || return 1
    export __SOURCE_DIRECTORY __DESTINATION_DIRECTORY

    _echo-info "Source: ${__SOURCE_DIRECTORY}"
    _echo-info "Destination: ${__DESTINATION_DIRECTORY}"
    __copy-collection || return 1
    __convert-collection || return 1
    __update-playlists || return 1
    _echo-success 'Music collection is ready.'
}

readonly -f _main

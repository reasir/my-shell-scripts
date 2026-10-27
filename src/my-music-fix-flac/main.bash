#!/usr/bin/env bash

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    printf 'CRITICAL ERROR: This script must be sourced from a file, not executed directly.\n' >&2
    exit 1
fi

# Read Vorbis comments without converting their UTF-8 values through the locale.
# Populates __MUSIC_FIX_FLAC_TAGS with NAME=VALUE entries.
__music-fix-flac-read-tags() {
    local file
    local tag_name
    local output

    if [[ $# -lt 1 || $# -gt 2 ]]; then
        _echo-critical "'__music-fix-flac-read-tags' expects a file and optional tag name."
        return 1
    fi

    file="$1"
    tag_name="${2:-}"
    if [[ -z "${file}" || ! -f "${file}" || ! -r "${file}" ]]; then
        _echo-error "FLAC file is not a readable regular file: ${file}"
        return 1
    fi

    if [[ -n "${tag_name}" ]]; then
        output="$(metaflac --no-utf8-convert --show-tag="${tag_name}" "${file}")" || {
            _echo-error "Failed to read ${tag_name} tags from: ${file}"
            return 1
        }
    else
        output="$(metaflac --no-utf8-convert --export-tags-to=- "${file}")" || {
            _echo-error "Failed to read Vorbis comments from: ${file}"
            return 1
        }
    fi

    __MUSIC_FIX_FLAC_TAGS=()
    if [[ -n "${output}" ]]; then
        mapfile -t __MUSIC_FIX_FLAC_TAGS <<<"${output}"
    fi
}

readonly -f __music-fix-flac-read-tags

# Ask for one operation. Sets __MUSIC_FIX_FLAC_APPROVED to true or false.
__music-fix-flac-request-approval() {
    local file
    local directory
    local answer

    if [[ $# -ne 1 ]]; then
        _echo-critical "'__music-fix-flac-request-approval' expects exactly one file argument."
        return 1
    fi

    file="$1"
    directory="$(dirname -- "${file}")" || return 1
    __MUSIC_FIX_FLAC_APPROVED='false'

    if [[ -n "${_ASSUME_YES:-}" ]] ||
        [[ -n "${__MUSIC_FIX_FLAC_APPROVED_DIRECTORIES["${directory}"]+approved}" ]]; then
        __MUSIC_FIX_FLAC_APPROVED='true'
        return 0
    fi

    if [[ ! -t 0 ]]; then
        _echo-warning "Non-interactive shell detected. Defaulting to 'no (skip)'."
        return 0
    fi

    while true; do
        printf '%s' 'Apply this operation? [y]es / [n]o (skip) / [a] yes (all in current directory) [y/N/a]: '
        if ! IFS= read -r answer; then
            printf '\n'
            _echo-warning "No input received (EOF). Defaulting to 'no (skip)'."
            return 0
        fi

        case "${answer,,}" in
        y | yes)
            __MUSIC_FIX_FLAC_APPROVED='true'
            return 0
            ;;
        n | no | 'no (skip)' | '')
            return 0
            ;;
        a | all | 'yes (all in current directory)')
            __MUSIC_FIX_FLAC_APPROVED='true'
            __MUSIC_FIX_FLAC_APPROVED_DIRECTORIES["${directory}"]=1
            return 0
            ;;
        *)
            _echo-warning "Please answer 'yes', 'no (skip)', or 'yes (all in current directory)' (y/n/a)."
            ;;
        esac
    done
}

readonly -f __music-fix-flac-request-approval

# Apply a metadata operation to a private copy before replacing the source.
__music-fix-flac-apply-staged() {
    local operation
    local file
    local staged_file

    if [[ $# -ne 2 ]]; then
        _echo-critical "'__music-fix-flac-apply-staged' expects operation and file arguments."
        return 1
    fi

    operation="$1"
    file="$2"
    staged_file="${_WORKSPACE_DIR}/staged.flac"
    rm -f -- "${staged_file}" || {
        _echo-error "Failed to clear the staged FLAC file: ${staged_file}"
        return 1
    }

    if ! cp -p -- "${file}" "${staged_file}"; then
        _echo-error "Failed to stage FLAC file for editing: ${file}"
        return 1
    fi

    if ! "__music-fix-flac-${operation}-apply" "${staged_file}"; then
        _echo-error "Operation '${operation}' failed; original left unchanged: ${file}"
        rm -f -- "${staged_file}"
        return 1
    fi

    # Full audio validation can reject the unsynchronized files this tool repairs.
    # Validate the edited FLAC metadata structure instead.
    if ! metaflac --list --block-type=STREAMINFO "${staged_file}" >/dev/null; then
        _echo-error "Edited FLAC metadata is invalid; original left unchanged: ${file}"
        rm -f -- "${staged_file}"
        return 1
    fi

    if ! mv -fT -- "${staged_file}" "${file}"; then
        _echo-error "Failed to replace original with edited FLAC file: ${file}"
        rm -f -- "${staged_file}"
        return 1
    fi
}

readonly -f __music-fix-flac-apply-staged

# Check, describe, approve, and run one operation.
__music-fix-flac-run-operation() {
    local operation
    local file
    local needs_status

    if [[ $# -ne 2 ]]; then
        _echo-critical "'__music-fix-flac-run-operation' expects operation and file arguments."
        return 1
    fi

    operation="$1"
    file="$2"
    needs_status=0
    "__music-fix-flac-${operation}-needs-change" "${file}" || needs_status=$?

    case "${needs_status}" in
    0) ;;
    1)
        return 0
        ;;
    *)
        __MUSIC_FIX_FLAC_ERROR_COUNT=$((__MUSIC_FIX_FLAC_ERROR_COUNT + 1))
        return 1
        ;;
    esac

    printf '\nFile: %s\n' "${file}"
    "__music-fix-flac-${operation}-describe" "${file}" || {
        __MUSIC_FIX_FLAC_ERROR_COUNT=$((__MUSIC_FIX_FLAC_ERROR_COUNT + 1))
        return 1
    }
    __music-fix-flac-request-approval "${file}" || return 1

    if [[ "${__MUSIC_FIX_FLAC_APPROVED}" != 'true' ]]; then
        __MUSIC_FIX_FLAC_SKIPPED_OPERATIONS=$((__MUSIC_FIX_FLAC_SKIPPED_OPERATIONS + 1))
        return 0
    fi

    if [[ "${operation}" == 'extension' ]]; then
        if ! "__music-fix-flac-${operation}-apply" "${file}"; then
            __MUSIC_FIX_FLAC_ERROR_COUNT=$((__MUSIC_FIX_FLAC_ERROR_COUNT + 1))
            return 1
        fi
    elif ! __music-fix-flac-apply-staged "${operation}" "${file}"; then
        __MUSIC_FIX_FLAC_ERROR_COUNT=$((__MUSIC_FIX_FLAC_ERROR_COUNT + 1))
        return 1
    fi

    __MUSIC_FIX_FLAC_FILE_CHANGED='true'
    _echo-success "Applied '${operation}' to: ${__MUSIC_FIX_FLAC_CURRENT_FILE}"
}

readonly -f __music-fix-flac-run-operation

__music-fix-flac-process-file() {
    local operation

    if [[ $# -ne 1 ]]; then
        _echo-critical "'__music-fix-flac-process-file' expects exactly one file argument."
        return 1
    fi

    __MUSIC_FIX_FLAC_CURRENT_FILE="$1"
    __MUSIC_FIX_FLAC_FILE_CHANGED='false'

    for operation in "${__MUSIC_FIX_FLAC_OPERATIONS[@]}"; do
        __music-fix-flac-run-operation "${operation}" "${__MUSIC_FIX_FLAC_CURRENT_FILE}" || true
    done

    if [[ "${__MUSIC_FIX_FLAC_FILE_CHANGED}" == 'true' ]]; then
        __MUSIC_FIX_FLAC_CHANGED_FILES=$((__MUSIC_FIX_FLAC_CHANGED_FILES + 1))
    fi
}

readonly -f __music-fix-flac-process-file

_main() {
    local input_directory
    local resolved_directory
    local file
    local canonical_file
    local file_list
    local -a directories=()
    local -a files=()
    local -A seen_files=()

    declare -gA __MUSIC_FIX_FLAC_APPROVED_DIRECTORIES=()
    declare -g __MUSIC_FIX_FLAC_CURRENT_FILE=''
    declare -g __MUSIC_FIX_FLAC_FILE_CHANGED='false'
    declare -gi __MUSIC_FIX_FLAC_CHANGED_FILES=0
    declare -gi __MUSIC_FIX_FLAC_SKIPPED_OPERATIONS=0
    declare -gi __MUSIC_FIX_FLAC_ERROR_COUNT=0

    for input_directory in "$@"; do
        resolved_directory="$(realpath -e -- "${input_directory}")" || {
            _echo-critical "Failed to resolve directory: ${input_directory}"
            return 1
        }
        if [[ ! -d "${resolved_directory}" || ! -r "${resolved_directory}" || ! -x "${resolved_directory}" ]]; then
            _echo-critical "Input path is not a readable directory: ${input_directory}"
            return 1
        fi
        directories+=("${resolved_directory}")
    done

    _workspace-create-directory || return 1
    trap '_workspace-remove-directory' EXIT
    file_list="${_WORKSPACE_DIR}/files"

    if ! find "${directories[@]}" -type f -iname '*.flac' -print0 | sort -zu >|"${file_list}"; then
        _echo-critical 'Failed to enumerate FLAC files.'
        return 1
    fi
    mapfile -d '' -t files <"${file_list}"

    if [[ ${#files[@]} -eq 0 ]]; then
        _echo-info 'No FLAC files found.'
        return 0
    fi

    for file in "${files[@]}"; do
        canonical_file="$(realpath -e -- "${file}")" || {
            _echo-error "Failed to resolve FLAC file: ${file}"
            __MUSIC_FIX_FLAC_ERROR_COUNT=$((__MUSIC_FIX_FLAC_ERROR_COUNT + 1))
            continue
        }
        if [[ -n "${seen_files["${canonical_file}"]+seen}" ]]; then
            continue
        fi
        seen_files["${canonical_file}"]=1
        __music-fix-flac-process-file "${canonical_file}"
    done

    _echo-info "FLAC files found: ${#files[@]}; changed files: ${__MUSIC_FIX_FLAC_CHANGED_FILES}; skipped operations: ${__MUSIC_FIX_FLAC_SKIPPED_OPERATIONS}."
    if ((__MUSIC_FIX_FLAC_ERROR_COUNT > 0)); then
        _echo-error "Completed with ${__MUSIC_FIX_FLAC_ERROR_COUNT} failed operation(s)."
        return 1
    fi
    _echo-success 'FLAC processing complete.'
}

readonly -f _main

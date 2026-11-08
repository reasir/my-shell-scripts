#!/usr/bin/env bash

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    printf 'CRITICAL ERROR: This script must be sourced from a file, not executed directly.\n' >&2
    exit 1
fi

__windows-filenames-sanitize() {
    local sanitized="${1//$'\n'/ }"
    local invalid_pattern='[[:cntrl:]<>:"\\|?*]'

    sanitized="${sanitized//${invalid_pattern}/_}"

    while [[ "${sanitized}" == *. || "${sanitized}" == *' ' ]]; do
        sanitized="${sanitized%?}"
    done

    [[ -n "${sanitized}" ]] || sanitized='_'
    [[ "${sanitized^^}" =~ ^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$ ]] && sanitized="_${sanitized}"

    printf -v "$2" '%s' "${sanitized}"
}

__windows-filenames-highlight() {
    local filename="$1"
    local highlighted=''
    local trailing=''
    local highlight="${_C_BOLD-}${_C_BLACK-}${_C_BG_YELLOW-}"
    local invalid_pattern='[[:cntrl:]<>:"\\|?*]'
    local character
    local index

    while [[ "${filename}" == *[.\ ] ]]; do
        trailing="${filename: -1}${trailing}"
        filename="${filename%?}"
    done

    for ((index = 0; index < ${#filename}; index++)); do
        character="${filename:index:1}"
        if [[ "${character}" == $'\n' ]]; then
            character='↲'
        elif [[ ! "${character}" =~ ${invalid_pattern} ]]; then
            highlighted+="${character}"
            continue
        fi
        highlighted+="${highlight}${character}${_C_RESET-}"
    done

    printf -v "$2" '%s%s%s%s' "${highlighted}" "${highlight}" "${trailing}" "${_C_RESET-}"
}

__windows-filenames-check-directory() {
    local directory="$1"
    local path
    local filename
    local highlighted_filename
    local fixed_filename
    local destination
    local result=0

    if [[ "${directory}" != '/' ]]; then
        directory="${directory%/}"
    fi

    shopt -s dotglob nullglob
    for path in "${directory}"/*; do
        filename="${path##*/}"
        __windows-filenames-sanitize "${filename}" fixed_filename
        if [[ "${filename}" != "${fixed_filename}" ]]; then
            __windows-filenames-highlight "${filename}" highlighted_filename
            destination="${directory}/${fixed_filename}"
            printf '%bRename: "%b%s%b%b"%b\n%b     -> "%b%s%b"%b\n' \
                "${_C_BLUE-}" "${_C_RESET-}" "${path%/*}/" "${highlighted_filename}" \
                "${_C_BLUE-}" "${_C_RESET-}" "${_C_BLUE-}" "${_C_RESET-}" \
                "${destination}" "${_C_BLUE-}" "${_C_RESET-}"
            if [[ "${__WINDOWS_FILENAMES_FIX}" == 'true' ]]; then
                if [[ -e "${destination}" || -L "${destination}" ]]; then
                    _echo-warning "Skipping rename because the destination already exists: \"${destination}\""
                    result=1
                elif _ask-yes-no 'Rename?'; then
                    if mv -nT -- "${path}" "${destination}"; then
                        path="${destination}"
                    else
                        _echo-error "Failed to rename: \"${path}\""
                        result=1
                    fi
                fi
            fi
            printf '\n'
        fi

        if [[ "${__WINDOWS_FILENAMES_RECURSIVE}" == 'true' && -d "${path}" && ! -L "${path}" ]]; then
            __windows-filenames-check-directory "${path}" || result=1
        fi
    done

    return "${result}"
}

_main() {
    local directory="$1"

    if [[ ! -d "${directory}" || ! -r "${directory}" ]]; then
        _echo-error "Directory does not exist or is not readable: \"${directory}\""
        return 1
    fi

    shopt -s dotglob nullglob
    __windows-filenames-check-directory "${directory}"
}

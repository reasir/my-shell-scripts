#!/usr/bin/env bash

# Terminate this script if executed instead of sourcing
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    printf 'CRITICAL ERROR: This script must be sourced from a file, not executed directly.\n' >&2
    exit 1
fi

# -------------------------------------
# Helpers

# Strip trailing slashes (and a single preceding dot before them) from a repository URL.
#
# Usage: __normalize-git-url GIT_URL
__normalize-git-url() {
    local git_url
    local normalized_url
    local -r url_regex='^[^[:space:]]+$'

    if [[ $# -ne 1 ]]; then
        _echo-critical "'__normalize-git-url' expects exactly one URL argument."
        return 1
    fi

    git_url="$1"

    if [[ -z "${git_url//[[:space:]]/}" ]]; then
        _echo-critical "Repository URL must not be empty."
        return 1
    fi

    normalized_url="$(
        sed -E 's/\.\/*$//; s/\/*$//' <<<"${git_url}"
    )" || {
        _echo-error "Failed to normalize repository URL: ${git_url}"
        return 1
    }

    if [[ -z "${normalized_url}" || ! "${normalized_url}" =~ ${url_regex} ]]; then
        _echo-error "Invalid repository URL after normalization: ${git_url}"
        return 1
    fi

    printf '%s\n' "${normalized_url}"
}

readonly -f __normalize-git-url

# Transform a repository URL into a normalized filesystem-safe directory name.
#
# Usage: __url-to-dirname GIT_URL
__url-to-dirname() {
    local git_url
    local dir_normalized
    local -r dirname_regex='^[^/[:space:]]+$'

    if [[ $# -ne 1 ]]; then
        _echo-critical "'__url-to-dirname' expects exactly one URL argument."
        return 1
    fi

    git_url="$1"

    if [[ -z "${git_url}" ]]; then
        _echo-critical "Repository URL must not be empty."
        return 1
    fi

    dir_normalized="$(
        sed -E \
            -e 's|^https?://||' \
            -e 's|^\.*www\.*||' \
            -e 's|/*$||' \
            -e 's|[[:space:]]|_|g' \
            -e 's|/+|_-_|g' \
            <<<"${git_url}"
    )" || {
        _echo-error "Failed to derive directory name from URL: ${git_url}"
        return 1
    }

    if [[ -z "${dir_normalized}" || "${dir_normalized}" == '.' || "${dir_normalized}" == '..' || ! "${dir_normalized}" =~ ${dirname_regex} ]]; then
        _echo-error "Invalid derived directory name for URL '${git_url}': ${dir_normalized}"
        return 1
    fi

    printf '%s\n' "${dir_normalized}"
}

readonly -f __url-to-dirname

# Clone GIT_URL into GIT_DIR.
# When FAIL_IF_NOT_FOUND is 'false', a missing remote repository is reported as a warning and returns 0.
#
# Usage: __git-clone-repository GIT_URL GIT_DIR [FAIL_IF_NOT_FOUND]
__git-clone-repository() {
    local git_url
    local git_dir
    local fail_if_not_found
    local git_stderr
    local git_rc

    if [[ $# -lt 2 || $# -gt 3 ]]; then
        _echo-critical "'__git-clone-repository' expects 2 or 3 arguments."
        return 1
    fi

    git_url="$1"
    git_dir="$2"
    fail_if_not_found="${3:-true}"

    if [[ -z "${git_url}" || -z "${git_dir}" ]]; then
        _echo-critical "'__git-clone-repository' requires non-empty URL and directory arguments."
        return 1
    fi

    if [[ ! "${fail_if_not_found}" =~ ^(true|false)$ ]]; then
        _echo-critical "Invalid fail_if_not_found value: ${fail_if_not_found}"
        return 1
    fi

    printf '%s%sCloning: %s%s\n' "${_C_BOLD-}" "${_C_GREEN-}" "${_C_RESET-}" "${git_url}"
    printf '%s%sInto:    %s%s\n' "${_C_BOLD-}" "${_C_GREEN-}" "${_C_RESET-}" "${git_dir}"

    # Prevent git from prompting for credentials when a public repository does not exist.
    git_rc=0
    git_stderr="$(GIT_TERMINAL_PROMPT=0 git clone -- "${git_url}" "${git_dir}" 2>&1 >/dev/null)" || git_rc=$?

    if ((git_rc != 0)); then
        if ((git_rc == 128)); then
            if [[ "${git_stderr}" == *"fatal: could not read Username for"* ||
                "${git_stderr}" == *"Repository not found"* ||
                "${git_stderr}" == *"does not appear to be a git repository"* ||
                "${git_stderr}" == *"does not exist"* ||
                ("${git_stderr}" == *"The requested URL returned error:"* && "${git_stderr}" == *"404"*) ]]; then
                if [[ "${fail_if_not_found}" == 'true' ]]; then
                    _echo-error "Repository probably doesn't exist: ${git_url}"
                    return 1
                fi

                _echo-warning "Repository probably doesn't exist: ${git_url}"
                return 0
            elif [[ "${git_stderr}" == *"already exists and is not an empty directory."* ]]; then
                _echo-error "Repository probably already cloned: ${git_url}"
                return 1
            else
                _echo-error "Error cloning repository: ${git_url}"
                if [[ -n "${git_stderr}" ]]; then
                    printf '%s\n' "${git_stderr}" >&2
                fi
                return 1
            fi
        fi

        _echo-error "Error cloning repository (exit code ${git_rc}): ${git_url}"
        if [[ -n "${git_stderr}" ]]; then
            printf '%s\n' "${git_stderr}" >&2
        fi
        return 1
    fi

    if [[ "${git_url}" != *.wiki ]]; then
        _echo-success "Project repository successfully cloned: ${git_url} (${git_dir})"
    else
        _echo-success "Wiki repository successfully cloned: ${git_url} (${git_dir})"
    fi

    return 0
}

readonly -f __git-clone-repository

# -------------------------------------
# Main

_main() {
    # shellcheck disable=SC2031
    local -r raw_git_url="${__PARAMETER_REPOSITORY}"
    # shellcheck disable=SC2031
    local -r output_directory="${__PARAMETER_DIRECTORY}"

    local git_url
    local git_dir_basename
    local projects_dir
    local git_dir

    git_url="$(__normalize-git-url "${raw_git_url}")" || return 1
    git_dir_basename="$(__url-to-dirname "${git_url}")" || return 1

    projects_dir="$(realpath -m -- "${output_directory}")" || {
        _echo-error "Failed to resolve output directory path: ${output_directory}"
        return 1
    }

    if ! mkdir -p -- "${projects_dir}"; then
        _echo-error "Failed to create output directory: ${projects_dir}"
        return 1
    fi

    git_dir="${projects_dir%/}/${git_dir_basename}"

    if [[ "${git_url}" == *.wiki ]]; then
        __git-clone-repository "${git_url}" "${git_dir}" 'true' || return 1
    else
        __git-clone-repository "${git_url}" "${git_dir}" 'true' || return 1
        printf '\n'
        __git-clone-repository "${git_url}.wiki" "${git_dir}.wiki" 'false' || return 1
    fi

    return 0
}

readonly -f _main

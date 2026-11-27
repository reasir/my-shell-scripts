#!/usr/bin/env bash

# Terminate this script if executed instead of sourcing.
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    printf 'CRITICAL ERROR: This script must be sourced from a file, not executed directly.\n' >&2
    exit 1
fi

# Keep format strings as plain data. In particular, do not use $'...' here:
# the backslashes in yt-dlp metadata regular expressions must survive unchanged.
__vd-format-selector() {
    local height="$1"
    local audio_bitrate="$2"

    if [[ "${height}" == 'highest' ]]; then
        printf '%s' 'bestvideo+bestaudio/best'
        return 0
    fi

    if ((height >= 1080)); then
        printf '%s' \
            "(bestvideo[height<=${height}]+bestaudio[abr<=${audio_bitrate}]) / " \
            "(bestvideo[height<=${height}]+bestaudio) / " \
            "(bestvideo[height<=${height}][acodec=none]+bestaudio[abr<=${audio_bitrate}]) / " \
            "(bestvideo[height<=${height}][acodec=none]+bestaudio) / " \
            "best[height<=${height}]"
        return 0
    fi

    printf '%s' \
        "(bestvideo[height<=${height}][fps<35]+bestaudio[abr<=${audio_bitrate}]) / " \
        "(bestvideo[height<=${height}]+bestaudio) / " \
        "(bestvideo[height<=${height}][fps<35][acodec=none]+bestaudio[abr<=${audio_bitrate}]) / " \
        "(bestvideo[height<=${height}][acodec=none]+bestaudio) / " \
        "best[height<=${height}][fps<35] / " \
        "(bestvideo[height<=${height}][acodec=none]+bestaudio[abr<=${audio_bitrate}]) / " \
        "best[height<=${height}]"
}

__vd-quality-label() {
    local group="$1"
    local height="${group#*:}"

    if [[ "${group}" == audio:* ]]; then
        printf '%s' 'audio'
        return 0
    fi

    case "${height}" in
    1440)
        printf '%s' '2k'
        ;;
    2160)
        printf '%s' '4k'
        ;;
    highest)
        printf '%s' 'highest'
        ;;
    *)
        printf '%sp' "${height}"
        ;;
    esac
}

# Add one download job. Each job has its own mode and height so presets can be
# mixed in a single invocation: --720p URL1 --1080p URL2.
__vd-add-job() {
    local url="$1"
    local single_url
    local -a urls=()

    if [[ -z "${url}" ]]; then
        _echo-critical 'URL must not be empty.'
        return 1
    fi

    # URL lists can be pasted as one quoted argument. Normalize every kind of
    # whitespace before splitting so spaces, tabs, and newlines behave alike.
    if [[ "${url}" =~ [[:space:]] ]]; then
        read -r -a urls <<<"${url//[[:space:]]/ }"
    else
        urls=("${url}")
    fi

    for single_url in "${urls[@]}"; do
        __VD_JOB_MODES+=("${__VD_CURRENT_MODE}")
        __VD_JOB_HEIGHTS+=("${__VD_CURRENT_HEIGHT}")
        __VD_JOB_URLS+=("${single_url}")
    done
}

__vd-append-common-options() {
    local -n options_ref="$1"

    if [[ "${__VD_PLAYLIST}" == 'true' ]]; then
        options_ref+=(
            --yes-playlist
            --sub-langs 'all,-live_chat'
            --write-info-json
            --no-write-comments
            --write-description
            --write-playlist-metafiles
        )
    else
        options_ref+=(
            --no-playlist
            --sub-langs 'en,ru,ua'
            --no-write-info-json
        )
    fi

    if [[ "${__VD_USE_COOKIES}" == 'true' ]]; then
        options_ref+=(--cookies "${__VD_COOKIES_FILE}")
    fi

    options_ref+=(
        --js-runtimes node
        --no-write-subs
        --no-write-auto-subs
        --convert-subs srt
        --embed-subs
        --embed-chapters
        --embed-thumbnail
        --convert-thumbnails jpg
        --no-write-thumbnail
        --embed-info-json
        --embed-metadata
        --xattrs
        --mtime
        --replace-in-metadata 'title' '/+' ', '
        --replace-in-metadata 'title' '\s+' ' '
        --replace-in-metadata 'title' '\s+,' ','
        --replace-in-metadata 'title' '\+' '＋'
        --replace-in-metadata 'title' '%+,' '％'
        --replace-in-metadata 'title' '#,' '＃'
        --console-title
        --progress
        --windows-filenames
        --trim-filenames 200
        --no-overwrites
        --remote-components ejs:github
        --sponsorblock-mark all
        --use-postprocessor DeArrow:when=pre_process
        --use-postprocessor ReturnYoutubeDislike:when=pre_process
        --http-chunk-size 5M
        --retries infinite
        --file-access-retries infinite
        --fragment-retries infinite
    )
}

__vd-list-formats() {
    local -a common_options=()
    local -a urls=("$@")

    __vd-append-common-options common_options

    # Deliberately bypass output and format-selection options: this operation
    # must behave exactly like yt-dlp --list-formats for every supplied URL.
    if ! yt-dlp "${common_options[@]}" --list-formats -- "${urls[@]}"; then
        _echo-warning 'Failed to list formats.'
        return 1
    fi
}

__vd-download-job() {
    local mode="$1"
    local height="$2"
    local url="$3"
    local -a common_options=()
    local -a command_options=()
    local output_template

    __vd-append-common-options common_options

    if [[ "${__VD_PLAYLIST}" == 'true' ]]; then
        output_template='%(playlist_uploader)s/%(playlist_title)s/%(playlist_index)s. %(title)s.%(ext)s'
    elif [[ "${__VD_CREATE_AUTHOR_DIRECTORY}" == 'true' ]]; then
        output_template='%(uploader)s/%(title).200B.%(ext)s'
    else
        output_template='%(title).200B.%(ext)s'
    fi

    if [[ "${__VD_OUTPUT_DIRECTORY%/}" == '.' ]]; then
        output_template="${PWD}/${output_template}"
    elif [[ -n "${__VD_OUTPUT_DIRECTORY}" ]]; then
        output_template="${__VD_OUTPUT_DIRECTORY%/}/${output_template}"
    fi

    if [[ "${mode}" == 'audio' ]]; then
        command_options+=(
            --format 'bestaudio/best'
            --extract-audio
            --audio-format best
            --output "${output_template}"
        )
    else
        command_options+=(
            --format "$(__vd-format-selector "${height}" "${__VD_AUDIO_BITRATE}")"
            --format-sort 'vcodec:av1,vcodec:av01,vcodec:vp9,vcodec:av09'
            --merge-output-format mkv
            --output "${output_template}"
        )
    fi

    yt-dlp "${common_options[@]}" "${command_options[@]}" -- "${url}"
}

_main() {
    local index
    local -a urls=("$@")

    if [[ "${__VD_ACTION}" == 'formats' ]]; then
        __vd-list-formats "${urls[@]}" || return 1
        return 0
    fi

    if ! mkdir -p -- "${__VD_OUTPUT_DIRECTORY}"; then
        _echo-error "Failed to create output directory: ${__VD_OUTPUT_DIRECTORY}"
        return 1
    fi

    local group
    local quality
    local total_videos="${#__VD_JOB_URLS[@]}"
    local -a groups=()
    local -A group_counts=()
    local -A group_positions=()

    for ((index = 0; index < total_videos; index++)); do
        group="${__VD_JOB_MODES[index]}:${__VD_JOB_HEIGHTS[index]}"
        if [[ -z "${group_counts[${group}]+set}" ]]; then
            groups+=("${group}")
            group_counts["${group}"]=0
        fi
        group_counts["${group}"]=$((group_counts[${group}] + 1))
    done

    for group in "${groups[@]}"; do
        quality="$(__vd-quality-label "${group}")"
        _echo-info "To download in \"${quality}\" quality group: ${group_counts[${group}]}."
    done
    _echo-info "To download total: ${total_videos}."

    # A separate yt-dlp process per URL permits different presets in one command.
    # Stop on the first failed download unless --continue-on-error is active.
    local url
    local -a failed_urls=()
    local -a not_downloaded_urls=()

    for ((index = 0; index < total_videos; index++)); do
        group="${__VD_JOB_MODES[index]}:${__VD_JOB_HEIGHTS[index]}"
        group_positions["${group}"]=$((${group_positions[${group}]:-0} + 1))
        quality="$(__vd-quality-label "${group}")"

        printf '\n'
        if ((${#groups[@]} == 1)); then
            _echo-info "Downloading $((index + 1))/${total_videos} (in \"${quality}\" group)"
        elif ((group_counts[${group}] > 1)); then
            _echo-info "Downloading $((index + 1))/${total_videos} (${group_positions[${group}]}/${group_counts[${group}]} in \"${quality}\" group)"
        else
            _echo-info "Downloading $((index + 1))/${total_videos}"
        fi
        if ! __vd-download-job \
            "${__VD_JOB_MODES[index]}" \
            "${__VD_JOB_HEIGHTS[index]}" \
            "${__VD_JOB_URLS[index]}"; then
            _echo-warning "Download failed: ${__VD_JOB_URLS[index]}"
            failed_urls+=("${__VD_JOB_URLS[index]}")
            if [[ "${__VD_CONTINUE_ON_ERROR}" != 'true' ]]; then
                not_downloaded_urls=("${__VD_JOB_URLS[@]:index+1}")
                break
            fi
        fi
    done

    if ((${#failed_urls[@]} > 0)); then
        printf '\n'
        _echo-error 'One or more downloads failed.'
        _echo-error 'Failed to download:'
        for url in "${failed_urls[@]}"; do
            printf '  %s\n' "${url}" >&2
        done
        if ((${#not_downloaded_urls[@]} > 0)); then
            _echo-warning 'Not downloaded:'
            for url in "${not_downloaded_urls[@]}"; do
                printf '  %s\n' "${url}" >&2
            done
        fi
        return 1
    fi
}

#!/usr/bin/env bash

# Terminate this script if executed instead of sourcing
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
	printf 'CRITICAL ERROR: This script must be sourced from a file, not executed directly.\n' >&2
	exit 1
fi

# -------------------------------------
# Constants

# Largest side of the embedded cover image, in pixels.
__COVER_MAX_SIZE=800
readonly __COVER_MAX_SIZE

# Base names (without extension) searched for an album cover, in priority order.
# Matched case-insensitively against '<name>.*' in the audio file's directory.
__COVER_BASENAMES=(
	'folder'
	'cover'
	'albumart'
	'image'
)
readonly __COVER_BASENAMES

# Extensions accepted for a cover image found on disk.
# ImageMagick also decodes documents (SVG, PDF, PS, ...), which are never album
# covers, so candidates are restricted to raster image formats.
__COVER_EXTENSIONS=(
	'jpg'
	'jpeg'
	'jpe'
	'png'
	'webp'
	'gif'
	'bmp'
	'tif'
	'tiff'
	'avif'
	'heic'
	'heif'
	'jxl'
)
readonly __COVER_EXTENSIONS

# -------------------------------------
# Input helpers

# Verify that the given file holds at least one audio stream.
#
# Usage: __assert-audio-file FILE
__assert-audio-file() {
	local audio_file
	local probe_output

	if [[ $# -ne 1 ]]; then
		_echo-critical "'__assert-audio-file' expects exactly one file argument."
		return 1
	fi

	audio_file="$1"

	if [[ -z "${audio_file}" ]]; then
		_echo-critical "Audio file path must not be empty."
		return 1
	fi

	if [[ ! -f "${audio_file}" ]]; then
		_echo-critical "Audio file does not exist or is not a regular file: ${audio_file}"
		return 1
	fi

	if [[ ! -r "${audio_file}" ]]; then
		_echo-critical "Audio file is not readable: ${audio_file}"
		return 1
	fi

	probe_output="$(
		ffprobe \
			-v error \
			-select_streams a \
			-show_entries stream=index \
			-of csv=p=0 \
			-- "${audio_file}"
	)" || {
		_echo-critical "Failed to probe audio streams of: ${audio_file}"
		return 1
	}

	if [[ -z "${probe_output//[[:space:]]/}" ]]; then
		_echo-critical "File contains no audio stream: ${audio_file}"
		return 1
	fi
}

# Prepare the output directory: create it when missing, then verify it is usable.
#
# Usage: __prepare-output-directory DIRECTORY
__prepare-output-directory() {
	local output_directory

	if [[ $# -ne 1 ]]; then
		_echo-critical "'__prepare-output-directory' expects exactly one directory argument."
		return 1
	fi

	output_directory="$1"

	if [[ -z "${output_directory}" ]]; then
		_echo-critical "Output directory path must not be empty."
		return 1
	fi

	if [[ -e "${output_directory}" && ! -d "${output_directory}" ]]; then
		_echo-critical "Output path exists but is not a directory: ${output_directory}"
		return 1
	fi

	if [[ ! -d "${output_directory}" ]]; then
		if ! _ask-yes-no "Output directory '${output_directory}' does not exist. Create it?"; then
			_echo-warning 'Aborted: output directory is missing.'
			return 1
		fi

		if ! mkdir -p -- "${output_directory}"; then
			_echo-critical "Failed to create output directory: ${output_directory}"
			return 1
		fi
	fi

	if [[ ! -w "${output_directory}" ]]; then
		_echo-critical "Output directory is not writable: ${output_directory}"
		return 1
	fi
}

# -------------------------------------
# Cover art helpers

# Print the target extension for a preset, without the leading dot.
#
# Usage: __get-preset-extension PRESET SOURCE_FILE
__get-preset-extension() {
	local preset
	local source_file

	if [[ $# -ne 2 ]]; then
		_echo-critical "'__get-preset-extension' expects preset and source file arguments."
		return 1
	fi

	preset="$1"
	source_file="$2"

	case "${preset}" in
	OPUS)
		printf 'opus'
		;;
	VORBIS)
		printf 'ogg'
		;;
	MP3)
		printf 'mp3'
		;;
	KEEP)
		_media-get-extension "${source_file}"
		;;
	*)
		_echo-critical "Unknown preset: ${preset}"
		return 1
		;;
	esac
}

# Extract the embedded cover image of SOURCE_FILE into the workspace and print
# its path. Prints nothing and returns 1 when the source carries no cover art.
#
# Usage: __extract-embedded-cover SOURCE_FILE
__extract-embedded-cover() {
	local source_file
	local extracted_cover
	local probe_status

	if [[ $# -ne 1 ]]; then
		_echo-critical "'__extract-embedded-cover' expects exactly one file argument."
		return 1
	fi

	source_file="$1"

	probe_status=0
	_media-has-embedded-album-art "${source_file}" || probe_status=$?

	case "${probe_status}" in
	0) ;;
	1)
		return 1
		;;
	*)
		return 1
		;;
	esac

	extracted_cover="${_WORKSPACE_DIR}/extracted-cover"

	if ! ffmpeg \
		-nostdin \
		-v error \
		-y \
		-i "${source_file}" \
		-an \
		-map 0:v:0 \
		-c:v copy \
		-f image2 \
		-- "${extracted_cover}"; then
		_echo-warning "Failed to extract the embedded cover art from: ${source_file}"
		return 1
	fi

	if [[ ! -s "${extracted_cover}" ]]; then
		_echo-warning "Extracted an empty cover image from: ${source_file}"
		return 1
	fi

	printf '%s' "${extracted_cover}"
}

# Report whether CANDIDATE is a readable, non-empty raster image file.
# The extension must be allowlisted *and* the contents must be decodable,
# so neither a misleading name nor a stray document is accepted.
#
# Usage: __is-image-file CANDIDATE
__is-image-file() {
	local candidate
	local extension
	local allowed_extension
	local is_allowed

	if [[ $# -ne 1 ]]; then
		_echo-critical "'__is-image-file' expects exactly one file argument."
		return 1
	fi

	candidate="$1"

	if [[ -z "${candidate}" || ! -f "${candidate}" || ! -r "${candidate}" || ! -s "${candidate}" ]]; then
		return 1
	fi

	extension="$(_media-get-extension "${candidate}")" || return 1

	if [[ -z "${extension}" ]]; then
		return 1
	fi

	is_allowed='false'
	for allowed_extension in "${__COVER_EXTENSIONS[@]}"; do
		if [[ "${extension}" == "${allowed_extension}" ]]; then
			is_allowed='true'
			break
		fi
	done

	if [[ "${is_allowed}" != 'true' ]]; then
		return 1
	fi

	# `magick identify` fails when no decoder matches the file's contents,
	# which rejects files that merely carry an image extension.
	magick identify -ping -format '%m' "${candidate}[0]" >/dev/null 2>&1
}

# Search SEARCH_DIRECTORY for an album cover and print its path.
# Well-known base names are preferred, in `__COVER_BASENAMES` order; otherwise
# the alphabetically first image file in the directory is used.
# Prints nothing and returns 1 when the directory holds no image file.
#
# Usage: __find-cover-in-directory SEARCH_DIRECTORY
__find-cover-in-directory() {
	local search_directory
	local cover_basename
	local candidate
	local saved_shopt
	local -a candidates

	if [[ $# -ne 1 ]]; then
		_echo-critical "'__find-cover-in-directory' expects exactly one directory argument."
		return 1
	fi

	search_directory="$1"

	if [[ -z "${search_directory}" ]]; then
		_echo-critical "'__find-cover-in-directory' requires a non-empty directory path."
		return 1
	fi

	if [[ ! -d "${search_directory}" || ! -r "${search_directory}" ]]; then
		return 1
	fi

	# `nullglob` makes non-matching patterns expand to nothing instead of
	# staying literal; `nocaseglob` matches 'Folder.jpg' as well as 'folder.JPG'.
	# `dotglob` stays off on purpose: hidden files are not album covers.
	# `shopt -p` exits non-zero when an option is unset, so guard it against `errexit`.
	saved_shopt="$(shopt -p nullglob nocaseglob dotglob || true)"
	shopt -s nullglob nocaseglob
	shopt -u dotglob

	for cover_basename in "${__COVER_BASENAMES[@]}"; do
		candidates=("${search_directory%/}/${cover_basename}".*)

		for candidate in "${candidates[@]}"; do
			if __is-image-file "${candidate}"; then
				eval "${saved_shopt}"
				printf '%s' "${candidate}"
				return 0
			fi
		done
	done

	# No well-known name matched — fall back to any image in the directory.
	candidates=("${search_directory%/}"/*)

	eval "${saved_shopt}"

	for candidate in "${candidates[@]}"; do
		if __is-image-file "${candidate}"; then
			printf '%s' "${candidate}"
			return 0
		fi
	done

	return 1
}

# Resolve the cover image to embed and print the path of the prepared JPEG.
# The picture embedded in SOURCE_FILE wins; when there is none, an album cover
# is looked up next to SOURCE_FILE.
# Prints nothing and returns 1 when no cover art is available.
#
# Usage: __prepare-cover SOURCE_FILE
__prepare-cover() {
	local source_file
	local source_directory
	local raw_cover
	local prepared_cover

	if [[ $# -ne 1 ]]; then
		_echo-critical "'__prepare-cover' expects exactly one source file argument."
		return 1
	fi

	source_file="$1"

	if ! raw_cover="$(__extract-embedded-cover "${source_file}")"; then
		source_directory="$(dirname -- "${source_file}")"

		if ! raw_cover="$(__find-cover-in-directory "${source_directory}")"; then
			return 1
		fi

		# This function's stdout is captured by the caller,
		# so status messages must go to stderr.
		_echo-info "Using the album cover found next to the source file: ${raw_cover}" >&2
	fi

	prepared_cover="${_WORKSPACE_DIR}/cover.jpg"

	if ! _media-resize-album-art "${raw_cover}" "${prepared_cover}" "${__COVER_MAX_SIZE}"; then
		_echo-warning "Failed to prepare the cover image: ${raw_cover}"
		return 1
	fi

	printf '%s' "${prepared_cover}"
}

# -------------------------------------
# Encoding helpers

# Decode SOURCE_FILE into a lossless FLAC file inside the workspace and print
# its path. `opusenc` accepts Wave, AIFF, FLAC, Ogg/FLAC, and raw PCM only,
# so an intermediate FLAC is required for every other input format.
#
# Usage: __decode-to-flac SOURCE_FILE
__decode-to-flac() {
	local source_file
	local intermediate_file

	if [[ $# -ne 1 ]]; then
		_echo-critical "'__decode-to-flac' expects exactly one file argument."
		return 1
	fi

	source_file="$1"
	intermediate_file="${_WORKSPACE_DIR}/intermediate.flac"

	if ! ffmpeg \
		-nostdin \
		-v error \
		-y \
		-i "${source_file}" \
		-map 0:a:0 \
		-c:a flac \
		-map_metadata 0 \
		-- "${intermediate_file}"; then
		_echo-critical "Failed to decode '${source_file}' into an intermediate FLAC file."
		return 1
	fi

	printf '%s' "${intermediate_file}"
}

# Encode SOURCE_FILE into OUTPUT_FILE according to PRESET.
# Audio streams and tags are converted; cover art is embedded separately.
#
# Usage: __encode-audio PRESET SOURCE_FILE OUTPUT_FILE
__encode-audio() {
	local preset
	local source_file
	local output_file
	local intermediate_file
	local -a ffmpeg_args

	if [[ $# -ne 3 ]]; then
		_echo-critical "'__encode-audio' expects preset, source file, and output file arguments."
		return 1
	fi

	preset="$1"
	source_file="$2"
	output_file="$3"

	case "${preset}" in
	OPUS)
		intermediate_file="$(__decode-to-flac "${source_file}")" || return 1

		if ! opusenc --bitrate 128 --vbr "${intermediate_file}" "${output_file}"; then
			_echo-critical "Failed to encode '${source_file}' with 'opusenc'."
			return 1
		fi

		rm -f -- "${intermediate_file}"
		return 0
		;;
	VORBIS)
		ffmpeg_args=(-c:a libvorbis -q:a 5)
		;;
	MP3)
		ffmpeg_args=(-c:a libmp3lame -q:a 2 -id3v2_version 3)
		;;
	KEEP)
		# Preserve the original format bit-for-bit; never touch the source.
		if ! cp -- "${source_file}" "${output_file}"; then
			_echo-critical "Failed to copy '${source_file}' to '${output_file}'."
			return 1
		fi

		if ! chmod u+w -- "${output_file}"; then
			_echo-critical "Failed to make '${output_file}' writable."
			return 1
		fi

		return 0
		;;
	*)
		_echo-critical "Unknown preset: ${preset}"
		return 1
		;;
	esac

	if ! ffmpeg \
		-nostdin \
		-v error \
		-y \
		-i "${source_file}" \
		-map 0:a:0 \
		"${ffmpeg_args[@]}" \
		-map_metadata 0 \
		-- "${output_file}"; then
		_echo-critical "Failed to encode '${source_file}' into '${output_file}'."
		return 1
	fi
}

# -------------------------------------
# Main

_main() {
	# shellcheck disable=SC2031
	local -r source_file="${__PARAMETER_AUDIO_FILE}"
	# shellcheck disable=SC2031
	local -r output_directory="${__PARAMETER_DIRECTORY}"
	# shellcheck disable=SC2031
	local -r preset="${__PARAMETER_PRESET}"

	local source_basename
	local output_basename
	local output_extension
	local output_file
	local staged_file
	local prepared_cover

	__assert-audio-file "${source_file}" || return 1
	__prepare-output-directory "${output_directory}" || return 1

	source_basename="${source_file##*/}"
	output_extension="$(__get-preset-extension "${preset}" "${source_file}")" || return 1

	if [[ -z "${output_extension}" ]]; then
		_echo-critical "Cannot keep the original format: source file has no extension: ${source_basename}"
		return 1
	fi

	if [[ "${source_basename}" == *.* ]]; then
		output_basename="${source_basename%.*}.${output_extension}"
	else
		output_basename="${source_basename}.${output_extension}"
	fi

	output_file="${output_directory%/}/${output_basename}"

	if [[ "${source_file}" -ef "${output_file}" ]]; then
		_echo-critical "Output file would overwrite the source file: ${output_file}"
		return 1
	fi

	if [[ -e "${output_file}" ]]; then
		if ! _ask-yes-no "File '${output_file}' already exists. Overwrite it?"; then
			_echo-warning 'Aborted: output file already exists.'
			return 1
		fi
	fi

	_workspace-create-directory || return 1
	trap '_workspace-remove-directory' EXIT

	staged_file="${_WORKSPACE_DIR}/${output_basename}"

	_echo-info "Converting '${source_basename}' (preset: ${preset})..."
	__encode-audio "${preset}" "${source_file}" "${staged_file}" || return 1

	if ! prepared_cover="$(__prepare-cover "${source_file}")"; then
		_echo-warning 'No cover art available; the shared file will have no cover image.'
	else
		_media-embed-album-art "${staged_file}" "${prepared_cover}" || return 1
	fi

	if ! mv -f -- "${staged_file}" "${output_file}"; then
		_echo-critical "Failed to move the prepared file to: ${output_file}"
		return 1
	fi

	# Shared files are meant to be readable by others.
	if ! chmod 644 -- "${output_file}"; then
		_echo-warning "Failed to adjust permissions of: ${output_file}"
	fi

	_workspace-remove-directory

	_echo-success "Prepared file to share: ${output_file}"
}

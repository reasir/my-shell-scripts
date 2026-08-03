#!/usr/bin/env bash

# Terminate this script if executed instead of sourcing
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
	printf 'CRITICAL ERROR: This script must be sourced from a file, not executed directly.\n' >&2
	exit 1
fi

# Source the loader
source "${_MODULES_DIR}/loader.bash" || {
	printf "CRITICAL ERROR: Failed to source loader module: %s/loader.bash\n" "${_MODULES_DIR}" >&2
	return 1
}

# Source required modules
_loader-import-modules \
	"${_MODULES_DIR}/init.bash" \
	|| return 1

_init-require-commands \
	"base64" \
	"cat" \
	"cp" \
	"dirname" \
	"ffmpeg" \
	"ffprobe" \
	"magick" \
	"mktemp" \
	"mv" \
	"rm" \
	"sed" \
	"stat" \
	"tail" \
	"tr" \
	|| return 1

# -------------------------------------
# Media helpers

# Convert an image to JPEG (quality 60).
# If the largest side is greater than MAX_SIZE px, downscale so the largest side is MAX_SIZE.
# If the image is already within MAX_SIZE on both sides:
#   - non-JPEG input is converted to JPEG (quality 60)
#   - JPEG input is copied to the output path as-is
#
# Usage: _media-resize-album-art INPUT_FILE OUTPUT_FILE [MAX_SIZE]
_media-resize-album-art() {
	local input_file
	local output_file
	local max_size
	local image_info
	local width
	local height
	local format
	local largest_side
	local output_dir
	local magick_status
	local resize_geometry

	if [[ $# -lt 2 || $# -gt 3 ]]; then
		_echo-critical "'_media-resize-album-art' expects input, output, and optional max size arguments."
		return 1
	fi

	input_file="$1"
	output_file="$2"
	max_size="${3:-800}"

	if [[ -z "${input_file}" || -z "${output_file}" || -z "${max_size}" ]]; then
		_echo-critical "'_media-resize-album-art' requires non-empty input, output, and size values."
		return 1
	fi

	if [[ ! "${max_size}" =~ ^[1-9][0-9]*$ ]]; then
		_echo-critical "'_media-resize-album-art' requires max size to be a positive integer: ${max_size}"
		return 1
	fi

	if [[ ! -f "${input_file}" ]]; then
		_echo-critical "Input file does not exist or is not a regular file: ${input_file}"
		return 1
	fi

	if [[ ! -r "${input_file}" ]]; then
		_echo-critical "Input file is not readable: ${input_file}"
		return 1
	fi

	# %m = format (e.g. JPEG, PNG), %w/%h = dimensions of the first frame/page
	image_info="$(magick identify -ping -format '%w %h %m' "${input_file}[0]")" || {
		_echo-critical "Failed to read image metadata: ${input_file}"
		return 1
	}

	# shellcheck disable=SC2034
	read -r width height format <<<"${image_info}" || {
		_echo-critical "Failed to parse image metadata: ${input_file}"
		return 1
	}

	if [[ ! "${width}" =~ ^[0-9]+$ || ! "${height}" =~ ^[0-9]+$ || -z "${format}" ]]; then
		_echo-critical "Unexpected image metadata for '${input_file}': ${image_info}"
		return 1
	fi

	if ((width > height)); then
		largest_side="${width}"
	else
		largest_side="${height}"
	fi

	output_dir="$(dirname -- "${output_file}")"
	if [[ ! -d "${output_dir}" ]]; then
		_echo-critical "Output directory does not exist: ${output_dir}"
		return 1
	fi

	# Already small enough and already JPEG — copy as-is.
	if ((largest_side <= max_size)) && [[ "${format}" == "JPEG" ]]; then
		if [[ "${input_file}" -ef "${output_file}" ]]; then
			_echo-info "Input and output are the same file; already JPEG and within ${max_size}px."
			return 0
		fi

		if ! cp -f -- "${input_file}" "${output_file}"; then
			_echo-critical "Failed to copy '${input_file}' to '${output_file}'."
			return 1
		fi

		return 0
	fi

	resize_geometry="${max_size}x${max_size}>"

	if ((largest_side > max_size)); then
		# Only shrink when larger; keep aspect ratio; largest side becomes max_size.
		magick_status=0
		magick \
			"${input_file}[0]" \
			-auto-orient \
			-resize "${resize_geometry}" \
			-quality 60 \
			-strip \
			"jpg:${output_file}" || magick_status=$?
	else
		# Within bounds but not JPEG — convert only.
		magick_status=0
		magick \
			"${input_file}[0]" \
			-auto-orient \
			-quality 60 \
			-strip \
			"jpg:${output_file}" || magick_status=$?
	fi

	if ((magick_status != 0)); then
		_echo-critical "ImageMagick failed while converting '${input_file}' (exit code ${magick_status})."
		return 1
	fi

	return 0
}

readonly -f _media-resize-album-art

# Report whether an audio file already carries an embedded cover image.
# Returns 0 when a picture stream is present, 1 when it is absent,
# and 2 when the file cannot be inspected.
#
# Usage: _media-has-embedded-album-art MUSIC_FILE
_media-has-embedded-album-art() {
	local music_file
	local probe_output

	if [[ $# -ne 1 ]]; then
		_echo-critical "'_media-has-embedded-album-art' expects exactly one music file argument."
		return 2
	fi

	music_file="$1"

	if [[ -z "${music_file}" ]]; then
		_echo-critical "'_media-has-embedded-album-art' requires a non-empty music file path."
		return 2
	fi

	if [[ ! -f "${music_file}" ]]; then
		_echo-critical "Music file does not exist or is not a regular file: ${music_file}"
		return 2
	fi

	if [[ ! -r "${music_file}" ]]; then
		_echo-critical "Music file is not readable: ${music_file}"
		return 2
	fi

	# Any video stream inside an audio container is an attached picture (cover art).
	probe_output="$(
		ffprobe \
			-v error \
			-select_streams v \
			-show_entries stream=index \
			-of csv=p=0 \
			-- "${music_file}"
	)" || {
		_echo-critical "Failed to probe streams of: ${music_file}"
		return 2
	}

	if [[ -n "${probe_output//[[:space:]]/}" ]]; then
		return 0
	fi

	return 1
}

readonly -f _media-has-embedded-album-art

# Print the lowercase extension of a path (without the leading dot).
# Prints an empty string when the path carries no extension.
#
# Usage: _media-get-extension FILE_PATH
_media-get-extension() {
	local file_path
	local basename

	if [[ $# -ne 1 ]]; then
		_echo-critical "'_media-get-extension' expects exactly one path argument."
		return 1
	fi

	file_path="$1"

	if [[ -z "${file_path}" ]]; then
		_echo-critical "'_media-get-extension' requires a non-empty path."
		return 1
	fi

	basename="${file_path##*/}"

	if [[ "${basename}" != *.* || "${basename}" == .* && "${basename#.}" != *.* ]]; then
		printf ''
		return 0
	fi

	printf '%s' "${basename##*.}" | tr '[:upper:]' '[:lower:]'
}

readonly -f _media-get-extension

# Report whether a container stores cover art as an Ogg `METADATA_BLOCK_PICTURE`
# comment instead of an `attached_pic` stream.
# Returns 0 for Ogg-family containers (opus, ogg, oga, spx), 1 otherwise.
#
# Usage: _media-uses-picture-comment EXTENSION
_media-uses-picture-comment() {
	local extension

	if [[ $# -ne 1 ]]; then
		_echo-critical "'_media-uses-picture-comment' expects exactly one extension argument."
		return 1
	fi

	extension="${1,,}"
	extension="${extension#.}"

	case "${extension}" in
	opus | ogg | oga | ogx | spx)
		return 0
		;;
	esac

	return 1
}

readonly -f _media-uses-picture-comment

# Print a base64-encoded FLAC `METADATA_BLOCK_PICTURE` structure for IMAGE_FILE.
# The picture type is 3 ("Cover (front)").
#
# Usage: _media-build-picture-comment IMAGE_FILE
_media-build-picture-comment() {
	local image_file
	local image_info
	local width
	local height
	local format
	local bit_depth
	local channels
	local channels_count
	local color_depth
	local mime_type
	local image_size

	if [[ $# -ne 1 ]]; then
		_echo-critical "'_media-build-picture-comment' expects exactly one image file argument."
		return 1
	fi

	image_file="$1"

	if [[ -z "${image_file}" ]]; then
		_echo-critical "'_media-build-picture-comment' requires a non-empty image file path."
		return 1
	fi

	if [[ ! -f "${image_file}" || ! -r "${image_file}" ]]; then
		_echo-critical "Image file does not exist or is not readable: ${image_file}"
		return 1
	fi

	# %z = channel depth in bits, %[channels] = channel layout (e.g. 'srgb 3.0').
	image_info="$(magick identify -ping -format '%w %h %m %z %[channels]' "${image_file}[0]")" || {
		_echo-critical "Failed to read image metadata: ${image_file}"
		return 1
	}

	read -r width height format bit_depth channels <<<"${image_info}" || {
		_echo-critical "Failed to parse image metadata: ${image_file}"
		return 1
	}

	if [[ ! "${width}" =~ ^[0-9]+$ || ! "${height}" =~ ^[0-9]+$ ]]; then
		_echo-critical "Unexpected image metadata for '${image_file}': ${image_info}"
		return 1
	fi

	# Total bits per pixel = channel depth * number of channels.
	# `%[channels]` looks like 'srgb 3.0' / 'gray 1.0' — keep the leading integer.
	channels_count="${channels//[^0-9.]/}"
	channels_count="${channels_count%%.*}"

	if [[ ! "${bit_depth}" =~ ^[0-9]+$ || ! "${channels_count}" =~ ^[0-9]+$ ]]; then
		# Per the FLAC picture spec, width, height, depth and colors may all be
		# zero when the values are unknown.
		width=0
		height=0
		color_depth=0
	else
		color_depth=$((bit_depth * channels_count))
	fi

	case "${format^^}" in
	JPEG | JPG)
		mime_type='image/jpeg'
		;;
	PNG)
		mime_type='image/png'
		;;
	*)
		_echo-critical "Unsupported cover image format for picture comment: ${format}"
		return 1
		;;
	esac

	image_size="$(stat -c '%s' -- "${image_file}")" || {
		_echo-critical "Failed to read image size: ${image_file}"
		return 1
	}

	# Big-endian 32-bit fields, per the FLAC PICTURE metadata block layout:
	# type, MIME length + MIME, description length + description (empty),
	# width, height, color depth, indexed colors, data length + data.
	__media-print-be32() {
		local -r value="$1"
		printf '\\x%02x\\x%02x\\x%02x\\x%02x' \
			$(((value >> 24) & 255)) \
			$(((value >> 16) & 255)) \
			$(((value >> 8) & 255)) \
			$((value & 255))
	}

	{
		# shellcheck disable=SC2059
		printf "$(__media-print-be32 3)"
		# shellcheck disable=SC2059
		printf "$(__media-print-be32 "${#mime_type}")"
		printf '%s' "${mime_type}"
		# shellcheck disable=SC2059
		printf "$(__media-print-be32 0)"
		# shellcheck disable=SC2059
		printf "$(__media-print-be32 "${width}")"
		# shellcheck disable=SC2059
		printf "$(__media-print-be32 "${height}")"
		# shellcheck disable=SC2059
		printf "$(__media-print-be32 "${color_depth}")"
		# Number of colors for indexed images; 0 for non-indexed formats.
		# shellcheck disable=SC2059
		printf "$(__media-print-be32 0)"
		# shellcheck disable=SC2059
		printf "$(__media-print-be32 "${image_size}")"
		cat -- "${image_file}"
	} | base64 -w0 || {
		unset -f __media-print-be32
		_echo-critical "Failed to encode picture comment for: ${image_file}"
		return 1
	}

	unset -f __media-print-be32

	return 0
}

readonly -f _media-build-picture-comment

# Write an FFmetadata file that carries METADATA_TARGET_FILE's tags plus a
# `METADATA_BLOCK_PICTURE` comment describing IMAGE_FILE.
#
# Usage: _media-write-picture-metadata SOURCE_FILE IMAGE_FILE OUTPUT_FILE
_media-write-picture-metadata() {
	local source_file
	local image_file
	local output_file
	local dumped_metadata
	local picture_comment

	if [[ $# -ne 3 ]]; then
		_echo-critical "'_media-write-picture-metadata' expects source, image, and output arguments."
		return 1
	fi

	source_file="$1"
	image_file="$2"
	output_file="$3"

	if [[ -z "${source_file}" || -z "${image_file}" || -z "${output_file}" ]]; then
		_echo-critical "'_media-write-picture-metadata' requires non-empty paths."
		return 1
	fi

	if [[ ! -f "${source_file}" || ! -r "${source_file}" ]]; then
		_echo-critical "Source file does not exist or is not readable: ${source_file}"
		return 1
	fi

	picture_comment="$(_media-build-picture-comment "${image_file}")" || return 1

	dumped_metadata="$(mktemp -- "${TMPDIR:-/tmp}/.my-media-ffmetadata.XXXXXXXXXX")" || {
		_echo-critical "Failed to create temporary metadata file."
		return 1
	}

	if ! ffmpeg -nostdin -v error -y -i "${source_file}" -f ffmetadata -- "${dumped_metadata}"; then
		rm -f -- "${dumped_metadata}"
		_echo-critical "Failed to read metadata of: ${source_file}"
		return 1
	fi

	# Keep the ';FFMETADATA1' header first, then inject the picture comment.
	# Escape FFmetadata's special characters inside the base64 payload.
	{
		printf ';FFMETADATA1\n'
		printf 'METADATA_BLOCK_PICTURE='
		printf '%s' "${picture_comment}" |
			sed -e 's/\\/\\\\/g' -e 's/=/\\=/g' -e 's/;/\\;/g' -e 's/#/\\#/g' -e 's/\n/\\\n/g'
		printf '\n'
		tail -n +2 -- "${dumped_metadata}"
	} >|"${output_file}" || {
		rm -f -- "${dumped_metadata}"
		_echo-critical "Failed to write metadata file: ${output_file}"
		return 1
	}

	rm -f -- "${dumped_metadata}"

	return 0
}

readonly -f _media-write-picture-metadata

# Embed IMAGE_FILE into MUSIC_FILE as cover art, but only when the music file
# has no embedded picture yet. Files that already contain cover art are left
# untouched. The music file is edited in place via an atomic replace.
#
# Ogg-family containers (opus, ogg, oga) cannot hold an `attached_pic` stream,
# so for them the cover is stored as a base64 `METADATA_BLOCK_PICTURE` comment.
#
# Usage: _media-embed-album-art MUSIC_FILE IMAGE_FILE
_media-embed-album-art() {
	local music_file
	local image_file
	local music_dir
	local music_extension
	local temp_file
	local metadata_file
	local probe_status
	local ffmpeg_status
	local -a ffmpeg_args

	if [[ $# -ne 2 ]]; then
		_echo-critical "'_media-embed-album-art' expects music file and image file arguments."
		return 1
	fi

	music_file="$1"
	image_file="$2"

	if [[ -z "${music_file}" || -z "${image_file}" ]]; then
		_echo-critical "'_media-embed-album-art' requires non-empty music and image file paths."
		return 1
	fi

	if [[ ! -f "${image_file}" ]]; then
		_echo-critical "Image file does not exist or is not a regular file: ${image_file}"
		return 1
	fi

	if [[ ! -r "${image_file}" ]]; then
		_echo-critical "Image file is not readable: ${image_file}"
		return 1
	fi

	probe_status=0
	_media-has-embedded-album-art "${music_file}" || probe_status=$?

	case "${probe_status}" in
	0)
		# Cover art already present — nothing to do.
		return 0
		;;
	1) ;;
	*)
		return 1
		;;
	esac

	if [[ ! -w "${music_file}" ]]; then
		_echo-critical "Music file is not writable: ${music_file}"
		return 1
	fi

	music_dir="$(dirname -- "${music_file}")"
	if [[ ! -w "${music_dir}" ]]; then
		_echo-critical "Music file directory is not writable: ${music_dir}"
		return 1
	fi

	# Keep the original extension so ffmpeg picks the matching muxer.
	music_extension="${music_file##*/}"
	if [[ "${music_extension}" == *.* ]]; then
		music_extension=".${music_extension##*.}"
	else
		music_extension=""
	fi

	temp_file="$(mktemp -- "${music_dir}/.my-embed-album-art.XXXXXXXXXX${music_extension}")" || {
		_echo-critical "Failed to create temporary file in: ${music_dir}"
		return 1
	}

	metadata_file=""

	if _media-uses-picture-comment "${music_extension}"; then
		# Ogg containers reject `attached_pic`; store the cover as a comment.
		metadata_file="$(mktemp -- "${music_dir}/.my-embed-album-art.XXXXXXXXXX.ffmeta")" || {
			rm -f -- "${temp_file}"
			_echo-critical "Failed to create temporary metadata file in: ${music_dir}"
			return 1
		}

		if ! _media-write-picture-metadata "${music_file}" "${image_file}" "${metadata_file}"; then
			rm -f -- "${temp_file}" "${metadata_file}"
			return 1
		fi

		ffmpeg_args=(
			-nostdin
			-v error
			-y
			-i "${music_file}"
			-i "${metadata_file}"
			-map 0:a
			-c:a copy
			-map_metadata 1
		)
	else
		ffmpeg_args=(
			-nostdin
			-v error
			-y
			-i "${music_file}"
			-i "${image_file}"
			-map 0:a
			-map 1:v:0
			-c copy
			-disposition:v:0 attached_pic
			-metadata:s:v:0 "title=Album cover"
			-metadata:s:v:0 "comment=Cover (front)"
			-map_metadata 0
		)

		case "${music_extension,,}" in
		.mp3)
			ffmpeg_args+=(-id3v2_version 3)
			;;
		esac
	fi

	ffmpeg_status=0
	ffmpeg "${ffmpeg_args[@]}" -- "${temp_file}" || ffmpeg_status=$?

	if [[ -n "${metadata_file}" ]]; then
		rm -f -- "${metadata_file}"
	fi

	if ((ffmpeg_status != 0)); then
		rm -f -- "${temp_file}"
		_echo-critical "ffmpeg failed while embedding cover art into '${music_file}' (exit code ${ffmpeg_status})."
		return 1
	fi

	if [[ ! -s "${temp_file}" ]]; then
		rm -f -- "${temp_file}"
		_echo-critical "ffmpeg produced an empty file while embedding cover art into: ${music_file}"
		return 1
	fi

	if ! mv -f -- "${temp_file}" "${music_file}"; then
		rm -f -- "${temp_file}"
		_echo-critical "Failed to replace '${music_file}' with the updated file."
		return 1
	fi

	_echo-success "Embedded cover art into: ${music_file}"

	return 0
}

readonly -f _media-embed-album-art

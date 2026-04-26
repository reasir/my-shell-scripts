#!/usr/bin/env bash

_SCRIPT_DESCRIPTION="
Preview ANSI text styles, 16-color combinations, and 256-color palettes.
Useful for checking terminal color support and validating the shared color variables.
"


_SCRIPT_FILE_DIR=$(dirname "$(realpath "${BASH_SOURCE[0]}")")
readonly _SCRIPT_FILE_DIR

source "${_SCRIPT_FILE_DIR}/../modules/loader.bash" || {
	printf 'CRITICAL ERROR: Failed to source loader module: %s/../modules/loader.bash\n' "${_SCRIPT_FILE_DIR}" >&2
	exit 1
}

_loader-import-modules "${_SCRIPT_FILE_DIR}/../modules/init.bash"
_require_commands "getopt"


# Script version.
_SCRIPT_VERSION='2026-03-06'
readonly _SCRIPT_VERSION="${_SCRIPT_VERSION}"

# Trim new lines on the sides of the descriptions
shopt -s extglob
_SCRIPT_DESCRIPTION="${_SCRIPT_DESCRIPTION##+($'\n')}"
_SCRIPT_DESCRIPTION="${_SCRIPT_DESCRIPTION%%+($'\n')}"
shopt -u extglob
readonly _SCRIPT_DESCRIPTION="${_SCRIPT_DESCRIPTION}"


# shellcheck disable=SC2317
_terminate_if_calling_script_is_sourced || { return 1 2>/dev/null || exit 1; }
# shellcheck disable=SC2317
_terminate_if_calling_script_is_privileged || { return 1 2>/dev/null || exit 1; }

print_usage() {
	cat <<EOF
Usage: ${_SCRIPT_INVOKED_BASENAME} [OPTIONS]

${_SCRIPT_DESCRIPTION}

Options:
  --no-color       Disable colored output
  -h, --help       Show this help message and exit
  -v, --version    Show version information and exit

Examples:
  ${_SCRIPT_INVOKED_BASENAME}
  ${_SCRIPT_INVOKED_BASENAME} --no-color
  ${_SCRIPT_INVOKED_BASENAME} --help

EOF
}

print_version() {
	local installation_dir="${_SCRIPT_INSTALLATION_DIR:-}"
	local bin_dir="${_SCRIPT_BIN_DIR:-}"

	printf '%s v.%s' "${_SCRIPT_INVOKED_BASENAME%%.*}" "${_SCRIPT_VERSION}"

	if [[ -n "${installation_dir}" && "${_SCRIPT_FILE_ABSOLUTE_PATH}" == "${installation_dir}"/* ]]; then
		printf ' (installed version'
	else
		printf ' (non-installed version'
	fi

	if [[ -n "${bin_dir}" && "${_SCRIPT_INVOKED_ABSOLUTE_PATH}" == "${bin_dir}"/* ]]; then
		printf ', in $PATH)\n'
	else
		printf ')\n'
	fi
}

print_styles_section() {
	printf '\nStyles:\n'
	printf '    Normal %sBold%s  %sDim%s  %sItalic%s  %sUnderline%s  %sBlink%s  %sReverse%s  %sStrike%s\n' \
		"${_C_BOLD}" "${_C_RESET}" \
		"${_C_DIM}" "${_C_RESET}" \
		"${_C_ITALIC}" "${_C_RESET}" \
		"${_C_UNDERLINE}" "${_C_RESET}" \
		"${_C_BLINK}" "${_C_RESET}" \
		"${_C_REVERSE}" "${_C_RESET}" \
		"${_C_STRIKETHROUGH}" "${_C_RESET}"
}

print_foreground_samples() {
	printf '\nForeground:\n'
	printf '    %s■ Black%s      %s■ Red%s        %s■ Green%s      %s■ Yellow%s\n' \
		"${_C_BLACK}" "${_C_RESET}" \
		"${_C_RED}" "${_C_RESET}" \
		"${_C_GREEN}" "${_C_RESET}" \
		"${_C_YELLOW}" "${_C_RESET}"
	printf '    %s■ Blue%s       %s■ Magenta%s    %s■ Cyan%s       %s■ White%s\n' \
		"${_C_BLUE}" "${_C_RESET}" \
		"${_C_MAGENTA}" "${_C_RESET}" \
		"${_C_CYAN}" "${_C_RESET}" \
		"${_C_WHITE}" "${_C_RESET}"
	printf '\n'
	printf '    %s■ BrBlack%s   %s■ BrRed%s      %s■ BrGreen%s    %s■ BrYellow%s\n' \
		"${_C_BRBLACK}" "${_C_RESET}" \
		"${_C_BRRED}" "${_C_RESET}" \
		"${_C_BRGREEN}" "${_C_RESET}" \
		"${_C_BRYELLOW}" "${_C_RESET}"
	printf '    %s■ BrBlue%s    %s■ BrMagenta%s  %s■ BrCyan%s     %s■ BrWhite%s\n' \
		"${_C_BRBLUE}" "${_C_RESET}" \
		"${_C_BRMAGENTA}" "${_C_RESET}" \
		"${_C_BRCYAN}" "${_C_RESET}" \
		"${_C_BRWHITE}" "${_C_RESET}"
}

print_color_matrix() {
	local -a backgrounds=(
		"${_C_BG_BLACK}"
		"${_C_BG_RED}"
		"${_C_BG_GREEN}"
		"${_C_BG_YELLOW}"
		"${_C_BG_BLUE}"
		"${_C_BG_MAGENTA}"
		"${_C_BG_CYAN}"
		"${_C_BG_WHITE}"
		"${_C_BG_BRBLACK}"
		"${_C_BG_BRRED}"
		"${_C_BG_BRGREEN}"
		"${_C_BG_BRYELLOW}"
		"${_C_BG_BRBLUE}"
		"${_C_BG_BRMAGENTA}"
		"${_C_BG_BRCYAN}"
		"${_C_BG_BRWHITE}"
	)
	local -a standard_foregrounds=(
		"Black:${_C_BLACK}"
		"Red:${_C_RED}"
		"Green:${_C_GREEN}"
		"Yellow:${_C_YELLOW}"
		"Blue:${_C_BLUE}"
		"Magenta:${_C_MAGENTA}"
		"Cyan:${_C_CYAN}"
		"White:${_C_WHITE}"
	)
	local -a bright_foregrounds=(
		"BrBlack:${_C_BRBLACK}"
		"BrRed:${_C_BRRED}"
		"BrGreen:${_C_BRGREEN}"
		"BrYellow:${_C_BRYELLOW}"
		"BrBlue:${_C_BRBLUE}"
		"BrMagenta:${_C_BRMAGENTA}"
		"BrCyan:${_C_BRCYAN}"
		"BrWhite:${_C_BRWHITE}"
	)
	local foreground_name
	local name
	local foreground_color
	local index

	printf '\n'
	printf '          %s Blk    Red    Grn    Yel    Blu    Mag    Cyn    Wht   BrBlk  BrRed  BrGrn  BrYel  BrBlu  BrMag  BrCyn  BrWht%s\n' \
		"${_C_DIM}" "${_C_RESET}"

	for foreground_name in "${standard_foregrounds[@]}"; do
		IFS=':' read -r name foreground_color <<<"${foreground_name}"
		printf '%-10s' "${name}"
		for index in {0..15}; do
			printf '%s%s Text %s ' "${foreground_color}" "${backgrounds[index]}" "${_C_RESET}"
		done
		printf '\n'
	done

	printf '\n'

	for foreground_name in "${bright_foregrounds[@]}"; do
		IFS=':' read -r name foreground_color <<<"${foreground_name}"
		printf '%-10s' "${name}"
		for index in {0..15}; do
			printf '%s%s Text %s ' "${foreground_color}" "${backgrounds[index]}" "${_C_RESET}"
		done
		printf '\n'
	done
}

print_256_palette() {
	local -r columns=36
	local color

	printf '\n256 colors (foreground):\n'
	for color in {16..255}; do
		if [[ -n "${NO_COLOR:-}" ]]; then
			printf '%3d ' "${color}"
		else
			printf '\e[38;5;%sm%3d\e[0m ' "${color}" "${color}"
		fi

		if (((color + 21) % columns == 0)); then
			printf '\n'
		fi
	done

	printf '\n256 colors (background):\n'
	for color in {16..255}; do
		if [[ -n "${NO_COLOR:-}" ]]; then
			printf '%3d ' "${color}"
		else
			printf '\e[48;5;%sm\e[38;5;15m%3d\e[0m ' "${color}" "${color}"
		fi

		if (((color + 21) % columns == 0)); then
			printf '\n'
		fi
	done

	printf '\n'
}

_script-parse-args() (
	local -r _script_short_parameters='hv'
	local -r _script_long_parameters='help,version,no-color'

	# ----------------------------------------
	# Boiler plate for every `_script-parse-args` function definition
	_set_execution_flags
	_set_locale
	_require_commands 'getopt'

	local parsed
	parsed=$(getopt --options "$_script_short_parameters" --longoptions "$_script_long_parameters" --name "${_SCRIPT_INVOKED_BASENAME}" -- "$@") ||
		exit 1

	# `set --` replaces script's received arguments with parsed ones
	eval set -- "$parsed"

	while true; do
		case "$1" in
		-h | --help)
			print_usage
			exit 0
			;;
		-v | --version)
			print_version
			exit 0
			;;
		--no-color)
			_disable_colors
			shift
			;;
		--)
			shift
			break
			;;
		*)
			_echo-critical 'Unexpected error parsing arguments'
			;;
		esac
	done

	main "$@"
)

main() {
	print_styles_section
	print_foreground_samples
	print_color_matrix
	print_256_palette
}

_script-parse-args "$@"

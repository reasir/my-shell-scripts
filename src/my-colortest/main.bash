#!/usr/bin/env bash

# Terminate this script if executed instead of sourcing
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
	printf 'CRITICAL ERROR: This script must be sourced from a file, not executed directly.\n' >&2
	exit 1
fi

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


_main() {
	print_styles_section
	print_foreground_samples
	print_color_matrix
	print_256_palette
}
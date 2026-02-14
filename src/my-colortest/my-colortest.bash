#!/usr/bin/env bash

# Source library scripts
SCRIPT_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )
source "${SCRIPT_DIR}/../lib/colors.bash"

echo
echo -e "Styles:"
echo -e "    Normal ${_C_BOLD}Bold${_C_RESET}  ${_C_DIM}Dim${_C_RESET}  ${_C_ITALIC}Italic${_C_RESET}  ${_C_UNDERLINE}Underline${_C_RESET}  ${_C_BLINK}Blink${_C_RESET}  ${_C_REVERSE}Reverse${_C_RESET}  ${_C_STRIKETHROUGH}Strike${_C_RESET}"

echo
echo -e "Foreground:"
printf "    ${_C_BLACK}■ Black${_C_RESET}      ${_C_RED}■ Red${_C_RESET}        ${_C_GREEN}■ Green${_C_RESET}      ${_C_YELLOW}■ Yellow${_C_RESET}\n"
printf "    ${_C_BLUE}■ Blue${_C_RESET}       ${_C_MAGENTA}■ Magenta${_C_RESET}    ${_C_CYAN}■ Cyan${_C_RESET}       ${_C_WHITE}■ White${_C_RESET}\n"
echo
printf "     ${_C_BRBLACK}■ BrBlack${_C_RESET}   ${_C_BRRED}■ BrRed${_C_RESET}      ${_C_BRGREEN}■ BrGreen${_C_RESET}    ${_C_BRYELLOW}■ BrYellow${_C_RESET}\n"
printf "     ${_C_BRBLUE}■ BrBlue${_C_RESET}    ${_C_BRMAGENTA}■ BrMagenta${_C_RESET}  ${_C_BRCYAN}■ BrCyan${_C_RESET}     ${_C_BRWHITE}■ BrWhite${_C_RESET}\n"

echo
echo -e "            ${_C_DIM} Blk    Red    Grn    Yel    Blu    Mag    Cyn    Wht   BrBlk  BrRed  BrGrn  BrYel  BrBlu  BrMag  BrCyn  BrWht${_C_RESET}"

bgs=(\
    "${_C_BG_BLACK}" \
    "${_C_BG_RED}" \
    "${_C_BG_GREEN}" \
    "${_C_BG_YELLOW}" \
    "${_C_BG_BLUE}" \
    "${_C_BG_MAGENTA}" \
    "${_C_BG_CYAN}" \
    "${_C_BG_WHITE}" \
    "${_C_BG_BRBLACK}" \
    "${_C_BG_BRRED}" \
    "${_C_BG_BRGREEN}" \
    "${_C_BG_BRYELLOW}" \
    "${_C_BG_BRBLUE}" \
    "${_C_BG_BRMAGENTA}" \
    "${_C_BG_BRCYAN}" \
    "${_C_BG_BRWHITE}")


for fg_name in \
        "Black:${_C_BLACK}" \
        "Red:${_C_RED}" \
        "Green:${_C_GREEN}" \
        "Yellow:${_C_YELLOW}" \
        "Blue:${_C_BLUE}" \
        "Magenta:${_C_MAGENTA}" \
        "Cyan:${_C_CYAN}" \
        "White:${_C_WHITE}"; \
        do
    IFS=':' read -r name fg <<< "$fg_name"
    printf "%-10s" "$name"
    for i in {0..15}; do
        echo -en "${fg}${bgs[$i]} "Text" ${_C_RESET} "
    done
    echo
done

echo

for fg_name in \
        "BrBlack:${_C_BRBLACK}" \
        "BrRed:${_C_BRRED}" \
        "BrGreen:${_C_BRGREEN}" \
        "BrYellow:${_C_BRYELLOW}" \
        "BrBlue:${_C_BRBLUE}" \
        "BrMagenta:${_C_BRMAGENTA}" \
        "BrCyan:${_C_BRCYAN}" \
        "BrWhite:${_C_BRWHITE}";
        do
    IFS=':' read -r name fg <<< "$fg_name"
    printf "%-10s" "$name"
    for i in {0..15}; do
        echo -en "${fg}${bgs[$i]} "Text" ${_C_RESET} "
    done
    echo
done

# Print 256 color palettes (aligned 16x16 grid)
cols=36

echo
for COLOR in {16..255}; do
	printf "\e[38;5;%sm%3d\e[0m " "$COLOR" "$COLOR"
	if (( (COLOR + 21) % cols == 0 )); then printf "\n"; fi
done

echo
echo "256 colors (background):"
for COLOR in {16..255}; do
	# Print color number using 48;5 (background) with bright white text for contrast.
	printf "\e[48;5;%sm\e[38;5;15m%3d\e[0m " "$COLOR" "$COLOR"
	if (( (COLOR + 21) % cols == 0 )); then printf "\n"; fi
done

echo
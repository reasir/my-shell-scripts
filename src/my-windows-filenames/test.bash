#!/usr/bin/env bash

set -Eeuo pipefail

TEST_SCRIPT_DIR="$(dirname "$(realpath "${BASH_SOURCE[0]}")")"
readonly TEST_SCRIPT_DIR
readonly APP="${TEST_SCRIPT_DIR}/my-windows-filenames.bash"
TEST_DIR="$(mktemp -d /tmp/my-windows-filenames-tests.XXXXXXXXXX)"
readonly TEST_DIR
trap 'rm -rf -- "${TEST_DIR}"' EXIT

fail() {
    printf 'FAIL: %s\n' "$*" >&2
    exit 1
}

mkdir -p -- "${TEST_DIR}/default" "${TEST_DIR}/preview" "${TEST_DIR}/fix" \
    "${TEST_DIR}/collision" "${TEST_DIR}/nonrecursive/nested" \
    "${TEST_DIR}/recursive/sub:dir"
touch -- "${TEST_DIR}/default/current:name.txt"
touch -- "${TEST_DIR}/preview/bad:name?.txt" "${TEST_DIR}/preview/CON.txt" \
    "${TEST_DIR}/preview/A & B:name?.txt"
touch -- "${TEST_DIR}/fix/bad:name?.txt" "${TEST_DIR}/fix/trailing. " \
    "${TEST_DIR}/fix/CON" "${TEST_DIR}/fix/CON.txt" "${TEST_DIR}/fix/.hidden*" \
    "${TEST_DIR}/fix/line"$'\n'"break.txt" \
    "${TEST_DIR}/fix/Aux. Boiler NRS 1-50.pdf"
touch -- "${TEST_DIR}/collision/bad:name.txt" "${TEST_DIR}/collision/bad_name.txt"
touch -- "${TEST_DIR}/nonrecursive/nested/child:name.txt"
touch -- "${TEST_DIR}/recursive/sub:dir/child:name.txt"

(cd "${TEST_DIR}/default" && "${APP}") >/dev/null
[[ -e "${TEST_DIR}/default/current:name.txt" ]] || fail 'Default-directory preview changed a filename'

preview_output="$("${APP}" "${TEST_DIR}/preview")"
[[ -e "${TEST_DIR}/preview/bad:name?.txt" ]] || fail 'Preview changed a filename'
[[ ! -e "${TEST_DIR}/preview/bad_name_.txt" ]] || fail 'Preview created a sanitized filename'
expected_output=$(printf 'Rename: "%s/preview/A & B:name?.txt"\n     -> "%s/preview/A & B_name_.txt"' \
    "${TEST_DIR}" "${TEST_DIR}")
[[ "${preview_output}" == *"${expected_output}"$'\n\n'* ]] || fail 'Preview did not use the aligned, separated output format'

"${APP}" --fix --yes "${TEST_DIR}/fix" >/dev/null
[[ -e "${TEST_DIR}/fix/bad_name_.txt" ]] || fail 'Invalid characters were not replaced'
[[ -e "${TEST_DIR}/fix/trailing" ]] || fail 'Trailing dot and space were not removed'
[[ -e "${TEST_DIR}/fix/_CON" ]] || fail 'Exact reserved device name was not prefixed'
[[ -e "${TEST_DIR}/fix/CON.txt" ]] || fail 'Reserved name with suffix was changed'
[[ -e "${TEST_DIR}/fix/.hidden_" ]] || fail 'Hidden filename was not fixed'
[[ -e "${TEST_DIR}/fix/line break.txt" ]] || fail 'Newline was not replaced with a space'
[[ -e "${TEST_DIR}/fix/Aux. Boiler NRS 1-50.pdf" ]] || fail 'AUX name with a suffix was changed'

"${APP}" --fix --yes "${TEST_DIR}/nonrecursive" >/dev/null
[[ -e "${TEST_DIR}/nonrecursive/nested/child:name.txt" ]] || fail 'Default mode traversed a subdirectory'

"${APP}" -r --recursive --fix --yes "${TEST_DIR}/recursive" >/dev/null
[[ -e "${TEST_DIR}/recursive/sub_dir/child_name.txt" ]] || fail 'Recursive mode did not fix nested entries'

if "${APP}" --fix --yes "${TEST_DIR}/collision" >/dev/null 2>&1; then
    fail 'A destination collision should produce a nonzero status'
fi
[[ -e "${TEST_DIR}/collision/bad:name.txt" ]] || fail 'Collision overwrote the source'
[[ -e "${TEST_DIR}/collision/bad_name.txt" ]] || fail 'Collision overwrote the destination'

if "${APP}" -y "${TEST_DIR}/preview" >/dev/null 2>&1; then
    fail '-y without --fix should be rejected'
fi

printf 'PASS: preview, fixes, recursion, hidden entries, reserved names, and collision handling\n'

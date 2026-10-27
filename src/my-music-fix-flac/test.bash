#!/usr/bin/env bash

# Disposable integration tests. Run from the repository root or any directory.
set -Eeuo pipefail

TEST_SCRIPT_DIR="$(dirname "$(realpath "${BASH_SOURCE[0]}")")"
readonly TEST_SCRIPT_DIR
readonly APP="${TEST_SCRIPT_DIR}/my-music-fix-flac.bash"
TEST_DIR="$(mktemp -d /tmp/my-music-fix-flac-tests.XXXXXXXXXX)"
readonly TEST_DIR
trap 'rm -rf -- "${TEST_DIR}"' EXIT

command -v python3 >/dev/null 2>&1 || {
    printf 'FAIL: python3 is required for interactive PTY tests.\n' >&2
    exit 1
}

fail() {
    printf 'FAIL: %s\n' "$*" >&2
    exit 1
}

assert_tag() {
    local file="$1"
    local expected="$2"
    local tags

    tags="$(metaflac --no-utf8-convert --export-tags-to=- "${file}")"
    grep -Fx -- "${expected}" <<<"${tags}" >/dev/null || fail "Missing '${expected}' in ${file}"
}

assert_no_tag() {
    local file="$1"
    local name="$2"
    local tags

    tags="$(metaflac --no-utf8-convert --export-tags-to=- "${file}")"
    if grep -Ei "^${name}=" <<<"${tags}" >/dev/null; then
        fail "Unexpected ${name} tag in ${file}"
    fi
}

make_flac() {
    local file="$1"
    local add_id3="${2:-false}"

    ffmpeg -nostdin -v error -y -f lavfi -i anullsrc=r=8000:cl=mono -t 0.05 "${file}"
    metaflac \
        --import-picture-from="${TEST_DIR}/cover.png" \
        --set-tag='TITLE=Keep me' \
        --set-tag='LYRICS=Keep these lyrics' \
        --set-tag='CUSTOM=Keep custom value' \
        --set-tag='DATE=2020-01-01' \
        --set-tag='DATE=1999-05-06' \
        --set-tag='DATE=2024-01-01T12:00:00' \
        --set-tag='LENGTH=12345' \
        --set-tag='REPLAYGAIN_TRACK_GAIN=-1.0 dB' \
        --set-tag='REPLAYGAIN_TRACK_PEAK=0.9' \
        --set-tag='REPLAYGAIN_ALBUM_GAIN=-2.0 dB' \
        --set-tag='REPLAYGAIN_ALBUM_PEAK=0.8' \
        --set-tag='REPLAYGAIN_REFERENCE_LOUDNESS=89 dB' \
        "${file}"

    if [[ "${add_id3}" == 'true' ]]; then
        id3v2 -t 'ID3 title' "${file}" >/dev/null
    fi
}

run_interactive() {
    local answers="$1"
    shift

    TEST_ANSWERS="${answers}" python3 - "$@" <<'PY'
import os
import select
import sys

pid, fd = os.forkpty()
if pid == 0:
    os.execvp(sys.argv[1], sys.argv[1:])

answers = os.environ['TEST_ANSWERS'].encode()
answer_index = 0
pending = b''
try:
    while True:
        ready, _, _ = select.select([fd], [], [], 10)
        if not ready:
            raise RuntimeError('Timed out waiting for interactive output')
        try:
            chunk = os.read(fd, 4096)
        except OSError:
            break
        if not chunk:
            break
        os.write(sys.stdout.fileno(), chunk)
        pending += chunk
        while b'[y/N/a]: ' in pending:
            if answer_index >= len(answers):
                raise RuntimeError('Application requested more answers than supplied')
            newline = answers.index(b'\n', answer_index) + 1
            os.write(fd, answers[answer_index:newline])
            answer_index = newline
            pending = pending.split(b'[y/N/a]: ', 1)[1]
finally:
    _, status = os.waitpid(pid, 0)
    os.close(fd)

if answer_index != len(answers):
    raise RuntimeError('Application requested fewer answers than supplied')
if os.waitstatus_to_exitcode(status) != 0:
    raise SystemExit(1)
PY
}

check_repaired_file() {
    local file="$1"
    local tag

    [[ -f "${file}" ]] || fail "Missing repaired file: ${file}"
    for tag in REPLAYGAIN_TRACK_GAIN REPLAYGAIN_TRACK_PEAK REPLAYGAIN_ALBUM_GAIN REPLAYGAIN_ALBUM_PEAK LENGTH; do
        assert_no_tag "${file}" "${tag}"
    done
    assert_tag "${file}" 'TITLE=Keep me'
    assert_tag "${file}" 'LYRICS=Keep these lyrics'
    assert_tag "${file}" 'CUSTOM=Keep custom value'
    assert_tag "${file}" 'REPLAYGAIN_REFERENCE_LOUDNESS=89 dB'
    assert_tag "${file}" 'DATE=2020'
    assert_tag "${file}" 'DATE=1999-05-06'
    assert_tag "${file}" 'DATE=2024-01-01T12:00:00'
    id3v2 --list "${file}" 2>&1 | grep -F ': No ID3 tag' >/dev/null || fail "ID3 remains in ${file}"
    flac --silent --test "${file}" || fail "Audio validation failed: ${file}"
}

mkdir -p "${TEST_DIR}/full" "${TEST_DIR}/scope/Sub" "${TEST_DIR}/collision"
ffmpeg -nostdin -v error -y -f lavfi -i color=c=red:s=16x16:d=0.1 -frames:v 1 -update 1 "${TEST_DIR}/cover.png"

# All operations, including valid ID3 data and artwork preservation.
make_flac "${TEST_DIR}/full/Test.FLAC" true
metaflac --export-picture-to="${TEST_DIR}/before.png" "${TEST_DIR}/full/Test.FLAC"
"${APP}" --yes "${TEST_DIR}/full"
check_repaired_file "${TEST_DIR}/full/Test.flac"
[[ ! -e "${TEST_DIR}/full/Test.FLAC" ]] || fail 'Uppercase extension remains'
metaflac --export-picture-to="${TEST_DIR}/after.png" "${TEST_DIR}/full/Test.flac"
cmp "${TEST_DIR}/before.png" "${TEST_DIR}/after.png" || fail 'Embedded artwork changed'
printf 'PASS: all fixes, valid ID3, dates, unrelated tags, and artwork\n'

# A second run must make no changes.
mtime_before="$(stat -c %Y "${TEST_DIR}/full/Test.flac")"
"${APP}" --yes "${TEST_DIR}/full"
mtime_after="$(stat -c %Y "${TEST_DIR}/full/Test.flac")"
[[ "${mtime_before}" == "${mtime_after}" ]] || fail 'Unchanged file was modified'
printf 'PASS: unchanged files are not rewritten\n'

# Approving metadata but declining a collision preserves both files.
make_flac "${TEST_DIR}/collision/Track.FLAC"
make_flac "${TEST_DIR}/collision/Track.flac"
metaflac --remove-tag=TITLE --set-tag='TITLE=Existing destination' "${TEST_DIR}/collision/Track.flac"
run_interactive $'no (skip)\nno (skip)\nno (skip)\nno (skip)\nno (skip)\nno (skip)\nno (skip)\n' "${APP}" "${TEST_DIR}/collision"
assert_tag "${TEST_DIR}/collision/Track.FLAC" 'TITLE=Keep me'
assert_tag "${TEST_DIR}/collision/Track.FLAC" 'LYRICS=Keep these lyrics'
assert_tag "${TEST_DIR}/collision/Track.FLAC" 'CUSTOM=Keep custom value'
assert_tag "${TEST_DIR}/collision/Track.FLAC" 'REPLAYGAIN_TRACK_GAIN=-1.0 dB'
assert_tag "${TEST_DIR}/collision/Track.FLAC" 'LENGTH=12345'
assert_tag "${TEST_DIR}/collision/Track.FLAC" 'DATE=2020-01-01'
assert_tag "${TEST_DIR}/collision/Track.flac" 'TITLE=Existing destination'
printf 'PASS: declined operations and rename collision preserve both files\n'

# --yes approves replacement of an existing lowercase destination.
make_flac "${TEST_DIR}/collision/Track.FLAC"
"${APP}" --yes "${TEST_DIR}/collision"
check_repaired_file "${TEST_DIR}/collision/Track.flac"
[[ ! -e "${TEST_DIR}/collision/Track.FLAC" ]] || fail '--yes did not complete rename'
printf 'PASS: --yes replaces a rename collision\n'

# A nested directory must still prompt after approval in its parent.
make_flac "${TEST_DIR}/scope/Parent.flac"
make_flac "${TEST_DIR}/scope/Sub/Child.flac"
run_interactive $'yes (all in current directory)\nn\nn\nn\n' "${APP}" "${TEST_DIR}/scope"
check_repaired_file "${TEST_DIR}/scope/Parent.flac"
assert_tag "${TEST_DIR}/scope/Sub/Child.flac" 'REPLAYGAIN_TRACK_GAIN=-1.0 dB'
assert_tag "${TEST_DIR}/scope/Sub/Child.flac" 'LENGTH=12345'
assert_tag "${TEST_DIR}/scope/Sub/Child.flac" 'DATE=2020-01-01'
[[ -f "${TEST_DIR}/scope/Sub/Child.flac" ]] || fail 'Nested file was renamed despite no'
printf 'PASS: parent-directory approval does not include subdirectories\n'

printf 'All integration tests passed.\n'

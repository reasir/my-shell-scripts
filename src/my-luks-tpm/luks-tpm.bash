#!/usr/bin/env bash

#
# Inspect and manage TPM2 enrollment on the running system's LUKS volumes.
#
# cryptsetup links TPM2 tokens to the keyslots they unlock. These mappings, not
# keyslot type labels, identify TPM2 enrollments. Only systemd-cryptenroll may
# change them; ordinary LUKS password slots are never removed.
#

# Terminate this script if executed instead of sourcing
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
	printf 'CRITICAL ERROR: This script must be sourced from a file, not executed directly.\n' >&2
	exit 1
fi

# Source the loader
# shellcheck disable=SC1091
source "${_MODULES_DIR}/loader.bash" || {
	printf "CRITICAL ERROR: Failed to source loader module: %s/loader.bash\n" "${_MODULES_DIR}" >&2
	return 1
}

# Source required modules
_loader-import-modules \
	"${_MODULES_DIR}/init.bash" \
	"${_MODULES_DIR}/flow.bash" \
	"${_MODULES_DIR}/workspace.bash" \
	"${_MODULES_DIR}/sysinfo.bash" ||
	return 1

_init-require-commands \
	"cryptsetup" \
	"date" \
	"find" \
	"findmnt" \
	"head" \
	"jq" \
	"lsblk" \
	"sort" \
	"swapon" \
	"systemd-cryptenroll" \
	"uptime" ||
	return 1

# -------------------------------------
# Constants

# Changing this set requires re-enrollment to bind new keys to the new PCRs.
# Updating firmware, boot files, or the initramfs can also require re-enrollment.
_PCRS='0+2+4+5+7+9+14'
readonly _PCRS

# Mount points that belong to the running operating system.
# Only volumes reachable from these mount points are considered targets, which
# is what keeps removable media and the disks of other installed systems out:
# they are never mounted here. Entries that are not a mount point on the running
# system are skipped silently.
_SYSTEM_MOUNTPOINTS=(
	'/'
	'/boot'
	'/boot/efi'
	'/efi'
	'/etc'
	'/home'
	'/opt'
	'/root'
	'/srv'
	'/usr'
	'/usr/local'
	'/var'
	'/var/lib'
	'/var/log'
	'/var/tmp'
)
readonly -a _SYSTEM_MOUNTPOINTS

# A device path as printed by `__luks-tpm-list-volumes`.
# Allows a slash, so a LUKS container on an LVM volume matches too.
_DEVICE_PATH_REGEX='^/dev/[A-Za-z0-9._/-]+$'
readonly _DEVICE_PATH_REGEX

# -------------------------------------
# Internal helpers

# Read and validate LUKS2 JSON metadata.
# Usage: __luks-tpm-read-metadata BACKING_DEVICE
__luks-tpm-read-metadata() {
	if [[ $# -ne 1 ]]; then
		_echo-critical "'__luks-tpm-read-metadata' expects exactly one argument."
		return 1
	fi

	local -r backing_device="$1"
	local metadata=''

	if [[ ! "${backing_device}" =~ ${_DEVICE_PATH_REGEX} ]]; then
		_echo-error "Unexpected device path: ${backing_device}"
		return 1
	fi

	if ! metadata="$(cryptsetup luksDump --dump-json-metadata "${backing_device}" 2>/dev/null)"; then
		_echo-error "Could not read LUKS2 metadata from: ${backing_device}"
		return 1
	fi

	if ! jq -e '(.keyslots | type) == "object" and (.tokens | type) == "object"' \
		>/dev/null <<<"${metadata}"; then
		_echo-error "Invalid LUKS2 metadata returned for: ${backing_device}"
		return 1
	fi

	printf '%s\n' "${metadata}"
}

readonly -f __luks-tpm-read-metadata

# Print token ID, keyslot ID, PCRs, and bank as tab-separated rows.
# Usage: __luks-tpm-list-tpm2-tokens LUKS2_JSON_METADATA
__luks-tpm-list-tpm2-tokens() {
	if [[ $# -ne 1 ]]; then
		_echo-critical "'__luks-tpm-list-tpm2-tokens' expects exactly one argument."
		return 1
	fi

	local -r metadata="$1"
	local rows=''
	local token_id=''
	local slot_id=''
	local pcrs=''
	local bank=''

	# A keyslot has no intrinsic "TPM2" type. Only a TPM2 token's keyslots
	# mapping identifies the slots that systemd-cryptenroll --wipe-slot=tpm2
	# will remove. Validate every such mapping before using it.
	if ! jq -e '
		. as $root |
		all(
			.tokens | to_entries[] | select(.value.type == "systemd-tpm2");
			. as $token |
			($token.key | test("^[0-9]+$")) and
			($token.value.keyslots | type) == "array" and
			($token.value.keyslots | length) > 0 and
			all(
				$token.value.keyslots[];
				. as $slot |
				($slot | type) == "string" and
				($slot | test("^[0-9]+$")) and
				($root.keyslots[$slot] | type) == "object"
			)
		)
	' >/dev/null <<<"${metadata}"; then
		_echo-error 'LUKS2 metadata contains an invalid TPM2 token mapping.'
		return 1
	fi

	if ! rows="$(jq -r '
		.tokens | to_entries[] | select(.value.type == "systemd-tpm2") |
		.key as $token_id | .value as $token | $token.keyslots[] |
		[
			$token_id,
			.,
			(($token["tpm2-pcrs"] // []) | map(tostring) | join("+")),
			($token["tpm2-pcr-bank"] // "unknown")
		] | @tsv
	' <<<"${metadata}")"; then
		_echo-error 'Could not parse TPM2 token metadata.'
		return 1
	fi

	[[ -n "${rows}" ]] || return 0

	while IFS=$'\t' read -r token_id slot_id pcrs bank; do
		if [[ ! "${token_id}" =~ ^[0-9]+$ || ! "${slot_id}" =~ ^[0-9]+$ ]]; then
			_echo-error 'Unexpected TPM2 token or keyslot identifier in LUKS2 metadata.'
			return 1
		fi
		if [[ -n "${pcrs}" && ! "${pcrs}" =~ ^[0-9]+(\+[0-9]+)*$ ]]; then
			_echo-error 'Unexpected PCR list in LUKS2 metadata.'
			return 1
		fi
		if [[ ! "${bank}" =~ ^(unknown|[a-z0-9]+)$ ]]; then
			_echo-error 'Unexpected PCR bank in LUKS2 metadata.'
			return 1
		fi
		printf '%s\t%s\t%s\t%s\n' "${token_id}" "${slot_id}" "${pcrs}" "${bank}"
	done <<<"${rows}"
}

readonly -f __luks-tpm-list-tpm2-tokens

# Read discovered volumes into a local array while preserving discovery errors.
# Usage: __luks-tpm-load-volumes ARRAY_NAME
__luks-tpm-load-volumes() {
	if [[ $# -ne 1 || ! "$1" =~ ^[a-zA-Z_][a-zA-Z0-9_]*$ ]]; then
		_echo-critical "'__luks-tpm-load-volumes' expects an array variable name."
		return 1
	fi

	local -n volume_array="$1"
	local volumes_output=''

	volume_array=()
	volumes_output="$(__luks-tpm-list-volumes)" || return 1
	mapfile -t volume_array <<<"${volumes_output}"
	if ((${#volume_array[@]} == 0)); then
		_echo-error 'No LUKS volumes were discovered.'
		return 1
	fi
}

readonly -f __luks-tpm-load-volumes

# Print total, TPM2-backed, and other keyslot counts as one tab-separated row.
# Usage: __luks-tpm-count-keyslots LUKS2_JSON_METADATA
__luks-tpm-count-keyslots() {
	if [[ $# -ne 1 ]]; then
		_echo-critical "'__luks-tpm-count-keyslots' expects exactly one argument."
		return 1
	fi

	local -r metadata="$1"
	local counts=''
	local total=''
	local tpm2=''
	local other=''

	if ! counts="$(jq -r '
		([.tokens | to_entries[] | select(.value.type == "systemd-tpm2") |
			.value.keyslots[]] | unique | length) as $tpm2 |
		(.keyslots | length) as $total |
		[$total, $tpm2, ($total - $tpm2)] | @tsv
	' <<<"${metadata}")"; then
		_echo-error 'Could not count LUKS2 keyslots.'
		return 1
	fi

	IFS=$'\t' read -r total tpm2 other <<<"${counts}"
	if [[ ! "${total}" =~ ^[0-9]+$ || ! "${tpm2}" =~ ^[0-9]+$ ||
		! "${other}" =~ ^[0-9]+$ ]] || ((total != tpm2 + other)); then
		_echo-error 'Unexpected keyslot counts in LUKS2 metadata.'
		return 1
	fi

	printf '%s\t%s\t%s\n' "${total}" "${tpm2}" "${other}"
}

readonly -f __luks-tpm-count-keyslots

# Test a TPM2 token without activating or modifying a volume.
# Print `Usable` or `Unusable`. Return status is only success or failure of the check.
# Usage: __luks-tpm-test-token BACKING_DEVICE TOKEN_ID
__luks-tpm-test-token() {
	if [[ $# -ne 2 ]]; then
		_echo-critical "'__luks-tpm-test-token' expects exactly two arguments."
		return 1
	fi

	local -r backing_device="$1"
	local -r token_id="$2"
	local state='Usable'

	if [[ ! "${backing_device}" =~ ${_DEVICE_PATH_REGEX} ||
		! "${token_id}" =~ ^[0-9]+$ ]]; then
		_echo-error "Invalid TPM2 token test arguments: ${backing_device}, ${token_id}"
		return 1
	fi

	# Callers loop over here-strings; keep cryptsetup off that stdin.
	if ! cryptsetup open --test-passphrase --token-only \
		"--token-id=${token_id}" "${backing_device}" </dev/null >/dev/null 2>&1; then
		_echo-warning "TPM2 token ${token_id} on ${backing_device} cannot currently unlock the volume."
		state='Unusable'
	fi

	printf '%s\n' "${state}"
}

readonly -f __luks-tpm-test-token

# Print the LUKS containers holding the running operating system,
# one absolute path per line. Removable media and the disks of
# other installed systems are excluded, because only the filesystems currently
# mounted at `_SYSTEM_MOUNTPOINTS` and the active swap devices are inspected.
# Fails when the running system uses no LUKS volume at all.
#
# Read the result into an array with:
#   mapfile -t volumes < <(__luks-tpm-list-volumes)
#
# Usage: __luks-tpm-list-volumes
# shellcheck disable=SC2120
__luks-tpm-list-volumes() {
	if [[ $# -ne 0 ]]; then
		_echo-critical "'__luks-tpm-list-volumes' does not accept arguments."
		return 1
	fi

	local -A seen_volumes=()
	local -a volumes=()
	local mountpoint=''
	local device=''
	local stack=''
	local path=''
	local fstype=''
	local volume=''

	# Reading a LUKS header requires root.
	_init-terminate-if-calling-script-is-unprivileged || return 1

	# Walk every block device of the running system, listed by the loop feeding
	# this one, and resolve it down to the LUKS containers it is built on.
	# `lsblk --inverse` descends the whole stack, so a container below LVM or
	# below a MD array is found too; an unencrypted device yields nothing.
	while read -r device; do
		[[ "${device}" == /dev/* ]] || continue

		stack="$(lsblk --noheadings --raw --inverse --output PATH,FSTYPE -- "${device}")" || {
			_echo-error "Could not inspect the device stack of: ${device}"
			return 1
		}

		while read -r path fstype; do
			[[ "${fstype}" == 'crypto_LUKS' ]] || continue
			seen_volumes["${path}"]=1
		done <<<"${stack}"
	done < <(
		# `findmnt --output SOURCES` reports every member of a multi device
		# filesystem such as `btrfs`, and a single device for `ext4`, `xfs` and
		# friends. A path that is not a mount point here yields no output.
		for mountpoint in "${_SYSTEM_MOUNTPOINTS[@]}"; do
			findmnt --noheadings --nofsroot \
				--mountpoint "${mountpoint}" \
				--output SOURCES || true
		done

		# An encrypted swap is part of the system too.
		swapon --noheadings --show=NAME || true
	)

	if [[ ${#seen_volumes[@]} -eq 0 ]]; then
		_echo-error 'No LUKS volume backs the running system.'
		return 1
	fi

	# Validate and confirm the LUKS header of every candidate.
	for volume in "${!seen_volumes[@]}"; do
		if [[ ! "${volume}" =~ ${_DEVICE_PATH_REGEX} ]]; then
			_echo-error "Unexpected device path: ${volume}"
			return 1
		fi

		if [[ ! -b "${volume}" ]]; then
			_echo-error "Not a block device: ${volume}"
			return 1
		fi

		if ! cryptsetup isLuks "${volume}"; then
			_echo-error "Device carries no LUKS header: ${volume}"
			return 1
		fi

		volumes+=("${volume}")
	done

	printf '%s\n' "${volumes[@]}" | sort
}

readonly -f __luks-tpm-list-volumes

# Print keyslot counts and test every TPM2 token of a single volume.
# Usage: __luks-tpm-report-volume BACKING_DEVICE
__luks-tpm-report-volume() {
	if [[ $# -ne 1 ]]; then
		_echo-critical "'__luks-tpm-report-volume' expects exactly one argument."
		return 1
	fi

	local -r backing_device="$1"
	local metadata=''
	local counts=''
	local total=''
	local tpm2=''
	local other=''
	local token_rows=''
	local token_id=''
	local slot_id=''
	local pcrs=''
	local bank=''
	local report_failed=0
	local token_state=''
	local uuid=''
	local -r uuid_regex='^[0-9a-fA-F-]{36}$'

	metadata="$(__luks-tpm-read-metadata "${backing_device}")" || return 1
	counts="$(__luks-tpm-count-keyslots "${metadata}")" || return 1
	IFS=$'\t' read -r total tpm2 other <<<"${counts}"
	if ! uuid="$(jq -er '.uuid | select(type == "string")' <<<"${metadata}")"; then
		_echo-error "Missing LUKS UUID for: ${backing_device}"
		return 1
	fi
	if [[ ! "${uuid}" =~ ${uuid_regex} ]]; then
		_echo-error "Unexpected LUKS UUID for: ${backing_device}"
		return 1
	fi

	printf '\nVolume: %s\n' "${backing_device}"
	printf '  LUKS UUID: %s\n' "${uuid}"
	printf '  Keyslots: %s total; %s TPM2-backed; %s other\n' "${total}" "${tpm2}" "${other}"

	if ((tpm2 == 0)); then
		printf '  TPM2 enrollment: none\n'
		return 0
	fi

	token_rows="$(__luks-tpm-list-tpm2-tokens "${metadata}")" || return 1
	while IFS=$'\t' read -r token_id slot_id pcrs bank; do
		[[ -n "${token_id}" ]] || continue
		printf '  Token %s: keyslot %s; PCRs %s; bank %s\n' \
			"${token_id}" "${slot_id}" "${pcrs:-none}" "${bank}"
		if [[ "${pcrs}" != "${_PCRS}" ]]; then
			_echo-warning "Token ${token_id} uses PCRs '${pcrs:-none}', expected '${_PCRS}'."
			report_failed=1
		fi
		token_state="$(__luks-tpm-test-token "${backing_device}" "${token_id}")" || return 1
		if [[ "${token_state}" == 'Usable' ]]; then
			printf '    Unlock test: usable\n'
		else
			printf '    Unlock test: not usable\n'
			report_failed=1
		fi
	done <<<"${token_rows}"

	if ((report_failed)); then
		_echo-warning "TPM2 enrollment on ${backing_device} is stale or does not match the configured PCRs."
	fi

	# Staleness is reported, not returned as a command failure.
	return 0
}

readonly -f __luks-tpm-report-volume

# Print Enabled or Disabled after checking the initramfs selected for the next
# boot is not newer than the boot that produced the running PCR 9 value.
# Usage: __luks-tpm-initramfs-state
# shellcheck disable=SC2120
__luks-tpm-initramfs-state() {
	if [[ $# -ne 0 ]]; then
		_echo-critical "'__luks-tpm-initramfs-state' does not accept arguments."
		return 1
	fi

	local initramfs_epoch=''
	local boot_epoch=''
	local state=''

	# Compare raw epoch values. Formatting the initramfs timestamp to minutes
	# first would allow a same-minute update to pass the safety check.
	if ! initramfs_epoch="$(find /boot -maxdepth 1 -name 'initramfs-*.img' -printf '%T@\n' 2>/dev/null |
		sort --numeric-sort --reverse | head -n 1)"; then
		_echo-warning 'Could not read the initramfs timestamp.'
		state='Disabled'
	elif [[ ! "${initramfs_epoch}" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
		_echo-warning 'Cannot verify PCR 9 freshness without an initramfs timestamp.'
		state='Disabled'
	elif ! boot_epoch="$(uptime --since)"; then
		_echo-warning 'Could not determine the system boot time.'
		state='Disabled'
	elif ! boot_epoch="$(date --date="${boot_epoch}" '+%s' 2>/dev/null)" ||
		[[ ! "${boot_epoch}" =~ ^[0-9]+$ ]]; then
		_echo-warning 'Could not parse the system boot timestamp.'
		state='Disabled'
	else
		initramfs_epoch="${initramfs_epoch%%.*}"
	fi

	if [[ -z "${state}" ]]; then
		if ((initramfs_epoch > boot_epoch)); then
			_echo-warning 'The latest initramfs is newer than this boot. Reboot before enrolling against PCR 9.'
			state='Disabled'
		else
			state='Enabled'
		fi
	fi

	if [[ ! "${state}" =~ ^(Enabled|Disabled)$ ]]; then
		_echo-error "Unexpected initramfs state: ${state}"
		return 1
	fi

	printf '%s\n' "${state}"
}

# shellcheck disable=SC2120
readonly -f __luks-tpm-initramfs-state

# Print the basic system state needed to diagnose TPM enrollment.
# Usage: __luks-tpm-report-system
# shellcheck disable=SC2120
__luks-tpm-report-system() {
	if [[ $# -ne 0 ]]; then
		_echo-critical "'__luks-tpm-report-system' does not accept arguments."
		return 1
	fi

	local hostname=''
	local os_name=''
	local tpm_state=''
	local secure_boot_state=''
	local initramfs_date=''
	local kernel_date=''

	hostname="$(_sysinfo-hostname)" || {
		_echo-error 'Could not determine the hostname.'
		return 1
	}
	os_name="$(_sysinfo-os-name)" || {
		_echo-error 'Could not determine the operating system name.'
		return 1
	}
	printf 'System\n'
	printf '  Hostname: %s\n' "${hostname}"
	printf '  Operating system: %s\n' "${os_name}"
	tpm_state="$(_sysinfo_tpm-status)" || return 1
	printf '  TPM2: %s\n' "${tpm_state}"
	secure_boot_state="$(_sysinfo_secure_boot_status)" || return 1
	printf '  Secure Boot: %s\n' "${secure_boot_state}"
	printf '  PCRs for new enrollments: %s\n' "${_PCRS}"
	if initramfs_date="$(_sysinfo_latest_initramfs_date)"; then
		printf '  Latest initramfs: %s\n' "${initramfs_date}"
	else
		_echo-warning 'Could not determine the latest initramfs date.'
	fi
	if kernel_date="$(_sysinfo_kernel_build_date)"; then
		printf '  Running kernel build: %s\n' "${kernel_date}"
	else
		_echo-warning 'Could not determine the running kernel build date.'
	fi
}

# shellcheck disable=SC2120
readonly -f __luks-tpm-report-system

# Print the operation and affected volumes before asking for confirmation.
# Usage: __luks-tpm-print-enrollment-plan MODE VOLUME...
__luks-tpm-print-enrollment-plan() {
	if [[ $# -lt 2 || ! "$1" =~ ^(enroll|add|reenroll)$ ]]; then
		_echo-critical "'__luks-tpm-print-enrollment-plan' expects a mode and at least one volume."
		return 1
	fi

	local -r mode="$1"
	shift
	local volume=''

	printf 'Operation: %s\nPCRs: %s\n' "${mode}" "${_PCRS}"
	for volume in "$@"; do
		if [[ ! "${volume}" =~ ${_DEVICE_PATH_REGEX} ]]; then
			_echo-error "Unexpected device path in enrollment plan: ${volume}"
			return 1
		fi
		printf '  %s\n' "${volume}"
	done

	case "${mode}" in
	enroll)
		printf 'One TPM2 keyslot will be added to each listed volume.\n'
		;;
	add)
		printf 'An additional TPM2 keyslot will be added; existing TPM2 slots stay in place.\n'
		;;
	reenroll)
		printf 'A new TPM2 keyslot will be added before old TPM2 slots are wiped, per volume.\n'
		_echo-warning 'Other LUKS keyslots are preserved. Keep an independent recovery passphrase available.'
		;;
	esac
}

readonly -f __luks-tpm-print-enrollment-plan

# Test whether a key file unlocks a LUKS volume without activating or modifying it.
# Print `Usable` or `Unusable`. Return status is only success or failure of the check.
# Usage: __luks-tpm-test-key-file BACKING_DEVICE KEY_FILE
__luks-tpm-test-key-file() {
	if [[ $# -ne 2 ]]; then
		_echo-critical "'__luks-tpm-test-key-file' expects exactly two arguments."
		return 1
	fi

	local -r backing_device="$1"
	local -r key_file="$2"
	local state='Usable'

	if [[ ! "${backing_device}" =~ ${_DEVICE_PATH_REGEX} || ! -s "${key_file}" ]]; then
		_echo-error "Invalid key-file test arguments: ${backing_device}"
		return 1
	fi

	if ! cryptsetup open --test-passphrase "--key-file=${key_file}" \
		"${backing_device}" </dev/null >/dev/null 2>&1; then
		state='Unusable'
	fi

	printf '%s\n' "${state}"
}

readonly -f __luks-tpm-test-key-file

# Enroll one volume. Use a working TPM2 token when available, then the
# TPM-sealed passphrase file if provided and valid for this volume; otherwise
# cryptenroll requests an existing LUKS passphrase on the controlling terminal.
# For reenroll, enrollment and wiping happen in the same cryptenroll invocation.
# Usage: __luks-tpm-enroll-volume BACKING_DEVICE WIPE_EXISTING [UNLOCK_KEY_FILE]
__luks-tpm-enroll-volume() {
	if [[ $# -lt 2 || $# -gt 3 ]]; then
		_echo-critical "'__luks-tpm-enroll-volume' expects two or three arguments."
		return 1
	fi

	local -r backing_device="$1"
	local -r wipe_existing="$2"
	local -r unlock_key_file="${3:-}"
	local -a enrollment_options=(
		'--tpm2-device=auto'
		"--tpm2-pcrs=${_PCRS}"
		'--tpm2-pcrlock='
		'--tpm2-with-pin=no'
	)
	local -a before_token_ids=()
	local -a before_slot_ids=()
	local -a after_slot_ids=()
	local metadata=''
	local counts=''
	local total=''
	local tpm2_count=''
	local other=''
	local token_rows=''
	local token_id=''
	local slot_id=''
	local existing_slot_id=''
	local pcrs=''
	local bank=''
	local token_state=''
	local key_state=''
	local before_count=0
	local expected_count=0
	local usable_found=0
	local already_present=0
	local new_token_found=0

	if [[ ! "${backing_device}" =~ ${_DEVICE_PATH_REGEX} ||
		! "${wipe_existing}" =~ ^[01]$ ]]; then
		_echo-error 'Invalid TPM2 enrollment arguments.'
		return 1
	fi

	metadata="$(__luks-tpm-read-metadata "${backing_device}")" || return 1
	token_rows="$(__luks-tpm-list-tpm2-tokens "${metadata}")" || return 1
	while IFS=$'\t' read -r token_id slot_id pcrs bank; do
		[[ -n "${token_id}" ]] || continue
		before_token_ids+=("${token_id}")
		before_slot_ids+=("${slot_id}")
	done <<<"${token_rows}"
	before_count="${#before_token_ids[@]}"

	# Use a working TPM2 token if possible, then fall back to the TPM-sealed
	# passphrase file if it unlocks this volume; otherwise cryptenroll asks for
	# a LUKS passphrase on the controlling terminal.
	for token_id in "${before_token_ids[@]}"; do
		token_state="$(__luks-tpm-test-token "${backing_device}" "${token_id}")" || return 1
		if [[ "${token_state}" == 'Usable' ]]; then
			usable_found=1
		fi
	done

	if ((usable_found)); then
		enrollment_options+=('--unlock-tpm2-device=auto')
		_echo-info "Using the existing TPM2 enrollment to unlock: ${backing_device}"
	elif [[ -n "${unlock_key_file}" ]]; then
		key_state="$(__luks-tpm-test-key-file "${backing_device}" "${unlock_key_file}")" || return 1
		if [[ "${key_state}" == 'Usable' ]]; then
			enrollment_options+=("--unlock-key-file=${unlock_key_file}")
			_echo-info "Using the TPM-sealed passphrase to unlock: ${backing_device}"
		else
			_echo-warning "The TPM-sealed passphrase does not unlock: ${backing_device}"
			_echo-info "Enter an existing LUKS passphrase when asked for: ${backing_device}"
		fi
	else
		# Do not redirect stdin or supply an empty passphrase file. cryptenroll
		# will ask for an existing LUKS passphrase on the controlling terminal.
		_echo-info "Enter an existing LUKS passphrase when asked for: ${backing_device}"
	fi

	if ((wipe_existing)); then
		enrollment_options+=('--wipe-slot=tpm2')
	fi

	_echo-info "Enrolling TPM2 on: ${backing_device}"
	systemd-cryptenroll "${enrollment_options[@]}" "${backing_device}" || {
		_echo-critical "TPM2 enrollment failed for: ${backing_device}"
		return 1
	}

	# Inspect the resulting metadata rather than trusting the command's status.
	metadata="$(__luks-tpm-read-metadata "${backing_device}")" || return 1
	token_rows="$(__luks-tpm-list-tpm2-tokens "${metadata}")" || return 1
	while IFS=$'\t' read -r token_id slot_id pcrs bank; do
		[[ -n "${token_id}" ]] || continue
		after_slot_ids+=("${slot_id}")
		already_present=0
		if ((wipe_existing == 0)); then
			for existing_slot_id in "${before_slot_ids[@]}"; do
				if [[ "${slot_id}" == "${existing_slot_id}" ]]; then
					already_present=1
					break
				fi
			done
		fi
		if ((already_present)); then
			continue
		fi

		((++new_token_found))
		if [[ "${pcrs}" != "${_PCRS}" ]]; then
			_echo-error "Enrolled token ${token_id} has unexpected PCRs: ${pcrs:-none}"
			return 1
		fi
		token_state="$(__luks-tpm-test-token "${backing_device}" "${token_id}")" || return 1
		if [[ "${token_state}" != 'Usable' ]]; then
			_echo-error "The new TPM2 token failed its verification on: ${backing_device}"
			return 1
		fi
	done <<<"${token_rows}"

	if ((new_token_found != 1)); then
		_echo-error "Expected exactly one new TPM2 token on ${backing_device}; found ${new_token_found}."
		return 1
	fi

	if ((${#after_slot_ids[@]} == before_count + 1)) ||
		((wipe_existing && ${#after_slot_ids[@]} == 1)); then
		expected_count="${#after_slot_ids[@]}"
	else
		_echo-error "Unexpected TPM2 token count after enrollment on ${backing_device}: ${#after_slot_ids[@]} (before: ${before_count})."
		return 1
	fi

	# Token and keyslot IDs are independent and may be reused. The resulting
	# mapping and unlock tests, not ID changes, verify a successful enrollment.

	counts="$(__luks-tpm-count-keyslots "${metadata}")" || return 1
	IFS=$'\t' read -r total tpm2_count other <<<"${counts}"
	if ((total < 1 || other < 1 || tpm2_count != expected_count)); then
		_echo-error "Unexpected keyslot state after enrollment on ${backing_device}: total=${total}, TPM2=${tpm2_count}, other=${other}."
		return 1
	fi

	_echo-success "TPM2 enrollment verified on ${backing_device}: ${expected_count} token(s)."
}

readonly -f __luks-tpm-enroll-volume

# Shared implementation of enroll, add, and reenroll. All volumes and global
# prerequisites are checked before the first header modification.
# Usage: tpm-enroll enroll|add|reenroll [KEY_DIRECTORY]
tpm-enroll() {
	if [[ $# -lt 1 || $# -gt 2 ]]; then
		_echo-critical "'tpm-enroll' expects a mode and an optional key directory."
		return 1
	fi

	local -r mode="$1"
	local -r key_directory="${2:-${_KEY_DIR_DEFAULT}}"
	local -a volumes=()
	local volume=''
	local metadata=''
	local token_rows=''
	local counts=''
	local total=''
	local tpm2_count=''
	local other=''
	local tpm_state=''
	local secure_boot_state=''
	local initramfs_state=''
	local key_files_state=''
	local unlock_key_file=''
	local wipe_existing=0
	local volume_failed=0
	local modified=0

	if [[ ! "${mode}" =~ ^(enroll|add|reenroll)$ ]]; then
		_echo-error "Unexpected enrollment mode: ${mode}"
		return 1
	fi

	_init-terminate-if-calling-script-is-unprivileged || return 1
	tpm_state="$(_sysinfo_tpm-status)" || return 1
	if [[ "${tpm_state}" != 'Enabled' ]]; then
		_echo-critical 'TPM is not enabled and accessible.'
		return 1
	fi
	secure_boot_state="$(_sysinfo_secure_boot_status)" || return 1
	if [[ "${secure_boot_state}" != 'Enabled' ]]; then
		_echo-critical 'Secure Boot is not enabled; refusing to bind LUKS keys to the current boot state.'
		return 1
	fi
	initramfs_state="$(__luks-tpm-initramfs-state)" || return 1
	if [[ "${initramfs_state}" != 'Enabled' ]]; then
		_echo-critical 'PCR 9 freshness could not be verified; refusing to enroll a key that may fail at the next boot.'
		return 1
	fi

	__luks-tpm-load-volumes volumes || return 1

	# Complete every preflight check before modifying the first volume.
	for volume in "${volumes[@]}"; do
		metadata="$(__luks-tpm-read-metadata "${volume}")" || return 1
		counts="$(__luks-tpm-count-keyslots "${metadata}")" || return 1
		IFS=$'\t' read -r total tpm2_count other <<<"${counts}"
		if ((total < 1 || other < 1)); then
			_echo-error "Refusing to enroll ${volume}: no independent non-TPM recovery keyslot was found."
			return 1
		fi

		token_rows="$(__luks-tpm-list-tpm2-tokens "${metadata}")" || return 1
		if [[ "${mode}" == 'enroll' && -n "${token_rows}" ]]; then
			_echo-critical "TPM2 enrollment already exists on ${volume}; use add or reenroll instead."
			return 1
		fi
	done

	if [[ "${mode}" == 'reenroll' ]]; then
		wipe_existing=1
	fi

	__luks-tpm-print-enrollment-plan "${mode}" "${volumes[@]}" || return 1
	if ! _ask-yes-no "Proceed with TPM2 ${mode} on all listed volumes?"; then
		_echo-warning 'Operation cancelled; no LUKS headers were changed.'
		return 1
	fi

	key_files_state="$(__key-files-state "${key_directory}")" || return 1
	if [[ "${key_files_state}" == 'Present' ]]; then
		_workspace-create-directory || return 1
		trap '_workspace-remove-directory' EXIT
		unlock_key_file="${_WORKSPACE_DIR}/password.txt"
		if ! __key-decrypt "${key_directory}" "${unlock_key_file}"; then
			_echo-warning "Could not decrypt TPM-sealed passphrase from '${key_directory}'; falling back to interactive prompt if needed."
			unlock_key_file=''
		fi
	fi

	for volume in "${volumes[@]}"; do
		if ! __luks-tpm-enroll-volume "${volume}" "${wipe_existing}" "${unlock_key_file}"; then
			_echo-error "Stopping after a failure on: ${volume}"
			volume_failed=1
			break
		fi
		((++modified))
	done

	if ((volume_failed)); then
		_echo-warning "${modified} volume(s) were completed before the failure; remaining volumes were not changed."
		return 1
	fi

	_echo-success "Completed ${mode} on ${modified} volume(s)."
}

readonly -f tpm-enroll

# -------------------------------------
# Commands

# Print system information and per-volume TPM2 state. Never modifies anything.
# Usage: tpm-status
tpm-status() {
	if [[ $# -ne 0 ]]; then
		_echo-critical "'tpm-status' does not accept arguments."
		return 1
	fi

	local volumes_output=''
	local -a volumes=()
	local volume=''

	_init-terminate-if-calling-script-is-unprivileged || return 1
	__luks-tpm-report-system || return 1
	volumes_output="$(__luks-tpm-list-volumes)" || return 1
	mapfile -t volumes <<<"${volumes_output}"

	for volume in "${volumes[@]}"; do
		__luks-tpm-report-volume "${volume}" || return 1
	done

	printf '\n'
	_echo-info 'A failed TPM2 unlock test means re-enrollment is needed; it is not a status-command error.'
}

readonly -f tpm-status

#!/usr/bin/env bash

#
# Management TPM keys for LUKS devices.
#
# A "TPM2 keyslot" is a `cryptsetup` keyslot whose unlocking key is sealed by
# the TPM and released only while the selected PCRs hold their expected values,
# as created by `systemd-cryptenroll --tpm2-device=`.
#
# The passphrase used to authorise every header modification is the TPM-sealed
# passphrase managed by `luks-tpm-key.bash`; it is never asked interactively.
#
# NOTE: This module is a skeleton. Every function below is a stub marked TODO.
#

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

# Directory of this module, used to reach its sibling `luks-tpm-key.bash`,
# which lives next to the command instead of in `modules`.
_LUKS_TPM_MODULE_DIR=$(dirname "$(realpath "${BASH_SOURCE[0]}")")
readonly _LUKS_TPM_MODULE_DIR

# Source required modules
_loader-import-modules \
	"${_MODULES_DIR}/init.bash" \
	"${_MODULES_DIR}/flow.bash" \
	"${_MODULES_DIR}/workspace.bash" \
	"${_MODULES_DIR}/sysinfo.bash" \
	"${_LUKS_TPM_MODULE_DIR}/luks-tpm-key.bash" ||
	return 1

_init-require-commands \
	"cryptsetup" \
	"findmnt" \
	"lsblk" \
	"realpath" \
	"sort" \
	"swapon" \
	"systemd-cryptenroll" ||
	return 1

# -------------------------------------
# Constants

# Hardcoded PCR set the TPM2 keyslots are bound to (systemd-cryptenroll),
# changing it invalidates every existing keyslot.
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

# Validate the shared arguments of every public function of this module.
# Usage: __luks-tpm-validate-arguments KEY_DIRECTORY
__luks-tpm-validate-arguments() {
	if [[ $# -ne 1 ]]; then
		_echo-critical "'__luks-tpm-validate-arguments' expects exactly one argument."
		return 1
	fi

	local -r key_directory="$1"

	# TODO: validate that `key_directory` is an absolute path holding usable key material.
	_echo-warning "TODO: '__luks-tpm-validate-arguments' is not implemented (${key_directory})."
}

readonly -f __luks-tpm-validate-arguments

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

# Print the TPM2 state of a single volume as a one line report.
# Usage: __luks-tpm-report-volume BACKING_DEVICE
__luks-tpm-report-volume() {
	if [[ $# -ne 1 ]]; then
		_echo-critical "'__luks-tpm-report-volume' expects exactly one argument."
		return 1
	fi

	local -r backing_device="$1"

	# TODO: list the keyslots and tokens of the header (`cryptsetup luksDump --dump-json-metadata`).
	# TODO: verify the TPM2 token with
	#       `cryptsetup luksOpen --test-passphrase --token-only`.
	# TODO: report staleness instead of failing.
	_echo-warning "TODO: '__luks-tpm-report-volume' is not implemented (${backing_device})."
}

readonly -f __luks-tpm-report-volume

# Enroll a TPM2 keyslot into a single volume.
# `WIPE_EXISTING` is `1` to pass `--wipe-slot=tpm2`, `0` to keep existing slots.
# Usage: __luks-tpm-enroll-volume BACKING_DEVICE KEY_DIRECTORY WIPE_EXISTING
__luks-tpm-enroll-volume() {
	if [[ $# -ne 3 ]]; then
		_echo-critical "'__luks-tpm-enroll-volume' expects exactly three arguments."
		return 1
	fi

	local -r backing_device="$1"
	local -r key_directory="$2"
	local -r wipe_existing="$3"

	# TODO: stage the passphrase from `key-print "${key_directory}"` inside
	#       `_WORKSPACE_DIR` and pass it as `--unlock-key-file=`.
	# TODO: call `systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=${_PCRS}`,
	#       adding `--wipe-slot=tpm2` when `wipe_existing` is `1`.
	# TODO: verify the resulting slot before reporting success.
	_echo-warning "TODO: '__luks-tpm-enroll-volume' is not implemented (${backing_device}, ${key_directory}, ${wipe_existing})."
}

readonly -f __luks-tpm-enroll-volume

# -------------------------------------
# Commands

# Print the information report and the per-volume TPM2 state.
# Never modifies anything; a stale enrollment is reported, not an error.
#
# Usage: tpm-status KEY_DIRECTORY
tpm-status() {
	if [[ $# -ne 1 ]]; then
		_echo-critical "'tpm-status' expects exactly one argument."
		return 1
	fi

	local -r key_directory="$1"

	# TODO: print the system report (TPM status, Secure Boot, initramfs date).
	# TODO: iterate over `__luks-tpm-list-volumes` and call
	#       `__luks-tpm-report-volume` for each of them.
	_echo-warning "TODO: 'tpm-status' is not implemented (${key_directory})."
}

readonly -f tpm-status

# Add a TPM2 keyslot to every target volume that does not have one yet.
# Refuses to run when a TPM2 keyslot already exists.
#
# Usage: tpm-enroll KEY_DIRECTORY
tpm-enroll() {
	if [[ $# -ne 1 ]]; then
		_echo-critical "'tpm-enroll' expects exactly one argument."
		return 1
	fi

	local -r key_directory="$1"

	# TODO: refuse, pointing at `reenroll` / `add`, when a TPM2 slot exists.
	# TODO: confirm with `_ask-yes-no`, then call `__luks-tpm-enroll-volume`
	#       with `WIPE_EXISTING` set to `0`.
	_echo-warning "TODO: 'tpm-enroll' is not implemented (${key_directory})."
}

readonly -f tpm-enroll

# Replace every TPM2 keyslot with a current one, in a single atomic
# `--wipe-slot=tpm2` plus enroll call per volume.
#
# Usage: tpm-reenroll KEY_DIRECTORY
tpm-reenroll() {
	if [[ $# -ne 1 ]]; then
		_echo-critical "'tpm-reenroll' expects exactly one argument."
		return 1
	fi

	local -r key_directory="$1"

	# TODO: confirm with `_ask-yes-no`, then call `__luks-tpm-enroll-volume`
	#       with `WIPE_EXISTING` set to `1`.
	_echo-warning "TODO: 'tpm-reenroll' is not implemented (${key_directory})."
}

readonly -f tpm-reenroll

# Add a TPM2 keyslot, leaving the existing TPM2 keyslots in place.
#
# Usage: tpm-add KEY_DIRECTORY
tpm-add() {
	if [[ $# -ne 1 ]]; then
		_echo-critical "'tpm-add' expects exactly one argument."
		return 1
	fi

	local -r key_directory="$1"

	# TODO: confirm with `_ask-yes-no`, then call `__luks-tpm-enroll-volume`
	#       with `WIPE_EXISTING` set to `0`.
	_echo-warning "TODO: 'tpm-add' is not implemented (${key_directory})."
}

readonly -f tpm-add

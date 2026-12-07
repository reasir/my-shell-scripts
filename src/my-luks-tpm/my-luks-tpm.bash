#!/usr/bin/env bash

_SCRIPT_DESCRIPTION="
Manage the TPM2 keyslots that unlock this machine's LUKS volumes at boot.

A TPM2 keyslot releases its key only while the selected PCRs hold the values
they had at enrollment time, so the volumes unlock unattended on this machine
and on this machine only.

TPM enrollment unlocks each volume using a working TPM2 token when available,
or otherwise using the TPM-sealed passphrase from '--key-dir' (same key as
'key-print') if present and valid for that volume, before falling back to
asking for an existing LUKS passphrase. No recovery key is created or changed.

The TPM-sealed passphrase utilities ('key-create' and 'key-print') manage that
passphrase, which is encrypted via the device's TPM. The parent key is
re-derived from the TPM owner seed on every run and is never written to disk,
so the key material is bound to this machine's TPM.
"

_SCRIPT_FILE_DIR=$(dirname "$(realpath "${BASH_SOURCE[0]}")")
readonly _SCRIPT_FILE_DIR

# Source modules loader and import required modules
source "${_SCRIPT_FILE_DIR}/../modules/loader.bash" || {
	printf "CRITICAL ERROR: Failed to source loader module: %s/../modules/loader.bash\n" "${_SCRIPT_FILE_DIR}" >&2
	exit 1
}

__init() {
	_loader-import-modules \
		"${_SCRIPT_FILE_DIR}/../modules/init.bash" \
		"${_SCRIPT_FILE_DIR}/../modules/flow.bash" \
		"${_SCRIPT_FILE_DIR}/../modules/workspace.bash" \
		"${_SCRIPT_FILE_DIR}/luks-tpm-key.bash" \
		"${_SCRIPT_FILE_DIR}/luks-tpm.bash" ||
		return 1
	_init-require-commands \
		"getopt" ||
		return 1
	_init-sanitize-description "_SCRIPT_DESCRIPTION" ||
		return 1
	_init-terminate-if-calling-script-is-sourced ||
		return 1
	_init-check-kernel ||
		return 1
}
# shellcheck disable=SC2317
__init || { return 1 2>/dev/null || exit 1; }

readonly _SCRIPT_DESCRIPTION

__print-usage() {
	cat <<EOF
${_SCRIPT_INVOKED_BASENAME}:
${_SCRIPT_DESCRIPTION}

Usage:
  ${_SCRIPT_INVOKED_BASENAME} COMMAND [OPTIONS]

Commands:
  key-create         Generate a ${_PASSWORD_LENGTH}-character passphrase and seal it with the TPM.
  key-print          Decrypt the stored passphrase and print it.
  status             Report only. Print the full information report and
                     per-volume TPM2 state. Never modifies anything.
                     Exits 0 even if the enrollment is stale (staleness is
                     reported, not an error).
  enroll             Initial enroll. Add a TPM2 keyslot to every target volume
                     that does not already have one. Refuses if any volume
                     already has one (run 'reenroll' or 'add' instead).
  reenroll           Remove all TPM2 keyslots and add a current one, in a single
                     atomic '--wipe-slot=tpm2' + enroll call per volume.
  add                Just add a TPM2 keyslot, leaving existing ones in place.

Options for key-create, key-print, enroll, reenroll, and add:
  --key-dir DIR      Directory with the key files:
                     'key.pub', 'key.priv', 'iv.dat', 'password.enc'
                     (Default: '${_KEY_DIR_DEFAULT}')

General options:
  --no-color         Disable colored output
  -y, --yes          Answer "yes" to confirmation prompts
  -h, --help         Show this help message and exit
  -v, --version      Show version information and exit

Notes:
  All commands except '--help' and '--version' require root or sudo.
  Enrollment affects only LUKS volumes backing the running system and active swap.
  Keep a tested, independent LUKS recovery passphrase before re-enrolling.
  'key-create' does not print the passphrase; read it back with 'key-print'.
  'key-create' replaces existing key material only after confirmation.
  PCR 9 binding requires a boot with the current initramfs; reboot after updates.

Examples:
  sudo ${_SCRIPT_INVOKED_BASENAME} key-create
  sudo ${_SCRIPT_INVOKED_BASENAME} key-create --key-dir /usr/share/luks-tpm
  sudo ${_SCRIPT_INVOKED_BASENAME} key-print
  sudo ${_SCRIPT_INVOKED_BASENAME} status
  sudo ${_SCRIPT_INVOKED_BASENAME} enroll
  sudo ${_SCRIPT_INVOKED_BASENAME} reenroll
  sudo ${_SCRIPT_INVOKED_BASENAME} add
  ${_SCRIPT_INVOKED_BASENAME} --help

EOF
}

__parse-args() (
	# ----------------------------------------
	# Boiler plate for every `__parse-args` function definition
	_init-set-execution-flags
	_init-set-locale
	_init-set-ifs
	# Intermediate files hold the cleartext passphrase, so keep them owner-only.
	_init-set-umask

	# define parameters for `GNU Getopt` to parse.
	local -r __short_parameters="hvy"
	local -r __long_parameters="key-dir:,no-color,yes,help,version"

	# Set default values for arguments
	local __PARAMETER_KEY_DIR="${_KEY_DIR_DEFAULT}"

	local parsed
	parsed=$(
		getopt \
			--options "$__short_parameters" \
			--longoptions "$__long_parameters" \
			--name "${_SCRIPT_INVOKED_BASENAME}" -- "$@"
	) ||
		{
			_echo-critical "Parsing Error"
			return 1
		}

	eval set -- "$parsed"

	while true; do
		case "$1" in
		--key-dir)
			__PARAMETER_KEY_DIR="$2"
			shift 2
			;;
		-h | --help)
			__print-usage
			return 0
			;;
		-v | --version)
			_init-print-version
			return 0
			;;
		--no-color)
			_init-disable-colors
			shift
			;;
		-y | --yes)
			_flow-assume-yes
			shift
			;;
		--)
			# End of options delimiter reached
			shift
			break
			;;
		*)
			_echo-critical "Unexpected error parsing arguments"
			return 1
			;;
		esac
	done

	if [[ $# -ne 1 ]]; then
		_echo-critical 'Exactly one command must be provided.'
		printf "Try '%s --help' for more information.\n" "${_SCRIPT_INVOKED_BASENAME}" >&2
		return 1
	fi

	case "$1" in
	key-create)
		key-create "${__PARAMETER_KEY_DIR}" || return 1
		;;
	key-print)
		key-print "${__PARAMETER_KEY_DIR}" || return 1
		;;
	status)
		tpm-status || return 1
		;;
	enroll | reenroll | add)
		tpm-enroll "$1" "${__PARAMETER_KEY_DIR}" || return 1
		;;
	*)
		_echo-critical "Unknown command: '$1'"
		printf "Try '%s --help' for more information.\n" "${_SCRIPT_INVOKED_BASENAME}" >&2
		return 1
		;;
	esac
)

__parse-args "$@"

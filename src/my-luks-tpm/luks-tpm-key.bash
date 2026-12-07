#!/usr/bin/env bash

#
# Creation and retrieval of a TPM-sealed passphrase for LUKS volumes.
#
# On-disk layout of the key directory (mode 700, root-owned, all files mode 400):
#   key.pub       - public part of the TPM AES key
#   key.priv      - private part of the TPM AES key, wrapped by the TPM
#   iv.dat        - initialisation vector for the symmetric cipher
#   password.enc  - the passphrase, encrypted with the TPM AES key
#
# The parent ("primary") key is never stored: it is re-derived on demand from the
# TPM's owner seed. Re-derivation is deterministic only for an identical template,
# so `_TPM_PRIMARY_TEMPLATE` and the `--key-algorithm` of `tpm2_create` below are
# part of the on-disk format and must not be changed once a key exists.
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
	"cat" \
	"cmp" \
	"dd" \
	"head" \
	"install" \
	"rm" \
	"tpm2_create" \
	"tpm2_createprimary" \
	"tpm2_encryptdecrypt" \
	"tpm2_load" \
	"tr" ||
	return 1

# -------------------------------------
# Constants

# Default directory holding the key material.
_KEY_DIR_DEFAULT='/usr/share/luks-tpm'
readonly _KEY_DIR_DEFAULT

# Length of the generated passphrase, in characters.
# Must not exceed 512: that is the longest passphrase `cryptsetup` accepts.
_PASSWORD_LENGTH=256
readonly _PASSWORD_LENGTH

# Alphabet of the generated passphrase, as a `tr` set.
# Contains no character that `tr` treats specially ('-', '[', ']', '\').
_PASSWORD_CHARSET='A-Za-z0-9!@#$%^&*()_+{}|:<>?='
readonly _PASSWORD_CHARSET

# Names of the files inside the key directory.
_KEY_FILES=('key.pub' 'key.priv' 'iv.dat' 'password.enc')
readonly -a _KEY_FILES

# Template of the re-derivable parent key. Part of the on-disk format.
# `ecc256` is used because it derives an order of magnitude faster than `rsa2048`.
_TPM_PRIMARY_TEMPLATE=('--hierarchy=o' '--key-algorithm=ecc256')
readonly -a _TPM_PRIMARY_TEMPLATE

# Generate a random passphrase and seal it with the TPM.
# The passphrase itself is never printed; use `key-print` to retrieve it.
#
# Usage: key-create KEY_DIRECTORY
key-create() {
	if [[ $# -ne 1 ]]; then
		_echo-critical "'key-create' expects exactly one argument."
		return 1
	fi

	local -r key_directory="$1"
	local password=''
	local attempts=0
	local file
	local tpm_status=''

	_init-terminate-if-calling-script-is-unprivileged || return 1
	tpm_status="$(_sysinfo_tpm-status)" || return 1
	if [[ ! "${tpm_status}" =~ ^Enabled$ ]]; then
		_echo-critical 'TPM is not enabled.'
		return 1
	fi

	if [[ "${key_directory}" != /* ]]; then
		_echo-critical "Key directory must be an absolute path: ${key_directory}"
		return 1
	fi

	if [[ -e "${key_directory}" && ! -d "${key_directory}" ]]; then
		_echo-critical "Key directory path exists but is not a directory: ${key_directory}"
		return 1
	fi

	for file in "${_KEY_FILES[@]}"; do
		if [[ -e "${key_directory}/${file}" ]]; then
			_echo-warning "Key material already exists in ${key_directory}."
			_echo-warning 'Replacing it makes the current passphrase unrecoverable.'
			_echo-warning 'Remove that passphrase from every LUKS volume first.'
			if ! _ask-yes-no "Replace the existing key material in ${key_directory}?"; then
				_echo-warning 'Key creation cancelled.'
				return 1
			fi
			break
		fi
	done

	# Everything, including the cleartext passphrase, is staged in the temporary
	# workspace; the key directory is only touched once the material is verified.
	_workspace-create-directory || return 1
	trap '_workspace-remove-directory' EXIT

	# `tr` discards most of the random bytes, so the passphrase is accumulated
	# chunk by chunk. Process substitution keeps `head` out of the pipeline,
	# so `pipefail` is not tripped by the closed pipe.
	_echo-info 'Generating a random passphrase...'
	while ((${#password} < _PASSWORD_LENGTH)); do
		if ((++attempts > 64)); then
			_echo-critical "Failed to gather ${_PASSWORD_LENGTH} passphrase characters from /dev/urandom."
			return 1
		fi
		password+="$(LC_ALL=C tr -dc "${_PASSWORD_CHARSET}" < <(head -c 4096 /dev/urandom) || true)"
	done
	printf '%s' "${password:0:_PASSWORD_LENGTH}" >|"${_WORKSPACE_DIR}/password.txt" || {
		_echo-critical 'Failed to stage the generated passphrase.'
		return 1
	}
	password=''

	_echo-info 'Generating an initialisation vector...'
	# 16 bytes: the AES block size.
	dd if=/dev/urandom of="${_WORKSPACE_DIR}/iv.dat" bs=16 count=1 status=none || {
		_echo-critical 'Failed to generate the initialisation vector.'
		return 1
	}

	# `aes128cfb`: the mode must be a stream mode, so that the ciphertext keeps
	# the length of the plaintext and needs no padding.
	_echo-info 'Creating the TPM key...'
	tpm2_createprimary \
		--quiet \
		"${_TPM_PRIMARY_TEMPLATE[@]}" \
		--key-context="${_WORKSPACE_DIR}/primary.ctx" ||
		{
			_echo-critical 'Failed to derive the TPM primary key.'
			return 1
		}
	tpm2_create \
		--quiet \
		--parent-context="${_WORKSPACE_DIR}/primary.ctx" \
		--key-algorithm='aes128cfb' \
		--public="${_WORKSPACE_DIR}/key.pub" \
		--private="${_WORKSPACE_DIR}/key.priv" ||
		{
			_echo-critical 'Failed to create the TPM sealing key.'
			return 1
		}

	# Re-derive the parent key from scratch, exactly as `key-print` does, so the
	# material is proven usable after a reboot before anything gets installed.
	rm -f -- "${_WORKSPACE_DIR}/primary.ctx" || return 1
	tpm2_createprimary \
		--quiet \
		"${_TPM_PRIMARY_TEMPLATE[@]}" \
		--key-context="${_WORKSPACE_DIR}/primary.ctx" ||
		{
			_echo-critical 'Failed to re-derive the TPM primary key.'
			return 1
		}
	tpm2_load \
		--quiet \
		--parent-context="${_WORKSPACE_DIR}/primary.ctx" \
		--public="${_WORKSPACE_DIR}/key.pub" \
		--private="${_WORKSPACE_DIR}/key.priv" \
		--key-context="${_WORKSPACE_DIR}/key.ctx" ||
		{
			_echo-critical 'Failed to load the TPM sealing key.'
			return 1
		}

	# The second part of `--iv` is the output IV, which is of no use here.
	_echo-info 'Encrypting the passphrase...'
	tpm2_encryptdecrypt \
		--quiet \
		--key-context="${_WORKSPACE_DIR}/key.ctx" \
		--iv="${_WORKSPACE_DIR}/iv.dat:/dev/null" \
		--output="${_WORKSPACE_DIR}/password.enc" \
		-- "${_WORKSPACE_DIR}/password.txt" ||
		{
			_echo-critical 'Failed to encrypt the passphrase with the TPM.'
			return 1
		}

	_echo-info 'Verifying that the passphrase can be recovered...'
	tpm2_encryptdecrypt \
		--quiet \
		--decrypt \
		--key-context="${_WORKSPACE_DIR}/key.ctx" \
		--iv="${_WORKSPACE_DIR}/iv.dat:/dev/null" \
		--output="${_WORKSPACE_DIR}/password.check" \
		-- "${_WORKSPACE_DIR}/password.enc" ||
		{
			_echo-critical 'Failed to decrypt the passphrase with the TPM.'
			return 1
		}

	# `tpm2_encryptdecrypt` accepts empty input and then silently writes an
	# empty file, so the result is compared byte by byte.
	if ! cmp --quiet -- "${_WORKSPACE_DIR}/password.txt" "${_WORKSPACE_DIR}/password.check"; then
		_echo-critical 'The decrypted passphrase differs from the generated one. Nothing was installed.'
		return 1
	fi

	_echo-info "Installing the key material into '${key_directory}'..."
	install --directory --mode=700 -- "${key_directory}" || {
		_echo-critical "Failed to create the key directory: ${key_directory}"
		return 1
	}

	for file in "${_KEY_FILES[@]}"; do
		install --mode=400 --no-target-directory -- \
			"${_WORKSPACE_DIR}/${file}" "${key_directory}/${file}" ||
			{
				_echo-critical "Failed to install the key file: ${key_directory}/${file}"
				return 1
			}
	done

	_echo-success "TPM-sealed passphrase created in '${key_directory}'."
	_echo-info "Run '${_SCRIPT_INVOKED_BASENAME} key-print' to read the passphrase."
}

readonly -f key-create

# Decrypt the stored passphrase to a file.
#
# Usage: __key-decrypt KEY_DIRECTORY OUTPUT_FILE
__key-decrypt() {
	if [[ $# -ne 2 ]]; then
		_echo-critical "'__key-decrypt' expects exactly two arguments."
		return 1
	fi

	local -r key_directory="$1"
	local -r output_file="$2"
	local file=''
	local tpm_status=''
	local workspace_created=0

	_init-terminate-if-calling-script-is-unprivileged || return 1
	tpm_status="$(_sysinfo_tpm-status)" || return 1
	if [[ ! "${tpm_status}" =~ ^Enabled$ ]]; then
		_echo-critical 'TPM is not enabled.'
		return 1
	fi

	if [[ "${key_directory}" != /* ]]; then
		_echo-critical "Key directory must be an absolute path: ${key_directory}"
		return 1
	fi

	if [[ ! -d "${key_directory}" ]]; then
		_echo-critical "Key directory does not exist: ${key_directory}"
		return 1
	fi

	for file in "${_KEY_FILES[@]}"; do
		if [[ ! -s "${key_directory}/${file}" ]]; then
			_echo-critical "Missing or empty key file: ${key_directory}/${file}"
			return 1
		fi
	done

	if [[ -z "${_WORKSPACE_DIR}" || ! -d "${_WORKSPACE_DIR}" ]]; then
		_workspace-create-directory || return 1
		trap '_workspace-remove-directory' EXIT
		workspace_created=1
	fi

	# Re-derive the parent key from the TPM seed, then load the sealing key.
	tpm2_createprimary \
		--quiet \
		"${_TPM_PRIMARY_TEMPLATE[@]}" \
		--key-context="${_WORKSPACE_DIR}/primary.ctx" ||
		{
			_echo-critical 'Failed to derive the TPM primary key. Is an owner authorisation value set?'
			return 1
		}
	tpm2_load \
		--quiet \
		--parent-context="${_WORKSPACE_DIR}/primary.ctx" \
		--public="${key_directory}/key.pub" \
		--private="${key_directory}/key.priv" \
		--key-context="${_WORKSPACE_DIR}/key.ctx" ||
		{
			_echo-critical 'Failed to load the TPM sealing key. Was it created on this TPM?'
			return 1
		}

	# The second part of `--iv` is the output IV, which is of no use here.
	tpm2_encryptdecrypt \
		--quiet \
		--decrypt \
		--key-context="${_WORKSPACE_DIR}/key.ctx" \
		--iv="${key_directory}/iv.dat:/dev/null" \
		--output="${output_file}" \
		-- "${key_directory}/password.enc" ||
		{
			_echo-critical 'Failed to decrypt the passphrase with the TPM.'
			return 1
		}

	# `tpm2_encryptdecrypt` accepts empty input and then silently writes an
	# empty file, so the result is checked before it is used.
	if [[ ! -s "${output_file}" ]]; then
		_echo-critical 'The TPM produced an empty passphrase.'
		return 1
	fi

	if ((workspace_created)); then
		rm -f -- "${_WORKSPACE_DIR}/primary.ctx" "${_WORKSPACE_DIR}/key.ctx"
	fi
}

readonly -f __key-decrypt

# Check whether a complete TPM-sealed key set exists in KEY_DIRECTORY.
# Prints `Present` or `Missing`.
#
# Usage: __key-files-state KEY_DIRECTORY
__key-files-state() {
	if [[ $# -ne 1 ]]; then
		_echo-critical "'__key-files-state' expects exactly one argument."
		return 1
	fi

	local -r key_directory="$1"
	local file=''

	if [[ "${key_directory}" != /* ]]; then
		_echo-error "Key directory must be an absolute path: ${key_directory}"
		return 1
	fi

	if [[ ! -d "${key_directory}" ]]; then
		printf 'Missing\n'
		return 0
	fi

	for file in "${_KEY_FILES[@]}"; do
		if [[ ! -s "${key_directory}/${file}" ]]; then
			printf 'Missing\n'
			return 0
		fi
	done

	printf 'Present\n'
}

readonly -f __key-files-state

# Decrypt the stored passphrase and print it to standard output.
# A trailing newline is added only when standard output is a terminal, so that
# the byte stream stays exact when it is piped or redirected.
#
# Usage: key-print KEY_DIRECTORY
key-print() {
	if [[ $# -ne 1 ]]; then
		_echo-critical "'key-print' expects exactly one argument."
		return 1
	fi

	local -r key_directory="$1"

	_workspace-create-directory || return 1
	trap '_workspace-remove-directory' EXIT

	__key-decrypt "${key_directory}" "${_WORKSPACE_DIR}/password.txt" || return 1

	cat -- "${_WORKSPACE_DIR}/password.txt" || {
		_echo-critical 'Failed to print the passphrase.'
		return 1
	}

	if [[ -t 1 ]]; then
		printf '\n'
	fi
}

readonly -f key-print

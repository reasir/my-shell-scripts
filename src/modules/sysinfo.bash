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
    dmesg \
|| return 1


# -------------------------------------

# Print whether a TPM 2.0 device is present and accessible: `Enabled` or `Disabled`.
# Reaching it requires root, so this must run after
# `_init-terminate-if-calling-script-is-unprivileged`.
# Return status is only success or failure of the check, not the TPM state.
#
# Usage: _sysinfo_tpm-status
_sysinfo_tpm-status() {
	local device
	local found_device=''
	local status=''
	local -r status_regex='^(Enabled|Disabled)$'

	if [[ $# -ne 0 ]]; then
		_echo-error "'_sysinfo_tpm-status' does not accept arguments."
		return 1
	fi

	for device in '/dev/tpmrm0' '/dev/tpm0'; do
		if [[ -c "${device}" ]]; then
			found_device="${device}"
			if [[ -r "${device}" && -w "${device}" ]]; then
				status='Enabled'
				break
			fi
		fi
	done

	if [[ -z "${status}" ]]; then
		if [[ -n "${found_device}" ]]; then
			_echo-warning "TPM device is present but not accessible: ${found_device}"
		else
			_echo-warning 'TPM device is not present.'
		fi
		status='Disabled'
	fi

	if [[ ! "${status}" =~ ${status_regex} ]]; then
		_echo-error "Unexpected TPM status: ${status}"
		return 1
	fi

	printf '%s\n' "${status}"
	return 0
}
readonly -f _sysinfo_tpm-status

# Print whether UEFI Secure Boot is enabled: `Enabled` or `Disabled`.
# Reaching it requires root, so this must run after
# `_init-terminate-if-calling-script-is-unprivileged`.
# Return status is only success or failure of the check, not the Secure Boot state.
#
# Usage: _sysinfo_secure_boot_status
_sysinfo_secure_boot_status() {
	local status=''
	local sysfs_value=''
	local bootctl_line=''
	local -r status_regex='^(Enabled|Disabled)$'
	local -r sysfs_path='/sys/firmware/efi/secure_boot'

	if [[ $# -ne 0 ]]; then
		_echo-error "'_sysinfo_secure_boot_status' does not accept arguments."
		return 1
	fi

	# Check modern sysfs entry (Kernel >= 5.6)
	if [[ -r "${sysfs_path}" ]]; then
		sysfs_value="$(tr -d '[:space:]' <"${sysfs_path}" 2>/dev/null || true)"
		if [[ "${sysfs_value}" == '1' ]]; then
			status='Enabled'
		else
			_echo-warning "Secure Boot is disabled according to sysfs: ${sysfs_path}"
			status='Disabled'
		fi
	fi

	# Fallback to bootctl
	if [[ -z "${status}" ]] && command -v bootctl >/dev/null 2>&1; then
		bootctl_line="$(bootctl status 2>/dev/null | grep 'Secure Boot' || true)"
		if [[ "${bootctl_line}" == *'Secure Boot: enabled'* ]]; then
			status='Enabled'
		elif [[ -n "${bootctl_line}" ]]; then
			_echo-warning 'Secure Boot is disabled according to bootctl.'
			status='Disabled'
		fi
	fi

	# Fallback to mokutil for older kernels
	if [[ -z "${status}" ]] && command -v mokutil >/dev/null 2>&1; then
		if mokutil --sb-state 2>/dev/null | grep -iq 'SecureBoot enabled'; then
			status='Enabled'
		else
			_echo-warning 'Secure Boot is disabled according to mokutil.'
			status='Disabled'
		fi
	fi

	if [[ -z "${status}" ]]; then
		_echo-warning 'Could not determine Secure Boot status.'
		status='Disabled'
	fi

	if [[ ! "${status}" =~ ${status_regex} ]]; then
		_echo-error "Unexpected Secure Boot status: ${status}"
		return 1
	fi

	printf '%s\n' "${status}"
	return 0
}
readonly -f _sysinfo_secure_boot_status


# Detect, verify and print OS hostname
# On failure (cannot determine or invalid), return 1 with no output.
#
# Usage: _sysinfo-hostname
_sysinfo-hostname() {
    local candidate="" host="" pattern='' label

    # RFC 952 / 1123 style hostname regex (each label 1-63 chars, alnum or hyphen, no leading/trailing hyphen, dot-separated, total <=253)
    pattern='^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?)*$'

    # Helper: validate candidate per pattern and length rules.
    _validate_hostname() {
        local _h="$1"
        # Empty check
        [ -n "$_h" ] || return 1
        # Trim possible trailing dot (common but not strictly needed for hostnames used locally)
        if [ "${_h%?}" != "${_h}" ] && [ "${_h##*.}" = "" ]; then
            _h="${_h%.}"
        fi
        # Length constraint
        [ ${#_h} -le 253 ] || return 1
        # Regex check
        if ! [[ $_h =~ $pattern ]]; then
            return 1
        fi
        # Each label length (defense in depth)
        IFS='.' read -r -a label <<<"$_h"
        for l in "${label[@]}"; do
            [ ${#l} -ge 1 ] && [ ${#l} -le 63 ] || return 1
        done
        printf '%s' "$_h"
        return 0
    }

    # Source 1: /proc/sys/kernel/hostname (fast, single read)
    if [ -r /proc/sys/kernel/hostname ]; then
        candidate=$(tr -d '\r' </proc/sys/kernel/hostname 2>/dev/null | head -n1 || true)
    fi

    # Source 2: hostname command (avoid subshell injection, path hardening)
    if [ -z "$candidate" ] || ! _validate_hostname "$candidate" >/dev/null 2>&1; then
        if command -v hostname >/dev/null 2>&1; then
            candidate=$(command hostname 2>/dev/null | tr -d '\r' | head -n1 || true)
        fi
    fi

    # Source 3: hostnamectl --static (systemd systems)
    if [ -z "$candidate" ] || ! _validate_hostname "$candidate" >/dev/null 2>&1; then
        if command -v hostnamectl >/dev/null 2>&1; then
            candidate=$(hostnamectl --static 2>/dev/null | tr -d '\r' | head -n1 || true)
        fi
    fi

    # Source 4: /etc/hostname file
    if [ -z "$candidate" ] || ! _validate_hostname "$candidate" >/dev/null 2>&1; then
        if [ -r /etc/hostname ]; then
            candidate=$(tr -d '\r' </etc/hostname 2>/dev/null | head -n1 || true)
        fi
    fi

    # Final validation & sanitation
    if host=$(_validate_hostname "$candidate" 2>/dev/null); then
        :
    else
        return 1
    fi

    # Echo canonical lowercase (optional normalization)
    printf '%s\n' "${host,,}"
    return 0
}
readonly -f _sysinfo-hostname

# Derive a human-friendly OS name safely.
# On failure (cannot determine or invalid), return 1 with no output.
#
# Usage: _sysinfo-os-name
_sysinfo-os-name() {
    local os="" pattern
    pattern='^[A-Za-z0-9][A-Za-z0-9 .,_()/+-]{0,127}$'

    _extract_pretty_name() {
        local _file="$1" _l _val
        [ -r "$1" ] || return 1
        while IFS= read -r _l; do
            case "$_l" in
            PRETTY_NAME=*)
                _val=${_l#PRETTY_NAME=}
                # Strip surrounding quotes only if BOTH leading & trailing quotes present
                if [ "${_val#\"}" != "$_val" ] && [ "${_val%\"}" != "$_val" ]; then
                    _val=${_val#\"}
                    _val=${_val%\"}
                fi
                _val=${_val//$'\r'/}
                printf '%s' "$_val"
                return 0
                ;;
            esac
        done <"$1"
        return 1
    }

    [ -n "$os" ] || os=$(_extract_pretty_name /etc/os-release 2>/dev/null || true)
    [ -n "$os" ] || os=$(_extract_pretty_name /usr/lib/os-release 2>/dev/null || true)
    if [ -z "$os" ] && command -v uname >/dev/null 2>&1; then
        os=$(uname -s 2>/dev/null || true)
    fi

    if [ -n "$os" ]; then
        os="${os#"${os%%[![:space:]]*}"}"
        os="${os%"${os##*[![:space:]]}"}"
        while [[ $os == *"  "* ]]; do os=${os//  / }; done
        os=${os//[$'\001'-$'\037'$'\177']/}
    fi

    if [ -n "$os" ] && [ ${#os} -le 128 ] && [[ $os =~ $pattern ]]; then
        printf '%s\n' "$os"
        return 0
    fi
    return 1
}
readonly -f _sysinfo-os-name


# Output current local time in strict format YYYY-MM-DD HH:MM
# Returns 0 and prints the timestamp if successful, otherwise returns 1 with no output.
_sysinfo_current_time_local() {
    local fmt='%Y-%m-%d %H:%M' re='^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}$'
    local out=""

    # Ensure 'date' is present
    command -v date >/dev/null 2>&1 || return 1

    out=$({ LC_ALL=C date "+$fmt" 2>/dev/null || true; })
    out=${out//$'\r'/}
    out=${out//$'\n'/}
    if [ ${#out} -eq 16 ] && [[ $out =~ $re ]]; then
        printf '%s\n' "$out"
        return 0
    fi
    return 1
}
readonly -f _sysinfo_current_time_local


# Output current UTC time in strict format YYYY-MM-DD HH:MM
# Returns 0 and prints the timestamp if successful, otherwise returns 1 with no output.
_sysinfo_current_time_utc() {
    local fmt='%Y-%m-%d %H:%M' re='^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}$'
    local out=""

    # Ensure 'date' is present
    command -v date >/dev/null 2>&1 || return 1

    out=$({ LC_ALL=C date -u "+$fmt" 2>/dev/null || true; })
    out=${out//$'\r'/}
    out=${out//$'\n'/}
    if [ ${#out} -eq 16 ] && [[ $out =~ $re ]]; then
        printf '%s\n' "$out"
        return 0
    fi
    return 1
}
readonly -f _sysinfo_current_time_utc


# Output OS installation time in strict format YYYY-MM-DD HH:MM.
# Tries ext filesystem creation time, RPM base-package install time,
# pacman.log, then machine-id/root birth time.
# Probe pipelines are optional and must not abort under errexit/pipefail.
# Returns 0 and prints the timestamp if successful, otherwise returns 1 with no output.
#
# Usage: _sysinfo_os_install_date
_sysinfo_os_install_date() {
	local raw_date=''
	local formatted_date=''
	local root_device=''
	local install_epoch=''
	local -r date_regex='^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}$'
	local -r epoch_regex='^[1-9][0-9]*$'

	if [[ $# -ne 0 ]]; then
		_echo-error "'_sysinfo_os_install_date' does not accept arguments."
		return 1
	fi

	if ! command -v date >/dev/null 2>&1; then
		_echo-error "Required command not found: date"
		return 1
	fi

	# Method 1: ext2/3/4 filesystem creation time
	if command -v tune2fs >/dev/null 2>&1 && command -v df >/dev/null 2>&1; then
		root_device="$(df -P / 2>/dev/null | awk 'END { print $1 }' || true)"
		if [[ -n "${root_device}" && -b "${root_device}" ]]; then
			raw_date="$(tune2fs -l "${root_device}" 2>/dev/null | grep 'Filesystem created:' | sed 's/Filesystem created: *//' || true)"
			if [[ -n "${raw_date}" ]]; then
				formatted_date="$(LC_ALL=C date -d "${raw_date}" +'%Y-%m-%d %H:%M' 2>/dev/null || true)"
			fi
		fi
	fi

	# Method 2: RPM base-package install time
	if [[ -z "${formatted_date}" ]] && command -v rpm >/dev/null 2>&1; then
		install_epoch="$(rpm -q --qf '%{INSTALLTIME}' setup 2>/dev/null || true)"
		if [[ ! "${install_epoch}" =~ ${epoch_regex} ]]; then
			install_epoch="$(rpm -q --qf '%{INSTALLTIME}' basesystem 2>/dev/null || true)"
		fi
		if [[ ! "${install_epoch}" =~ ${epoch_regex} ]]; then
			install_epoch="$(rpm -q --qf '%{INSTALLTIME}' filesystem 2>/dev/null || true)"
		fi
		if [[ "${install_epoch}" =~ ${epoch_regex} ]]; then
			formatted_date="$(LC_ALL=C date -d "@${install_epoch}" +'%Y-%m-%d %H:%M' 2>/dev/null || true)"
		fi
	fi

	# Method 3: Pacman log (Arch Linux)
	if [[ -z "${formatted_date}" && -r /var/log/pacman.log ]]; then
		raw_date="$(head -n 1 /var/log/pacman.log | grep -oP '\[\K[^]]+' | sed 's/T/ /' || true)"
		if [[ -n "${raw_date}" ]]; then
			formatted_date="$(LC_ALL=C date -d "${raw_date}" +'%Y-%m-%d %H:%M' 2>/dev/null || true)"
		fi
	fi

	# Method 4: birth time of machine-id or root
	if [[ -z "${formatted_date}" ]] && command -v stat >/dev/null 2>&1; then
		install_epoch="$(stat -c '%W' /etc/machine-id 2>/dev/null || true)"
		if [[ ! "${install_epoch}" =~ ${epoch_regex} ]]; then
			install_epoch="$(stat -c '%W' / 2>/dev/null || true)"
		fi
		if [[ "${install_epoch}" =~ ${epoch_regex} ]]; then
			formatted_date="$(LC_ALL=C date -d "@${install_epoch}" +'%Y-%m-%d %H:%M' 2>/dev/null || true)"
		fi
	fi

	formatted_date="${formatted_date//$'\r'/}"
	formatted_date="${formatted_date//$'\n'/}"

	if [[ ${#formatted_date} -eq 16 && "${formatted_date}" =~ ${date_regex} ]]; then
		printf '%s\n' "${formatted_date}"
		return 0
	fi

	_echo-error 'Could not determine a valid system installation date.'
	return 1
}
readonly -f _sysinfo_os_install_date


_sysinfo_latest_initramfs_date() {
    local initramfs_epoch initramfs_date
    local -r date_regex='^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}$'

    initramfs_epoch=$(find /boot -maxdepth 1 -name "initramfs-*.img" -printf "%T@\n" 2>/dev/null | sort -nr | head -n1)

    if [[ -z $initramfs_epoch ]]; then
        _echo-error "Failed to determine latest initramfs epoch time."
        return 1
    else
        initramfs_date=$(/usr/bin/date -d "@${initramfs_epoch%.*}" '+%F %R' 2>/dev/null || true)
        if [[ -z $initramfs_date ]] || [[ ! $initramfs_date =~ $date_regex ]]; then
            _echo-error "Failed to determine latest initramfs date."
            return 1
        fi
    fi

    echo "$initramfs_date"
    return 0
}
readonly -f _sysinfo_latest_initramfs_date


# Output kernel build time in strict format YYYY-MM-DD HH:MM.
# Prefers the compile timestamp from uname -v / /proc/version.
# Falls back to vmlinuz mtime, then in-tree module mtime.
# Does not use /lib/modules/*/extra (out-of-tree / NVIDIA akmods).
# Probe pipelines are optional and must not abort under errexit/pipefail.
# Returns 0 and prints the timestamp if successful, otherwise returns 1 with no output.
#
# Usage: _sysinfo_kernel_build_date
_sysinfo_kernel_build_date() {
	local raw_date=''
	local formatted_date=''
	local kernel_epoch=''
	local version_line=''
	local -r date_regex='^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}$'
	local -r epoch_regex='^[1-9][0-9]*(\.[0-9]+)?$'
	local -r uname_date_regex='([A-Z][a-z][a-z] [A-Z][a-z][a-z] [ 0-9][0-9] [0-9]{2}:[0-9]{2}:[0-9]{2} [A-Z]+ [0-9]{4})'

	if [[ $# -ne 0 ]]; then
		_echo-error "'_sysinfo_kernel_build_date' does not accept arguments."
		return 1
	fi

	if ! command -v date >/dev/null 2>&1; then
		_echo-error "Required command not found: date"
		return 1
	fi

	# Method 1: compile timestamp baked into the running kernel
	if command -v uname >/dev/null 2>&1; then
		version_line="$(uname -v 2>/dev/null || true)"
	fi
	if [[ -z "${version_line}" && -r /proc/version ]]; then
		version_line="$(tr -d '\r' </proc/version 2>/dev/null || true)"
	fi
	if [[ -n "${version_line}" && "${version_line}" =~ ${uname_date_regex} ]]; then
		raw_date="${BASH_REMATCH[1]}"
		formatted_date="$(LC_ALL=C date -d "${raw_date}" +'%Y-%m-%d %H:%M' 2>/dev/null || true)"
	fi

	# Method 2: latest non-rescue vmlinuz mtime
	if [[ -z "${formatted_date}" ]] && command -v find >/dev/null 2>&1; then
		kernel_epoch="$(
			{
				find /boot -maxdepth 1 -name 'vmlinuz-*' ! -name '*rescue*' -printf '%T@\n' 2>/dev/null
				find /lib/modules -maxdepth 2 -name vmlinuz -printf '%T@\n' 2>/dev/null
			} | sort -nr | head -n1 || true
		)"
		if [[ "${kernel_epoch}" =~ ${epoch_regex} ]]; then
			formatted_date="$(LC_ALL=C date -d "@${kernel_epoch%.*}" +'%Y-%m-%d %H:%M' 2>/dev/null || true)"
		fi
	fi

	# Method 3: latest in-tree kernel module mtime (.ko and compressed variants)
	if [[ -z "${formatted_date}" ]] && command -v find >/dev/null 2>&1; then
		kernel_epoch="$(
			find /lib/modules -path '*/kernel/*' \( \
				-name '*.ko' -o \
				-name '*.ko.xz' -o \
				-name '*.ko.gz' -o \
				-name '*.ko.zst' \
			\) -printf '%T@\n' 2>/dev/null | sort -nr | head -n1 || true
		)"
		if [[ "${kernel_epoch}" =~ ${epoch_regex} ]]; then
			formatted_date="$(LC_ALL=C date -d "@${kernel_epoch%.*}" +'%Y-%m-%d %H:%M' 2>/dev/null || true)"
		fi
	fi

	formatted_date="${formatted_date//$'\r'/}"
	formatted_date="${formatted_date//$'\n'/}"

	if [[ ${#formatted_date} -eq 16 && "${formatted_date}" =~ ${date_regex} ]]; then
		printf '%s\n' "${formatted_date}"
		return 0
	fi

	_echo-error 'Failed to determine latest kernel build date.'
	return 1
}
readonly -f _sysinfo_kernel_build_date
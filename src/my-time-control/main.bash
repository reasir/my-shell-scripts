#!/usr/bin/env bash

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
	printf 'CRITICAL ERROR: This script must be sourced from a file, not executed directly.\n' >&2
	exit 1
fi

_script-read-current-timezone() {
	timedatectl show --property=Timezone --value
}

_script-read-current-offset-minutes() {
	local offset
	local sign
	local hours
	local minutes
	local total_minutes

	offset="$(date '+%z')"

	if [[ ! "${offset}" =~ ^([+-])([0-9]{2})([0-9]{2})$ ]]; then
		_echo-critical "Failed to parse current UTC offset: ${offset}"
		return 1
	fi

	sign="${BASH_REMATCH[1]}"
	hours=$((10#${BASH_REMATCH[2]}))
	minutes=$((10#${BASH_REMATCH[3]}))
	total_minutes=$((hours * 60 + minutes))

	if [[ "${sign}" == '-' ]]; then
		total_minutes=$((-total_minutes))
	fi

	printf '%d\n' "${total_minutes}"
}

_script-parse-offset-hours() {
	local -r timezone="$1"
	local sign
	local hours

	case "${timezone}" in
	Etc/GMT | Etc/GMT0 | Etc/GMT+0 | Etc/GMT-0)
		printf '0\n'
		return 0
		;;
	esac

	if [[ ! "${timezone}" =~ ^Etc/GMT([+-])([0-9]{1,2})$ ]]; then
		_echo-critical "Current timezone must match the pattern Etc/GMT*: ${timezone}"
		return 1
	fi

	sign="${BASH_REMATCH[1]}"
	hours="${BASH_REMATCH[2]}"

	if [[ "${sign}" == '+' ]]; then
		printf '%d\n' "$((-hours))"
		return 0
	fi

	printf '%d\n' "${hours}"
}

_script-format-timezone() {
	local -r offset_hours="$1"
	local absolute_hours

	if ((offset_hours == 0)); then
		printf 'Etc/GMT\n'
		return 0
	fi

	if ((offset_hours > 0)); then
		printf 'Etc/GMT-%d\n' "${offset_hours}"
		return 0
	fi

	absolute_hours=$((-offset_hours))
	printf 'Etc/GMT+%d\n' "${absolute_hours}"
}

_script-round-offset-minutes-to-hours() {
	local -r offset_minutes="$1"
	local absolute_offset_minutes
	local absolute_offset_hours
	local difference_minutes
	local rounded_offset_hours

	absolute_offset_minutes=$((offset_minutes < 0 ? -offset_minutes : offset_minutes))
	absolute_offset_hours=$(((absolute_offset_minutes + 30) / 60))
	difference_minutes=$((absolute_offset_minutes - absolute_offset_hours * 60))
	difference_minutes=$((difference_minutes < 0 ? -difference_minutes : difference_minutes))
	rounded_offset_hours="${absolute_offset_hours}"

	if ((difference_minutes > 1)); then
		_echo-critical "Current UTC offset cannot be represented by an Etc/GMT timezone within one minute: ${offset_minutes} minutes."
		return 1
	fi

	if ((offset_minutes < 0)); then
		rounded_offset_hours=$((-absolute_offset_hours))
	fi

	if ((rounded_offset_hours < -12 || rounded_offset_hours > 14)); then
		_echo-critical "Current UTC offset is outside the Etc/GMT range: ${rounded_offset_hours} hours."
		return 1
	fi

	printf '%d\n' "${rounded_offset_hours}"
}


_script-advance-one-hour() {
	local current_timezone
	local current_offset_hours
	local next_offset_hours
	local target_timezone

	current_timezone="$(_script-read-current-timezone)"
	current_offset_hours="$(_script-parse-offset-hours "${current_timezone}")" || return 1
	next_offset_hours=$((current_offset_hours + 1))
	target_timezone="$(_script-format-timezone "${next_offset_hours}")"

	if [[ "${target_timezone}" == 'Etc/GMT-15' ]]; then
		_echo-critical "Cannot advance one more hour from ${current_timezone}; no matching Etc/GMT timezone exists."
		return 1
	fi

	_main "${current_timezone}" "${target_timezone}"
}

_script-retard-one-hour() {
	local current_timezone
	local current_offset_hours
	local next_offset_hours
	local target_timezone

	current_timezone="$(_script-read-current-timezone)"
	current_offset_hours="$(_script-parse-offset-hours "${current_timezone}")" || return 1
	next_offset_hours=$((current_offset_hours - 1))
	target_timezone="$(_script-format-timezone "${next_offset_hours}")"

	if [[ "${target_timezone}" == 'Etc/GMT+13' ]]; then
		_echo-critical "Cannot retard one more hour from ${current_timezone}; no matching Etc/GMT timezone exists."
		return 1
	fi

	_main "${current_timezone}" "${target_timezone}"
}

_script-convert-to-utc() {
	local current_timezone
	local current_offset_minutes
	local target_offset_hours
	local target_timezone

	current_timezone="$(_script-read-current-timezone)"
	current_offset_minutes="$(_script-read-current-offset-minutes)" || return 1
	target_offset_hours="$(_script-round-offset-minutes-to-hours "${current_offset_minutes}")" || return 1
	target_timezone="$(_script-format-timezone "${target_offset_hours}")"

	_main "${current_timezone}" "${target_timezone}"
}

_main() {
	local -r arguments_count=$#
	local -r current_timezone="${1:-}"
	local -r target_timezone="${2:-}"

	if ((arguments_count != 2)); then
		_echo-critical 'Expected current and target timezones'
		return 1
	fi

	if [[ "${current_timezone}" == "${target_timezone}" ]]; then
		_echo-info "Timezone is already ${target_timezone}."
		return 0
	fi

	if ! _ask-yes-no "Change timezone from ${current_timezone} to ${target_timezone}?"; then
		_echo-warning 'Timezone change cancelled.'
		return 1
	fi

	_echo-info "Setting timezone to ${target_timezone}..."
	sudo timedatectl set-timezone "${target_timezone}"
	_echo-success "Timezone changed from ${current_timezone} to ${target_timezone}."
}
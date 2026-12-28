#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

appname_is_valid() {
	local -u APPNAME=${1-}
	if [[ ${APPNAME-} == *":" ]]; then
		APPNAME="${APPNAME%:*}"
	elif [[ ${APPNAME-} == ":"* ]]; then
		APPNAME="${APPNAME#:*}"
	fi
	if [[ ${APPNAME} =~ ^[A-Z][A-Z0-9]*(__[A-Z0-9]+)?$ ]]; then
		local -a InvalidInstanceNames=(
			CONTAINER
			DEVICE
			DEVICES
			ENABLED
			ENVIRONMENT
			HOSTNAME
			IP
			PORT
			NETWORK
			RESTART
			STORAGE
			STORAGE2
			STORAGE3
			STORAGE4
			TAG
		)
		local InvalidInstanceNamesRegex
		{
			IFS='|'
			InvalidInstanceNamesRegex="${InvalidInstanceNames[*]}"
		}
		local -u InstanceName
		run_script 'appname_to_instancename_into' InstanceName "${APPNAME}"
		[[ ! ${InstanceName} =~ ^(${InvalidInstanceNamesRegex})$ ]]
		return
	fi
	false
	return
}

test_appname_is_valid() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local -a Test=(
		SONARR valid
		Sonarr valid
		SONARR_4K invalid
		SONARR__4K valid
		"SONARR 4K" invalid
		"SONARR:" valid
		SONARR__TAG invalid
		SONARR__IP invalid
		SONARR__PORT invalid
		SONARR__STAGE valid
		SONARR__PORTAL valid
	)
	run_unit_tests_pipe "App" "Notice" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			local Result='invalid'
			if run_script 'appname_is_valid' "${Test[i]}"; then
				Result='valid'
			fi
			printf '%s\n' \
				"${Test[i]}" \
				"${Test[i + 1]}" \
				"${Result}"
		done
	)
}

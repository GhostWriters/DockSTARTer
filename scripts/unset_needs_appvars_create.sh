#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare timestamps_folder="${TIMESTAMPS_FOLDER:?}/appvars_create"

# shellcheck disable=SC2317  # Don't warn about unreachable commands in this function
unset_needs_appvars_create() {
	if [[ ! -d ${timestamps_folder} ]]; then
		mkdir -p "${timestamps_folder}"
		run_script 'set_permissions' "${timestamps_folder}"
	fi

	if [[ $# -eq 0 ]]; then
		# BULK UNSET
		# 1. Record Global .env state
		cp -a "${COMPOSE_ENV}" "${timestamps_folder}/$(basename "${COMPOSE_ENV}")"

		# 2. Record Added Apps List
		local -a AddedApps
		run_script 'app_list_added_into_array' AddedApps
		printf '%s\n' "${AddedApps[@]-}" > "${timestamps_folder}/AddedApps"

		# 3. Record app-specific .env state for all added apps
		for AppName in "${AddedApps[@]-}"; do
			if [[ -z ${AppName} ]]; then
				continue
			fi
			local -a AppEnvFiles
			run_script 'appvars_filepaths_into' AppEnvFiles "${AppName}"
			local AppEnvFile
			for AppEnvFile in "${AppEnvFiles[@]}"; do
				if [[ -f ${AppEnvFile} ]]; then
					cp -a "${AppEnvFile}" "${timestamps_folder}/$(basename "${AppEnvFile}")"
				fi
			done
		done

		# 4. Create LastSynced sentinel
		touch "${timestamps_folder}/LastSynced"
		return
	fi

	# PRECISE UNSET
	for AppName in "$@"; do
		local -u APPNAME=${AppName^^}
		touch "${timestamps_folder}/LastSynced_${APPNAME}"
		# Also update the timestamps of its .env.app.* files
		local -a AppEnvFiles
		run_script 'appvars_filepaths_into' AppEnvFiles "${AppName}"
		local AppEnvFile
		for AppEnvFile in "${AppEnvFiles[@]}"; do
			if [[ -f ${AppEnvFile} ]]; then
				cp -a "${AppEnvFile}" "${timestamps_folder}/$(basename "${AppEnvFile}")"
			fi
		done
	done
}

test_unset_needs_appvars_create() {
	warn "CI does not test unset_needs_appvars_create."
}

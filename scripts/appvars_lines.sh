#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=(
	grep
)

appvars_lines() {
	# Return all lines in `.env` file for app APPNAME
	# If APPNAME ends in a ':', returns all lines in `.env.app.appname'
	# If APPNAME is empty, return all lines in `.env` file that are not for an app
	local -u APPNAME=${1-}
	local VAR_FILE=${2:-$COMPOSE_ENV}

	if [[ -z ${APPNAME} ]]; then
		# Every line that isn't listed for one of the referenced apps
		local -a ReferencedApps
		run_script 'app_list_referenced_into_array' ReferencedApps
		local VAR_REGEX
		VAR_REGEX="$(
			IFS='|'
			echo "${ReferencedApps[*]^^}"
		)"
		if [[ -n ${VAR_REGEX} ]]; then
			local APP_VARS_REGEX="^\s*(?:${VAR_REGEX})__(?![A-Za-z0-9]+__)\w+\s*="
			${GREP} -v -P '^\s*$|^\s*\#' "${VAR_FILE}" | ${GREP} --color=never -v -P "${APP_VARS_REGEX}" || true
		else
			${GREP} --color=never -v -P '^\s*$|^\s*\#' "${VAR_FILE}" || true
		fi
	elif [[ ${APPNAME} == *":"* ]]; then
		# APPNAME is in the form of "APPNAME:", list all variable lines in "appname.env"
		APPNAME=${APPNAME%%:*}
		run_script 'app_env_file_into' VAR_FILE "${APPNAME}"
		run_script 'env_lines' "${VAR_FILE}"
	else
		# Search for all variables for app "APPNAME"
		local VAR_REGEX="${APPNAME}__(?![A-Za-z0-9]+__)\w+"
		local APP_VARS_REGEX="^\s*${VAR_REGEX}\s*="
		${GREP} --color=never -P "${APP_VARS_REGEX}" "${VAR_FILE}" || true
	fi
}

test_appvars_lines() {
	notice "[WATCHTOWER]"
	run_script 'appvars_lines' WATCHTOWER
	notice "[RADARR__4K]"
	run_script 'appvars_lines' RADARR__4K
	notice "[WATCHTOWER:]"
	run_script 'appvars_lines' WATCHTOWER:
	notice "[RADARR__4K:]"
	run_script 'appvars_lines' RADARR__4K:
	notice "[]"
	run_script 'appvars_lines' ''
	#warn "CI does not test appvars_lines."
}

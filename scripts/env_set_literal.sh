#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=(
	sed
)

env_set_literal() {
	# env_set_literal SET_VAR NEW_VAL [VAR_FILE]
	# env_set_literal APPNAME:SET_VAR NEW_VAL
	#
	# Sets the variable "SET_VAR"  If no "VAR_FILE" is given, uses the global .env file
	# If "APPNAME:" is provided, sets the variable in ".env.app.appname"
	local SET_VAR=${1-}
	local NEW_VAL=${2-}
	local VAR_FILE=${3:-$COMPOSE_ENV}

	if ! run_script 'varname_is_valid' "${SET_VAR}"; then
		error "'{{|Var|}}${SET_VAR}{{[-]}}' is an invalid variable name."
		return
	fi

	if [[ ${SET_VAR} == *":"* ]]; then
		# SET_VAR is in the form of "APPNAME:VARIABLE", set new file to use
		local APPNAME=${SET_VAR%%:*}
		run_script 'app_env_file_into' VAR_FILE "${APPNAME}"
		SET_VAR=${SET_VAR#"${APPNAME}:"}
	fi
	if [[ ! -f ${VAR_FILE} ]]; then
		# VAR_FILE does not exist, create it
		touchfile "${VAR_FILE}"
	fi
	# The second command ends the last line with a newline if it has none
	# shellcheck disable=SC1003,SC2016 # The $ and \ are for sed.
	${SED} -i -e "/^\s*${SET_VAR}\s*=/d" -e '$a\' "${VAR_FILE}" || true
	echo "${SET_VAR}=${NEW_VAL}" >> "${VAR_FILE}" ||
		fatal \
			"Failed to set {{|Var|}}${SET_VAR}=${NEW_VAL}{{[-]}}" \
			"Failing command: {{|FailingCommand|}} echo \"${SET_VAR}=${NEW_VAL}\" >> \"${VAR_FILE}\""
}

test_env_set_literal() {
	run_script 'appvars_create' WATCHTOWER
	run_script 'env_set_literal' WATCHTOWER__ENABLED false
	run_script 'env_set_literal' WATCHTOWER:WATCHTOWER_NOTIFICATIONS newvalue
	run_script 'env_get_literal' WATCHTOWER__ENABLED
	run_script 'env_get_literal' WATCHTOWER:WATCHTOWER_NOTIFICATIONS
	run_script 'appvars_purge' WATCHTOWER
}

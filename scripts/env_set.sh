#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=(
	sed
)

env_set() {
	# env_set SET_VAR NEW_VAL [VAR_FILE]
	# env_set APPNAME:SET_VAR NEW_VAL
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

	_env_set_quote_ NEW_VAL "${NEW_VAL}"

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

# Sets OutVar to Value as Compose has to find it in a .env file. In single
# quotes nothing but a \' means something else. Double quotes read better with
# an apostrophe in the value, if there's nothing that would mean something in
# those. Mirrors DockSTARTer2's quoteValue (internal/appenv/set.go).
_env_set_quote_() {
	local -n _esq_out_="${1}"
	local _esq_Value_=${2-}
	if [[ ${_esq_Value_} == *$'\\' ]]; then
		# It would take the quote after it for part of the value, unless there's none
		if [[ ${_esq_Value_} != *[$' \t"\'$#']* ]]; then
			_esq_out_="${_esq_Value_}"
			return
		fi
		_esq_Value_=${_esq_Value_//\\/\\\\}
		_esq_Value_=${_esq_Value_//\"/\\\"}
		_esq_Value_=${_esq_Value_//\$/\\\$}
		_esq_out_="\"${_esq_Value_}\""
	elif [[ ${_esq_Value_} != *"'"* ]]; then
		_esq_out_="'${_esq_Value_}'"
	elif [[ ${_esq_Value_} != *[$'"\\$']* ]]; then
		_esq_out_="\"${_esq_Value_}\""
	else
		_esq_Value_=${_esq_Value_//\'/\\\'}
		_esq_out_="'${_esq_Value_}'"
	fi
}

test_env_set() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local -i result=0
	# shellcheck disable=SC1003,SC2016 # The values have backslashes and $ as they are.
	local -a Test=(
		'' "''"
		'plain' "'plain'"
		'two words' "'two words'"
		'a$b#c"d&e' "'a\$b#c\"d&e'"
		"It's" "\"It's\""
		'It'"'"'s $5' "'It\\'s \$5'"
		'C:\Data\me' "'C:\\Data\\me'"
		'C:\' 'C:\'
		'C:\My $1 "Files"\' '"C:\\My \$1 \"Files\"\\"'
	)
	run_unit_tests_pipe "Var" "Var" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			local Result
			_env_set_quote_ Result "${Test[i]}"
			printf '%s\n' \
				"${Test[i]}" \
				"${Test[i + 1]}" \
				"${Result}"
		done
	)
	result=$?

	local VarFile Expected
	VarFile=$(mktemp -t "${APPLICATION_NAME}.${FUNCNAME[0]}.VarFile.XXXXXXXXXX")
	printf "Var_01='1'\nVar_02='2'" > "${VarFile}"
	run_script 'env_set' Var_01 3 "${VarFile}"
	Expected=$'Var_02=\'2\'\nVar_01=\'3\''
	if [[ $(cat "${VarFile}") != "${Expected}" ]]; then
		error "A file without a final newline became:" "$(cat "${VarFile}")"
		result=1
	fi
	rm -f "${VarFile}"

	run_script 'appvars_create' WATCHTOWER
	run_script 'env_set' WATCHTOWER__ENABLED false
	run_script 'env_set' WATCHTOWER:WATCHTOWER_NOTIFICATIONS newvalue
	run_script 'env_get' WATCHTOWER__ENABLED
	run_script 'env_get' WATCHTOWER:WATCHTOWER_NOTIFICATIONS
	run_script 'appvars_purge' WATCHTOWER
	return ${result}
}

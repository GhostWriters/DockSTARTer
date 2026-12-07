#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=()

env_get_into() {
	# env_get_into OutVar VarName [VarFile]
	# env_get_into OutVar APPNAME:VarName
	#
	# Returns the variable "VarName" If no "VarFile" is given, uses the global .env file
	# If "APPNAME:" is provided, gets variable from ".env.app.appname"
	local -n _egi_out_="${1}"
	assert_nameref_is_string "${1}"
	local _egi_VarName_=${2-}
	local _egi_VarFile_=${3:-$COMPOSE_ENV}

	if ! run_script 'varname_is_valid' "${_egi_VarName_}"; then
		error "{{[cyan]}}${_egi_VarName_}{{[-]}} is an invalid variable name."
		return
	fi

	if [[ ${_egi_VarName_} =~ ^[A-Za-z0-9_]+: ]]; then
		# VarName is in the form of "APPNAME:VARIABLE", set new file to use
		local _egi_APPNAME_=${_egi_VarName_%%:*}
		run_script 'app_env_file_into' _egi_VarFile_ "${_egi_APPNAME_}"
		_egi_VarName_=${_egi_VarName_#"${_egi_APPNAME_}:"}
	fi
	if [[ -e ${_egi_VarFile_} ]]; then
		local _egi_Value_
		run_script 'env_get_literal_into' _egi_Value_ "${_egi_VarName_}" "${_egi_VarFile_}"
		_egi_parse_value_ _egi_out_ "${_egi_Value_}"
	else
		# VarFile does not exist, give a warning
		warn "File '{{|File|}}${_egi_VarFile_}{{[-]}}' does not exist."
	fi
}

# Sets OutVar to the value in a .env line's literal (everything after its
# first =), ending where Compose ends it: a quoted value at its first matching
# quote that a backslash doesn't escape (a backslash escapes the character
# after it, so "\\" is one escaped backslash), or an unquoted one at " #",
# with trailing whitespace trimmed. Backslashes are kept as written. Mirrors
# DockSTARTer2's ParseValue (internal/appenv/get.go).
_egi_parse_value_() {
	local -n _egipv_out_="${1}"
	local _egipv_Value_=${2-}
	_egipv_Value_="${_egipv_Value_#"${_egipv_Value_%%[![:space:]]*}"}"

	local _egipv_Quote_="${_egipv_Value_:0:1}"
	if [[ ${#_egipv_Value_} -ge 2 && (${_egipv_Quote_} == "'" || ${_egipv_Quote_} == '"') ]]; then
		local -i _egipv_i_
		local _egipv_Char_ _egipv_Escaped_=''
		for ((_egipv_i_ = 1; _egipv_i_ < ${#_egipv_Value_}; _egipv_i_++)); do
			_egipv_Char_="${_egipv_Value_:_egipv_i_:1}"
			if [[ -n ${_egipv_Escaped_} ]]; then
				_egipv_Escaped_=''
			elif [[ ${_egipv_Char_} == $'\\' ]]; then
				_egipv_Escaped_='Y'
			elif [[ ${_egipv_Char_} == "${_egipv_Quote_}" ]]; then
				_egipv_out_="${_egipv_Value_:1:_egipv_i_-1}"
				return
			fi
		done
	fi

	if [[ ${_egipv_Value_} == *" #"* ]]; then
		_egipv_Value_="${_egipv_Value_%%" #"*}"
	fi
	_egipv_out_="${_egipv_Value_%"${_egipv_Value_##*[![:space:]]}"}"
}

test_env_get_into() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local -i result=0
	local -a Test=(
		Var_01 "Var_01='Value'" Value
		Var_02 "    Var_02='Value'" Value
		Var_03 "Var_03  ='Value'" Value
		Var_04 "    Var_04  ='Value'" Value
		Var_05 "Var_05=  'Value'" Value
		Var_06 "Var_06='Value'# Comment # kljkl" Value
		Var_07 "    Var_07='Value' # Comment" Value
		Var_08 "Var_08  ='Value' # Comment" Value
		Var_09 "    Var_09  ='Value' # Comment" Value
		Var_10 "Var_10=  'Value' # Comment" Value
		Var_11 "Var_11=  Value# Not a Comment" "Value# Not a Comment"
		Var_12 "Var_12=  '#Value' # Comment" "#Value"
		Var_13 "Var_13=  #Value# Not a Comment" "#Value# Not a Comment"
		Var_14 "Var_14=  'Va#lue' # Comment" "Va#lue"
		Var_15 "Var_15=  Va# lue# Not a Comment" "Va# lue# Not a Comment"
		Var_16 "Var_16=  Va# lue # Comment" "Va# lue"
		Var_17 "Var_17='hotio'   # It's a comment" hotio
		Var_18 "Var_18=''   # Blank uses the template's default image" ""
		Var_19 'Var_19="Va\"lue" # A "quoted" comment' 'Va\"lue'
		Var_20 "Var_20='It\\'s' # A comment" "It\\'s"
		Var_21 "Var_21='Value" "'Value"
		Var_22 "Var_22=Va  lue" "Va  lue"
		Var_23 "Var_23='C:\\\\' # It's a comment" $'C:\\\\'
		Var_24 "Var_24='a\\\\\\'b' # It's a comment" "a\\\\\\'b"
		Var_25 $'Var_25=Value\r' Value
	)
	VarFile=$(mktemp -t "${APPLICATION_NAME}.${FUNCNAME[0]}.VarFile.XXXXXXXXXX") ||
		fatal \
			"Failed to create temporary file." \
			"Failing command: {{|FailingCommand|}}mktemp -t \"${APPLICATION_NAME}.${FUNCNAME[0]}.VarFile.XXXXXXXXXX\""
	{
		printf '### %s\n' \
			"" \
			"${VarFile}" \
			""
		for ((i = 0; i < ${#Test[@]}; i += 3)); do
			printf '%s\n' "${Test[i + 1]}"
		done
	} > "${VarFile}"

	notice "$(cat "${VarFile}")"
	run_unit_tests_pipe "Var" "Var" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 3)); do
			local Result
			run_script 'env_get_into' Result "${Test[i]}" "${VarFile}"
			printf '%s\n' \
				"${Test[i + 1]}" \
				"${Test[i + 2]}" \
				"${Result}"
		done
	)
	result=$?

	rm -f "${VarFile}" ||
		warn \
			"Failed to remove temporary file." \
			"Failing command: {{|FailingCommand|}}rm -f \"${VarFile}\""

	return ${result}
}

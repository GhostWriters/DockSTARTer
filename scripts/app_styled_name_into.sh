#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=()

# Text (the app name if not given) wrapped in the app's style: UserTemplate for
# a user template, App for a templates repo app, UserApp otherwise. Mirrors
# DockSTARTer2's StyledAppName (internal/appenv/naming.go).
app_styled_name_into() {
	local -n _asni_out_="${1}"
	assert_nameref_is_string "${1}"
	local _asni_AppName_=${2-}
	local _asni_Text_=${3-${_asni_AppName_}}

	local _asni_Tag_="UserApp"
	if run_script 'appname_is_valid' "${_asni_AppName_}"; then
		if run_script 'app_is_user_template' "${_asni_AppName_}"; then
			_asni_Tag_="UserTemplate"
		elif run_script 'app_is_builtin' "${_asni_AppName_}"; then
			_asni_Tag_="App"
		fi
	fi
	_asni_out_="{{|${_asni_Tag_}|}}${_asni_Text_}{{[-]}}"
}

test_app_styled_name_into() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local -i result=0
	user_template_test_folder_create
	local -a Test=(
		"WATCHTOWER" "<App>WATCHTOWER</>"
		"WATCHTOWER__4K Watchtower__4k" "<App>Watchtower__4k</>"
		"RADARR" "<UserTemplate>RADARR</>"
		"ZZUSERTEMPLATE" "<UserTemplate>ZZUSERTEMPLATE</>"
		"NONEXISTENTAPP" "<UserApp>NONEXISTENTAPP</>"
		"not/valid" "<UserApp>not/valid</>"
	)
	run_unit_tests_pipe "App" "App" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			local Result
			local AppName="${Test[i]%% *}"
			if [[ ${Test[i]} == *" "* ]]; then
				run_script 'app_styled_name_into' Result "${AppName}" "${Test[i]#* }"
			else
				run_script 'app_styled_name_into' Result "${AppName}"
			fi
			# Shown as <Tag>Text</> so the table doesn't apply the styles
			Result="${Result//"{{|"/<}"
			Result="${Result//"|}}"/>}"
			Result="${Result//"{{[-]}}"/</>}"
			printf '%s\n' \
				"${Test[i]}" \
				"${Test[i + 1]}" \
				"${Result}"
		done
	)
	result=$?
	user_template_test_folder_remove
	return ${result}
}

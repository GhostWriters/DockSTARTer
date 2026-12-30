#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=()

# app_displayname_into <App_Name> <APPNAME>
# Sets App_Name to the name that the menus and the headings in the .env files show for a
# single app: the display name from its template, such as "Home Assistant", or else its
# "NiceName", which commands and file names have.
# An instance always has its "NiceName", such as "HomeAssistant__Test".
app_displayname_into() {
	local -n _adn_out_="${1}"
	assert_nameref_is_string "${1}"
	local _adn_AppName_=''
	if [[ -n ${2-} ]]; then
		run_script 'app_nicename_from_template_into' _adn_AppName_ "${2}"
	fi
	_adn_out_="${_adn_AppName_}"
	if [[ -z ${_adn_AppName_} || ${_adn_AppName_} == *__* ]]; then
		return
	fi
	local _adn_labels_yml_
	run_script 'app_instance_file_into' _adn_labels_yml_ "${_adn_AppName_}" "*.labels.yml"
	if [[ ! -f ${_adn_labels_yml_} ]]; then
		return
	fi
	local _adn_line_ _adn_pattern_='[[:space:]]com\.dockstarter\.appinfo\.displayname: "([^"\\]+)"$'
	while IFS= read -r _adn_line_; do
		if [[ ${_adn_line_} =~ ${_adn_pattern_} ]]; then
			if [[ ${BASH_REMATCH[1]} != *"{{"* ]]; then
				_adn_out_="${BASH_REMATCH[1]}"
			fi
			return
		fi
	done < "${_adn_labels_yml_}"
}

test_app_displayname_into() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local -i result=0
	user_template_test_folder_create
	local -A Labels=(
		[zzspaces]='"Zz With Spaces"'
		[zzsigns]='"Zz (++)"'
		[zzstyled]='"{{|App|}}Zz"'
		[zzempty]='""'
	)
	local App
	for App in "${!Labels[@]}"; do
		mkdir -p "${USER_APPS_FOLDER}/${App}"
		printf '%s\n' \
			"services:" \
			"  ${App}<__instance>:" \
			"    labels:" \
			"      com.dockstarter.appinfo.displayname: ${Labels["${App}"]}" \
			"      com.dockstarter.appinfo.nicename: \"${App^}<__Instance>\"" \
			> "${USER_APPS_FOLDER}/${App}/${App}.labels.yml"
	done
	local -a Test=(
		"Zzspaces" "Zz With Spaces"
		"ZZSPACES" "Zz With Spaces"
		"Zzspaces__Test" "Zzspaces__Test"
		"ZZSPACES__TEST" "Zzspaces__Test"
		"Zzsigns" "Zz (++)"
		"Zzstyled" "Zzstyled"
		"Zzempty" "Zzempty"
		"NONEXISTENTAPP" "Nonexistentapp"
		"" ""
	)
	run_unit_tests_pipe "App" "App" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			local App_Name
			run_script 'app_displayname_into' App_Name "${Test[i]}"
			printf '%s\n' \
				"${Test[i]}" \
				"${Test[i + 1]}" \
				"${App_Name}"
		done
	)
	result=$?
	user_template_test_folder_remove
	return ${result}
}

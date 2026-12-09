#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=(
	find
	git
	stat
)

# The "### Template updated:" and "### Vars updated:" heading lines for an app:
# the author dates of the newest commits on the templates repo's first-parent
# history that changed the app's template folder, and its var file VarFile
# (e.g. ".env" or ".env.app.radarr"). For a user template, the newest file time
# in its folder and VarFile's time instead. No lines when the folder has no
# history, and no "Vars updated:" line when VarFile has none. Mirrors DockSTARTer2's
# templateTimestampLines (internal/appenv/format.go).
app_template_timestamp_lines_into_array() {
	local -n _attl_out_="${1}"
	assert_nameref_is_array "${1}"
	local _attl_AppName_=${2-}
	local _attl_VarFile_=${3-}
	_attl_out_=()

	local _attl_BaseApp_
	run_script 'appname_to_baseappname_into' _attl_BaseApp_ "${_attl_AppName_}"

	local _attl_Template_ _attl_Vars_=''
	if run_script 'app_is_user_template' "${_attl_BaseApp_}"; then
		# A user template has no git history, so its files' times stand in
		local _attl_UserFolder_
		run_script 'app_template_folder_into' _attl_UserFolder_ "${_attl_BaseApp_}"
		local -i _attl_Newest_=0 _attl_Time_
		while IFS= read -r _attl_Time_; do
			if ((_attl_Time_ > _attl_Newest_)); then
				_attl_Newest_=${_attl_Time_}
			fi
		done < <(${FIND} "${_attl_UserFolder_}" -type f -printf '%Ts\n' 2> /dev/null || true)
		if ((_attl_Newest_ == 0)); then
			return
		fi
		printf -v _attl_Template_ '%(%Y-%m-%d %H:%M:%S)T' "${_attl_Newest_}"
		if [[ -n ${_attl_VarFile_} && -f ${_attl_UserFolder_}/${_attl_VarFile_} ]]; then
			printf -v _attl_Vars_ '%(%Y-%m-%d %H:%M:%S)T' "$(${STAT} -c %Y "${_attl_UserFolder_}/${_attl_VarFile_}")"
		fi
	else
		local _attl_Folder_="${TEMPLATES_FOLDER_NAME}/${_attl_BaseApp_,,}"
		_attl_Template_="$(_attl_last_change_ "${_attl_Folder_}")"
		if [[ -z ${_attl_Template_} ]]; then
			return
		fi
		if [[ -n ${_attl_VarFile_} ]]; then
			_attl_Vars_="$(_attl_last_change_ "${_attl_Folder_}/${_attl_VarFile_}")"
		fi
	fi
	_attl_out_+=("### Template updated: ${_attl_Template_}")
	if [[ -n ${_attl_Vars_} ]]; then
		_attl_out_+=("### Vars updated:     ${_attl_Vars_}")
	fi
}

# The local author date of the newest first-parent commit that changed path in
# the templates repo, or nothing.
_attl_last_change_() {
	git -C "${TEMPLATES_PARENT_FOLDER}" log -1 --first-parent --format=%ad --date=format-local:'%Y-%m-%d %H:%M:%S' -- "${1}" 2> /dev/null || true
}

test_app_template_timestamp_lines_into_array() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	# Dates change with the templates, so each digit shows as 9.
	local Template="### Template updated: 9999-99-99 99:99:99"
	local Vars="### Vars updated:     9999-99-99 99:99:99"
	local -a Test=(
		"watchtower .env" "${Template} | ${Vars}"
		"watchtower__4k .env" "${Template} | ${Vars}"
		"watchtower .env.app.nonexistentfile" "${Template}"
		"watchtower" "${Template}"
		"nonexistentapp .env" ""
		"zzusertemplate .env" "${Template}"
		"zzusertemplate zzusertemplate.yml" "${Template} | ${Vars}"
	)
	local -i result=0
	user_template_test_folder_create
	run_unit_tests_pipe "App" "App" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			local -a Lines=()
			local AppName="${Test[i]%% *}" VarFile=''
			if [[ ${Test[i]} == *" "* ]]; then
				VarFile="${Test[i]#* }"
			fi
			run_script 'app_template_timestamp_lines_into_array' Lines "${AppName}" "${VarFile}"
			local Result=''
			if [[ -n ${Lines[*]-} ]]; then
				Result="$(printf '%s | ' "${Lines[@]}")"
				Result="${Result% | }"
			fi
			printf '%s\n' \
				"${Test[i]}" \
				"${Test[i + 1]}" \
				"${Result//[0-9]/9}"
		done
	)
	result=$?
	user_template_test_folder_remove
	return ${result}
}

#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=()

# The template folder for an app (instances use their base app's): a user
# template under USER_APPS_FOLDER when there is one, otherwise the templates
# repo's folder, whether or not that exists. Mirrors DockSTARTer2's
# TemplateFolder (internal/appenv/user_templates.go).
#
# In the user folder, a folder named after the app wins over one inside a
# "*.d" folder; "*.d" folders are searched in name order, recursively, and
# names starting with a dot are skipped.
app_template_folder_into() {
	local -n _atfo_out_="${1}"
	assert_nameref_is_string "${1}"
	local -l _atfo_appname_=${2-}

	local -l _atfo_baseapp_
	run_script 'appname_to_baseappname_into' _atfo_baseapp_ "${_atfo_appname_}"

	if [[ -z ${_atfo_baseapp_} ]]; then
		# No app: the bare repo folder, and nothing to cache (an empty key is a bad subscript)
		_atfo_out_="${TEMPLATES_FOLDER}/"
		return
	fi
	if [[ -n ${APP_TEMPLATE_FOLDER_CACHE["${_atfo_baseapp_}"]-} ]]; then
		_atfo_out_="${APP_TEMPLATE_FOLDER_CACHE["${_atfo_baseapp_}"]}"
		return
	fi

	local _atfo_found_=''
	if [[ -z ${USER_APPS_FOLDER-} ]] || ! _atfo_search_ "${USER_APPS_FOLDER}" "${_atfo_baseapp_}"; then
		_atfo_found_="${TEMPLATES_FOLDER}/${_atfo_baseapp_}"
	fi
	APP_TEMPLATE_FOLDER_CACHE["${_atfo_baseapp_}"]="${_atfo_found_}"
	_atfo_out_="${_atfo_found_}"
}

# Sets the caller's _atfo_found_ to the folder named Base in Dir or, failing
# that, in its "*.d" folders.
_atfo_search_() {
	local Dir=${1} Base=${2}
	if [[ -d ${Dir}/${Base} ]]; then
		_atfo_found_="${Dir}/${Base}"
		return 0
	fi
	local Sub
	for Sub in "${Dir}"/*.d/; do
		if [[ -d ${Sub} ]] && _atfo_search_ "${Sub%/}" "${Base}"; then
			return 0
		fi
	done
	return 1
}

test_app_template_folder_into() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local -i result=0
	user_template_test_folder_create
	local -a Test=(
		WATCHTOWER "REPO/watchtower"
		RADARR "USER/radarr"
		RADARR__4K "USER/radarr"
		SONARR "USER/a.d/sonarr"
		LIDARR "USER/b.d/lidarr"
		PROWLARR "USER/a.d/nested.d/prowlarr"
		ZZUSERTEMPLATE "USER/c.d/zzusertemplate"
		BAZARR "REPO/bazarr"
		ZZHIDDENTEMPLATE "REPO/zzhiddentemplate"
		DRAFT "USER/draft"
		NONEXISTENTAPP "REPO/nonexistentapp"
		"" "REPO/"
	)
	run_unit_tests_pipe "App" "App" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			local Result
			run_script 'app_template_folder_into' Result "${Test[i]}"
			Result="${Result/#"${USER_APPS_FOLDER}"/USER}"
			Result="${Result/#"${TEMPLATES_FOLDER}"/REPO}"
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

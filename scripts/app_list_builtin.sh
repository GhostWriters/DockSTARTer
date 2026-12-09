#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=(
	find
)

app_list_builtin() {
	{
		local dir name
		while IFS= read -r dir; do
			name="$(basename "${dir}")"
			name="${name^^}"
			if run_script 'appname_is_valid' "${name}"; then
				echo "${name}"
			fi
		done < <(${FIND} "${TEMPLATES_FOLDER}" -maxdepth 1 -mindepth 1 -type d 2> /dev/null || true)
		if [[ -n ${USER_APPS_FOLDER-} ]]; then
			_alb_user_apps_ "${USER_APPS_FOLDER}"
		fi
	} | sort -u
}

# Prints the user templates in Dir: each folder holding its own compose file
# (<name>/<name>.yml), then those in its "*.d" folders. Names starting with a
# dot are skipped. Mirrors DockSTARTer2's walkUserAppFolders.
_alb_user_apps_() {
	local Dir=${1} Sub Name
	for Sub in "${Dir}"/*/; do
		Sub="${Sub%/}"
		Name="${Sub##*/}"
		if [[ ${Name} == *.d || ! -d ${Sub} ]]; then
			continue
		fi
		if run_script 'appname_is_valid' "${Name^^}" && [[ -f ${Sub}/${Name,,}.yml ]]; then
			echo "${Name^^}"
		fi
	done
	for Sub in "${Dir}"/*.d/; do
		if [[ -d ${Sub} ]]; then
			_alb_user_apps_ "${Sub%/}"
		fi
	done
}

test_app_list_builtin() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local -i result=0
	user_template_test_folder_create
	local -a AppList
	readarray -t AppList < <(run_script 'app_list_builtin')
	local -a Test=(
		WATCHTOWER YES
		RADARR YES
		ZZUSERTEMPLATE YES
		ZZHIDDENTEMPLATE NO
		ZZDISABLEDTEMPLATE NO
		DRAFT NO
		NONEXISTENTAPP NO
	)
	run_unit_tests_pipe "App" "App" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			local Found="NO" App
			for App in "${AppList[@]}"; do
				if [[ ${App} == "${Test[i]}" ]]; then
					Found="YES"
					break
				fi
			done
			printf '%s\n' \
				"${Test[i]}" \
				"${Test[i + 1]}" \
				"${Found}"
		done
	)
	result=$?
	user_template_test_folder_remove
	return ${result}
}

#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=()

# True when the app's template comes from USER_APPS_FOLDER, not the templates repo.
app_is_user_template() {
	local Folder
	run_script 'app_template_folder_into' Folder "${1-}"
	[[ -n ${USER_APPS_FOLDER-} && ${Folder} == "${USER_APPS_FOLDER}/"* ]]
}

test_app_is_user_template() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local -i result=0
	user_template_test_folder_create
	local -a Test=(
		WATCHTOWER NO
		RADARR YES
		RADARR__4K YES
		PROWLARR YES
		BAZARR NO
		DRAFT YES
		NONEXISTENTAPP NO
	)
	run_unit_tests_pipe "App" "App" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			printf '%s\n' \
				"${Test[i]}" \
				"${Test[i + 1]}" \
				"$(run_script 'app_is_user_template' "${Test[i]}" && echo "YES" || echo "NO")"
		done
	)
	result=$?
	user_template_test_folder_remove
	return ${result}
}

#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

app_template_folder() {
	local result
	run_script 'app_template_folder_into' result "${1-}"
	printf '%s\n' "${result}"
}

test_app_template_folder() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local -i result=0
	user_template_test_folder_create
	local -a Test=(
		WATCHTOWER "REPO/watchtower"
		RADARR__4K "USER/radarr"
	)
	run_unit_tests_pipe "App" "App" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			local Result
			Result="$(run_script 'app_template_folder' "${Test[i]}")"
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

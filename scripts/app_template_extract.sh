#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=(
	find
)

# app_template_extract <AppName|.TEMPLATE> [user:<subfolder>]
# Copies a templates repo app folder into the user app templates folder, where
# it takes precedence over the repo's while it exists. Fails if the
# destination exists, unless FORCE is set, which replaces it. Mirrors
# DockSTARTer2's --app-template-extract.
app_template_extract() {
	local -l AppName=${1-}
	local DestArg=${2-}
	if [[ ${AppName} == ".template" ]]; then
		AppName=".TEMPLATE"
	fi
	if [[ -z ${AppName} ]]; then
		error "Usage: '{{|UserCommand|}}${APPLICATION_COMMAND} --app-template-extract <appname|.TEMPLATE> [user:<subfolder>]{{[-]}}'"
		return 1
	fi

	local SrcDir="${TEMPLATES_FOLDER}/${AppName}"
	if [[ ! -d ${SrcDir} ]]; then
		local StyledAppName
		run_script 'app_styled_name_into' StyledAppName "${AppName}"
		error "App template '${StyledAppName}' not found."
		return 1
	fi

	local DestBase
	run_script 'user_apps_subfolder_into' DestBase "${DestArg}" || return 1
	local DestDir="${DestBase}/${AppName}"
	if [[ -e ${DestDir} ]]; then
		if [[ -z ${FORCE-} ]]; then
			error "'{{|Folder|}}${DestDir}{{[-]}}' already exists. Use '{{|UserCommand|}}-f{{[-]}}' or '{{|UserCommand|}}--force{{[-]}}' to overwrite it."
			return 1
		fi
		# Removed first so files no longer in the template don't linger
		rm -rf "${DestDir:?}" ||
			fatal \
				"Failed to remove folder '{{|Folder|}}${DestDir}{{[-]}}'." \
				"Failing command: {{|FailingCommand|}}rm -rf \"${DestDir}\""
	fi

	mkdir -p "${DestDir}" ||
		fatal \
			"Failed to create folder '{{|Folder|}}${DestDir}{{[-]}}'." \
			"Failing command: {{|FailingCommand|}}mkdir -p \"${DestDir}\""
	cp -R "${SrcDir}/." "${DestDir}/" ||
		fatal \
			"Failed to copy folder '{{|Folder|}}${SrcDir}{{[-]}}'." \
			"Failing command: {{|FailingCommand|}}cp -R \"${SrcDir}/.\" \"${DestDir}/\""
	run_script 'set_permissions' "${DestDir}"
	# shellcheck disable=SC2034 # (warning): APP_TEMPLATE_FOLDER_CACHE is read by app_template_folder_into.
	APP_TEMPLATE_FOLDER_CACHE=()

	local -i Count
	Count=$(${FIND} "${DestDir}" -type f | wc -l)
	local Files="files"
	((Count == 1)) && Files="file"
	if [[ ${AppName} == ".TEMPLATE" ]]; then
		notice "App template '{{|App|}}${AppName}{{[-]}}' extracted to '{{|Folder|}}${DestDir}{{[-]}}' (${Count} ${Files})."
		notice "This is a reference starter template, not one meant to be used as-is. Rename it and edit the copy, or use '{{|UserCommand|}}${APPLICATION_COMMAND} --app-template-new <appname>{{[-]}}'."
	else
		local StyledAppName
		run_script 'app_styled_name_into' StyledAppName "${AppName}"
		notice "App template '${StyledAppName}' extracted to '{{|Folder|}}${DestDir}{{[-]}}' (${Count} ${Files})."
		notice "Enable and edit this copy to test your changes. It takes precedence over the bundled template while it exists."
	fi
}

test_app_template_extract() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local -i result=0
	user_template_test_folder_create
	local -a Test=(
		"watchtower" "OK USER/watchtower"
		"watchtower" "FAIL"
		"watchtower force" "OK USER/watchtower"
		"watchtower user:media/streaming" "OK USER/media.d/streaming.d/watchtower"
		".TEMPLATE" "OK"
		"nonexistentapp" "FAIL"
		"watchtower /tmp" "FAIL"
	)
	run_unit_tests_pipe "App" "App" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			local -a Args
			IFS=' ' read -ra Args <<< "${Test[i]}"
			local Result="FAIL"
			if [[ ${Args[1]-} == "force" ]]; then
				if FORCE=true run_script 'app_template_extract' "${Args[0]}" &> /dev/null; then
					Result="OK"
				fi
			elif run_script 'app_template_extract' "${Args[@]}" &> /dev/null; then
				Result="OK"
			fi
			if [[ ${Result} == "OK" && ${Args[0]} != ".TEMPLATE" ]]; then
				local Folder
				run_script 'app_template_folder_into' Folder "${Args[0]}"
				# A bare user copy wins over one in a .d folder, so check the one just made
				if [[ ${Args[1]-} == user:* ]]; then
					Folder="${USER_APPS_FOLDER}/media.d/streaming.d/watchtower"
					[[ -f ${Folder}/watchtower.yml ]] || Folder="missing"
				fi
				Result+=" ${Folder/#"${USER_APPS_FOLDER}"/USER}"
			fi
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

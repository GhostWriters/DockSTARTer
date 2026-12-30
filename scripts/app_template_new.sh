#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=(
	find
	sed
)

# app_template_new <AppName> [user:<subfolder>]
# Builds a new user app template from the .TEMPLATE reference (the user
# folder's copy, else the templates repo's). In file contents, <APPNAME>,
# <AppName> and <appname> become the name in upper case, as typed, and in
# lower case; file names use the same words without brackets. <App Name>, the
# name that DockSTARTer2 shows, also becomes the name as typed. The
# <__instance> tokens are left for app_instance_file_into. Mirrors
# DockSTARTer2's --app-template-new.
app_template_new() {
	local AppName=${1-}
	local DestArg=${2-}
	local Upper=${AppName^^} Lower=${AppName,,}
	if [[ -z ${AppName} ]] || ! run_script 'appname_is_valid' "${Upper}" || [[ ${Upper} == *__* ]]; then
		error "'{{|UserApp|}}${AppName}{{[-]}}' is not a valid app name."
		return 1
	fi

	local SrcDir="${USER_APPS_FOLDER}/.TEMPLATE"
	if [[ ! -d ${SrcDir} ]]; then
		SrcDir="${TEMPLATES_FOLDER}/.TEMPLATE"
		if [[ ! -d ${SrcDir} ]]; then
			error "App template reference (.TEMPLATE) not found. Run '{{|UserCommand|}}${APPLICATION_COMMAND} --update-templates{{[-]}}' first."
			return 1
		fi
	fi

	local DestBase
	run_script 'user_apps_subfolder_into' DestBase "${DestArg}" || return 1
	local DestDir="${DestBase}/${Lower}"
	if [[ -e ${DestDir} ]]; then
		error "'{{|Folder|}}${DestDir}{{[-]}}' already exists."
		return 1
	fi
	mkdir -p "${DestDir}" ||
		fatal \
			"Failed to create folder '{{|Folder|}}${DestDir}{{[-]}}'." \
			"Failing command: {{|FailingCommand|}}mkdir -p \"${DestDir}\""

	local -i Count=0
	local SrcFile
	while IFS= read -r SrcFile; do
		local Rel="${SrcFile#"${SrcDir}/"}"
		Rel="${Rel//APPNAME/"${Upper}"}"
		Rel="${Rel//AppName/"${AppName}"}"
		Rel="${Rel//appname/"${Lower}"}"
		local DestFile="${DestDir}/${Rel}"
		mkdir -p "$(dirname "${DestFile}")"
		# App names are letters and digits only, so they are safe in the sed replacements
		${SED} -e "s/<APPNAME>/${Upper}/g ; s/<AppName>/${AppName}/g ; s/<App Name>/${AppName}/g ; s/<appname>/${Lower}/g" \
			"${SrcFile}" > "${DestFile}" ||
			fatal \
				"Failed to create file '{{|File|}}${DestFile}{{[-]}}'." \
				"Failing command: {{|FailingCommand|}}${SED} ... \"${SrcFile}\" > \"${DestFile}\""
		Count+=1
	done < <(${FIND} "${SrcDir}" -type f)
	run_script 'set_permissions' "${DestDir}"
	# Cleared before the notices, so they name the app by its new nice name
	# shellcheck disable=SC2034 # (warning): APP_TEMPLATE_FOLDER_CACHE is read by app_template_folder_into.
	APP_TEMPLATE_FOLDER_CACHE=()

	local Files="files"
	((Count == 1)) && Files="file"
	local NiceName StyledAppName
	run_script 'app_nicename_into' NiceName "${Upper}"
	run_script 'app_styled_name_into' StyledAppName "${Upper}" "${NiceName}"
	notice "New app template '${StyledAppName}' created in '{{|Folder|}}${DestDir}{{[-]}}' (${Count} ${Files})."
	notice "Fill in the compose snippet and defaults, then enable '${StyledAppName}' to test it."
}

test_app_template_new() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local -i result=0
	user_template_test_folder_create
	local -a Test=(
		"ZzNewApp" "OK renamed replaced"
		"zznewapp" "FAIL"
		"zzother user:drafts" "OK drafts.d/zzother/zzother.yml"
		"zz__bad" "FAIL"
		"zz-bad" "FAIL"
		"ZzOwnStart" "OK ZzOwnStart zzownstart ZZOWNSTART ZzOwnStart"
	)
	run_unit_tests_pipe "App" "App" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			local -a Args
			IFS=' ' read -ra Args <<< "${Test[i]}"
			local Result="FAIL"
			if [[ ${Args[0]} == ZzOwnStart ]]; then
				mkdir "${USER_APPS_FOLDER}/.TEMPLATE"
				echo "<App Name> <appname> <APPNAME> <AppName>" > "${USER_APPS_FOLDER}/.TEMPLATE/appname.yml"
			fi
			if run_script 'app_template_new' "${Args[@]}" &> /dev/null; then
				local Lower=${Args[0],,}
				if [[ ${Args[0]} == ZzOwnStart ]]; then
					Result="OK $(< "${USER_APPS_FOLDER}/${Lower}/${Lower}.yml")"
				elif [[ -n ${Args[1]-} ]]; then
					local File="drafts.d/${Lower}/${Lower}.yml"
					[[ -f ${USER_APPS_FOLDER}/${File} ]] || File="missing"
					Result="OK ${File}"
				else
					local Folder="${USER_APPS_FOLDER}/${Lower}"
					Result="OK"
					if [[ -f ${Folder}/${Lower}.yml && -f ${Folder}/.env.app.${Lower} ]]; then
						Result+=" renamed"
					fi
					if grep -q "^  ${Lower}<__instance>:" "${Folder}/${Lower}.yml" && ! grep -rq "<appname>" "${Folder}"; then
						Result+=" replaced"
					fi
				fi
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

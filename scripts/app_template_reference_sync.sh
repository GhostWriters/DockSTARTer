#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=(
	find
)

# Keeps the user app templates folder's .TEMPLATE copy in step with the
# templates repo's, for reference: writes only files that are missing or
# differ, and leaves any other file there alone. Nothing to do before the
# templates repo is cloned. Mirrors DockSTARTer2's SyncUserAppTemplateReference.
app_template_reference_sync() {
	local SrcDir="${TEMPLATES_FOLDER}/.TEMPLATE"
	[[ -d ${SrcDir} && -n ${USER_APPS_FOLDER-} ]] || return 0
	local DestDir="${USER_APPS_FOLDER}/.TEMPLATE"

	local -i Written=0
	local SrcFile
	while IFS= read -r SrcFile; do
		local DestFile="${DestDir}/${SrcFile#"${SrcDir}/"}"
		if [[ -f ${DestFile} ]] && cmp -s "${SrcFile}" "${DestFile}"; then
			continue
		fi
		mkdir -p "$(dirname "${DestFile}")" || continue
		if cp "${SrcFile}" "${DestFile}"; then
			Written+=1
		fi
	done < <(${FIND} "${SrcDir}" -type f 2> /dev/null || true)

	if ((Written > 0)); then
		run_script 'set_permissions' "${DestDir}"
		notice "App template reference updated in '{{|Folder|}}${DestDir}{{[-]}}'."
	fi
}

test_app_template_reference_sync() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local -i result=0
	user_template_test_folder_create
	local Dest="${USER_APPS_FOLDER}/.TEMPLATE"
	local -a Test=(
		"first sync" "copied"
		"edited file restored" "restored"
		"extra file kept" "kept"
	)
	run_unit_tests_pipe "Step" "Step" "${ForcePass}" < <(
		run_script 'app_template_reference_sync' &> /dev/null
		local Result="missing"
		if diff -rq "${TEMPLATES_FOLDER}/.TEMPLATE" "${Dest}" &> /dev/null; then
			Result="copied"
		fi
		printf '%s\n' "${Test[0]}" "${Test[1]}" "${Result}"

		printf 'edited\n' > "${Dest}/appname.yml"
		run_script 'app_template_reference_sync' &> /dev/null
		Result="not restored"
		if cmp -s "${TEMPLATES_FOLDER}/.TEMPLATE/appname.yml" "${Dest}/appname.yml"; then
			Result="restored"
		fi
		printf '%s\n' "${Test[2]}" "${Test[3]}" "${Result}"

		printf 'mine\n' > "${Dest}/notes.txt"
		run_script 'app_template_reference_sync' &> /dev/null
		Result="removed"
		if [[ -f ${Dest}/notes.txt ]]; then
			Result="kept"
		fi
		printf '%s\n' "${Test[4]}" "${Test[5]}" "${Result}"
	)
	result=$?
	user_template_test_folder_remove
	return ${result}
}

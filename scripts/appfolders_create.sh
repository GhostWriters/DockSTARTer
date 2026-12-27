#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=(
	find
	stat
)

appfolders_create() {
	# appfolders_create APPNAME [VarFile]
	#
	# Creates the folders of APPNAME that don't exist yet, and gives them their owner. An
	# empty one that's there already gets its owner too if it still belongs to root, as the
	# folders that Docker creates do, or to the user that runs DockSTARTer or the apps.
	local -u APPNAME=${1-}
	local VarFile=${2:-$COMPOSE_ENV}

	local -a Folders=()
	run_script 'appfolders_list_into' Folders "${APPNAME}" "${VarFile}"
	local -a Missing=() Empty=()
	local -i i
	for ((i = 0; i < ${#Folders[@]}; i += 3)); do
		local Folder="${Folders[i + 1]}"
		if [[ ! -d ${Folder} ]]; then
			Missing+=("${i}")
		elif [[ ! -L ${Folder} && -n "$(${FIND} "${Folder}" -maxdepth 0 -empty 2> /dev/null)" ]]; then
			Empty+=("${i}")
		fi
	done
	if [[ ${#Missing[@]} -eq 0 && ${#Empty[@]} -eq 0 ]]; then
		return 0
	fi

	# The apps run as .env's user and group, if both are set and neither is root's.
	local AppUID AppGID
	run_script 'env_get_into' AppUID PUID "${VarFile}"
	run_script 'env_get_into' AppGID PGID "${VarFile}"
	if [[ ! ${AppUID} =~ ^[1-9][0-9]*$ || ! ${AppGID} =~ ^[1-9][0-9]*$ ]]; then
		AppUID="${DETECTED_PUID}"
		AppGID="${DETECTED_PGID}"
	fi
	for ((i = 2; i < ${#Folders[@]}; i += 3)); do
		Folders[i]="${Folders[i]:-${AppUID}}"
		if [[ ${Folders[i]} != *:* ]]; then
			Folders[i]+=":${AppGID}"
		fi
	done

	local -a ToOwn=()
	for i in "${Empty[@]}"; do
		local Folder="${Folders[i + 1]}" Owner="${Folders[i + 2]}" Current
		Current="$(${STAT} -c '%u:%g' "${Folder}")"
		if [[ ${Current} != "${Owner}" && ${Current%:*} =~ ^(0|${DETECTED_PUID}|${AppUID})$ ]]; then
			notice "Changing the owner of the empty folder '{{|Folder|}}${Folder}{{[-]}}' to user '{{|User|}}${Owner%:*}{{[-]}}' and group '{{|User|}}${Owner#*:}{{[-]}}'"
			ToOwn+=("${Folder}" "${Owner}")
		fi
	done
	if [[ ${#Missing[@]} -gt 0 ]]; then
		local AppName StyledAppName
		run_script 'app_nicename_into' AppName "${APPNAME}"
		run_script 'app_styled_name_into' StyledAppName "${APPNAME}" "${AppName}"
		notice "Creating config folders for '${StyledAppName}'."
	fi
	for i in "${Missing[@]}"; do
		local Folder="${Folders[i + 1]}"
		notice "Creating folder '{{|Folder|}}${Folder}{{[-]}}'"
		if mkdir -p "${Folder}" 2> /dev/null || sudo mkdir -p "${Folder}"; then
			ToOwn+=("${Folder}" "${Folders[i + 2]}")
		else
			warn \
				"Could not create folder '{{|Folder|}}${Folder}{{[-]}}'" \
				"Failing command: {{|FailingCommand|}}mkdir -p \"${Folder}\""
		fi
	done

	# This is done last, as a folder may not be writable any more once it has its owner.
	for ((i = 0; i < ${#ToOwn[@]}; i += 2)); do
		local Folder="${ToOwn[i]}" Owner="${ToOwn[i + 1]}"
		run_script 'set_permissions' "${Folder}" "${Owner%:*}" "${Owner#*:}"
		if [[ "$(${STAT} -c '%u:%g' "${Folder}")" != "${Owner}" ]]; then
			warn \
				"Could not set the owner of folder '{{|Folder|}}${Folder}{{[-]}}' to user '{{|User|}}${Owner%:*}{{[-]}}' and group '{{|User|}}${Owner#*:}{{[-]}}'" \
				"Failing command: {{|FailingCommand|}}sudo chown ${Owner} \"${Folder}\""
		fi
	done
}

test_appfolders_create() {
	run_script 'appfolders_create' WATCHTOWER
	run_script 'appfolders_create' AUDIOBOOKSHELF
	run_script 'appfolders_create' APPTHATDOESNOTEXIST

	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local TestApp="zzfoldercreatetest"
	local Template="${TEMPLATES_FOLDER}/${TestApp}/${TestApp}.folders.conf"
	mkdir -p "${Template%/*}"
	local AppData VarFile
	AppData=$(mktemp -d -t "${APPLICATION_NAME}.${FUNCNAME[0]}.AppData.XXXXXXXXXX")
	VarFile=$(mktemp -t "${APPLICATION_NAME}.${FUNCNAME[0]}.VarFile.XXXXXXXXXX")
	printf '%s\n' "DOCKER_VOLUME_CONFIG='${AppData}'" "PUID='1234'" "PGID='2345'" > "${VarFile}"
	mkdir -p "${AppData}"/{mine,used,roots,others,linked}
	touch "${AppData}/used/.file"
	ln -s "${AppData}/linked" "${AppData}/link"
	sudo chown 0:0 "${AppData}/roots" "${AppData}/linked"
	sudo chown 999:999 "${AppData}/others"

	# Each folder, its settings, and its owner afterwards.
	local Account="${DETECTED_PUID}:${DETECTED_PGID}"
	local -a Test=(
		"new" "" "1234:2345"
		"new/inside" "user=5050:0" "5050:0"
		"new/inside/deeper" "" "1234:2345"
		"group" "user=5050" "5050:2345"
		"mine" "user=5050:0" "5050:0"
		"used" "user=5050:0" "${Account}"
		"roots" "" "1234:2345"
		"others" "" "999:999"
		"link" "" "0:0"
		"group/later" "" "1234:2345"
	)
	local -i result=0
	run_unit_tests_pipe "Folder" "Folder" "${ForcePass}" < <(
		# The last one is created in a folder that's another user's by then.
		local -i Last=${#Test[@]}-3
		for ((i = 0; i < ${#Test[@]}; i += 3)); do
			if ((i == 0 || i == Last)); then
				: > "${Template}"
			fi
			printf '%s\n' "\${DOCKER_VOLUME_CONFIG?}/${Test[i]} ${Test[i + 1]} # comment" >> "${Template}"
			if ((i == Last - 3 || i == Last)); then
				run_script 'appfolders_create' "${TestApp}" "${VarFile}" > /dev/null 2>&1
			fi
		done
		for ((i = 0; i < ${#Test[@]}; i += 3)); do
			printf '%s\n' \
				"${Test[i]} ${Test[i + 1]}" \
				"${Test[i + 2]}" \
				"$(${STAT} -L -c '%u:%g' "${AppData}/${Test[i]}")"
		done
	) || result=$?
	sudo rm -rf "${AppData:?}"
	rm -f "${VarFile}"
	rm -rf "${Template%/*}" "${INSTANCES_FOLDER:?}/${TestApp}" "${INSTANCES_FOLDER:?}/${TEMPLATES_FOLDER_NAME:?}/${TestApp}"
	return ${result}
}

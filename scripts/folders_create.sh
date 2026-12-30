#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=()

folders_create() {
	# folders_create Folder...
	#
	# Creates each Folder that the apps need, and the ones it's in, for the user that runs
	# the apps. Those that exist already aren't changed.
	local -a MissingFolders=()
	local Folder
	for Folder in "$@"; do
		# This also follows a link to somewhere that doesn't exist
		Folder="$(realpath -m "${Folder}" 2> /dev/null || printf '%s' "${Folder}")"
		if [[ ! -d ${Folder} ]]; then
			MissingFolders+=("${Folder}")
		fi
	done
	if [[ ${#MissingFolders[@]} -eq 0 ]]; then
		return
	fi
	notice \
		"Creating the folders that the apps need:" \
		"$(printf "   {{|Folder|}}%s{{[-]}}\n" "${MissingFolders[@]}")"
	for Folder in "${MissingFolders[@]}"; do
		if [[ -d ${Folder} ]]; then
			continue
		fi
		local FirstFolder="${Folder}"
		while [[ -n ${FirstFolder%/*} && ! -e ${FirstFolder%/*} ]]; do
			FirstFolder="${FirstFolder%/*}"
		done
		mkdir -p "${Folder}" &> /dev/null || sudo mkdir -p "${Folder}" ||
			warn \
				"Could not create folder '{{|Folder|}}${Folder}{{[-]}}'" \
				"Failing command: {{|FailingCommand|}}mkdir -p \"${Folder}\""
		if [[ -d ${FirstFolder} ]]; then
			run_script 'set_permissions' "${FirstFolder}"
		fi
	done
}

test_folders_create() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local TestFolder
	TestFolder=$(mktemp -d "${DETECTED_HOMEDIR}/${APPLICATION_NAME}.${FUNCNAME[0]}.XXXXXXXXXX") ||
		fatal \
			"Failed to create temporary folder." \
			"Failing command: {{|FailingCommand|}}mktemp -d \"${DETECTED_HOMEDIR}/${APPLICATION_NAME}.${FUNCNAME[0]}.XXXXXXXXXX\""
	mkdir -m 700 "${TestFolder}/existing"
	run_script 'folders_create' "${TestFolder}/existing" "${TestFolder}/existing/new" "${TestFolder}/two words/deeper" "${TestFolder}/two words"
	# Folder, expected permissions
	local -a Test=(
		"existing" "700"
		"existing/new" "775"
		"two words" "775"
		"two words/deeper" "775"
		"other" "none"
	)
	local -i result=0
	run_unit_tests_pipe "Folder" "Folder" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			printf '%s\n' \
				"${Test[i]}" \
				"${Test[i + 1]}" \
				"$(stat -c %a "${TestFolder}/${Test[i]}" 2> /dev/null || echo none)"
		done
	) || result=$?
	rmdir "${TestFolder}/existing/new" "${TestFolder}/existing" "${TestFolder}/two words/deeper" "${TestFolder}/two words" "${TestFolder}"
	return ${result}
}

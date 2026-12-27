#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

symlink_ds() {
	run_script 'set_permissions' "${SCRIPTNAME}"

	# The list of folders to try to create the symlink in
	local -a SymlinkFolders=(
		"/usr/bin"
		"/usr/local/bin"
		"${HOME}/bin"
		"${HOME}/.local/bin"
	)

	# Re-arrange the folders to the order they are listed in the PATH variable
	readarray -t SymlinkFolders < <(path_order "${SymlinkFolders[@]}")

	local FinalSymlinkFolder=''
	for Folder in "${SymlinkFolders[@]}"; do
		local SymlinkTarget="${Folder}/${APPLICATION_COMMAND}"
		if [[ -L ${SymlinkTarget} ]] && [[ ${SCRIPTNAME} != "$(readlink -f "${SymlinkTarget}")" ]]; then
			info "Attempting to remove '{{|File|}}${SymlinkTarget}{{[-]}}' symlink."
			sudo rm -f "${SymlinkTarget}" &> /dev/null || true
		fi
		if [[ ! -L ${SymlinkTarget} ]]; then
			info "Creating '{{|File|}}${SymlinkTarget}{{[-]}}' symbolic link for {{|ApplicationName|}}${APPLICATION_NAME}{{[-]}}."
			mkdir -p "${Folder}" &> /dev/null || true
			sudo ln -s "${SCRIPTNAME}" "${SymlinkTarget}" &> /dev/null || true
		fi
		if [[ -L ${SymlinkTarget} ]]; then
			FinalSymlinkFolder="${Folder}"
			break
		fi
	done
	if [[ -n ${FinalSymlinkFolder} ]]; then
		if [[ ":${PATH}:" != *":${FinalSymlinkFolder}:"* ]]; then
			warn \
				"'{{|File|}}${FinalSymlinkFolder}{{[-]}}' not found in '{{|Var|}}PATH{{[-]}}'. Please add it to your '{{|Var|}}PATH{{[-]}}' in order to use the '{{|UserCommand|}}${APPLICATION_COMMAND}{{[-]}}' command alias."
		fi
	else
		fatal "Failed to create symlink."
	fi
}

path_order() {
	# Re-arrange the folders to the order they are listed in the PATH variable
	local -a FoldersArray=("$@")
	local -a PathArray
	IFS=':' read -ra PathArray <<< "${PATH}"
	for path_index in "${!PathArray[@]}"; do
		local PathFolder="${PathArray[path_index]}"
		local Folder
		for folder_index in "${!FoldersArray[@]}"; do
			Folder="${FoldersArray[folder_index]}"
			if [[ ${Folder} == "${PathFolder}" ]]; then
				unset 'FoldersArray[folder_index]'
				break
			fi
		done
		if [[ ${Folder} != "${PathFolder}" ]]; then
			unset 'PathArray[path_index]'
		fi
	done
	printf '%s\n' "${PathArray[@]}" "${FoldersArray[@]}"
}

test_symlink_ds() {
	run_script 'symlink_ds'
}

#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=(
	stat
)

composefolders_create() {
	# composefolders_create Confirmed Folder...
	#
	# Creates each Folder that doesn't exist yet, as Docker would create it for root. One
	# that may be on a disk that isn't mounted is only created if Confirmed isn't blank.
	local Confirmed=${1-}
	shift
	local -a MissingFolders=() UnsureFolders=()
	local Folder
	for Folder in "$@"; do
		if [[ ! -e ${Folder} ]]; then
			if [[ -z ${Confirmed} ]] && run_script 'folder_may_be_unmounted' "${Folder}"; then
				UnsureFolders+=("${Folder}")
			else
				MissingFolders+=("${Folder}")
			fi
		elif [[ -d ${Folder} && ! -w ${Folder} && $(${STAT} -L -c %u "${Folder}") == 0 ]] && folder_is_empty "${Folder}"; then
			warn \
				"The folder '{{|Folder|}}${Folder}{{[-]}}' is empty and belongs to root, so your apps may not be able to write to it." \
				"If a disk or a network share belongs there, it may not be mounted." \
				"If not, run '{{|UserCommand|}}sudo chown ${DETECTED_PUID}:${DETECTED_PGID} \"${Folder}\"{{[-]}}' to let them write to it."
		fi
	done
	if [[ -n ${UnsureFolders[*]-} ]]; then
		local FolderNames
		run_script 'missing_folders_text_into' FolderNames "${UnsureFolders[@]}"
		warn \
			"${FolderNames}" \
			"If a disk or a network share belongs there, it may not be mounted." \
			"{{|ApplicationName|}}${APPLICATION_NAME}{{[-]}} doesn't create what's missing, so Docker will, and your apps may not be able to write there."
	fi
	if [[ -n ${MissingFolders[*]-} ]]; then
		notice "Creating the folders that the apps need."
		run_script 'folders_create' "${MissingFolders[@]}"
	fi
}

test_composefolders_create() {
	run_script 'composefolders_create' '' "${DETECTED_HOMEDIR}" "/zzmissing/disk"
}

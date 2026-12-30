#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=(
	stat
)

folder_may_be_unmounted() {
	# folder_may_be_unmounted Folder
	#
	# Returns true if Folder doesn't exist, and the disk that it's meant to be on may not be
	# mounted: it would be created on the system's disk, in a place where disks are mounted.
	local Folder=${1-}
	if [[ -e ${Folder} ]]; then
		return 1
	fi
	# This also follows a link to somewhere that doesn't exist
	Folder="$(realpath -m "${Folder}" 2> /dev/null || printf '%s' "${Folder}")"
	local HomeFolder
	HomeFolder="$(realpath -m "${DETECTED_HOMEDIR}" 2> /dev/null || printf '%s' "${DETECTED_HOMEDIR}")"
	if [[ ${Folder} == "${HomeFolder}"/* ]]; then
		return 1
	fi

	local Parent="${Folder}"
	while [[ ${Parent} == */* && ! -d ${Parent} ]]; do
		Parent="${Parent%/*}"
	done
	Parent="${Parent:-/}"
	case "${Parent}/" in
		/opt/* | /tmp/* | /var/*) return 1 ;;
	esac

	local Disk OnSystemDisk=''
	Disk="$(${STAT} -c %d "${Parent}" 2> /dev/null || true)"
	if [[ -z ${Disk} || ${Disk} == "$(${STAT} -c %d /)" ]]; then
		OnSystemDisk=1
	fi
	# The folders that other disks are mounted in can be on another disk than / is
	local MountFolder
	for MountFolder in /mnt /media /run/media /Volumes; do
		if [[ -d ${MountFolder} ]] &&
			[[ ${Disk} == "$(${STAT} -L -c %d "${MountFolder}")" ]] &&
			[[ ${Disk} == "$(${STAT} -L -c %d "${MountFolder}/..")" ]]; then
			OnSystemDisk=1
		fi
	done
	if [[ -z ${OnSystemDisk} ]]; then
		return 1
	fi

	# The folder of a disk that isn't mounted is empty
	if folder_is_empty "${Parent}"; then
		return 0
	fi
	case "${Parent}" in
		/ | /home | /srv | /mnt | /media) return 0 ;;
		/mnt/* | /media/* | /run/media | /run/media/* | /Volumes | /Volumes/*)
			# Root's can have the folders of several disks
			[[ $(${STAT} -c %u "${Parent}") == 0 ]]
			return
			;;
	esac
	return 1
}

test_folder_may_be_unmounted() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local TestFolder
	TestFolder=$(mktemp -d "${DETECTED_HOMEDIR}/${APPLICATION_NAME}.${FUNCNAME[0]}.XXXXXXXXXX") ||
		fatal \
			"Failed to create temporary folder." \
			"Failing command: {{|FailingCommand|}}mktemp -d \"${DETECTED_HOMEDIR}/${APPLICATION_NAME}.${FUNCNAME[0]}.XXXXXXXXXX\""
	ln -s "/zzmissing/disk" "${TestFolder}/link"
	# Folder, expected result
	local -a Test=(
		"/" "no"
		"${TestFolder}" "no"
		"${TestFolder}/missing/folder" "no"
		"/zzmissing" "YES"
		"/zzmissing/disk/folder" "YES"
		"/srv/zzmissing" "YES"
		"/opt/zzmissing/folder" "no"
		"/tmp/zzmissing" "no"
		"${TestFolder}/link" "YES"
		"${TestFolder}/link/folder" "YES"
	)
	local -i result=0
	run_unit_tests_pipe "Folder" "Folder" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			local Result="no"
			if run_script 'folder_may_be_unmounted' "${Test[i]}"; then
				Result="YES"
			fi
			printf '%s\n' \
				"${Test[i]}" \
				"${Test[i + 1]}" \
				"${Result}"
		done
	) || result=$?
	rm -f "${TestFolder}/link"
	rmdir "${TestFolder}"
	return ${result}
}

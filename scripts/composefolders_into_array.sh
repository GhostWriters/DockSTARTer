#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=()

composefolders_into_array() {
	# composefolders_into_array OutArray
	#
	# Returns the folders that the enabled apps need: those in their .folders files, and
	# the ones that docker-compose.yml mounts. The system's own are left to Docker.
	local -n _cfia_out_="${1}"
	assert_nameref_is_array "${1}"
	_cfia_out_=()

	local -a _cfia_EnabledApps_ _cfia_Folders_
	run_script 'app_list_enabled_into_array' _cfia_EnabledApps_
	local _cfia_App_
	for _cfia_App_ in "${_cfia_EnabledApps_[@]-}"; do
		if [[ -n ${_cfia_App_} ]]; then
			run_script 'appfolders_into_array' _cfia_Folders_ "${_cfia_App_}"
			_cfia_out_+=("${_cfia_Folders_[@]}")
		fi
	done

	local -A _cfia_Known_=()
	local _cfia_Folder_
	for _cfia_Folder_ in "${_cfia_out_[@]}"; do
		_cfia_Known_["${_cfia_Folder_%/}"]=1
	done
	run_script 'bindfolders_into_array' _cfia_Folders_
	for _cfia_Folder_ in "${_cfia_Folders_[@]}"; do
		case "${_cfia_Folder_%/}/" in
			/run/media/*) ;;
			/ | /bin/* | /boot/* | /dev/* | /etc/* | /lib/* | /lib32/* | /lib64/* | /libx32/*) continue ;;
			/proc/* | /root/* | /run/* | /sbin/* | /sys/* | /usr/*) continue ;;
			/var/lib/docker/* | /var/log/* | /var/run/* | /Library/* | /System/*) continue ;;
		esac
		if [[ ! -v _cfia_Known_["${_cfia_Folder_%/}"] ]]; then
			_cfia_Known_["${_cfia_Folder_%/}"]=1
			_cfia_out_+=("${_cfia_Folder_}")
		fi
	done
}

test_composefolders_into_array() {
	local -a ComposeFolders
	run_script 'appvars_create' WATCHTOWER
	run_script 'composefolders_into_array' ComposeFolders
	notice "Folders that the enabled apps need:"
	notice "${ComposeFolders[@]-}"
}

#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=()

composefolders_into_array() {
	# composefolders_into_array OutArray
	#
	# Returns the folders that the enabled apps need: those in their .folders files, those of
	# the config files that their templates have, and the ones that docker-compose.yml mounts.
	# The system's own are left to Docker, and so is what looks like a file.
	local -n _cfia_out_="${1}"
	assert_nameref_is_array "${1}"
	_cfia_out_=()

	local -a _cfia_EnabledApps_ _cfia_Folders_ _cfia_Files_ _cfia_AllFiles_=()
	run_script 'app_list_enabled_into_array' _cfia_EnabledApps_
	local _cfia_App_
	for _cfia_App_ in "${_cfia_EnabledApps_[@]-}"; do
		if [[ -n ${_cfia_App_} ]]; then
			run_script 'appfolders_into_array' _cfia_Folders_ "${_cfia_App_}"
			_cfia_out_+=("${_cfia_Folders_[@]}")
			run_script 'app_starterfiles_into_array' _cfia_Files_ "${_cfia_App_}"
			_cfia_AllFiles_+=("${_cfia_Files_[@]}")
		fi
	done

	local -A _cfia_Known_=()
	local _cfia_Folder_
	for _cfia_Folder_ in "${_cfia_out_[@]}"; do
		_cfia_Known_["${_cfia_Folder_%/}"]=1
	done
	local -i _cfia_i_
	for ((_cfia_i_ = 1; _cfia_i_ < ${#_cfia_AllFiles_[@]}; _cfia_i_ += 2)); do
		if [[ -z ${_cfia_AllFiles_[_cfia_i_]} ]]; then
			continue
		fi
		_cfia_Known_["${_cfia_AllFiles_[_cfia_i_]}"]=1
		_cfia_Folder_="${_cfia_AllFiles_[_cfia_i_]%/*}"
		if [[ ! -v _cfia_Known_["${_cfia_Folder_}"] ]]; then
			_cfia_Known_["${_cfia_Folder_}"]=1
			_cfia_out_+=("${_cfia_Folder_}")
		fi
	done
	run_script 'bindfolders_into_array' _cfia_Folders_
	for ((_cfia_i_ = 0; _cfia_i_ < ${#_cfia_Folders_[@]}; _cfia_i_ += 2)); do
		_cfia_Folder_="${_cfia_Folders_[_cfia_i_]}"
		case "${_cfia_Folder_%/}/" in
			/run/media/*) ;;
			/ | /bin/* | /boot/* | /dev/* | /etc/* | /lib/* | /lib32/* | /lib64/* | /libx32/*) continue ;;
			/proc/* | /root/* | /run/* | /sbin/* | /sys/* | /usr/*) continue ;;
			/var/lib/docker/* | /var/log/* | /var/run/* | /Library/* | /System/*) continue ;;
		esac
		if [[ -v _cfia_Known_["${_cfia_Folder_%/}"] ]]; then
			continue
		fi
		_cfia_Known_["${_cfia_Folder_%/}"]=1
		if ! run_script 'mount_looks_like_file' "${_cfia_Folder_}" "${_cfia_Folders_[_cfia_i_ + 1]}"; then
			_cfia_out_+=("${_cfia_Folder_}")
		elif [[ ! -e ${_cfia_Folder_} ]]; then
			warn \
				"'{{|File|}}${_cfia_Folder_}{{[-]}}' doesn't exist. It looks like a file, but Docker will create a folder with that name." \
				"If an app needs that file, delete the folder, create the file, and start the app again."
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

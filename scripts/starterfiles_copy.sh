#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=(
	stat
)

starterfiles_copy() {
	# Copies the files that the enabled apps' templates have for their config folders, where
	# there are none yet. One whose folder doesn't exist, or is closed, is left out: a disk may
	# belong there.
	local -a EnabledApps Files Sources=() Targets=()
	run_script 'app_list_enabled_into_array' EnabledApps
	local AppName
	local -i i
	for AppName in "${EnabledApps[@]-}"; do
		if [[ -z ${AppName} ]]; then
			continue
		fi
		run_script 'app_starterfiles_into_array' Files "${AppName}"
		for ((i = 0; i < ${#Files[@]}; i += 2)); do
			local File="${Files[i + 1]}"
			if [[ -z ${File} ]]; then
				local -l BaseAppName
				run_script 'appname_to_baseappname_into' BaseAppName "${AppName}"
				warn "'{{|File|}}${Files[i]}{{[-]}}' isn't in a folder named '{{|Folder|}}${BaseAppName}{{[-]}}' or '{{|Folder|}}${BaseAppName}-<name>{{[-]}}', so it isn't copied."
				continue
			fi
			local Folder="${File%/*}"
			# In a folder that can't be searched, a file that exists seems not to
			if [[ -e ${File} || -L ${File} || ! -d ${Folder} || ! -x ${Folder} ]] || folder_is_closed "${Folder}"; then
				continue
			fi
			Sources+=("${Files[i]}")
			Targets+=("${File}")
		done
	done
	if [[ ${#Targets[@]} -eq 0 ]]; then
		return
	fi
	notice \
		"Copying the config files that the apps need to start:" \
		"$(printf "   {{|File|}}%s{{[-]}}\n" "${Targets[@]}")"
	for i in "${!Targets[@]}"; do
		if cp "${Sources[i]}" "${Targets[i]}" 2> /dev/null || sudo cp "${Sources[i]}" "${Targets[i]}"; then
			run_script 'set_permissions' "${Targets[i]}"
		else
			warn \
				"Could not copy config file to '{{|File|}}${Targets[i]}{{[-]}}'" \
				"Failing command: {{|FailingCommand|}}cp \"${Sources[i]}\" \"${Targets[i]}\""
		fi
	done
}

test_starterfiles_copy() {
	run_script 'starterfiles_copy'
}

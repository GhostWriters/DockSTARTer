#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=()

app_has_image_source() {
	# app_has_image_source APPNAME Source
	#
	# Returns true if APPNAME's template has any file for image source Source: a file
	# named <name>-<Source>.yml. A name with anything but lowercase letters and digits
	# never has one.
	local -l appname=${1-}
	local Source=${2-}

	if [[ ! ${Source} =~ ^[a-z0-9]+$ ]]; then
		return 1
	fi
	local -l baseappname
	run_script 'appname_to_baseappname_into' baseappname "${appname}"
	local Folder
	run_script 'app_template_folder_into' Folder "${baseappname}"
	local -a Files=("${Folder}/"*"-${Source}.yml")
	[[ -e ${Files[0]} ]]
}

test_app_has_image_source() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local TestApp="zzimagesourcetest"
	image_variant_test_template_create "${TestApp}"
	local -a Test=(
		"${TestApp} hotio" "true"
		"${TestApp^^}__4K hotio" "true"
		"${TestApp} lsio" "false"
		"${TestApp} database" "false"
		"${TestApp} *" "false"
		"${TestApp} h?tio" "false"
		"${TestApp} ../hotio" "false"
		"${TestApp} hot-io" "false"
		"${TestApp} Hotio" "false"
		"${TestApp} " "false"
	)
	local -i result=0
	run_unit_tests_pipe "App" "App" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			local Result=false
			if run_script 'app_has_image_source' "${Test[i]%% *}" "${Test[i]#* }"; then
				Result=true
			fi
			printf '%s\n' \
				"${Test[i]}" \
				"${Test[i + 1]}" \
				"${Result}"
		done
	) || result=$?
	image_variant_test_template_remove "${TestApp}"
	return ${result}
}

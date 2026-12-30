#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=()

missing_folders_text_into() {
	# missing_folders_text_into OutVar Folder...
	#
	# Returns a line that says that the folders don't exist. It names the outermost folder
	# that's missing for each.
	local -n _mfti_out_="${1}"
	assert_nameref_is_string "${1}"
	shift
	local -A _mfti_Known_=()
	local _mfti_Folder_ _mfti_Names_=''
	for _mfti_Folder_ in "$@"; do
		_mfti_Folder_="${_mfti_Folder_%/}"
		while [[ -n ${_mfti_Folder_%/*} && ! -e ${_mfti_Folder_%/*} ]]; do
			_mfti_Folder_="${_mfti_Folder_%/*}"
		done
		if [[ ! -v _mfti_Known_["${_mfti_Folder_}"] ]]; then
			_mfti_Known_["${_mfti_Folder_}"]=1
			_mfti_Names_+="${_mfti_Names_:+, }'{{|Folder|}}${_mfti_Folder_}{{[-]}}'"
		fi
	done
	if [[ ${#_mfti_Known_[@]} -gt 1 ]]; then
		_mfti_out_="The folders ${_mfti_Names_} don't exist."
	else
		_mfti_out_="The folder ${_mfti_Names_} doesn't exist."
	fi
}

test_missing_folders_text_into() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	# Folders, expected result
	local -a Test=(
		"/zz/a/b" "The folder '/zz' doesn't exist."
		"/zz/a /zz/b/" "The folder '/zz' doesn't exist."
		"/usr/zz/a /zz" "The folders '/usr/zz', '/zz' don't exist."
	)
	run_unit_tests_pipe "Folder" "Notice" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			local -a Folders
			IFS=' ' read -ra Folders <<< "${Test[i]}"
			local Text
			run_script 'missing_folders_text_into' Text "${Folders[@]}"
			Text="${Text//'{{|Folder|}}'/}"
			printf '%s\n' \
				"${Test[i]}" \
				"${Test[i + 1]}" \
				"${Text//'{{[-]}}'/}"
		done
	)
}

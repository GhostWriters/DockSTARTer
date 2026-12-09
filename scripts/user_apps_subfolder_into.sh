#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=()

# The destination folder for --app-template-extract and --app-template-new:
# USER_APPS_FOLDER for an empty argument, or a "user:<subfolder>" folder in it
# with ".d" added to each segment, so the app inside is still found. Fails for
# anything else. Mirrors DockSTARTer2's resolveAppDestSubfolder.
user_apps_subfolder_into() {
	local -n _uasi_out_="${1}"
	assert_nameref_is_string "${1}"
	local _uasi_Arg_=${2-}
	_uasi_out_=''

	if [[ -z ${_uasi_Arg_} ]]; then
		_uasi_out_="${USER_APPS_FOLDER}"
		return
	fi
	if [[ ${_uasi_Arg_} != user:* ]]; then
		error \
			"The destination must be given as '{{|UserCommand|}}user:<subfolder>{{[-]}}', for example '{{|UserCommand|}}user:mynewapps{{[-]}}': '{{|UserCommand|}}${_uasi_Arg_}{{[-]}}'"
		return 1
	fi

	local _uasi_Folder_="${USER_APPS_FOLDER}"
	local -a _uasi_Segments_
	IFS='/' read -ra _uasi_Segments_ <<< "${_uasi_Arg_#user:}"
	local _uasi_Segment_
	for _uasi_Segment_ in "${_uasi_Segments_[@]}"; do
		[[ -n ${_uasi_Segment_} ]] || continue
		[[ ${_uasi_Segment_} == *.d ]] || _uasi_Segment_+=".d"
		_uasi_Folder_+="/${_uasi_Segment_}"
	done
	_uasi_out_="${_uasi_Folder_}"
}

test_user_apps_subfolder_into() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local -a Test=(
		"" "USER"
		"user:" "USER"
		"user:media" "USER/media.d"
		"user:media/streaming" "USER/media.d/streaming.d"
		"user:media.d//streaming/" "USER/media.d/streaming.d"
		"/tmp/elsewhere" "FAIL"
	)
	run_unit_tests_pipe "App" "App" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			local Result
			if run_script 'user_apps_subfolder_into' Result "${Test[i]}" &> /dev/null; then
				Result="${Result/#"${USER_APPS_FOLDER}"/USER}"
			else
				Result="FAIL"
			fi
			printf '%s\n' \
				"${Test[i]}" \
				"${Test[i + 1]}" \
				"${Result}"
		done
	)
}

#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

# Returns the full paths of every ".env.app.*" file APPNAME has or should
# have: the ones its templates call for (see apptemplate_filelist_into) and
# any others in COMPOSE_FOLDER (see appvars_filelist_into). An app with
# neither gets its plain ".env.app.appname". The files may not exist.
appvars_filepaths_into() {
	local -n _afpi_out_="${1}"
	assert_nameref_is_array "${1}"
	local -l _afpi_appname_=${2-}

	local -a _afpi_Templates_ _afpi_Files_
	run_script 'apptemplate_filelist_into' _afpi_Templates_ "${_afpi_appname_}"
	run_script 'appvars_filelist_into' _afpi_Files_ "${_afpi_appname_}"
	_afpi_Files_=("${_afpi_Templates_[@]//"*"/"${_afpi_appname_}"}" "${_afpi_Files_[@]}")
	if [[ -z ${_afpi_Files_[*]-} ]]; then
		_afpi_Files_=(".env.app.${_afpi_appname_}")
	fi

	local -A _afpi_Seen_=()
	local _afpi_File_
	_afpi_out_=()
	for _afpi_File_ in "${_afpi_Files_[@]}"; do
		if [[ -n ${_afpi_File_} && -z ${_afpi_Seen_["${_afpi_File_}"]-} ]]; then
			_afpi_Seen_["${_afpi_File_}"]=1
			_afpi_out_+=("${COMPOSE_FOLDER}/${_afpi_File_}")
		fi
	done
}

test_appvars_filepaths_into() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local -a Test=(
		WATCHTOWER ".env.app.watchtower"
		NONEXISTENTAPP ".env.app.nonexistentapp"
		NONEXISTENTAPP__4K ".env.app.nonexistentapp__4k"
	)
	run_unit_tests_pipe "App" "File" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			local -a Files
			run_script 'appvars_filepaths_into' Files "${Test[i]}"
			printf '%s\n' \
				"${Test[i]}" \
				"${COMPOSE_FOLDER}/${Test[i + 1]}" \
				"${Files[*]}"
		done
	)
}

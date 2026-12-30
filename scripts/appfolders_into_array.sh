#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=(
	grep
)

appfolders_into_array() {
	# appfolders_into_array OutArray APPNAME
	#
	# Returns the folders in APPNAME's .folders file.
	local -n _afia_out_="${1}"
	assert_nameref_is_array "${1}"
	local -l _afia_appname_=${2-}
	_afia_out_=()

	local _afia_File_
	run_script 'app_instance_file_into' _afia_File_ "${_afia_appname_}" "*.folders"
	if [[ ! -f ${_afia_File_} ]]; then
		return 0
	fi
	local -a _afia_Lines_
	readarray -t _afia_Lines_ < <(${GREP} -o -P '^\s*\K.*(?=\s*)$' "${_afia_File_}" | ${GREP} -v '^$' || true)
	local _afia_Line_
	for _afia_Line_ in "${_afia_Lines_[@]-}"; do
		_afia_Line_="$(run_script 'expand_vars_using_varfile' "${_afia_Line_}")"
		if [[ ${_afia_Line_} == /* ]]; then
			_afia_out_+=("${_afia_Line_}")
		fi
	done
}

test_appfolders_into_array() {
	local -a AppFolders
	local AppName
	for AppName in WATCHTOWER AUDIOBOOKSHELF APPTHATDOESNOTEXIST; do
		run_script 'appfolders_into_array' AppFolders "${AppName}"
		notice "Folders of ${AppName}:"
		notice "${AppFolders[@]-}"
	done
}

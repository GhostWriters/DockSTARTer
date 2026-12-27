#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=()

appfolders_list_into() {
	# appfolders_list_into OutArray APPNAME [VarFile]
	#
	# Sets OutArray to three elements for each folder of APPNAME: the folder as its line has
	# it, its path, and the "UID" or "UID:GID" that own it, blank if the line has none.
	#
	# They're in the app's .folders.conf file, or else in its .folders file, which is the one
	# for versions that take a whole line as the folder. A line is
	#
	#	FOLDER [user=UID[:GID]] [# comment]
	#
	# with any of the variables in VarFile (the global .env file if not given), which are also
	# all that an app's mounts can have. One that can't be used is skipped with a warning.
	local -n _afli_out_="${1}"
	assert_nameref_is_array "${1}"
	local -l _afli_appname_=${2-}
	local _afli_VarFile_=${3:-$COMPOSE_ENV}
	_afli_out_=()

	local _afli_File_
	run_script 'app_instance_file_into' _afli_File_ "${_afli_appname_}" "*.folders.conf"
	if [[ ! -f ${_afli_File_} ]]; then
		run_script 'app_instance_file_into' _afli_File_ "${_afli_appname_}" "*.folders"
		if [[ ! -f ${_afli_File_} ]]; then
			return 0
		fi
	fi

	local -a _afli_Lines_=()
	readarray -t _afli_Lines_ < "${_afli_File_}"
	local _afli_Line_
	for _afli_Line_ in "${_afli_Lines_[@]}"; do
		if [[ ${_afli_Line_} =~ (^|[[:space:]])# ]]; then
			_afli_Line_="${_afli_Line_%%"${BASH_REMATCH[0]}"*}"
		fi
		_afli_Line_="${_afli_Line_#"${_afli_Line_%%[![:space:]]*}"}"
		_afli_Line_="${_afli_Line_%"${_afli_Line_##*[![:space:]]}"}"
		if [[ -z ${_afli_Line_} ]]; then
			continue
		fi
		local -a _afli_Settings_=()
		while [[ ${_afli_Line_} =~ ^(.*[^[:space:]])[[:space:]]+([A-Za-z0-9_]+=[^[:space:]]*)$ ]]; do
			_afli_Line_="${BASH_REMATCH[1]}"
			_afli_Settings_=("${BASH_REMATCH[2]}" "${_afli_Settings_[@]}")
		done

		local _afli_Folder_
		if ! _appfolders_expand_ _afli_Folder_ "${_afli_Line_}" "${_afli_VarFile_}"; then
			_appfolders_warn_ "${_afli_appname_}" "${_afli_Line_}" "uses a variable that isn't set."
			continue
		fi
		if [[ ${_afli_Folder_} != /* ]]; then
			_appfolders_warn_ "${_afli_appname_}" "${_afli_Line_}" "isn't a full path."
			continue
		fi
		while [[ ${_afli_Folder_} == ?*/ ]]; do
			_afli_Folder_="${_afli_Folder_%/}"
		done

		local _afli_Owner_="" _afli_Setting_
		for _afli_Setting_ in "${_afli_Settings_[@]}"; do
			local _afli_Value_
			if [[ ${_afli_Setting_} == user=* ]] &&
				_appfolders_expand_ _afli_Value_ "${_afli_Setting_#user=}" "${_afli_VarFile_}" &&
				[[ ${_afli_Value_} =~ ^([0-9]{1,10})(:([0-9]{1,10}))?$ ]]; then
				_afli_Owner_="$((10#${BASH_REMATCH[1]}))"
				if [[ -n ${BASH_REMATCH[3]} ]]; then
					_afli_Owner_+=":$((10#${BASH_REMATCH[3]}))"
				fi
			else
				_appfolders_warn_ "${_afli_appname_}" "${_afli_Line_}" "has the setting '${_afli_Setting_}', which isn't valid."
			fi
		done
		_afli_out_+=("${_afli_Line_}" "${_afli_Folder_}" "${_afli_Owner_}")
	done
}

# Sets OutVar to Text with its variables replaced by what they are in VarFile. Returns false
# if one of them isn't set there or is blank: "${BLANK}/app" isn't "/app".
_appfolders_expand_() {
	local -n _afe_out_="${1}"
	_afe_out_=${2-}
	local _afe_VarFile_=${3-}
	local -i _afe_Count_
	for ((_afe_Count_ = 0; _afe_Count_ < 20; _afe_Count_++)); do
		if [[ ! ${_afe_out_} =~ \$(\{([A-Za-z_][A-Za-z0-9_]*)[?-]?\}|([A-Za-z_][A-Za-z0-9_]*)) ]]; then
			[[ ${_afe_out_} != *"\${"* ]]
			return
		fi
		local _afe_Match_="${BASH_REMATCH[0]}" _afe_Name_="${BASH_REMATCH[2]}${BASH_REMATCH[3]}"
		local _afe_Value_=""
		run_script 'env_get_into' _afe_Value_ "${_afe_Name_}" "${_afe_VarFile_}"
		if [[ -z ${_afe_Value_} ]]; then
			return 1
		fi
		_afe_out_="${_afe_out_/"${_afe_Match_}"/"${_afe_Value_}"}"
	done
	return 1
}

# Warns about the folder in a Line of APPNAME's file, with what the Problem is.
_appfolders_warn_() {
	local -u APPNAME=${1-}
	local Line=${2-} Problem=${3-}
	local AppName StyledAppName
	run_script 'app_nicename_into' AppName "${APPNAME}"
	run_script 'app_styled_name_into' StyledAppName "${APPNAME}" "${AppName}"
	warn "The folder '{{|Folder|}}${Line}{{[-]}}' of '${StyledAppName}' ${Problem}"
}

test_appfolders_list_into() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local TestApp="zzfolderlisttest"
	local Template="${TEMPLATES_FOLDER}/${TestApp}/${TestApp}"
	mkdir -p "${Template%/*}"
	local VarFile
	VarFile=$(mktemp -t "${APPLICATION_NAME}.${FUNCNAME[0]}.VarFile.XXXXXXXXXX")
	# shellcheck disable=SC2016 # Expressions don't expand in single quotes, use double quotes for that.
	printf '%s\n' \
		"BASE='/R&B'" \
		'DOCKER_VOLUME_CONFIG="${BASE?}/my conf"' \
		"PGID='1002'" \
		"ID='5050'" \
		"BLANK=''" \
		"LOOP='\${LOOP}'" \
		> "${VarFile}"

	# Each line, and its folder, path and owner, or the warning about it.
	# shellcheck disable=SC2016 # Expressions don't expand in single quotes, use double quotes for that.
	local -a Test=(
		'' ""
		'# comment' ""
		'   # user=5050' ""
		'${DOCKER_VOLUME_CONFIG}/app' '${DOCKER_VOLUME_CONFIG}/app | /R&B/my conf/app |'
		'	${DOCKER_VOLUME_CONFIG?}/app/ ' '${DOCKER_VOLUME_CONFIG?}/app/ | /R&B/my conf/app |'
		'$BASE/app<__instance>' '$BASE/app__4k | /R&B/app__4k |'
		'/a/C#/b c # comment' '/a/C#/b c | /a/C#/b c |'
		'/a user=5050' '/a | /a | 5050'
		'/a	user=5050:0	# comment' '/a | /a | 5050:0'
		'/a b user=${ID?}:${PGID?}' '/a b | /a b | 5050:1002'
		'/a user=me' "/a | /a |  has the setting 'user=me', which isn't valid."
		'/a user=1:' "/a | /a |  has the setting 'user=1:', which isn't valid."
		'/a user=-1' "/a | /a |  has the setting 'user=-1', which isn't valid."
		'/a user=${NONE}' "/a | /a |  has the setting 'user=\${NONE}', which isn't valid."
		'/a mode=700 user=5050' "/a | /a | 5050 has the setting 'mode=700', which isn't valid."
		'${NONE?}/app' "uses a variable that isn't set."
		'${BLANK}/app' "uses a variable that isn't set."
		'${LOOP}/app' "uses a variable that isn't set."
		'${ID:-x}/app' "uses a variable that isn't set."
		'app' "isn't a full path."
		'user=5050' "isn't a full path."
	)
	local -i result=0
	run_unit_tests_pipe "Folder" "Folder" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			printf '%s\n' "${Test[i]}" > "${Template}.folders.conf"
			local Result
			Result="$(
				local -a Folders=()
				local Warning
				Warning="$(run_script 'appfolders_list_into' Folders "${TestApp}__4k" "${VarFile}" 2>&1)"
				run_script 'appfolders_list_into' Folders "${TestApp}__4k" "${VarFile}" 2> /dev/null
				if [[ ${#Folders[@]} -gt 0 ]]; then
					printf '%s | %s | %s' "${Folders[@]}"
				fi
				if [[ ${Warning} =~ (uses\ a\ variable|isn\'t\ a\ full\ path|has\ the\ setting).*\. ]]; then
					printf ' %s' "${BASH_REMATCH[0]}"
				fi
			)"
			Result="${Result#"${Result%%[![:space:]]*}"}"
			printf '%s\n' "${Test[i]}" "${Test[i + 1]}" "${Result%"${Result##*[![:space:]]}"}"
		done
		# Which of the two files is read.
		local -a Files=("none" "" ".folders" "/old" ".folders and .folders.conf" "/new" ".folders and a .folders.conf without folders" "")
		rm -f "${Template}.folders.conf"
		for ((i = 0; i < ${#Files[@]}; i += 2)); do
			case "${Files[i]}" in
				".folders") printf '/old\n' > "${Template}.folders" ;;
				".folders and .folders.conf") printf '/new\n' > "${Template}.folders.conf" ;;
				*without*) printf '# comment\n' > "${Template}.folders.conf" ;;
			esac
			local -a Folders=()
			run_script 'appfolders_list_into' Folders "${TestApp}" "${VarFile}"
			printf '%s\n' "${Files[i]}" "${Files[i + 1]}" "${Folders[1]-}"
		done
	) || result=$?
	rm -f "${VarFile}"
	rm -rf "${Template%/*}" "${INSTANCES_FOLDER:?}/${TestApp}" "${INSTANCES_FOLDER:?}/${TestApp}__4k" \
		"${INSTANCES_FOLDER:?}/${TEMPLATES_FOLDER_NAME:?}/${TestApp}" "${INSTANCES_FOLDER:?}/${TEMPLATES_FOLDER_NAME:?}/${TestApp}__4k"
	return ${result}
}

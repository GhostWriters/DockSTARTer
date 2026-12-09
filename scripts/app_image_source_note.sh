#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=()

app_image_source_note() {
	# app_image_source_note APPNAME Source [VarFile]
	#
	# Records that APPNAME is merged with image source Source, and warns when that
	# differs from its last merge and its config folder holds files: each image may
	# keep the app's settings in a different place. It never changes the folder. With
	# no record yet, the last merge counts as the default image. VarFile (the global
	# .env file if not given) expands the app's .folders entries.
	local -u APPNAME=${1-}
	local -l appname=${APPNAME}
	local Source=${2-}
	local VarFile=${3:-$COMPOSE_ENV}

	local InstanceFolder
	run_script 'app_instance_folder_into' InstanceFolder "${appname}"
	# No record means the default image, the only one before image sources.
	local Marker="${InstanceFolder}/.image_source" Previous=""
	if [[ -f ${Marker} ]]; then
		Previous="$(< "${Marker}")"
		if [[ ${Previous} == "${Source}" ]]; then
			return 0
		fi
	fi
	if [[ ${Previous} != "${Source}" ]]; then
		local Folder
		if _app_image_source_used_config_folder_ Folder "${appname}" "${VarFile}"; then
			local AppName Where="its config folder"
			run_script 'app_nicename_into' AppName "${APPNAME}"
			local StyledAppName
			run_script 'app_styled_name_into' StyledAppName "${APPNAME}" "${AppName}"
			if [[ -n ${Folder} ]]; then
				Where="'{{|Folder|}}${Folder}{{[-]}}'"
			fi
			warn \
				"'${StyledAppName}' now runs $(_app_image_source_name_ "${Source}") instead of $(_app_image_source_name_ "${Previous}")." \
				"Each image may keep its settings in a different place in ${Where}, so they may not carry over." \
				"Back up that folder before using the app, and see the app's README for anything else to change."
		fi
	fi
	if ! mkdir -p "${InstanceFolder}" 2> /dev/null || ! printf '%s' "${Source}" > "${Marker}" 2> /dev/null; then
		debug "Failed to record the image source of ${appname}."
	fi
}

# Names image source Source for a message.
_app_image_source_name_() {
	if [[ -z ${1-} ]]; then
		printf '%s' "its default image"
	else
		printf '%s' "the '${1}' image"
	fi
}

# Returns true if any of appname's config folders (.folders entries in
# DOCKER_VOLUME_CONFIG) holds files, setting OutVar to the first that does. One
# that can't be read counts as used; one that doesn't exist doesn't.
_app_image_source_used_config_folder_() {
	local -n _aisucf_out_="${1}"
	local -l _aisucf_appname_=${2-}
	local _aisucf_VarFile_=${3-}
	_aisucf_out_=""

	local _aisucf_FoldersFile_
	run_script 'app_instance_file_into' _aisucf_FoldersFile_ "${_aisucf_appname_}" "*.folders"
	if [[ ! -f ${_aisucf_FoldersFile_} ]]; then
		return 1
	fi
	local -a _aisucf_Lines_=()
	readarray -t _aisucf_Lines_ < "${_aisucf_FoldersFile_}"
	local _aisucf_Line_
	for _aisucf_Line_ in "${_aisucf_Lines_[@]}"; do
		_aisucf_Line_="${_aisucf_Line_#"${_aisucf_Line_%%[![:space:]]*}"}"
		_aisucf_Line_="${_aisucf_Line_%"${_aisucf_Line_##*[![:space:]]}"}"
		if [[ -z ${_aisucf_Line_} || ${_aisucf_Line_} == "#"* || ${_aisucf_Line_} != *DOCKER_VOLUME_CONFIG* ]]; then
			continue
		fi
		local _aisucf_Folder_
		_aisucf_Folder_="$(run_script 'expand_vars_using_varfile' "${_aisucf_Line_}" "" "${_aisucf_VarFile_}")"
		if [[ -z ${_aisucf_Folder_} ]]; then
			continue
		fi
		if [[ ! -e ${_aisucf_Folder_} ]]; then
			# Missing, unless its nearest existing parent can't be searched, which
			# hides whether it exists.
			local _aisucf_Parent_="${_aisucf_Folder_%/*}"
			while [[ -n ${_aisucf_Parent_} && ! -e ${_aisucf_Parent_} ]]; do
				_aisucf_Parent_="${_aisucf_Parent_%/*}"
			done
			if [[ -z ${_aisucf_Parent_} || -x ${_aisucf_Parent_} ]]; then
				continue
			fi
		fi
		if [[ ! -r ${_aisucf_Folder_} || ! -x ${_aisucf_Folder_} ]] || (
			shopt -s nullglob dotglob
			local -a Entries=("${_aisucf_Folder_}"/*)
			((${#Entries[@]} > 0))
		); then
			_aisucf_out_="${_aisucf_Folder_}"
			return 0
		fi
	done
	return 1
}

test_app_image_source_note() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local TestApp="zzimageswitchtest"
	local AppData VarFile
	AppData=$(mktemp -d -t "${APPLICATION_NAME}.${FUNCNAME[0]}.AppData.XXXXXXXXXX")
	VarFile=$(mktemp -t "${APPLICATION_NAME}.${FUNCNAME[0]}.VarFile.XXXXXXXXXX")
	printf "DOCKER_VOLUME_CONFIG='%s'\n" "${AppData}" > "${VarFile}"
	mkdir -p "${TEMPLATES_FOLDER}/${TestApp}"
	printf '%s\n' "# A comment" "\${DOCKER_VOLUME_CONFIG}/${TestApp}<__instance>" > "${TEMPLATES_FOLDER}/${TestApp}/${TestApp}.folders"

	# Each step: what it does, the source merged with, and the warnings expected.
	local -a Test=(
		"First merge" "" "none"
		"Same source" "" "none"
		"Switch, empty config folder" "hotio" "none"
		"Switch, config folder holds files" "" "now runs its default image instead of the 'hotio' image"
		"Same source again" "" "none"
		"No record, config folder holds files" "hotio" "now runs the 'hotio' image instead of its default image"
	)
	if [[ ${EUID} -ne 0 ]]; then
		# Root can search any folder.
		Test+=(
			"Switch, parent folder can't be searched" "" "now runs its default image instead of the 'hotio' image"
		)
	fi
	local -i result=0
	run_unit_tests_pipe "App" "App" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 3)); do
			case ${Test[i]} in
				"Switch, empty config folder") mkdir -p "${AppData}/${TestApp}" ;;
				"Switch, config folder holds files") printf 'x\n' > "${AppData}/${TestApp}/settings.conf" ;;
				"No record, config folder holds files") rm -f "${INSTANCES_FOLDER}/${TestApp}/.image_source" ;;
				"Switch, parent folder can't be searched") chmod 000 "${AppData}" ;;
			esac
			local Output Result="none"
			Output="$(run_script 'app_image_source_note' "${TestApp}" "${Test[i + 1]}" "${VarFile}" 2>&1)"
			# The switch, shown when the warning also gives both pieces of advice.
			if [[ ${Output} =~ (now runs [^.]*)\. && ${Output} == *"so they may not carry over."* && ${Output} == *"Back up that folder before using the app"* ]]; then
				Result="${BASH_REMATCH[1]}"
			elif [[ ${Output} == *"now runs"* ]]; then
				Result="incomplete warning"
			fi
			printf '%s\n' \
				"${Test[i]} [${Test[i + 1]}]" \
				"${Test[i + 2]}" \
				"${Result}"
		done
	) || result=$?
	chmod 700 "${AppData}"
	image_variant_test_template_remove "${TestApp}"
	rm -rf "${INSTANCES_FOLDER:?}/${TestApp}" "${INSTANCES_FOLDER:?}/${TEMPLATES_FOLDER_NAME}/${TestApp}" "${AppData:?}"
	rm -f "${VarFile}"
	return ${result}
}

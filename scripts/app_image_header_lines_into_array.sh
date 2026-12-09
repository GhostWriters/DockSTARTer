#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=()

app_image_header_lines_into_array() {
	# app_image_header_lines_into_array OutArray APPNAME Source [Service]
	#
	# Returns the "### Image:" heading lines for APPNAME: what each of its image
	# sources runs on this host's arch, with "*" on the one Source picks (blank is
	# the default), or one line for an app without variants. Service, when set,
	# keeps only that service. Empty when no image source has an arch file for
	# this host.
	local -n _aihl_out_="${1}"
	assert_nameref_is_array "${1}"
	local -l _aihl_appname_=${2-}
	local _aihl_Source_=${3-}
	local _aihl_Service_=${4-}
	_aihl_out_=()

	# Each choice: its label, "*" or blank, and its "service image" lines.
	local -a _aihl_Labels_=() _aihl_Marks_=() _aihl_Images_=()
	local -a _aihl_ChoiceImages_=()

	_app_image_header_file_images_ _aihl_ChoiceImages_ "${_aihl_appname_}" "*.${ARCH}.yml" "${_aihl_Service_}"
	local -a _aihl_DefaultImages_=("${_aihl_ChoiceImages_[@]}")
	if [[ ${#_aihl_DefaultImages_[@]} -gt 0 ]]; then
		_aihl_Labels_+=("Default")
		if [[ -z ${_aihl_Source_} ]]; then
			_aihl_Marks_+=("*")
		else
			_aihl_Marks_+=("")
		fi
		_aihl_Images_+=("$(printf '%s\n' "${_aihl_DefaultImages_[@]}")")
	fi

	local -l _aihl_baseapp_
	run_script 'appname_to_baseappname_into' _aihl_baseapp_ "${_aihl_appname_}"
	local _aihl_Folder_
	run_script 'app_template_folder_into' _aihl_Folder_ "${_aihl_baseapp_}"
	local -a _aihl_Values_=()
	local _aihl_File_
	local LC_ALL=C
	for _aihl_File_ in "${_aihl_Folder_}/"*".${ARCH}-"*.yml; do
		if [[ -f ${_aihl_File_} ]]; then
			local _aihl_Name_="${_aihl_File_##*/}"
			_aihl_Name_="${_aihl_Name_%.yml}"
			_aihl_Values_+=("${_aihl_Name_##*-}")
		fi
	done
	local _aihl_Value_
	for _aihl_Value_ in "${_aihl_Values_[@]-}"; do
		[[ -n ${_aihl_Value_} ]] || continue
		_app_image_header_file_images_ _aihl_ChoiceImages_ "${_aihl_appname_}" "*.${ARCH}-${_aihl_Value_}.yml" "${_aihl_Service_}"
		if [[ ${#_aihl_ChoiceImages_[@]} -gt 0 ]]; then
			_aihl_Labels_+=("${_aihl_Value_}")
			if [[ ${_aihl_Source_} == "${_aihl_Value_}" ]]; then
				_aihl_Marks_+=("*")
			else
				_aihl_Marks_+=("")
			fi
			_aihl_Images_+=("$(printf '%s\n' "${_aihl_ChoiceImages_[@]}")")
		fi
	done

	if [[ ${#_aihl_Labels_[@]} -eq 0 ]]; then
		return 0
	fi
	if [[ ${#_aihl_Labels_[@]} -eq 1 && ${_aihl_Labels_[0]} == "Default" ]]; then
		if [[ ${#_aihl_DefaultImages_[@]} -eq 1 ]]; then
			_aihl_out_=("### Image: ${_aihl_DefaultImages_[0]#* }")
		else
			_aihl_out_=("### Image:")
			_app_image_header_service_lines_ _aihl_out_ "   " "${_aihl_DefaultImages_[@]}"
		fi
		return 0
	fi

	local -i _aihl_Width_=0 _aihl_i_
	for _aihl_i_ in "${!_aihl_Labels_[@]}"; do
		if ((${#_aihl_Labels_[_aihl_i_]} > _aihl_Width_)); then
			_aihl_Width_=${#_aihl_Labels_[_aihl_i_]}
		fi
	done
	_aihl_out_=("### Image:")
	for _aihl_i_ in "${!_aihl_Labels_[@]}"; do
		local _aihl_Mark_="  "
		if [[ -n ${_aihl_Marks_[_aihl_i_]} ]]; then
			_aihl_Mark_="* "
		fi
		local _aihl_Label_="   ${_aihl_Mark_}${_aihl_Labels_[_aihl_i_]}:"
		local -a _aihl_Lines_=()
		readarray -t _aihl_Lines_ <<< "${_aihl_Images_[_aihl_i_]}"
		if [[ ${#_aihl_Lines_[@]} -eq 1 ]]; then
			local _aihl_Pad_
			printf -v _aihl_Pad_ '%*s' $((_aihl_Width_ - ${#_aihl_Labels_[_aihl_i_]} + 1)) ''
			_aihl_out_+=("### ${_aihl_Label_}${_aihl_Pad_}${_aihl_Lines_[0]#* }")
			continue
		fi
		_aihl_out_+=("### ${_aihl_Label_}")
		_app_image_header_service_lines_ _aihl_out_ "       " "${_aihl_Lines_[@]}"
	done
}

# Sets OutArray to the "service image" pairs in appname's instance file for
# FilenameTemplate, in file order, with ${VAR?} shown as ${VAR}. Service, when
# set, keeps only that service. Empty if the file doesn't exist.
_app_image_header_file_images_() {
	local -n _aihfi_out_="${1}"
	local -l _aihfi_appname_=${2-}
	local _aihfi_FilenameTemplate_=${3-}
	local _aihfi_Service_=${4-}
	_aihfi_out_=()

	local _aihfi_File_
	run_script 'app_instance_file_into' _aihfi_File_ "${_aihfi_appname_}" "${_aihfi_FilenameTemplate_}"
	if [[ ! -s ${_aihfi_File_} ]]; then
		return 0
	fi
	local -a _aihfi_Lines_=()
	readarray -t _aihfi_Lines_ < "${_aihfi_File_}"
	local _aihfi_Line_ _aihfi_Current_='' _aihfi_InServices_=''
	for _aihfi_Line_ in "${_aihfi_Lines_[@]}"; do
		_aihfi_Line_="${_aihfi_Line_%$'\r'}"
		if [[ ${_aihfi_Line_} =~ ^[[:space:]]*(#|$) ]]; then
			continue
		fi
		if [[ ${_aihfi_Line_} =~ ^services:[[:space:]]*$ ]]; then
			_aihfi_InServices_=Y
		elif [[ ${_aihfi_Line_} =~ ^[^[:space:]] ]]; then
			_aihfi_InServices_=''
			_aihfi_Current_=''
		elif [[ -z ${_aihfi_InServices_} ]]; then
			continue
		elif [[ ${_aihfi_Line_} =~ ^\ \ ([^[:space:]:#]+):[[:space:]]*$ ]]; then
			_aihfi_Current_="${BASH_REMATCH[1]}"
		elif [[ -n ${_aihfi_Current_} && ${_aihfi_Line_} =~ ^\ \ \ \ image:[[:space:]]+([^[:space:]#]+) ]]; then
			local _aihfi_Image_="${BASH_REMATCH[1]}"
			while [[ ${_aihfi_Image_} =~ ^(.*)\$\{([A-Za-z0-9_]+)\?\}(.*)$ ]]; do
				_aihfi_Image_="${BASH_REMATCH[1]}\${${BASH_REMATCH[2]}}${BASH_REMATCH[3]}"
			done
			if [[ -z ${_aihfi_Service_} || ${_aihfi_Current_} == "${_aihfi_Service_}" ]]; then
				_aihfi_out_+=("${_aihfi_Current_} ${_aihfi_Image_}")
			fi
			_aihfi_Current_=''
		fi
	done
}

# Appends a line per "service image" pair to OutArray, after Indent, with the
# service names aligned.
_app_image_header_service_lines_() {
	local -n _aihsl_out_="${1}"
	local _aihsl_Indent_=${2-}
	shift 2
	local -i _aihsl_Width_=0
	local _aihsl_Pair_
	for _aihsl_Pair_ in "$@"; do
		local _aihsl_Name_="${_aihsl_Pair_%% *}"
		if ((${#_aihsl_Name_} > _aihsl_Width_)); then
			_aihsl_Width_=${#_aihsl_Name_}
		fi
	done
	for _aihsl_Pair_ in "$@"; do
		local _aihsl_Name_="${_aihsl_Pair_%% *}" _aihsl_Pad_
		printf -v _aihsl_Pad_ '%*s' $((_aihsl_Width_ - ${#_aihsl_Name_} + 1)) ''
		_aihsl_out_+=("### ${_aihsl_Indent_}${_aihsl_Name_}:${_aihsl_Pad_}${_aihsl_Pair_#* }")
	done
}

test_app_image_header_lines_into_array() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local Prefix="zzimageheader"
	local -a Apps=("${Prefix}qbit" "${Prefix}sonarr" "${Prefix}vonly" "${Prefix}immich")
	_app_image_header_test_template_ "${Prefix}qbit" "${ARCH}" "lscr.io/linuxserver/qbit"
	_app_image_header_test_template_ "${Prefix}qbit" "${ARCH}-lsio" "lscr.io/linuxserver/qbit"
	_app_image_header_test_template_ "${Prefix}qbit" "${ARCH}-hotio" "ghcr.io/hotio/qbit"
	_app_image_header_test_template_ "${Prefix}sonarr" "${ARCH}" "lscr.io/linuxserver/sonarr"
	_app_image_header_test_template_ "${Prefix}vonly" "${ARCH}-hotio" "ghcr.io/hotio/vonly"
	local Immich="${Prefix}immich" IMMICH="${Prefix^^}IMMICH"
	mkdir -p "${TEMPLATES_FOLDER}/${Immich}"
	printf '%s\n' \
		"services:" \
		"  ${Immich}<__instance>:" \
		"    image: ghcr.io/immich-app/immich-server:\${${IMMICH}<__INSTANCE>__TAG?}" \
		"  # A comment" \
		"  ${Immich}<__instance>-postgres:" \
		"    image: ghcr.io/immich-app/postgres:\${${IMMICH}<__INSTANCE>___POSTGRES__TAG?}" \
		> "${TEMPLATES_FOLDER}/${Immich}/${Immich}.${ARCH}.yml"

	local Q="${Prefix^^}QBIT"
	local -a Test=(
		"${Prefix}qbit" "" ""
		"### Image:|###    * Default: lscr.io/linuxserver/qbit:\${${Q}__TAG}|###      hotio:   ghcr.io/hotio/qbit:\${${Q}__TAG}|###      lsio:    lscr.io/linuxserver/qbit:\${${Q}__TAG}"
		"${Prefix}qbit__4k" "hotio" ""
		"### Image:|###      Default: lscr.io/linuxserver/qbit:\${${Q}__4K__TAG}|###    * hotio:   ghcr.io/hotio/qbit:\${${Q}__4K__TAG}|###      lsio:    lscr.io/linuxserver/qbit:\${${Q}__4K__TAG}"
		"${Prefix}sonarr" "" ""
		"### Image: lscr.io/linuxserver/sonarr:\${${Prefix^^}SONARR__TAG}"
		"${Immich}" "" ""
		"### Image:|###    ${Immich}:          ghcr.io/immich-app/immich-server:\${${IMMICH}__TAG}|###    ${Immich}-postgres: ghcr.io/immich-app/postgres:\${${IMMICH}___POSTGRES__TAG}"
		"${Immich}" "" "${Immich}-postgres"
		"### Image: ghcr.io/immich-app/postgres:\${${IMMICH}___POSTGRES__TAG}"
		"${Prefix}vonly" "hotio" ""
		"### Image:|###    * hotio: ghcr.io/hotio/vonly:\${${Prefix^^}VONLY__TAG}"
		"${Prefix}missing" "" ""
		""
	)
	local -i result=0
	run_unit_tests_pipe "App" "App" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 4)); do
			local -a Lines=()
			run_script 'app_image_header_lines_into_array' Lines "${Test[i]}" "${Test[i + 1]}" "${Test[i + 2]}"
			local Result=''
			if [[ ${#Lines[@]} -gt 0 ]]; then
				Result="$(printf '%s|' "${Lines[@]}")"
				Result="${Result%|}"
			fi
			printf '%s\n' \
				"${Test[i]} [${Test[i + 1]}] [${Test[i + 2]}]" \
				"${Test[i + 3]}" \
				"${Result}"
		done
	) || result=$?
	local App
	for App in "${Apps[@]}" "${Prefix}qbit__4k"; do
		image_variant_test_template_remove "${App}"
		rm -rf "${INSTANCES_FOLDER:?}/${App}" "${INSTANCES_FOLDER:?}/${TEMPLATES_FOLDER_NAME}/${App}"
	done
	return ${result}
}

# Writes a one-service arch file for the image header test: <app>.<Suffix>.yml
# running Image.
_app_image_header_test_template_() {
	local -l App=${1-}
	local Suffix=${2-} Image=${3-}
	mkdir -p "${TEMPLATES_FOLDER}/${App}"
	printf '%s\n' \
		"services:" \
		"  ${App}<__instance>:" \
		"    image: ${Image}:\${${App^^}<__INSTANCE>__TAG?}" \
		> "${TEMPLATES_FOLDER}/${App}/${App}.${Suffix}.yml"
}

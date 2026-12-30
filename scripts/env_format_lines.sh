#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=()

env_format_lines() {
	local CurrentEnvFile=${1-}
	local DefaultEnvFile=${2-}
	local APPNAME=${3-}
	local FileLabel=${4-}
	APPNAME=${APPNAME^^}

	local GlobalVarsHeading="Global Variables"
	local AppDeprecatedTag=" [*DEPRECATED*]"
	local AppDisabledTag=" (Disabled)"
	local AppUserDefinedTag=" (User Defined)"
	local UserDefinedVarsTag=" (User Defined Variables)"
	local UserDefinedGlobalVarsTag=" (User Defined)"

	local -a CurrentEnvLines=()
	run_script 'env_lines_into_array' CurrentEnvLines "${CurrentEnvFile}"

	local App_Name=''
	local AppDescription=''
	local AppIsUserDefined=''
	local -a FormattedEnvLines=()
	# FileLabel, when set, is a single standalone line placed above whatever
	# heading block follows (unconditionally -- the global .env case has no
	# app heading of its own, but still gets this line) -- the file's own
	# full path, shown on every file (global .env and every app's
	# .env.app.*, not gated on a multi-service app having more than one), so
	# it's always clear which file this is even when read outside DS
	# (a direct edit, or a backed-up copy found later).
	# env_update inserts a "Last written:" line after it when it writes the file.
	if [[ -n ${FileLabel} ]]; then
		FormattedEnvLines+=("### File:         ${FileLabel}")
		FormattedEnvLines+=("")
	fi
	if [[ -n ${APPNAME-} ]]; then
		# APPNAME is specified and added, output main app heading
		local AppName
		run_script 'app_nicename_into' AppName "${APPNAME}"
		App_Name="${AppName}"
		if run_script 'app_is_user_defined' "${APPNAME}"; then
			AppIsUserDefined='Y'
		else
			run_script 'app_displayname_into' App_Name "${APPNAME}"
		fi
		AppDescription="$(run_script 'app_description' "${APPNAME}" | wordwrap_pipe 75)"
		local HeadingTitle="${App_Name}"
		if [[ ${AppIsUserDefined} == Y ]]; then
			HeadingTitle+="${AppUserDefinedTag}"
		else
			run_script 'app_is_deprecated' "${APPNAME}" && HeadingTitle+="${AppDeprecatedTag}"
			run_script 'app_is_disabled' "${APPNAME}" && HeadingTitle+="${AppDisabledTag}"
		fi

		local -a HeadingText=()
		HeadingText+=("")
		readarray -t -O ${#HeadingText[@]} HeadingText < <(printf '%b\n' "${HeadingTitle}")
		if [[ ${App_Name} != "${AppName}" ]]; then
			HeadingText+=("Name in commands: ${AppName}")
		fi
		HeadingText+=("")
		readarray -t -O ${#HeadingText[@]} HeadingText < <(printf '%b\n' "${AppDescription}")
		HeadingText+=("")
		for line in "${HeadingText[@]}"; do
			local trimmed="${line%"${line##*[![:space:]]}"}"
			FormattedEnvLines+=("###${trimmed:+ ${trimmed}}")
		done

		# The template's var file is the default file's name with the instance
		# name put back to the base app's (".env.app.radarr__4k" is from
		# ".env.app.radarr").
		local VarFile=''
		if [[ -n ${DefaultEnvFile} ]]; then
			local BaseAppName
			run_script 'appname_to_baseappname_into' BaseAppName "${APPNAME}"
			VarFile="${DefaultEnvFile##*/}"
			VarFile="${VarFile/"${APPNAME,,}"/"${BaseAppName,,}"}"
		fi

		# The image each image source runs, and which one is picked: from the
		# lines being formatted (unsaved .env edits) when they hold the
		# variable, else the saved .env. A per-service file (".env.app.*___postgres")
		# shows only its own service.
		if [[ ${AppIsUserDefined} != Y ]]; then
			local SourceFile="${COMPOSE_ENV}" CurrentLine
			for CurrentLine in "${CurrentEnvLines[@]-}"; do
				if [[ ${CurrentLine} =~ ^[[:space:]]*${APPNAME}__IMAGE_SOURCE[[:space:]]*= ]]; then
					SourceFile="${CurrentEnvFile}"
					break
				fi
			done
			local ImageSource ImageService=''
			run_script 'app_image_source_into' ImageSource "${APPNAME}" "${SourceFile}"
			if [[ ${VarFile} == *___?* ]]; then
				ImageService="${APPNAME,,}-${VarFile#*___}"
				ImageService="${ImageService,,}"
			fi
			local -a ImageLines=()
			run_script 'app_image_header_lines_into_array' ImageLines "${APPNAME}" "${ImageSource}" "${ImageService}"
			if [[ ${#ImageLines[@]} -gt 0 ]]; then
				FormattedEnvLines+=("${ImageLines[@]}")
				FormattedEnvLines+=("###")
			fi
		fi

		# When the app's template and this file's template last changed.
		if [[ ${AppIsUserDefined} != Y && -n ${DefaultEnvFile} ]]; then
			local -a TimestampLines=()
			run_script 'app_template_timestamp_lines_into_array' TimestampLines "${APPNAME}" "${VarFile}"
			if [[ -n ${TimestampLines[*]-} ]]; then
				FormattedEnvLines+=("${TimestampLines[@]}")
				FormattedEnvLines+=("###")
			fi
		fi
	fi
	if [[ -n ${DefaultEnvFile} && -f ${DefaultEnvFile} ]]; then
		# Default file is specified and exists, add the contents verbatim
		readarray -t -O ${#FormattedEnvLines[@]} FormattedEnvLines < "${DefaultEnvFile}"
		if [[ -n ${FormattedEnvLines[*]} ]]; then
			# Add a blank if there are existing lines (not at top of file)
			FormattedEnvLines+=("")
		fi
	fi

	# FormattedEnvVarIndex["VarName"]=index position of line in FormattedEnvLines
	local -A FormattedEnvVarIndex=()
	_build_var_index

	if [[ -n ${CurrentEnvLines[*]} ]]; then
		# Update the default variables
		for index in "${!CurrentEnvLines[@]}"; do
			local line=${CurrentEnvLines[index]}
			local VarName=${line%%=*}
			if [[ -n ${FormattedEnvVarIndex[$VarName]-} ]]; then
				# Variable already exists, update its value
				_update_line "${line}" "${VarName}"
				unset 'CurrentEnvLines[index]'
			fi
		done
		CurrentEnvLines=("${CurrentEnvLines[@]-}")
		if [[ -n ${CurrentEnvLines[*]} ]]; then
			if [[ -z ${APPNAME-} || ${AppIsUserDefined} != Y ]]; then
				# Add the "User Defined" heading
				local HeadingTitle
				if [[ -n ${App_Name-} ]]; then
					HeadingTitle="${App_Name}${UserDefinedVarsTag}"
				else
					HeadingTitle="${GlobalVarsHeading}${UserDefinedGlobalVarsTag}"
				fi
				local HeadingText=()
				HeadingText+=("")
				readarray -t -O ${#HeadingText[@]} HeadingText < <(printf '%b\n' "${HeadingTitle}")
				HeadingText+=("")
				for line in "${HeadingText[@]}"; do
					local trimmed="${line%"${line##*[![:space:]]}"}"
					FormattedEnvLines+=("###${trimmed:+ ${trimmed}}")
				done
			fi
			# Add the user defined variables
			for index in "${!CurrentEnvLines[@]}"; do
				local line=${CurrentEnvLines[index]}
				local VarName=${line%%=*}
				if [[ -n ${FormattedEnvVarIndex[$VarName]-} ]]; then
					# Variable already exists, update its value
					_update_line "${line}" "${VarName}"
				else
					# Variable is new, add it
					_add_line "${line}" "${VarName}"
				fi
			done
			FormattedEnvLines+=("")
		fi
	else
		FormattedEnvLines+=("")
	fi

	# Remove all trailing empty strings to avoid extra newlines from printf
	# This ensures parity with Go's strings.Join which doesn't add a trailing delimiter.
	while [[ ${#FormattedEnvLines[@]} -gt 0 && -z ${FormattedEnvLines[-1]-} ]]; do
		unset 'FormattedEnvLines[-1]'
	done

	if [[ ${#FormattedEnvLines[@]} -gt 0 ]]; then
		printf "%s\n" "${FormattedEnvLines[@]}"
	fi
}

_build_var_index() {
	FormattedEnvVarIndex=()
	local i line
	for i in "${!FormattedEnvLines[@]}"; do
		line="${FormattedEnvLines[${i}]}"
		if [[ ${line} =~ ^([A-Za-z0-9_]+)= ]]; then
			FormattedEnvVarIndex["${BASH_REMATCH[1]}"]="${i}"
		fi
	done
}

_update_line() {
	local line="${1}"
	local varname="${2:-${line%%=*}}"
	FormattedEnvLines[${FormattedEnvVarIndex[${varname}]}]="${line}"
}

_add_line() {
	local line="${1}"
	local varname="${2:-${line%%=*}}"
	FormattedEnvLines+=("${line}")
	FormattedEnvVarIndex["${varname}"]=$((${#FormattedEnvLines[@]} - 1))
}

test_env_format_lines() {
	local CurrentEnvFile DefaultEnvFile
	CurrentEnvFile=$(mktemp -t "${APPLICATION_NAME}.${FUNCNAME[0]}.CurrentEnvFile.XXXXXXXXXX")
	DefaultEnvFile=$(mktemp -t "${APPLICATION_NAME}.${FUNCNAME[0]}.DefaultEnvFile.XXXXXXXXXX")
	printf 'ALLOW_CORS=1\n' > "${CurrentEnvFile}"

	notice "Without a FileLabel (existing behavior, unchanged):"
	run_script 'env_format_lines' "${CurrentEnvFile}" "${DefaultEnvFile}" "WATCHTOWER" | while IFS= read -r line; do notice "[${line}]"; done

	notice "With a FileLabel (standalone line above the unchanged heading block):"
	local -a Result
	readarray -t Result < <(run_script 'env_format_lines' "${CurrentEnvFile}" "${DefaultEnvFile}" "WATCHTOWER" ".env.app.watchtower-database")
	printf '[%s]\n' "${Result[@]}" | while IFS= read -r line; do notice "${line}"; done

	local -i result=0
	if [[ ${Result[0]} != "### File:         .env.app.watchtower-database" ]]; then
		error "Expected first line to be the File line, got [${Result[0]}]"
		result=1
	fi
	if [[ ${Result[1]-UNSET} != "" ]]; then
		error "Expected second line to be blank, got [${Result[1]-UNSET}]"
		result=1
	fi
	if [[ ${Result[2]} != "###" ]]; then
		error "Expected third line to start the unchanged heading block ('###'), got [${Result[2]}]"
		result=1
	fi

	notice "With a FileLabel and no APPNAME (global .env case, no app heading):"
	local -a GlobalResult
	readarray -t GlobalResult < <(run_script 'env_format_lines' "${CurrentEnvFile}" "${DefaultEnvFile}" "" "/home/user/.config/compose/.env")
	printf '[%s]\n' "${GlobalResult[@]}" | while IFS= read -r line; do notice "${line}"; done
	if [[ ${GlobalResult[0]} != "### File:         /home/user/.config/compose/.env" ]]; then
		error "Expected first line to be the File line even with no APPNAME, got [${GlobalResult[0]}]"
		result=1
	fi
	if [[ ${GlobalResult[1]-UNSET} != "" ]]; then
		error "Expected second line to be blank, got [${GlobalResult[1]-UNSET}]"
		result=1
	fi

	user_template_test_folder_create
	mkdir -p "${USER_APPS_FOLDER}/zznames"
	printf '%s\n' \
		"services:" \
		"  zznames<__instance>:" \
		"    labels:" \
		'      com.dockstarter.appinfo.displayname: "Zz (New)"' \
		'      com.dockstarter.appinfo.nicename: "ZzNames<__Instance>"' \
		> "${USER_APPS_FOLDER}/zznames/zznames.labels.yml"
	local COMPOSE_ENV
	COMPOSE_ENV=$(mktemp -t "${APPLICATION_NAME}.${FUNCNAME[0]}.COMPOSE_ENV.XXXXXXXXXX")
	printf '%s\n' "ZZNAMES__ENABLED='true'" "ZZNAMES__TWO__ENABLED='false'" > "${COMPOSE_ENV}"
	local -a Test=(
		ZZNAMES "### Zz (New)|### Name in commands: ZzNames"
		ZZNAMES__TWO "### ZzNames__Two (Disabled)|###"
		ZZNAMES__MINE "### Zznames__Mine (User Defined)|###"
	)
	run_unit_tests_pipe "App" "App" "" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			local -a Lines
			readarray -t Lines < <(run_script 'env_format_lines' "${CurrentEnvFile}" "${DefaultEnvFile}" "${Test[i]}")
			printf '%s\n' \
				"${Test[i]}" \
				"${Test[i + 1]}" \
				"${Lines[1]}|${Lines[2]}"
		done
	) || result=1
	user_template_test_folder_remove

	rm -f "${CurrentEnvFile}" "${DefaultEnvFile}" "${COMPOSE_ENV}"
	return ${result}
}

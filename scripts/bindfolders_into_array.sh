#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=()

bindfolders_into_array() {
	# bindfolders_into_array OutArray [File]
	#
	# Returns the folders and files that the services in File (docker-compose.yml if not
	# given) mount: for each, its path, and then the one that it has in the container. File has
	# to be in the layout that `docker compose config` writes.
	local -n _bfia_out_="${1}"
	assert_nameref_is_array "${1}"
	local _bfia_File_=${2:-${DOCKER_COMPOSE_FILE}}
	_bfia_out_=()
	if [[ ! -f ${_bfia_File_} ]]; then
		return 0
	fi

	local _bfia_Line_ _bfia_Part_='' _bfia_Source_='' _bfia_Target_
	while IFS= read -r _bfia_Line_; do
		case "${_bfia_Part_}:${_bfia_Line_}" in
			source:*' target: '*)
				if [[ ${_bfia_Source_} == \'*\' ]]; then
					_bfia_Source_="${_bfia_Source_:1:-1}"
					_bfia_Source_="${_bfia_Source_//\'\'/\'}"
				fi
				if [[ ${_bfia_Source_} == /* ]]; then
					_bfia_Target_="${_bfia_Line_#*target: }"
					_bfia_Target_="${_bfia_Target_#\'}"
					_bfia_out_+=("${_bfia_Source_//\$\$/\$}" "${_bfia_Target_%\'}")
				fi
				_bfia_Part_=''
				;;
			source:*)
				# The rest of a long name that's split over more lines
				_bfia_Source_+=" ${_bfia_Line_#"${_bfia_Line_%%[! ]*}"}"
				;;
			*' - type: bind')
				_bfia_Part_='bind'
				;;
			bind:*' source: '*)
				_bfia_Source_="${_bfia_Line_#*source: }"
				_bfia_Part_='source'
				;;
		esac
	done < "${_bfia_File_}"
}

test_bindfolders_into_array() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local TestFile
	TestFile=$(mktemp -t "${APPLICATION_NAME}.${FUNCNAME[0]}.XXXXXXXXXX") ||
		fatal \
			"Failed to create temporary file." \
			"Failing command: {{|FailingCommand|}}mktemp -t \"${APPLICATION_NAME}.${FUNCNAME[0]}.XXXXXXXXXX\""
	# The lines after "source: ", expected path
	# shellcheck disable=SC2016 # Expressions don't expand in single quotes, use double quotes for that.
	local -a Test=(
		"/plain" "/plain"
		"/two words/x" "/two words/x"
		"'/hash #1'" "/hash #1"
		"'/colon: it''s'" "/colon: it's"
		"/source: x" "/source: x"
		'/dollar$$x' '/dollar$x'
		$'/a long name that\n          is split\n          twice' "/a long name that is split twice"
		$'\'/it\'\'s\n          split #2\'' "/it's split #2"
		"relative" ""
	)
	local -i result=0
	run_unit_tests_pipe "File" "Folder" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			printf '%s\n' \
				"services:" \
				"  app:" \
				"    volumes:" \
				"      - type: volume" \
				"        source: /named" \
				"        target: /a" \
				"      - type: bind" \
				"        source: ${Test[i]}" \
				"        target: '/b'" \
				"        bind: {}" \
				> "${TestFile}"
			local -a Folders
			run_script 'bindfolders_into_array' Folders "${TestFile}"
			printf '%s\n' \
				"${Test[i]//$'\n'/|}" \
				"${Test[i + 1]:+${Test[i + 1]} in /b}" \
				"${Folders[0]-}${Folders[1]:+ in ${Folders[1]}}"
		done
	) || result=$?
	rm -f "${TestFile}"
	return ${result}
}

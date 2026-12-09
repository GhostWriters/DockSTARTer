#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=()

# Succeeds when the override file (or the given file) defines at least one service
# under a top-level "services:" key. Reads the file directly, so it works before
# docker is installed.
override_has_services() {
	local OverrideFile=${1:-${COMPOSE_OVERRIDE}}

	if [[ ! -f ${OverrideFile} ]]; then
		return 1
	fi
	local InServices='' Line
	while IFS= read -r Line || [[ -n ${Line} ]]; do
		Line="${Line%$'\r'}"
		if [[ ${Line} =~ ^[[:space:]]*(#|$) ]]; then
			continue
		fi
		if [[ -n ${InServices} ]]; then
			# The first indented line under "services:" is a service
			[[ ${Line} =~ ^[[:space:]] ]]
			return
		fi
		if [[ ${Line} =~ ^services:[[:space:]]*(#.*)?$ ]]; then
			InServices=1
		elif [[ ${Line} =~ ^services:[[:space:]]*\{[[:space:]]*\} ]]; then
			return 1
		elif [[ ${Line} =~ ^services:[[:space:]]*\{ ]]; then
			return 0
		fi
	done < "${OverrideFile}"
	return 1
}

test_override_has_services() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local -i result=0
	local TestFile
	TestFile=$(mktemp -t "${APPLICATION_NAME}.${FUNCNAME[0]}.TestFile.XXXXXXXXXX") ||
		fatal \
			"Failed to create temporary file." \
			"Failing command: {{|FailingCommand|}}mktemp -t \"${APPLICATION_NAME}.${FUNCNAME[0]}.TestFile.XXXXXXXXXX\""
	# Label, file contents (printf %b), expected result
	local -a Test=(
		"service" 'services:\n  hello:\n    image: hello-world\n' "YES"
		"comments and blank lines" '# comment\nservices: # apps\n\n  # a comment\n  hello:\n    image: hello-world\n' "YES"
		"flow style service" 'services: {hello: {image: hello-world}}\n' "YES"
		"empty services key" 'services:\n' "no"
		"empty flow services" 'services: {}\n' "no"
		"key after services" 'services:\nnetworks:\n  default:\n' "no"
		"no services key" 'networks:\n  default:\n' "no"
		"empty file" '' "no"
		"no file" 'NOFILE' "no"
	)
	run_unit_tests_pipe "Override" "Override" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 3)); do
			local File="${TestFile}"
			if [[ ${Test[i + 1]} == NOFILE ]]; then
				File="${TestFile}.missing"
			else
				printf '%b' "${Test[i + 1]}" > "${TestFile}"
			fi
			local Result="no"
			if run_script 'override_has_services' "${File}"; then
				Result="YES"
			fi
			printf '%s\n' \
				"${Test[i]}" \
				"${Test[i + 2]}" \
				"${Result}"
		done
	)
	result=$?
	rm -f "${TestFile}"
	return ${result}
}

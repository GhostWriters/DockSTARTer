#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=()

app_image_source_normalize_into() {
	# app_image_source_normalize_into OutVar Value
	#
	# Returns Value as an image source: trimmed and lowercased, with "default"
	# meaning blank, the template's default image.
	local -n _aisni_out_="${1}"
	assert_nameref_is_string "${1}"
	local -l _aisni_Value_=${2-}

	_aisni_Value_="${_aisni_Value_#"${_aisni_Value_%%[![:space:]]*}"}"
	_aisni_Value_="${_aisni_Value_%"${_aisni_Value_##*[![:space:]]}"}"
	if [[ ${_aisni_Value_} == "default" ]]; then
		_aisni_Value_=""
	fi
	_aisni_out_="${_aisni_Value_}"
}

test_app_image_source_normalize_into() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local -a Test=(
		"" ""
		"  " ""
		"default" ""
		" Default " ""
		"DEFAULT" ""
		"hotio" "hotio"
		" HOTIO " "hotio"
		"Lsio" "lsio"
	)
	run_unit_tests_pipe "Var" "Var" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			local Result
			run_script 'app_image_source_normalize_into' Result "${Test[i]}"
			printf '%s\n' \
				"'${Test[i]}'" \
				"'${Test[i + 1]}'" \
				"'${Result}'"
		done
	)
}

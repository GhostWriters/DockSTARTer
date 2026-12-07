#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=()

app_variant_file_into() {
	# app_variant_file_into OutVar APPNAME FilenameTemplate Source [arch]
	#
	# Returns the filename template to use for FilenameTemplate with image source
	# Source, or blank when that image doesn't use the file at all. Blank Source uses
	# FilenameTemplate. A variant's copy (<name>-<Source>.yml) replaces the untagged
	# file; an empty copy means the image doesn't use it. Other files fall back to the
	# untagged file, except an arch file (given "arch"): returns false when the image
	# has no arch file or an empty one, as it isn't available on that arch.
	local -n _avfi_out_="${1}"
	assert_nameref_is_string "${1}"
	local -l _avfi_appname_=${2-}
	local _avfi_FilenameTemplate_=${3-}
	local _avfi_Source_=${4-}
	local _avfi_IsArch_=${5-}

	_avfi_out_="${_avfi_FilenameTemplate_}"
	if [[ -z ${_avfi_Source_} ]]; then
		return 0
	fi
	local -l _avfi_baseapp_
	run_script 'appname_to_baseappname_into' _avfi_baseapp_ "${_avfi_appname_}"
	local _avfi_Variant_="${_avfi_FilenameTemplate_%.yml}-${_avfi_Source_}.yml"
	local _avfi_File_
	run_script 'app_template_file_into' _avfi_File_ "${_avfi_baseapp_}" "${_avfi_Variant_}"
	if [[ -s ${_avfi_File_} ]]; then
		_avfi_out_="${_avfi_Variant_}"
	elif [[ -n ${_avfi_IsArch_} ]]; then
		_avfi_out_=""
		return 1
	elif [[ -f ${_avfi_File_} ]]; then
		_avfi_out_=""
	fi
	return 0
}

test_app_variant_file_into() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local TestApp="zzimagesourcetest"
	image_variant_test_template_create "${TestApp}"
	local NotOnArch="(not available on this arch)"
	local -a Test=(
		"${TestApp} *.yml" "*.yml"
		"${TestApp} *.x86_64.yml - arch" "*.x86_64.yml"
		"${TestApp} *.yml hotio" "*-hotio.yml"
		"${TestApp^^}__4K *.yml hotio" "*-hotio.yml"
		"${TestApp} *.x86_64.yml hotio arch" "*.x86_64-hotio.yml"
		"${TestApp} *.aarch64.yml hotio arch" "${NotOnArch}"
		"${TestApp} *.armv7l.yml hotio arch" "${NotOnArch}"
		"${TestApp} *.ports.yml hotio" "*.ports.yml"
		"${TestApp} *.hostname.yml hotio" "*.hostname-hotio.yml"
		"${TestApp} *.devices.yml hotio" "(skipped)"
	)
	local -i result=0
	run_unit_tests_pipe "App" "App" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			# Fields: app, filename template, source ("-" for blank), "arch".
			local App Template Source IsArch Result
			IFS=' ' read -r App Template Source IsArch <<< "${Test[i]}"
			if [[ ${Source-} == "-" ]]; then
				Source=""
			fi
			if run_script 'app_variant_file_into' Result "${App}" "${Template}" "${Source-}" "${IsArch-}"; then
				Result="${Result:-(skipped)}"
			else
				Result="${NotOnArch}"
			fi
			printf '%s\n' \
				"${Test[i]}" \
				"${Test[i + 1]}" \
				"${Result}"
		done
	) || result=$?
	image_variant_test_template_remove "${TestApp}"
	return ${result}
}

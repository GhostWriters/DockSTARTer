#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=()

app_image_source_into() {
	# app_image_source_into OutVar APPNAME [VarFile]
	#
	# Returns APPNAME's image source from VarFile (the global .env file if not given):
	# APPNAME__IMAGE_SOURCE trimmed and lowercased, with "default" meaning blank, the
	# template's default image.
	local -n _aisi_out_="${1}"
	assert_nameref_is_string "${1}"
	local _aisi_APPNAME_=${2-}
	local _aisi_VarFile_=${3:-$COMPOSE_ENV}

	local -l _aisi_Value_
	run_script 'env_get_into' _aisi_Value_ "${_aisi_APPNAME_^^}__IMAGE_SOURCE" "${_aisi_VarFile_}"
	run_script 'app_image_source_normalize_into' _aisi_out_ "${_aisi_Value_}"
}

test_app_image_source_into() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local VarFile
	VarFile=$(mktemp -t "${APPLICATION_NAME}.${FUNCNAME[0]}.VarFile.XXXXXXXXXX")
	cat > "${VarFile}" << 'EOF'
QBIT__IMAGE_SOURCE='hotio'
QBIT__4K__IMAGE_SOURCE=' HOTIO ' # A comment
SONARR__IMAGE_SOURCE=Default
RADARR__IMAGE_SOURCE=
EOF
	local -a Test=(
		QBIT hotio
		QBIT__4K hotio
		qbit hotio
		SONARR ""
		RADARR ""
		LIDARR ""
	)
	local -i result=0
	run_unit_tests_pipe "App" "App" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			local Result
			run_script 'app_image_source_into' Result "${Test[i]}" "${VarFile}"
			printf '%s\n' \
				"${Test[i]}" \
				"${Test[i + 1]}" \
				"${Result}"
		done
	) || result=$?
	rm -f "${VarFile}"
	return ${result}
}

#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=(
	find
)

app_starterfiles_into_array() {
	# app_starterfiles_into_array OutArray APPNAME [VarFile]
	#
	# Returns the files that APPNAME's template has for its config folders: for each, its path
	# in the template, and then the one where the app looks for it. They're in the template's
	# folder config, or config-<source> if VarFile (the global .env file if not given) chooses
	# another image than the default. In there, <app> stands for the app's own config folder,
	# and <app>-<name> for the one that its container <name> has. The second path of a file
	# that's in another folder is blank.
	local -n _asia_out_="${1}"
	assert_nameref_is_array "${1}"
	local -l _asia_appname_=${2-}
	local _asia_VarFile_=${3:-$COMPOSE_ENV}
	_asia_out_=()

	local -l _asia_baseapp_
	run_script 'appname_to_baseappname_into' _asia_baseapp_ "${_asia_appname_}"
	local _asia_Folder_
	run_script 'app_template_folder_into' _asia_Folder_ "${_asia_appname_}"
	_asia_Folder_+="/config"
	if ! compgen -G "${_asia_Folder_}*" > /dev/null; then
		return 0
	fi
	local _asia_Source_
	run_script 'app_image_source_into' _asia_Source_ "${_asia_appname_}" "${_asia_VarFile_}"
	_asia_Folder_+="${_asia_Source_:+-${_asia_Source_}}"
	if [[ ! ${_asia_Source_} =~ ^[a-z0-9]*$ || ! -d ${_asia_Folder_} ]]; then
		return 0
	fi

	local _asia_ConfigFolder_
	# shellcheck disable=SC2016 # Expressions don't expand in single quotes, use double quotes for that.
	_asia_ConfigFolder_="$(run_script 'expand_vars_using_varfile' '${DOCKER_VOLUME_CONFIG}' '' "${_asia_VarFile_}")"
	if [[ ${_asia_ConfigFolder_} != /* ]]; then
		return 0
	fi
	local _asia_File_
	while IFS= read -r _asia_File_; do
		local _asia_Name_="${_asia_File_#"${_asia_Folder_}/"}" _asia_Target_=''
		if [[ ${_asia_Name_} == "${_asia_baseapp_}"/* || ${_asia_Name_} == "${_asia_baseapp_}"-*/* ]]; then
			_asia_Target_="${_asia_ConfigFolder_%/}/${_asia_appname_}${_asia_Name_#"${_asia_baseapp_}"}"
		fi
		_asia_out_+=("${_asia_File_}" "${_asia_Target_}")
	done < <(${FIND} "${_asia_Folder_}" -type f | sort)
}

test_app_starterfiles_into_array() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	user_template_test_folder_create
	local Folder="${USER_APPS_FOLDER}/zzusertemplate"
	mkdir -p "${Folder}/config/zzusertemplate/two words" "${Folder}"/config-hotio/zzusertemplate{,-db/db} "${Folder}"/config-official/{sonarr,zzusertemplates}
	printf 'services: {}\n' > "${Folder}/zzusertemplate.yml"
	printf 'a\n' > "${Folder}/config/zzusertemplate/two words/a.yml"
	printf 'b\n' > "${Folder}/config/zzusertemplate/b.conf"
	printf 'c\n' > "${Folder}/config-hotio/zzusertemplate/c.toml"
	printf 'd\n' > "${Folder}/config-hotio/zzusertemplate-db/db/d.cnf"
	# These aren't in a folder of the app's
	printf 'e\n' | tee "${Folder}"/config-official/{sonarr/e.toml,zzusertemplate-e.toml,zzusertemplates/e.toml} > /dev/null
	local VarFile="${USER_APPS_FOLDER}/.env"
	cat > "${VarFile}" << 'EOT'
HOME='/zz/home'
DOCKER_VOLUME_CONFIG="${HOME?}/appdata"
ZZUSERTEMPLATE__4K__IMAGE_SOURCE='Hotio'
ZZUSERTEMPLATE__BAD__IMAGE_SOURCE='official'
ZZUSERTEMPLATE__HD__IMAGE_SOURCE='lsio'
ZZUSERTEMPLATE__UP__IMAGE_SOURCE='x/../..'
EOT
	# App, expected result
	local -a Test=(
		ZZUSERTEMPLATE "config/zzusertemplate/b.conf>zzusertemplate/b.conf|config/zzusertemplate/two words/a.yml>zzusertemplate/two words/a.yml"
		ZZUSERTEMPLATE__4K "config-hotio/zzusertemplate-db/db/d.cnf>zzusertemplate__4k-db/db/d.cnf|config-hotio/zzusertemplate/c.toml>zzusertemplate__4k/c.toml"
		ZZUSERTEMPLATE__BAD "config-official/sonarr/e.toml>|config-official/zzusertemplate-e.toml>|config-official/zzusertemplates/e.toml>"
		ZZUSERTEMPLATE__HD ""
		ZZUSERTEMPLATE__UP ""
		SONARR ""
	)
	local -i result=0
	run_unit_tests_pipe "App" "File" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			local -a Files
			run_script 'app_starterfiles_into_array' Files "${Test[i]}" "${VarFile}"
			local Result=''
			for ((j = 0; j < ${#Files[@]}; j += 2)); do
				Result+="${Result:+|}${Files[j]#"${Folder}/"}>${Files[j + 1]#/zz/home/appdata/}"
			done
			printf '%s\n' \
				"${Test[i]}" \
				"${Test[i + 1]}" \
				"${Result}"
		done
	) || result=$?
	user_template_test_folder_remove
	return ${result}
}

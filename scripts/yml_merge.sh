#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

yml_merge() {
	commands_yml_merge
}

commands_yml_merge() {
	if ! run_script 'needs_yml_merge'; then
		# Compose file has already been created, nothing to do
		notice "Enabled app templates already merged to '{{|File|}}docker-compose.yml{{[-]}}'."
		return 0
	fi
	run_script 'appvars_create_all'
	if ! run_script 'needs_yml_merge'; then
		# Compose file has already been created, nothing to do
		notice "Enabled app templates already merged to '{{|File|}}docker-compose.yml{{[-]}}'."
		return 0
	fi
	local COMPOSE_FILE=""
	notice "Adding enabled app templates to merge '{{|File|}}docker-compose.yml{{[-]}}'. Please be patient, this can take a while."
	local -a EnabledApps
	run_script 'app_list_enabled_into_array' EnabledApps
	# The image source each app is merged with, recorded once the merge succeeds.
	local -A MergedSources=()
	for APPNAME in "${EnabledApps[@]-}"; do
		if [[ -z ${APPNAME} ]]; then
			continue
		fi
		local -l appname=${APPNAME}
		local AppName
		run_script 'app_nicename_into' AppName "${APPNAME}"
		local StyledAppName
		run_script 'app_styled_name_into' StyledAppName "${APPNAME}" "${AppName}"
		local APP_FOLDER
		run_script 'app_instance_folder_into' APP_FOLDER "${appname}"
		if [[ -d ${APP_FOLDER}/ ]]; then
			if run_script 'app_is_deprecated' "${APPNAME}"; then
				warn \
					"'${StyledAppName}' IS DEPRECATED!" \
					"Please run '{{|UserCommand|}}${APPLICATION_COMMAND} --status-disable ${AppName}{{[-]}}' to disable it."
			fi
			# The image source picks each file's variant: <name>-<source>.yml.
			local ImageSource
			run_script 'app_image_source_into' ImageSource "${APPNAME}"
			if [[ -n ${ImageSource} ]] && ! run_script 'app_has_image_source' "${appname}" "${ImageSource}"; then
				error "'{{|Var|}}${APPNAME}__IMAGE_SOURCE{{[-]}}' is '${ImageSource}', but ${StyledAppName} has no '${ImageSource}' image."
				return 1
			fi
			local main_template
			run_script 'app_variant_file_into' main_template "${appname}" "*.yml" "${ImageSource}"
			if [[ -z ${main_template} ]]; then
				error "The '${ImageSource}' image of ${StyledAppName} has an empty main file."
				return 1
			fi
			local main_yml
			run_script 'app_instance_file_into' main_yml "${appname}" "${main_template}"
			if [[ -f ${main_yml} ]]; then
				local arch_template
				if ! run_script 'app_variant_file_into' arch_template "${appname}" "*.${ARCH}.yml" "${ImageSource}" arch; then
					error "The '${ImageSource}' image of ${StyledAppName} isn't available on ${ARCH}."
					return 1
				fi
				local arch_yml
				run_script 'app_instance_file_into' arch_yml "${appname}" "${arch_template}"
				if [[ ! -f ${arch_yml} ]]; then
					error "File '{{|File|}}${arch_yml}{{[-]}}' does not exist."
					return 1
				fi
				COMPOSE_FILE="${COMPOSE_FILE}:${arch_yml}"
				local AppNetMode
				run_script 'env_get_into' AppNetMode "${APPNAME}__NETWORK_MODE"
				if [[ -z ${AppNetMode-} ]] || [[ ${AppNetMode} == "bridge" ]]; then
					yml_merge_add_optional_file "${appname}" "*.hostname.yml" "${ImageSource}"
					yml_merge_add_optional_file "${appname}" "*.ports.yml" "${ImageSource}"
				elif [[ -n ${AppNetMode} ]]; then
					yml_merge_add_optional_file "${appname}" "*.netmode.yml" "${ImageSource}"
				fi
				local MultipleStorage
				run_script 'env_get_into' MultipleStorage DOCKER_MULTIPLE_STORAGE
				local -a StorageNumbers=('')
				if is_true "${MultipleStorage}"; then
					StorageNumbers+=(2 3 4)
				fi
				for Number in "${StorageNumbers[@]}"; do
					local StorageOn
					run_script 'env_get_into' StorageOn "${APPNAME}__STORAGE${Number}_ON"
					if [[ -z ${StorageOn-} ]]; then
						run_script 'env_get_into' StorageOn "DOCKER_STORAGE${Number}_ON"
					fi
					if is_true "${StorageOn}"; then
						local StorageVolume
						run_script 'env_get_into' StorageVolume "DOCKER_VOLUME_STORAGE${Number}"
						if [[ -n ${StorageVolume-} ]]; then
							yml_merge_add_optional_file "${appname}" "*.storage${Number}.yml" "${ImageSource}"
						fi
					fi
				done
				local AppDevices
				run_script 'env_get_into' AppDevices "${APPNAME}__DEVICES"
				if is_true "${AppDevices}"; then
					yml_merge_add_optional_file "${appname}" "*.devices.yml" "${ImageSource}"
				fi
				COMPOSE_FILE="${COMPOSE_FILE}:${main_yml}"
				MergedSources["${APPNAME}"]="${ImageSource}"
				info "All configurations for '${StyledAppName}' are included."
			else
				error "File '{{|File|}}${main_yml}{{[-]}}' does not exist."
				return 1
			fi
			run_script 'appfolders_create' "${APPNAME}"
		else
			error "Folder '{{|Folder|}}${APP_FOLDER}/{{[-]}}' does not exist."
			return 1
		fi
	done
	local MKTEMP_COMPOSE_YML
	MKTEMP_COMPOSE_YML=$(mktemp -t "${APPLICATION_NAME}.${FUNCNAME[0]}.MKTEMP_COMPOSE_YML.XXXXXXXXXX") ||
		fatal \
			"Failed to create temporary '{{|File|}}docker-compose.yml{{[-]}}' file." \
			"Failing command: {{|FailingCommand|}}mktemp -t \"${APPLICATION_NAME}.${FUNCNAME[0]}.MKTEMP_COMPOSE_YML.XXXXXXXXXX\""
	if [[ -z ${COMPOSE_FILE} ]]; then
		# No enabled apps: an empty project, so only the override's services run
		notice "No enabled apps. '{{|File|}}docker-compose.yml{{[-]}}' has no services."
		printf 'services: {}\n' > "${MKTEMP_COMPOSE_YML}"
	else
		info "Running compose config to create '{{|File|}}docker-compose.yml{{[-]}}' file from enabled templates."
		export COMPOSE_FILE="${COMPOSE_FILE#:}"
		local -i result=0
		docker compose --project-directory "${COMPOSE_FOLDER}/" config > "${MKTEMP_COMPOSE_YML}" || result=$?
		if [[ ${result} != 0 ]]; then
			rm -f "${MKTEMP_COMPOSE_YML}"
			error \
				"Failed to output compose config." \
				"Failing command: {{|FailingCommand|}}docker compose --project-directory ${COMPOSE_FOLDER}/ config > \"${MKTEMP_COMPOSE_YML}\""
			return ${result}
		fi
	fi
	if [[ ! -f ${COMPOSE_FOLDER}/docker-compose.yml ]] || ! cmp -s "${MKTEMP_COMPOSE_YML}" "${COMPOSE_FOLDER}/docker-compose.yml"; then
		cp -f "${MKTEMP_COMPOSE_YML}" "${COMPOSE_FOLDER}/docker-compose.yml" ||
			fatal \
				"Failed to copy file." \
				"Failing command: {{|FailingCommand|}}cp -f \"${MKTEMP_COMPOSE_YML}\" \"${COMPOSE_FOLDER}/docker-compose.yml\""
	fi
	rm -f "${MKTEMP_COMPOSE_YML}"
	if [[ -z ${COMPOSE_FILE} ]]; then
		if ! run_script 'override_has_services'; then
			# Left marked as needing a merge, so the override is checked again next run
			error "No enabled apps, and '{{|File|}}docker-compose.override.yml{{[-]}}' has no services."
			return 1
		fi
		notice "Using only the services in '{{|File|}}docker-compose.override.yml{{[-]}}'."
	fi
	info "Merging '{{|File|}}docker-compose.yml{{[-]}}' complete."
	run_script 'unset_needs_yml_merge'

	# Warns for each app whose image source changed since its last merge.
	for APPNAME in "${EnabledApps[@]-}"; do
		if [[ -n ${APPNAME} && -v MergedSources["${APPNAME}"] ]]; then
			run_script 'app_image_source_note' "${APPNAME}" "${MergedSources["${APPNAME}"]}"
		fi
	done
	return 0
}

# Adds appname's instance file for FilenameTemplate to COMPOSE_FILE when it exists,
# or image source Source's variant of it; skips it when that image doesn't use it.
yml_merge_add_optional_file() {
	local -l appname=${1-}
	local FilenameTemplate=${2-}
	local Source=${3-}
	run_script 'app_variant_file_into' FilenameTemplate "${appname}" "${FilenameTemplate}" "${Source}"
	if [[ -z ${FilenameTemplate} ]]; then
		return 0
	fi
	local InstanceFile
	run_script 'app_instance_file_into' InstanceFile "${appname}" "${FilenameTemplate}"
	if [[ -f ${InstanceFile} ]]; then
		COMPOSE_FILE="${COMPOSE_FILE}:${InstanceFile}"
	else
		info "File '{{|File|}}${InstanceFile}{{[-]}}' does not exist."
	fi
}

test_yml_merge() {
	run_script 'appvars_create' WATCHTOWER
	cat "${COMPOSE_ENV}"
	run_script 'yml_merge'
	eval "docker compose --project-directory ${COMPOSE_FOLDER}/ config" ||
		fatal \
			"Failed to display compose config." \
			"Failing command: {{|FailingCommand|}}docker compose --project-directory ${COMPOSE_FOLDER}/ config"
	run_script 'appvars_purge' WATCHTOWER
}

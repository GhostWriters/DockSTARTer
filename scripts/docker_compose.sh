#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

docker_compose() {
	local -a InputList
	IFS=$' \t\n\r' read -d '' -ra InputList <<< "$*" || true
	local ComposeInput
	printf -v ComposeInput '%s ' "${InputList[@]}"
	ComposeInput="${ComposeInput% }"
	local Command=${ComposeInput%% *}
	local APPNAME AppName
	if [[ ${ComposeInput} == *" "* ]]; then
		APPNAME=${ComposeInput#* }
		local -a AppList AppNameArray
		IFS=$' \t\n\r' read -d '' -ra AppList <<< "${APPNAME}" || true
		run_script 'app_nicename_into_array' AppNameArray "${AppList[@]}"
		# Each name in its own app style
		local -a StyledNames=()
		local Index Styled
		for Index in "${!AppList[@]}"; do
			run_script 'app_styled_name_into' Styled "${AppList[Index]}" "${AppNameArray[Index]}"
			StyledNames+=("${Styled}")
		done
		printf -v AppName '%s, ' "${StyledNames[@]}"
		AppName="${AppName%, }"
	fi

	local Title="Docker Compose"

	local Question YesNotice NoNotice
	local -a ComposeCommand
	case ${Command} in
		merge | generate)
			Question="Merge enabled app templates to '{{|File|}}docker-compose.yml{{[-]}}'?"
			NoNotice="Not merging enabled app templates to '{{|File|}}docker-compose.yml{{[-]}}'."
			YesNotice="Merging enabled app templates to '{{|File|}}docker-compose.yml{{[-]}}'."
			;;
		down)
			if [[ -n ${AppName-} ]]; then
				Question="Stop and remove: ${AppName}?"
				NoNotice="Not stopping and removing: ${AppName}."
				YesNotice="Stopping and removing ${AppName}."
			else
				Question="Stop and remove containers and networks created by {{|ApplicationName|}}${APPLICATION_NAME}{{[-]}}?"
				NoNotice="Not stopping and removing containers and networks created by {{|ApplicationName|}}${APPLICATION_NAME}{{[-]}}."
				YesNotice="Stopping and removing containers and networks created by {{|ApplicationName|}}${APPLICATION_NAME}{{[-]}}."
			fi
			ComposeCommand[0]="down --remove-orphans ${APPNAME-}"
			;;
		pause)
			if [[ -n ${AppName-} ]]; then
				Question="Pause: ${AppName}?"
				NoNotice="Not pausing: ${AppName}."
				YesNotice="Pausing: ${AppName}."
			else
				Question="Pause all running containers?"
				NoNotice="Not pausing all running containers."
				YesNotice="Pausing all running containers."
			fi
			ComposeCommand[0]="pause ${APPNAME-}"
			;;
		pull)
			if [[ -n ${AppName-} ]]; then
				Question="Pull the latest images for: ${AppName}?"
				NoNotice="Not pulling the latest images for: ${AppName}."
				YesNotice="Pulling the latest images for: ${AppName}."
			else
				Question="Pull the latest images for all enabled services?"
				NoNotice="Not pulling the latest images for all enabled services."
				YesNotice="Pulling the latest images for all enabled services."
			fi
			ComposeCommand[0]="pull --include-deps ${APPNAME-}"
			;;
		restart)
			if [[ -n ${AppName-} ]]; then
				Question="Restart: ${AppName}?"
				NoNotice="Not restarting: ${AppName}."
				YesNotice="Restarting: ${AppName}."
			else
				Question="Restart all stopped and running containers?"
				NoNotice="Not restarting all stopped and running containers."
				YesNotice="Restarting all stopped and running containers."
			fi
			ComposeCommand[0]="restart ${APPNAME-}"
			;;
		stop)
			if [[ -n ${AppName-} ]]; then
				Question="Stop: ${AppName}?"
				NoNotice="Not stopping: ${AppName}."
				YesNotice="Stopping: ${AppName}."
			else
				Question="Stop all running services?"
				NoNotice="Not stopping all running services."
				YesNotice="Stopping all running services."
			fi
			ComposeCommand[0]="stop ${APPNAME-}"
			;;
		unpause)
			if [[ -n ${AppName-} ]]; then
				Question="Unpause: ${AppName}?"
				NoNotice="Not unpausing: ${AppName}."
				YesNotice="Unpausing: ${AppName}."
			else
				Question="Unpause all running containers?"
				NoNotice="Not unpausing all running containers."
				YesNotice="Unpausing all running containers."
			fi
			ComposeCommand[0]="unpause ${APPNAME-}"
			;;
		update)
			if [[ -n ${AppName-} ]]; then
				Question="Update and start: ${AppName}?"
				NoNotice="Not updating and starting: ${AppName}."
				YesNotice="Updating and starting: ${AppName}."
			else
				Question="Update and start containers for all enabled services?"
				NoNotice="Not updating and starting containers for all enabled services."
				YesNotice="Updating and starting containers for all enabled services."
			fi
			ComposeCommand[0]="up -d --remove-orphans --pull always ${APPNAME-}"
			;;
		up)
			if [[ -n ${AppName-} ]]; then
				Question="Start: ${AppName}?"
				NoNotice="Not starting: ${AppName}."
				YesNotice="Starting: ${AppName}."
			else
				Question="Start containers for all enabled services?"
				NoNotice="Not starting containers for all enabled services."
				YesNotice="Starting containers for all enabled services."
			fi
			ComposeCommand[0]="up -d --remove-orphans --pull missing ${APPNAME-}"
			;;
		*)
			Question="Update containers for all enabled services?"
			NoNotice="Not updating containers for all enabled services."
			YesNotice="Updating containers for all enabled services."
			ComposeCommand[0]="up -d --remove-orphans --pull always"
			;;
	esac

	# Docker creates the folders that a container mounts, for root, when it starts
	local StartsContainers=''
	case ${Command} in
		merge | generate | down | pause | pull | stop | unpause) ;;
		*) StartsContainers=1 ;;
	esac

	local -i result=0
	if ! run_script 'question_prompt' Y "${Question}" "${Title}" "${ASSUMEYES:+Y}"; then
		docker_compose_declined "${Title}" "${NoNotice}"
		return 0
	fi

	local SubTitle="${YesNotice}{{[-]}}\n{{|CommandLine|}} ${APPLICATION_COMMAND} --compose ${ComposeInput}"
	local -a ComposeFolders=() UnsureFolders=()
	local Confirmed=''
	#shellcheck disable=SC2034 # (warning): PipePID is passed by name to tui_pipe_open/close via nameref and appears unused to shellcheck.
	local -i PipeFD PipePID
	tui_pipe_open PipeFD PipePID "{{|TitleSuccess|}}${Title}" "${SubTitle}"
	{
		[[ -n ${YesNotice-} ]] && notice "${YesNotice}"
		run_script 'require_docker'
		if ! run_script 'yml_merge'; then
			result=1
		elif [[ -n ${StartsContainers} ]]; then
			run_script 'composefolders_into_array' ComposeFolders
			if [[ -z ${ASSUMEYES-} ]]; then
				local Folder
				for Folder in "${ComposeFolders[@]}"; do
					if run_script 'folder_may_be_unmounted' "${Folder}"; then
						UnsureFolders+=("${Folder}")
					fi
				done
			fi
			if [[ -n ${UnsureFolders[*]-} ]] && in_tui_box; then
				notice "Some folders don't exist. Press Enter to choose what to do."
			fi
		fi
	} >&${PipeFD} 2>&1 || true

	if [[ -n ${UnsureFolders[*]-} ]]; then
		tui_pipe_close PipeFD PipePID
		if ! run_script 'composefolders_confirm' "${UnsureFolders[@]}"; then
			docker_compose_declined "${Title}" "${NoNotice}"
			return 0
		fi
		Confirmed=1
		tui_pipe_open PipeFD PipePID "{{|TitleSuccess|}}${Title}" "${SubTitle}"
	fi

	if [[ ${result} == 0 ]]; then
		{
			if [[ -n ${ComposeFolders[*]-} ]]; then
				run_script 'composefolders_create' "${Confirmed}" "${ComposeFolders[@]}"
				run_script 'starterfiles_copy'
			fi
			for index in "${!ComposeCommand[@]}"; do
				local -a Command=(
					docker compose --project-directory "${COMPOSE_FOLDER}/"
				)
				local -a CommandArgs
				IFS=' ' read -ra CommandArgs <<< "${ComposeCommand[index]}"
				if ! RunAndLog notice "" error "Failed to run compose." "${Command[@]}" "${CommandArgs[@]}"; then
					result=1
					break
				fi
			done
		} >&${PipeFD} 2>&1 || true
	fi
	tui_pipe_close PipeFD PipePID
	return ${result}
}

# Shows that nothing is done, as the user answered no.
docker_compose_declined() {
	local Title=${1-}
	local NoNotice=${2-}
	#shellcheck disable=SC2034 # (warning): PipePID is passed by name to tui_pipe_open/close via nameref and appears unused to shellcheck.
	local -i PipeFD PipePID
	tui_pipe_open PipeFD PipePID "{{|TitleError|}}${Title}" "${NoNotice}"
	{ [[ -n ${NoNotice-} ]] && notice "${NoNotice}" || true; } >&${PipeFD} 2>&1
	tui_pipe_close PipeFD PipePID
}

test_docker_compose() {
	run_script 'appvars_create' WATCHTOWER
	cat "${COMPOSE_ENV}"
	run_script 'yml_merge'
	notice "COMPOSE_FOLDER: ${COMPOSE_FOLDER}"
	eval "docker compose --project-directory ${COMPOSE_FOLDER}/ config" ||
		fatal \
			"Failed to display compose config." \
			"Failing command: {{|FailingCommand|}}docker compose --project-directory ${COMPOSE_FOLDER}/ config"
	run_script 'docker_compose'
}

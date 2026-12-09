#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

# The user's character set, saved before LC_ALL=C below when it's UTF-8, for
# tui_exec. Only an installed locale is used (ssh can pass along one the host
# lacks), falling back to C.UTF-8. Kept when already set, so a re-run of DS1
# doesn't lose it.
if [[ -z ${TUI_CTYPE+x} ]]; then
	declare -gx TUI_CTYPE=''
	_user_ctype_=${LC_ALL:-${LC_CTYPE:-${LANG:-}}}
	if [[ ${_user_ctype_,,} =~ utf-?8 ]]; then
		if command -v locale &> /dev/null; then
			_installed_locales_=$(locale -a 2> /dev/null || true)
			_installed_locales_=${_installed_locales_,,}
			_installed_locales_=${_installed_locales_//-/}
			for _try_ctype_ in "${_user_ctype_}" C.UTF-8; do
				_try_name_=${_try_ctype_,,}
				if [[ $'
'${_installed_locales_}$'
' == *$'
'${_try_name_//-/}$'
'* ]]; then
					TUI_CTYPE=${_try_ctype_}
					break
				fi
			done
			unset _installed_locales_ _try_ctype_ _try_name_
		else
			TUI_CTYPE=${_user_ctype_}
		fi
	fi
	unset _user_ctype_
fi

declare -gx LC_ALL=C

# Environment Information

declare -rgx APPLICATION_CACHE_FOLDER="${XDG_CACHE_HOME}/${APPLICATION_NAME,,}"
if [[ -e ${APPLICATION_CACHE_FOLDER} ]]; then
	sudo rm -rf "${APPLICATION_CACHE_FOLDER}"
fi
declare -rgx APPLICATION_STATE_FOLDER="${XDG_STATE_HOME}/${APPLICATION_NAME,,}"

declare -rgx APPLICATION_ASSETS_FOLDER="${SCRIPTPATH}/assets"

declare -rgx DEFAULTS_FOLDER_NAME="defaults"
declare -rgx THEME_FOLDER_NAME="themes"
declare -rgx APP_ENV_FOLDER_NAME="env_files"

declare -rgx TEMPLATES_FOLDER_NAME=".apps"
declare -rgx INSTANCES_FOLDER_NAME="instances"
declare -rgx TIMESTAMPS_FOLDER_NAME="timestamps"
declare -rgx TEMP_FOLDER_NAME="temp"
declare -rgx APPLICATION_INI_NAME="${APPLICATION_NAME,,}.ini"
declare -rgx APPLICATION_TOML_NAME="${APPLICATION_NAME,,}.toml"
declare -rgx THEME_FILE_NAME="theme.toml"
declare -rgx THEME_FILE_EXT=".dstheme"

declare -rgx TEMPLATES_PARENT_FOLDER="${APPLICATION_STATE_FOLDER}/${TEMPLATES_PARENT_FOLDER_NAME}/${TEMPLATES_REPO_FOLDER_NAME}"
declare -rgx TEMPLATES_FOLDER="${TEMPLATES_PARENT_FOLDER}/${TEMPLATES_FOLDER_NAME}"
declare -rgx TEMP_FOLDER="${APPLICATION_CACHE_FOLDER}/${TEMP_FOLDER_NAME}"
declare -rgx EXTRACTED_THEME_FILE="${TEMP_FOLDER}/${THEME_FILE_NAME}"

declare -gx APPLICATION_CONFIG_FOLDER="${XDG_CONFIG_HOME}/${APPLICATION_NAME,,}"
declare -gx USER_THEMES_FOLDER="${APPLICATION_CONFIG_FOLDER}/${THEME_FOLDER_NAME}"
declare -gx ACTIVE_THEME_FILE="${APPLICATION_STATE_FOLDER}/theme${THEME_FILE_EXT}"

declare -a FolderList=(
	"${APPLICATION_CACHE_FOLDER}"
	"${APPLICATION_STATE_FOLDER}"
	"${TEMPLATES_PARENT_FOLDER}"
	"${TEMP_FOLDER}"
	"${USER_THEMES_FOLDER}"
)
for Folder in "${FolderList[@]}"; do
	if [[ ! -d ${Folder} ]]; then
		if [[ -f ${Folder} ]]; then
			# Folder exists, but it's not a folder, so remove it
			info "Removing existing file '${Folder}' before folder can be created."
			sudo rm -f "${Folder}" ||
				fatal \
					"Failed to remove existing file." \
					"Failing command: {{|FailingCommand|}}sudo rm -f \"${Folder}\""
		fi
		info "Creating folder '{{|Folder|}}${Folder}{{[-]}}'."
		mkdir -p "${Folder}" ||
			fatal \
				"Failed to create folder." \
				"Failing command: {{|FailingCommand|}}mkdir -p \"${Folder}\""
		sudo chown "${DETECTED_PUID}":"${DETECTED_PGID}" "${Folder}" ||
			fatal \
				"Failed to set ownership of folder." \
				"Failing command: {{|FailingCommand|}}sudo chown \"${DETECTED_PUID}\":\"${DETECTED_PGID}\" \"${Folder}\""
		sudo chmod 700 "${Folder}" ||
			fatal \
				"Failed to set permissions of folder." \
				"Failing command: {{|FailingCommand|}}sudo chmod 700 \"${Folder}\""
	fi
done

declare -rgx TIMESTAMPS_FOLDER="${APPLICATION_STATE_FOLDER}/${TIMESTAMPS_FOLDER_NAME}"
if [[ -d ${SCRIPTPATH}/compose/.timestamps ]]; then
	# Migrate old timestamps folder
	if [[ ! -d ${TIMESTAMPS_FOLDER} ]]; then
		mv "${SCRIPTPATH}/compose/.timestamps" "${TIMESTAMPS_FOLDER}" || true
	else
		rm -rf "${SCRIPTPATH}/compose/.timestamps" || true
	fi
fi

declare -gx INSTANCES_FOLDER="${APPLICATION_STATE_FOLDER}/${INSTANCES_FOLDER_NAME}"
if [[ -d ${SCRIPTPATH}/compose/.instances ]]; then
	# Migrate old instances folder
	if [[ ! -d ${INSTANCES_FOLDER} ]]; then
		mv "${SCRIPTPATH}/compose/.instances" "${INSTANCES_FOLDER}" || true
	else
		rm -rf "${SCRIPTPATH}/compose/.instances" || true
	fi
fi

declare -gx APPLICATION_INI_FOLDER="${APPLICATION_CONFIG_FOLDER}"
declare -gx APPLICATION_INI_FILE="${APPLICATION_INI_FOLDER}/${APPLICATION_INI_NAME}"
declare -gx APPLICATION_TOML_FILE="${APPLICATION_CONFIG_FOLDER}/${APPLICATION_TOML_NAME}"

declare -gx DEFAULTS_FOLDER="${APPLICATION_ASSETS_FOLDER}/${DEFAULTS_FOLDER_NAME}"
declare -gx DEFAULT_TOML_FILE="${DEFAULTS_FOLDER}/${APPLICATION_TOML_NAME}"
# Lives in the DockSTARTer-Templates repo root (fetched/cached the same way
# as every per-app template), not as a local embedded asset -- keeps DS1 and
# DockSTARTer2 reading the exact same file instead of two separate copies.
declare -gx COMPOSE_ENV_DEFAULT_FILE="${TEMPLATES_PARENT_FOLDER}/.env"

declare -gx THEME_FOLDER="${APPLICATION_ASSETS_FOLDER}/${THEME_FOLDER_NAME}"

declare -gx COMPOSE_FOLDER
declare -gx CONFIG_FOLDER
declare -gx LITERAL_COMPOSE_FOLDER
declare -gx LITERAL_CONFIG_FOLDER
declare -gx APP_ENV_FOLDER
declare -gx USER_APPS_FOLDER
# Base app name -> resolved template folder (see app_template_folder_into)
declare -gA APP_TEMPLATE_FOLDER_CACHE=()

set_global_variables() {
	if [[ -z ${LITERAL_CONFIG_FOLDER} ]]; then
		fatal "'{{|Var|}}LITERAL_CONFIG_FOLDER{{[-]}}' is not set."
	fi
	if [[ -z ${LITERAL_COMPOSE_FOLDER} ]]; then
		fatal "'{{|Var|}}LITERAL_COMPOSE_FOLDER{{[-]}}' is not set."
	fi
	CONFIG_FOLDER="$(
		expand_vars "${LITERAL_CONFIG_FOLDER}" \
			ScriptFolder "${SCRIPTPATH}" \
			XDG_CONFIG_HOME "${XDG_CONFIG_HOME}" \
			HOME "${DETECTED_HOMEDIR}"
	)"
	LITERAL_CONFIG_FOLDER="$(
		replace_with_vars "${CONFIG_FOLDER}" \
			HOME "${DETECTED_HOMEDIR}"
	)"
	COMPOSE_FOLDER="$(
		expand_vars "${LITERAL_COMPOSE_FOLDER}" \
			ConfigFolder "${CONFIG_FOLDER}" \
			DOCKER_CONFIG_FOLDER "${CONFIG_FOLDER}" \
			ScriptFolder "${SCRIPTPATH}" \
			XDG_CONFIG_HOME "${XDG_CONFIG_HOME}" \
			HOME "${DETECTED_HOMEDIR}"
	)"
	LITERAL_COMPOSE_FOLDER="$(
		replace_with_vars "${COMPOSE_FOLDER}" \
			DOCKER_CONFIG_FOLDER "${CONFIG_FOLDER}" \
			HOME "${DETECTED_HOMEDIR}"
	)"
	declare -gx COMPOSE_FOLDER_NAME
	COMPOSE_FOLDER_NAME="$(basename "${COMPOSE_FOLDER}")"
	declare -gx DOCKER_COMPOSE_FILE="${COMPOSE_FOLDER}/docker-compose.yml"
	declare -gx COMPOSE_OVERRIDE_NAME="docker-compose.override.yml"
	declare -gx COMPOSE_OVERRIDE="${COMPOSE_FOLDER}/${COMPOSE_OVERRIDE_NAME}"
	declare -gx COMPOSE_ENV="${COMPOSE_FOLDER}/.env"
	declare -gx APP_ENV_FOLDER="${COMPOSE_FOLDER}/${APP_ENV_FOLDER_NAME}"
	# User app templates, shared with DockSTARTer2
	declare -gx USER_APPS_FOLDER="${COMPOSE_FOLDER}/user/apps"
	# shellcheck disable=SC2034 # (warning): APP_TEMPLATE_FOLDER_CACHE is read by app_template_folder_into.
	APP_TEMPLATE_FOLDER_CACHE=()
}

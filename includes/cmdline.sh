#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -gxa REST_OF_ARGS_ARRAY=()
declare -gxa CURRENT_FLAGS_ARRAY=()

declare -a ParsedArgs=()

cmdline() {
	parse_arguments parse "$@"
	parse_arguments run "${ParsedArgs[@]}"
}

# Command Line Arguments
parse_arguments() {
	local mode=${1}
	shift

	if [[ ${mode} == "parse" ]]; then
		ParsedArgs=()
	fi

	if [[ -z $* ]]; then
		# No arguments on the command line, nothing to parse
		if [[ ${mode} != "parse" ]]; then
			notice \
				"${APPLICATION_NAME} command: '{{|UserCommand|}}${APPLICATION_COMMAND}{{[-]}}'"
			run_command 0 0
		fi
		return
	fi

	local -i OPTIND
	local OPTARG
	while [[ $# -gt 0 ]]; do
		unset_flags
		local -a CurrentFlags=()
		local -a CurrentCommand=()

		while getopts ":-:acefghilMprRsStTuvVxy" OPTION; do
			if [[ ${OPTION} == "-" ]]; then
				# Rename the long option to --option
				OPTION="--${OPTARG}"
			else
				# Rename the short option to -o
				OPTION="-${OPTION}"
			fi
			case ${OPTION} in
				# --flag
				-f | --force) ;&
				-g | --gui) ;&
				-v | --verbose) ;&
				-x | --debug) ;&
				-y | --yes)
					CurrentFlags+=("${OPTION}")
					continue
					;;

				# --command
				--config-pm-auto) ;&
				--config-pm-list | --config-pm-table) ;&
				--config-pm-existing-list | --config-pm-existing-table) ;&
				--config-show | --show-config) ;&
				-e | --env) ;&
				-i | --install) ;&
				-l | --list) ;&
				--list-builtin) ;&
				--list-deprecated) ;&
				--list-nondeprecated) ;&
				--list-added) ;&
				--list-enabled) ;&
				--list-disabled) ;&
				--list-referenced) ;&
				-p | --prune) ;&
				-R | --reset) ;&
				-S | --select) ;&
				--theme-list | --theme-table) ;&
				--theme-shadows | --theme-no-shadows) ;&
				--theme-scrollbar | --theme-no-scrollbar) ;&
				--theme-lines | --theme-no-lines) ;&
				--theme-borders | --theme-no-borders) ;&
				--uninstall)
					CurrentCommand=("${OPTION}")
					break
					;;

				# --command [ --command ]
				-h | --help)
					CurrentCommand+=("${OPTION}")
					if [[ ${OPTIND} -le $# && ${!OPTIND} == "-"* ]]; then
						CurrentCommand+=("${!OPTIND}")
						OPTIND+=1
					fi
					break
					;;

				# --command param
				-t | --test)
					if [[ ${OPTIND} -gt $# || ${!OPTIND} == "-"* ]]; then
						cmdline_error \
							"${OPTION}" \
							"Command %c requires a script name." \
							"${ParsedArgs[@]}" "${CurrentFlags[@]}" "${CurrentCommand[@]}" "${OPTION}"
						exit 1
					fi
					CurrentCommand+=("${OPTION}" "${!OPTIND}")
					OPTIND+=1
					break
					;;

				--config-display-engine)
					if [[ ${OPTIND} -gt $# || ${!OPTIND} == "-"* ]]; then
						cmdline_error \
							"${OPTION}" \
							"Command %c requires a display engine name." \
							"${ParsedArgs[@]}" "${CurrentFlags[@]}" "${CurrentCommand[@]}" "${OPTION}"
						exit 1
					fi
					CurrentCommand+=("${OPTION}" "${!OPTIND}")
					OPTIND+=1
					break
					;;

				--config-pm)
					if [[ ${OPTIND} -gt $# || ${!OPTIND} == "-"* ]]; then
						cmdline_error \
							"${OPTION}" \
							"Command %c requires a package manager name." \
							"${ParsedArgs[@]}" "${CurrentFlags[@]}" "${CurrentCommand[@]}" "${OPTION}"
						exit 1
					fi
					CurrentCommand+=("${OPTION}" "${!OPTIND}")
					OPTIND+=1
					break
					;;

				-M | --menu)
					CurrentCommand=("${OPTION}")
					if [[ ${OPTIND} -le $# && ${!OPTIND} != "-"* ]]; then
						local MenuCommand=${!OPTIND}
						case "${MenuCommand,,}" in
							main) ;&
							config) ;&
							#config-apps | apps) ;&
							config-app-select | app-select | select) ;&
							config-global | global) ;&
							options) ;&
							options-display | display) ;&
							options-theme | theme)
								CurrentCommand+=("${MenuCommand}")
								OPTIND+=1
								;;
							*)
								cmdline_error \
									"${OPTION}" \
									"Invalid menu option %o" \
									"${ParsedArgs[@]}" "${CurrentFlags[@]}" "${CurrentCommand[@]}" "${!OPTIND}"
								exit 1
								;;
						esac
					fi
					break
					;;

				# --command [param]
				-T | --theme) ;&
				--theme-extract-all) ;&
				--update-app) ;&
				--update-templates)
					CurrentCommand+=("${OPTION}")
					if [[ ${OPTIND} -le $# && ${!OPTIND} != "-"* ]]; then
						CurrentCommand+=("${!OPTIND}")
						OPTIND+=1
					fi
					break
					;;

				# --command param [param]
				--app-template-extract) ;&
				--app-template-new)
					if [[ ${OPTIND} -gt $# || ${!OPTIND} == "-"* ]]; then
						cmdline_error \
							"${OPTION}" \
							"Command %c requires an app name." \
							"${ParsedArgs[@]}" "${CurrentFlags[@]}" "${CurrentCommand[@]}" "${OPTION}"
						exit 1
					fi
					CurrentCommand+=("${OPTION}" "${!OPTIND}")
					OPTIND+=1
					# Optional destination
					if [[ ${OPTIND} -le $# && ${!OPTIND} != "-"* ]]; then
						CurrentCommand+=("${!OPTIND}")
						OPTIND+=1
					fi
					break
					;;

				# --command param [param] [param]
				--theme-extract)
					CurrentCommand+=("${OPTION}")
					if [[ ${OPTIND} -le $# && ${!OPTIND} != "-"* ]]; then
						CurrentCommand+=("${!OPTIND}")
						OPTIND+=1
					else
						cmdline_error "$(printf "'%s' requires a theme name." "${OPTION}")"
						break
					fi
					# Optional destination dir
					if [[ ${OPTIND} -le $# && ${!OPTIND} != "-"* ]]; then
						CurrentCommand+=("${!OPTIND}")
						OPTIND+=1
					fi
					# Optional filename
					if [[ ${OPTIND} -le $# && ${!OPTIND} != "-"* ]]; then
						CurrentCommand+=("${!OPTIND}")
						OPTIND+=1
					fi
					break
					;;

				# --command [param] [param]
				-u | --update) ;&
				-V | --version)
					CurrentCommand+=("${OPTION}")
					if [[ ${OPTIND} -le $# && ${!OPTIND} != "-"* ]]; then
						CurrentCommand+=("${!OPTIND}")
						OPTIND+=1
					fi
					if [[ ${OPTIND} -le $# && ${!OPTIND} != "-"* ]]; then
						CurrentCommand+=("${!OPTIND}")
						OPTIND+=1
					fi
					break
					;;

				# --command=Param
				--env-get=* | --env-get-lower=*) ;&
				--env-get-line=* | --env-get-lower-line=*) ;&
				--env-get-literal=* | --env-get-lower-literal=*)
					local Command="${OPTION%%=*}="
					local Param="${OPTION#*=}"
					if [[ -z ${Param} ]]; then
						cmdline_error \
							"${Command}" \
							"Command %c requires a variable name." \
							"${ParsedArgs[@]}" "${CurrentFlags[@]}" "${CurrentCommand[@]}" "${OPTION}"
						exit 1
					fi
					CurrentCommand+=("${OPTION}")
					break
					;;

				# --command=parameter1,[paremeter2]
				--env-set=* | env-set-lower=*)
					local Command="${OPTION%%=*}="
					local Param="${OPTION#*=}"
					if [[ ${Param} != *","* ]]; then
						cmdline_error \
							"${Command}" \
							"Command %c requires a variable name and a value." \
							"${ParsedArgs[@]}" "${CurrentFlags[@]}" "${CurrentCommand[@]}" "${OPTION}"
						exit 1
					fi
					CurrentCommand+=("${OPTION}")
					break
					;;

				# --command param1=[param2]
				--env-set | --env-set-lower)
					if [[ ${OPTIND} -gt $# || ${!OPTIND} != *"="* ]]; then
						cmdline_error \
							"${OPTION}" \
							"Command %c requires a variable name and a value." \
							"${ParsedArgs[@]}" "${CurrentFlags[@]}" "${CurrentCommand[@]}" "${OPTION}"
						exit 1
					fi
					CurrentCommand+=("${OPTION}" "${!OPTIND}")
					OPTIND+=1
					break
					;;

				# --command param1 ...
				-a | --add) ;&
				--env-appvars | --env-appvars-lines) ;&
				--env-appfiles) ;&
				-s | --status) ;&
				--status-enable | --status-disable)
					if [[ ${OPTIND} -gt $# || ${!OPTIND} == "-"* ]]; then
						cmdline_error \
							"${OPTION}" \
							"Command %c requires one or more application names." \
							"${ParsedArgs[@]}" "${CurrentFlags[@]}" "${CurrentCommand[@]}" "${OPTION}"
						exit 1
					fi
					CurrentCommand+=("${OPTION}")
					while [[ ${OPTIND} -le $# && ${!OPTIND} != "-"* ]]; do
						CurrentCommand+=("${!OPTIND}")
						OPTIND+=1
					done
					break
					;;
				--env-get | --env-get-lower) ;&
				--env-get-line | --env-get-lower-line) ;&
				--env-get-literal | --env-get-lower-literal)
					if [[ ${OPTIND} -gt $# || ${!OPTIND} == "-"* ]]; then
						cmdline_error \
							"${OPTION}" \
							"Command %c requires one or more variable names." \
							"${ParsedArgs[@]}" "${CurrentFlags[@]}" "${CurrentCommand[@]}" "${OPTION}"
						exit 1
					fi
					CurrentCommand+=("${OPTION}")
					while [[ ${OPTIND} -le $# && ${!OPTIND} != "-"* ]]; do
						CurrentCommand+=("${!OPTIND}")
						OPTIND+=1
					done
					break
					;;

				# --command [param ...]
				-r | --remove)
					CurrentCommand+=("${OPTION}")
					while [[ ${OPTIND} -le $# && ${!OPTIND} != "-"* ]]; do
						CurrentCommand+=("${!OPTIND}")
						OPTIND+=1
					done
					break
					;;

				# --compose [ [down|pull|stop|restart|update|up] [param ...] ]
				-c | --compose)
					CurrentCommand+=("${OPTION}")
					if [[ -n ${!OPTIND-} && ${!OPTIND} != "-"* ]]; then
						case ${!OPTIND} in
							generate | merge) ;&
							down | pause | pull | stop | restart | unpause | update | up) ;&
							"down "* | "pause "* | "pull "* | "stop "* | "restart "* | "unpause "* | "update "* | "up "*)
								until [[ ${OPTIND} -gt $# || ${!OPTIND} == "-"* ]]; do
									CurrentCommand+=("${!OPTIND}")
									OPTIND+=1
								done
								;;
							*)
								cmdline_error \
									"${OPTION}" \
									"Invalid compose option %o" \
									"${ParsedArgs[@]}" "${CurrentFlags[@]}" "${CurrentCommand[@]}" "${!OPTIND}"
								exit 1
								;;
						esac
					fi
					break
					;;

				-\?)
					# Unknown '-o'
					local PreviousArgsString
					local -a ArgsList
					IFS=' ' read -ra ArgsList <<< "${APPLICATION_COMMAND} ${ParsedArgs[*]-}"
					printf -v PreviousArgsString '%s ' "${ArgsList[@]}"
					PreviousArgsString="${PreviousArgsString% }"
					cmdline_error \
						"" \
						"Invalid option %o" \
						"${ParsedArgs[@]}" "${CurrentFlags[@]}" "${CurrentCommand[@]}" "-${OPTARG}"
					exit 1
					;;
				*)
					# Unknown '--option'
					cmdline_error \
						"" \
						"Invalid option %o" \
						"${ParsedArgs[@]}" "${CurrentFlags[@]}" "${CurrentCommand[@]}" "${OPTION}"
					exit 1
					;;
			esac
		done

		if [[ OPTIND -eq 1 && ${OPTIND} -le $# ]]; then
			# Unknown 'option'
			local PreviousArgsString
			local -a ArgsList
			IFS=' ' read -ra ArgsList <<< "${APPLICATION_COMMAND} ${ParsedArgs[*]-}"
			printf -v PreviousArgsString '%s ' "${ArgsList[@]}"
			PreviousArgsString="${PreviousArgsString% }"
			cmdline_error \
				"" \
				"Invalid option %o" \
				"${ParsedArgs[@]}" "${CurrentFlags[@]}" "${CurrentCommand[@]}" "${!OPTIND}"
			exit 1
		fi
		# Remove the arguments just processed from the argument list
		shift $((OPTIND - 1))
		OPTIND=1

		local -a CurrentArgs=("${CurrentFlags[@]}" "${CurrentCommand[@]}")
		if [[ ${mode} == parse ]]; then
			ParsedArgs+=("${CurrentArgs[@]}")
			continue
		fi

		# Execute the current command
		local CommandLineString
		CommandLineString="$(quote_elements_with_spaces "${APPLICATION_COMMAND}" "${CurrentFlags[@]}" "${CurrentCommand[@]}")"
		notice \
			"${APPLICATION_NAME} command: '{{|UserCommand|}}${CommandLineString}{{[-]}}'"
		run_command ${#CurrentFlags[@]} ${#CurrentCommand[@]} "${CurrentArgs[@]}" "$@"
	done
	return
}

run_command() {
	# run_command (int FlagsLength, int CommandLength, array Flags, array CommandArray, array REST_OF_ARGS_ARRAY)
	local -i FlagsLength=${1}
	local -i CommandLength=${2}
	shift 2

	# Split the arguments in FullCommand (flags + command), Flags, CommandArray, and the remaining arguments
	local -i FullCommandLength
	FullCommandLength=$((FlagsLength + CommandLength))

	local -a FullCommand=("${@:1:FullCommandLength}")
	CURRENT_FLAGS_ARRAY=("${@:1:FlagsLength}")
	shift ${FlagsLength}

	local -a CommandArray=("${@:1:CommandLength}")
	shift ${CommandLength}

	REST_OF_ARGS_ARRAY=("$@")

	declare -gx CURRENT_COMMANDLINE
	CURRENT_COMMANDLINE="$(quote_elements_with_spaces "${APPLICATION_COMMAND}" "${FullCommand[@]-}")"

	local Command="${CommandArray[0]-}"
	local EqualsParam
	if [[ ${Command} == *"="* ]]; then
		# Command="--command=param"
		# Extract the parameter into EqualsParam, and strip it from Command
		EqualsParam="${Command#*=}"
		Command="${Command%%=*}="
	fi

	local -a ParamsArray=("${CommandArray[@]:1}")
	local SubTitleCommandString="{{[-]}} {{|CommandLine|}}${CURRENT_COMMANDLINE}"

	if [[ -z ${Command-} ]]; then
		Command="--menu"
	fi

	# Set the flags passed
	set_flags "${CURRENT_FLAGS_ARRAY[@]}"

	local -A \
		CommandScript \
		CommandRequireDialog CommandUseDialog \
		CommandTitle CommandSubTitle CommandNotice \
		CommandEnvBackup CommandEnvCreate CommandEnvUpdate \
		CommandUpperCase \
		CommandConfigVar CommandConfigValue

	local -A \
		MenuCommandScript \
		MenuCommandEnvBackup MenuCommandEnvCreate MenuCommandEnvUpdate \
		MenuCommandUpperCase

	CommandScript+=(
		["-a"]="appvars_create"
		["--add"]="appvars_create"
		["-c"]="docker_compose"
		["--compose"]="docker_compose"
		["--config-display-engine"]="config_display_engine"
		["--config-pm"]="config_package_manager"
		["--config-pm-auto"]="config_package_manager"
		["--config-pm-list"]="package_manager_list"
		["--config-pm-table"]="package_manager_table"
		["--config-pm-existing-list"]="package_manager_existing_list"
		["--config-pm-existing-table"]="package_manager_existing_table"
		["--config-show"]="config_show"
		["--show-config"]="config_show"
		["-e"]="appvars_create_all"
		["--env"]="appvars_create_all"
		["--env-appvars"]="appvars_list"
		["--env-appvars-lines"]="appvars_lines"
		["--env-appfiles"]="env_appfiles"
		["--env-get"]="env_get"
		["--env-get-lower"]="env_get"
		["--env-get-line"]="env_get_line"
		["--env-get-lower-line"]="env_get_line"
		["--env-get-literal"]="env_get_literal"
		["--env-get-lower-literal"]="env_get_literal"
		["--env-get="]="env_get"
		["--env-get-lower="]="env_get"
		["--env-get-line="]="env_get_line"
		["--env-get-lower-line="]="env_get_line"
		["--env-get-literal="]="env_get_literal"
		["--env-get-lower-literal="]="env_get_literal"
		["--env-set"]="env_set"
		["--env-set="]="env_set"
		["--env-set-lower"]="env_set"
		["--env-set-lower="]="env_set"
		["-i"]="run_install"
		["--install"]="run_install"
		["-l"]="app_list"
		["--list"]="app_list"
		["-p"]="docker_prune"
		["--prune"]="docker_prune"
		["-r"]="appvars_purge"
		["--remove"]="appvars_purge"
		["-R"]="reset_needs"
		["--reset"]="reset_needs"
		["-s"]="app_status"
		["--status"]="app_status"
		["-S"]="menu_app_select"
		["--select"]="menu_app_select"
		["--status-disable"]="disable_app"
		["--status-enable"]="enable_app"
		["--list-builtin"]="app_list_builtin"
		["--list-deprecated"]="app_list_deprecated"
		["--list-nondeprecated"]="app_list_nondeprecated"
		["--list-added"]="app_list_added"
		["--list-enabled"]="app_list_enabled"
		["--list-disabled"]="app_list_disabled"
		["--list-referenced"]="app_list_referenced"
		["--theme-list"]="theme_list"
		["--theme-table"]="theme_table"
		["--uninstall"]="uninstall"
	)
	MenuCommandScript+=(
		["main"]="menu_main"
		["config"]="menu_config"
		["config-apps"]="menu_config_apps"
		["apps"]="menu_config_apps"
		["config-global"]="menu_config_vars"
		["global"]="menu_config_vars"
		["config-app-select"]="menu_app_select"
		["select"]="menu_app_select"
		["app-select"]="menu_app_select"
		["options"]="menu_options"
		["options-display"]="menu_options_display"
		["options-display-engine"]="menu_options_display_engine"
		["display-engine"]="menu_options_display_engine"
		["display"]="menu_options_display"
		["options-theme"]="menu_options_theme"
		["theme"]="menu_options_theme"
		["env"]="menu_config_vars"
	)
	MenuCommandEnvCreate+=(
		["global"]=1
	)
	MenuCommandEnvBackup+=(
		["global"]=1
	)
	CommandRequireDialog+=(
		["-S"]=1
		["--select"]=1
	)

	CommandUseDialog+=(
		["-a"]=1
		["--add"]=1
		["-e"]=1
		["--config-display-engine"]=1
		["--config-pm"]=1
		["--config-pm-auto"]=1
		["--config-pm-list"]=1
		["--config-pm-table"]=1
		["--config-pm-existing-list"]=1
		["--config-pm-existing-table"]=1
		["--env"]=1
		["-l"]=1
		["--list"]=1
		["--config-show"]=1
		["--show-config"]=1
		["-r"]=1
		["--remove"]=1
		["--theme-list"]=1
		["--theme-table"]=1
	)

	CommandTitle+=(
		["-a"]="Add Application"
		["--add"]="Add Application"
		["--config-display-engine"]="Select display engine"
		["--config-pm"]="Select package manager"
		["--config-pm-auto"]="Select package manager"
		["--config-pm-list"]="List known package managers"
		["--config-pm-table"]="List known package managers"
		["--config-pm-existing-list"]="List existing package managers"
		["--config-pm-existing-table"]="List existing package managers"
		["--config-show"]="Show Configuration"
		["--show-config"]="Show Configuration"
		["-e"]="{{|TitleSuccess|}}Creating environment variables for added apps"
		["--env"]="{{|TitleSuccess|}}Creating environment variables for added apps"
		["--env-appvars"]="Variables for Application"
		["--env-appvars-lines"]="Variable lines for Application"
		["--env-appfiles"]="App Var Files"
		["--env-get"]="Get Value of Variable"
		["--env-get-lower"]="Get Value of Variable"
		["--env-get-line"]="Get Line of Variable"
		["--env-get-lower-line"]="Get Line of Variable"
		["--env-get-literal"]="Get Literal Value of Variable"
		["--env-get-lower-literal"]="Get Literal Value of Variable"
		["--env-get="]="Get Value of Variable"
		["--env-get-lower="]="Get Value of Variable"
		["--env-get-line="]="Get Line of Variable"
		["--env-get-lower-line="]="Get Line of Variable"
		["--env-get-literal="]="Get Literal Value of Variable"
		["--env-get-lower-literal="]="Get Literal Value of Variable"
		["--env-set"]="Set Value of Variable"
		["--env-set-lower"]="Set Value of Variable"
		["-l"]="List All Applications"
		["--list"]="List All Applications"
		["--list-builtin"]="List Builtin Applications"
		["--list-deprecated"]="List Deprecated Applications"
		["--list-nondeprecated"]="List Non-Deprecated Applications"
		["--list-added"]="List Added Applications"
		["--list-enabled"]="List Enabled Applications"
		["--list-disabled"]="List Disabled Applications"
		["--list-referenced"]="List Referenced Applications"
		["-r"]="Remove Application"
		["--remove"]="Remove Application"
		["-R"]="Resetting {{|ApplicationName|}}${APPLICATION_NAME}{{[-]}} to process all actions."
		["--reset"]="Resetting {{|ApplicationName|}}${APPLICATION_NAME}{{[-]}} to process all actions."
		["-s"]="Application Status"
		["--status"]="Application Status"
		["--theme-shadows"]="Turned on shadows"
		["--theme-no-shadows"]="Turned off shadows"
		["--theme-scrollbar"]="Turned on scrollbars"
		["--theme-no-scrollbar"]="Turned off scrollbars"
		["--theme-lines"]="Turned on line drawing"
		["--theme-no-lines"]="Turned off line drawing"
		["--theme-borders"]="Turned on borders"
		["--theme-no-borders"]="Turned off borders"
		["--theme-list"]="List Themes"
		["--theme-table"]="List Themes"
		["--app-template-extract"]="Extract App Template"
		["--app-template-new"]="New App Template"
		["--theme-extract"]="Extract Theme"
		["--theme-extract-all"]="Extract All Themes"
	)

	CommandSubTitle+=(
		["-e"]="Please be patient, this can take a while.\n${SubTitleCommandString}"
		["--env"]="Please be patient, this can take a while.\n${SubTitleCommandString}"
	)

	CommandNotice+=(
		["--theme-shadows"]="Turning on GUI shadows."
		["--theme-no-shadows"]="Turning off GUI shadows."
		["--theme-scrollbar"]="Turning on GUI scrollbars."
		["--theme-no-scrollbar"]="Turning off GUI scrollbars."
		["--theme-lines"]="Turning on GUI line drawing characters."
		["--theme-no-lines"]="Turning off GUI line drawing characters."
		["--theme-borders"]="Turning on GUI borders."
		["--theme-no-borders"]="Turning off GUI borders."
	)

	CommandConfigVar+=(
		["--theme-shadows"]="ui.shadow"
		["--theme-no-shadows"]="ui.shadow"
		["--theme-scrollbar"]="ui.scrollbar"
		["--theme-no-scrollbar"]="ui.scrollbar"
		["--theme-lines"]="ui.line_characters"
		["--theme-no-lines"]="ui.line_characters"
		["--theme-borders"]="ui.borders"
		["--theme-no-borders"]="ui.borders"
	)

	CommandConfigValue=(
		["--theme-shadows"]="true"
		["--theme-no-shadows"]="false"
		["--theme-scrollbar"]="true"
		["--theme-no-scrollbar"]="false"
		["--theme-lines"]="true"
		["--theme-no-lines"]="false"
		["--theme-borders"]="true"
		["--theme-no-borders"]="false"
	)
	CommandEnvCreate+=(
		["--list-disabled"]=1
		["--list-enabled"]=1
		["-r"]=1
		["--remove"]=1
		["-s"]=1
		["--status"]=1
	)

	CommandEnvBackup+=(
		["-a"]=1
		["--add"]=1
		["-r"]=1
		["--remove"]=1
		["--env-set"]=1
		["--env-set-lower"]=1
		["--env-set="]=1
		["--env-set-lower="]=1
		["--status-disable"]=1
		["--status-enable"]=1
	)

	CommandEnvUpdate+=(
		["-a"]=1
		["--add"]=1
		["-r"]=1
		["--remove"]=1
		["--status-disable"]=1
		["--status-enable"]=1
	)

	CommandUpperCase+=(
		["--env-get"]=1
		["--env-get-line"]=1
		["--env-get-literal"]=1
		["--env-get="]=1
		["--env-get-line="]=1
		["--env-get-literal="]=1
		["--env-set"]=1
		["--env-set="]=1
	)

	local Script="${CommandScript["${Command}"]-}"
	local RequireDialog="${CommandRequireDialog["${Command}"]-}"
	local UseDialog="${CommandUseDialog["${Command}"]-}"
	local EnvBackup="${CommandEnvBackup["${Command}"]-}"
	local EnvCreate="${CommandEnvCreate["${Command}"]-}"
	local EnvUpdate="${CommandEnvUpdate["${Command}"]-}"
	local Title="${CommandTitle["${Command}"]-${APPLICATION_NAME}}"
	local SubTitle="${CommandSubTitle["${Command}"]-${SubTitleCommandString}}"
	local Notice="${CommandNotice["${Command}"]-}"
	local UpperCase="${CommandUpperCase["${Command}"]-}"
	local ConfigVar="${CommandConfigVar["${Command}"]-}"
	local ConfigValue="${CommandConfigValue["${Command}"]-}"

	# A fresh install has no .env yet; set it up, as -e does, before a command that uses it
	if [[ ! -f ${COMPOSE_ENV} ]]; then
		case "${Command}" in
			-a | --add | -r | --remove | -s | --status | -l | --list) ;&
			--list-added | --list-enabled | --list-disabled | --list-referenced) ;&
			--env-get* | --env-set* | --env-appvars* | --env-appfiles) ;&
			--status-enable | --status-disable) ;&
			-M | --menu | -S | --select | --menu-config-app)
				run_script 'appvars_create_all'
				;;
		esac
	fi

	# Execute the command passed
	local -i result=0
	case "${Command}" in
		-h | --help)
			usage "${ParamsArray[0]-}"
			;;

		-t | --test)
			run_test "${ParamsArray[0]}" || result=$?
			;;

		-u | --update)
			local AppBranch="${ParamsArray[0]-}"
			local TemplatesBranch="${ParamsArray[1]-}"
			run_script 'update_templates' "${TemplatesBranch-}" || true
			run_script 'update_self' "${AppBranch-}" "${REST_OF_ARGS_ARRAY[@]}" || result=$?
			;;

		--update-templates)
			run_script 'update_templates' "${ParamsArray[0]-}" || result=$?
			;;

		--update-app)
			run_script 'update_self' "${ParamsArray[0]-}" "${REST_OF_ARGS_ARRAY[@]}" || result=$?
			;;

		-V | --version)
			local AppBranch="${ParamsArray[0]-}"
			local TemplatesBranch="${ParamsArray[1]-}"
			if [[ -z ${AppBranch} ]]; then
				resolve_strings C "{{|ApplicationName|}}${APPLICATION_NAME}{{[-]}} [{{|Version|}}${APPLICATION_VERSION}{{[-]}}]"
			else
				if ! ds_ref_exists "${AppBranch}"; then
					error \
						"{{|ApplicationName|}}${APPLICATION_NAME}{{[-]}} ref '{{|Branch|}}${AppBranch}{{[-]}}' does not exist."
					exit 1
				fi
				local AppVersion
				ds_version_into AppVersion "${AppBranch}"
				resolve_strings C "{{|ApplicationName|}}${APPLICATION_NAME}{{[-]}} [{{|Version|}}${AppVersion}{{[-]}}]"
			fi
			if [[ -z ${TemplatesBranch} ]]; then
				local TempVersion
				templates_version_into TempVersion
				resolve_strings C "{{|ApplicationName|}}${TEMPLATES_NAME}{{[-]}} [{{|Version|}}${TempVersion}{{[-]}}]"
			else
				if ! templates_ref_exists "${TemplatesBranch}"; then
					error \
						"{{|ApplicationName|}}${TEMPLATES_NAME}{{[-]}} ref '{{|Branch|}}${TemplatesBranch}{{[-]}}' does not exist."
					exit 1
				fi
				local TempVersion
				templates_version_into TempVersion "${TemplatesBranch}"
				resolve_strings C "{{|ApplicationName|}}${TEMPLATES_NAME}{{[-]}} [{{|Version|}}${TempVersion}{{[-]}}]"
			fi
			;;

		-M | --menu)
			local -l MenuCommand=${ParamsArray[0]-main}
			local Script="${MenuCommandScript["${MenuCommand}"]-}"
			local EnvBackup="${MenuCommandEnvBackup["${MenuCommand}"]-}"
			local EnvCreate="${MenuCommandEnvCreate["${MenuCommand}"]-}"
			local EnvUpdate="${MenuCommandEnvUpdate["${MenuCommand}"]-}"
			local UpperCase="${MenuCommandUpperCase["${MenuCommand}"]-}"

			check_display_engine

			if [[ ${#ParamsArray[@]} -gt 1 ]]; then
				# --menu MenuCommand Parameter ...
				case "${MenuCommand}" in
					app) ;;
					env | env-lower) ;;
				esac
			else
				# --menu MenuCommand
				local Script=${MenuCommandScript["${MenuCommand}"]-}
				case "${MenuCommand}" in
					main | config | options)
						CURRENT_COMMANDLINE=""
						;&
					config-apps | apps) ;&
					config-app-select | app-select | select) ;&
					config-global | global) ;&
					config-display-engine | display-engine) ;&
					options-display | display) ;&
					options-theme | theme)
						if [[ -z ${Script} ]]; then
							fatal \
								"No script is defined for menu command '{{|UserCommand|}}${MenuCommand}{{[-]}}'."
						fi
						if [[ -n ${EnvCreate-} ]]; then
							run_script 'env_create'
						fi
						# env_create already backs up
						if [[ -n ${EnvBackup-} && -z ${EnvCreate-} ]]; then
							run_script 'env_backup'
						fi
						declare -gx PROMPT="GUI"
						run_script "${Script}" || result=$?
						if [[ -n ${EnvUpdate-} ]]; then
							run_script 'env_update'
						fi
						;;
				esac
			fi
			;;
		-a | --add) ;&
		-c | --compose) ;&
		--config-display-engine) ;&
		--config-pm) ;&
		--config-pm-list | --config-pm-table) ;&
		--config-pm-existing-list | --config-pm-existing-table) ;&
		--config-show | --show-config) ;&
		-e | --env) ;&
		-i | --install) ;&
		-l | --list) ;&
		--menu-config) ;&
		--menu-config-global) ;&
		--menu-app-select | --menu-config-app-select) ;&
		--menu-display | --menu-display-display | --menu-display-theme) ;&
		-p | --prune) ;&
		-r | --remove) ;&
		-R | --reset) ;&
		-s | --status) ;&
		-S | --select) ;&
		--status-disable | --status-enable) ;&
		--theme-list | --theme-table) ;&
		--uninstall)
			if [[ -z ${Script} ]]; then
				fatal \
					"No script is defined for command '{{|UserCommand|}}${Command}{{[-]}}'."
			fi
			if [[ -n ${EnvCreate-} ]]; then
				run_script 'env_create'
			fi
			# env_create already backs up
			if [[ -n ${EnvBackup-} && -z ${EnvCreate-} ]]; then
				run_script 'env_backup'
			fi
			if [[ ${RequireDialog-} ]]; then
				check_display_engine
				declare -gx PROMPT="GUI"
				run_script "${Script}" "${ParamsArray[@]-}" || result=$?
			else
				if [[ ${UseDialog} ]]; then
					run_script_tui "${Title}" "${SubTitle}" "" \
						"${Script}" "${ParamsArray[@]-}" || result=$?
				else
					declare -gx PROMPT="CLI"
					run_script "${Script}" "${ParamsArray[@]-}" || result=$?
				fi
			fi
			if [[ -n ${EnvUpdate-} ]]; then
				run_script 'env_update'
			fi
			;;

		--config-pm-auto)
			if [[ -z ${Script} ]]; then
				fatal \
					"No script is defined for command '{{|UserCommand|}}${Command}{{[-]}}'."
			fi
			if [[ -n ${EnvCreate-} ]]; then
				run_script 'env_create'
			fi
			# env_create already backs up
			if [[ -n ${EnvBackup-} && -z ${EnvCreate-} ]]; then
				run_script 'env_backup'
			fi
			if [[ ${RequireDialog-} ]]; then
				check_display_engine
				declare -gx PROMPT="GUI"
				run_script "${Script}" "" || result=$?
			else
				if [[ ${UseDialog} ]]; then
					run_script_tui "${Title}" "${SubTitle}" "" \
						"${Script}" "" || result=$?
				else
					run_script "${Script}" "" || result=$?
				fi
			fi
			if [[ -n ${EnvUpdate-} ]]; then
				run_script 'env_update'
			fi
			;;

		--menu-config-app)
			if [[ -z ${Script} ]]; then
				fatal \
					"No script is defined for command '{{|UserCommand|}}${Command}{{[-]}}'."
			fi
			check_display_engine
			declare -gx PROMPT="GUI"
			local AppName="${ParamsArray[0]-}"
			if [[ -z ${AppName} ]]; then
				run_script "${Script}" || result=$?
			else
				if ! run_script 'appname_is_valid' "${AppName}"; then
					error \
						"'${AppName}' is not a valid application name."
					exit 1
				fi
				if ! run_script 'app_is_referenced' "${AppName}"; then
					error \
						"'${AppName}' is not installed."
					exit 1
				fi
				run_script 'env_update'
				run_script 'menu_config_vars' "${ParamsArray[0]-}" || result=$?
			fi
			;;

		-T | --theme)
			local NoticeText
			local ThemeName=${ParamsArray[0]-}
			if [[ -n ${ThemeName} ]]; then
				NoticeText="Applying ${APPLICATION_NAME} theme '{{|Theme|}}${ThemeName}{{[-]}}'"
			else
				run_script 'theme_name_into' ThemeName
				NoticeText="Re-applying ${APPLICATION_NAME} theme '{{|Theme|}}${ThemeName}{{[-]}}'"
			fi
			notice \
				"${NoticeText}"
			if use_tui_box; then
				run_script 'config_theme' "${ThemeName}" && run_script 'menu_dialog_example' "" "${CURRENT_COMMANDLINE}" || result=$?
			else
				run_script 'config_theme' "${ThemeName}" || result=$?
			fi
			;;

		--app-template-extract)
			run_script 'app_template_extract' "${ParamsArray[@]-}" || result=$?
			;;

		--app-template-new)
			run_script 'app_template_new' "${ParamsArray[@]-}" || result=$?
			;;

		--theme-extract)
			run_script 'theme_extract' "${ParamsArray[@]-}" || result=$?
			;;

		--theme-extract-all)
			notice "Extracting all embedded themes."
			run_script 'theme_extract_all' "${ParamsArray[0]-}" || result=$?
			;;

		--theme-shadows | --theme-no-shadows) ;&
		--theme-scrollbar | --theme-no-scrollbar) ;&
		--theme-lines | --theme-no-lines) ;&
		--theme-borders | --theme-no-borders)
			if [[ -z ${ConfigVar-} || -z ${ConfigValue-} ]]; then
				fatal \
					"The configuration variable and value are not defined for command '{{|UserCommand|}}${Command}{{[-]}}{{[-]}}'."
			fi
			if [[ -n ${Notice-} ]]; then
				notice \
					"${Notice}"
			fi
			run_script 'config_set' "${ConfigVar}" "${ConfigValue}" || result=$?
			if use_tui_box; then
				run_script 'menu_dialog_example' "${Title}" "${CURRENT_COMMANDLINE}"
			fi
			;;

		--env-appvars | --env-appvars-lines) ;&
		--env-appfiles)
			if [[ -z ${Script-} ]]; then
				fatal \
					"No script is defined for command '{{|UserCommand|}}${Command}{{[-]}}'."
			fi
			#shellcheck disable=SC2034 # (warning): PipePID is passed by name to tui_pipe_open/close via nameref and appears unused to shellcheck.
			local -i PipeFD PipePID
			tui_pipe_open PipeFD PipePID "${Title}" "${SubTitle}" ""
			local -a AppList
			IFS=$' \t\n\r' read -d '' -ra AppList <<< "${ParamsArray[0]}" || true
			for AppName in "${AppList[@]}"; do
				run_script "${Script}" "${AppName}"
			done >&${PipeFD} 2>&1 || result=$?
			tui_pipe_close PipeFD PipePID
			;;

		--env-get | --env-get-lower) ;&
		--env-get-line | --env-get-lower-line) ;&
		--env-get-literal | --env-get-lower-literal)
			if [[ -z ${Script-} ]]; then
				fatal \
					"No script is defined for command '{{|UserCommand|}}${Command}{{[-]}}'."
			fi
			[[ -n ${UpperCase} ]] && ParamsArray=("${ParamsArray[@]^^}")
			#shellcheck disable=SC2034 # (warning): PipePID is passed by name to tui_pipe_open/close via nameref and appears unused to shellcheck.
			local -i PipeFD PipePID
			tui_pipe_open PipeFD PipePID "${Title}" "${SubTitle}" ""
			for VarName in "${ParamsArray[@]}"; do
				run_script "${Script}" "${VarName}"
			done >&${PipeFD} 2>&1 || result=$?
			tui_pipe_close PipeFD PipePID
			;;

		--env-get= | --env-get-lower=) ;&
		--env-get-line= | --env-get-lower-line=) ;&
		--env-get-literal= | --env-get-lower-literal=)
			if [[ -z ${Script-} ]]; then
				fatal \
					"No script is defined for command '{{|UserCommand|}}${Command}{{[-]}}'."
			fi
			[[ -n ${UpperCase} ]] && EqualsParam="${EqualsParam^^}"
			if use_tui_box; then
				run_script_tui "${Title}" "${SubTitle}" "" \
					"${Script}" "${EqualsParam}"
			else
				run_script "${Script}" "${EqualsParam}" || result=$?
			fi
			;;

		--env-set | --env-set-lower)
			if [[ -z ${Script-} ]]; then
				fatal \
					"No script is defined for command '{{|UserCommand|}}${Command}{{[-]}}'."
			fi
			run_script 'env_backup'
			local VarName="${ParamsArray[0]%%=*}"
			local Value="${ParamsArray[0]#*=}"
			[[ -n ${UpperCase} ]] && VarName="${VarName^^}"
			run_script "${Script}" "${VarName}" "${Value}"
			run_script 'env_update'
			;;

		--env-set=* | --env-set-lower=*)
			if [[ -z ${Script-} ]]; then
				fatal \
					"No script is defined for command '{{|UserCommand|}}${Command}{{[-]}}'."
			fi
			run_script 'env_backup'
			local VarName="${EqualsParam%%,*}"
			local Value="${EqualsParam#*,}"
			[[ -n ${UpperCase} ]] && VarName="${VarName^^}"
			run_script "${Script}" "${VarName}" "${Value}"
			run_script 'env_update'
			;;

		--list-builtin) ;&
		--list-deprecated) ;&
		--list-nondeprecated) ;&
		--list-added) ;&
		--list-enabled) ;&
		--list-disabled) ;&
		--list-referenced)
			if [[ -z ${Script-} ]]; then
				fatal \
					"No script is defined for command '{{|UserCommand|}}${Command}{{[-]}}'."
			fi
			local -a _list_
			run_script "${Script}_into_array" _list_
			run_script_tui \
				"${Title}" \
				"${SubTitle}" \
				"" \
				'app_nicename' ${_list_[@]+"${_list_[@]}"}
			;;

		*)
			fatal \
				"Option '{{|UserCommand|}}${Command}{{[-]}}' not implemented."
			;;
	esac

	# Unset the flags
	unset_flags

	# Exit if the command had an error
	if [[ ${result} != 0 ]]; then
		exit ${result}
	fi
}

set_flags() {
	for flag in "$@"; do
		case "${flag}" in
			-f | --force)
				declare -gx FORCE=true
				;;
			-g | --gui)
				if [[ -n ${DIALOG-} || -n ${WHIPTAIL-} ]]; then
					declare -gx PROMPT="GUI"
				else
					warn \
						"The '{{|UserCommand|}}${APPLICATION_COMMAND} ${flag}{{[-]}}' option requires the '{{|Folder|}}dialog$}NC}' or '{{|Folder|}}whiptail$}NC}' command to be installed." \
						"'{{|Program|}}dialog{{[-]}}' or '{{|Program|}}whiptail{{[-]}}' command not found. Run '{{|UserCommand|}}${APPLICATION_COMMAND} -i{{[-]}}' to install all dependencies." \
						"" \
						"Coninuing without '{{|UserCommand|}}${flag}{{[-]}}' option."
				fi
				;;
			-v | --verbose)
				declare -gx VERBOSE=true
				;;
			-x | --debug)
				declare -gx DEBUG=true
				;;
			-y | --yes)
				declare -gx ASSUMEYES=true
				;;
		esac
	done
	if [[ -n ${DEBUG-} && -n ${VERBOSE-} ]]; then
		declare -gx TRACE=true
	fi
	if [[ -n ${DEBUG-} ]]; then
		set -x
	fi
}

unset_flags() {
	set +x
	declare -gx PROMPT="CLI"
	unset ASSUMEYES FORCE VERBOSE DEBUG TRACE
}

cmdline_error() {
	# 'cmdline_error'
	# string FailingCommand, string Message, array FailingCommandLineArray
	#
	# In Message, '%c' will be replaced with FailingCommand,
	# and '%o' will be replaced with the failing option (the last element in FailingCommandLineArray)
	#
	local FailingCommand=${1}
	local Message=${2}
	shift 2
	local -a FailingCommandLineArray=("${APPLICATION_COMMAND}" "${@}")

	local FailingCommandLine FailingOption
	local FormattedFailingCommandLine FormattedFailingCommand
	local FailingMessage

	FailingCommandLine=$(
		quote_elements_with_spaces "${FailingCommandLineArray[@]:0:$((${#FailingCommandLineArray[@]} - 1))}"
	)
	FailingOption=$(
		quote_elements_with_spaces "${FailingCommandLineArray[-1]}"
	)

	FormattedFailingCommandLine="'{{|UserCommand|}}${FailingCommandLine}{{[-]}} {{|UserCommandError|}}${FailingOption}{{[-]}}'"
	FormattedFailingCommand="'{{|UserCommand|}}${FailingCommand}{{[-]}}'"
	FormattedFailingOption="'{{|UserCommand|}}${FailingOption}{{[-]}}'"

	FailingMessage="$(
		sed "s/%c/${FormattedFailingCommand}/g ; s/%o/${FormattedFailingOption}/g" <<< "${Message}"
	)"

	local PrefixString="'${FailingCommandLine}"
	if [[ -n ${FailingCommandLine} ]]; then
		PrefixString+=" "
	fi
	local -i CaretOffset=${#PrefixString}

	error "$(
		cmdline_error_text "${FailingCommand}" "${FormattedFailingCommandLine}" "${FailingMessage}" "${CaretOffset}"
	)"
}

cmdline_error_text() {
	# 'cmdline_error_text'
	# string Command, string CommandLine, string Message, int CaretOffset
	local Command=${1-}
	local CommandLine=${2-}
	local Message=${3-}
	local -i CaretOffset=${4-0}

	local -i Indent=3

	CommandLine="$(
		expand <<< "${CommandLine}" | indent_string_pipe "${Indent}" | sed 's/[[:space:]]\+$//'
	)"
	Message=${Message//\\n/$'\n'}
	Message="$(
		expand <<< "${Message}" | indent_string_pipe "${Indent}" | sed 's/[[:space:]]\+$//'
	)"

	local UsageText
	if [[ -z ${Command} ]]; then
		UsageText="Run '{{|UserCommand|}}ds --help{{[-]}}' for usage."
	else
		local CommandUsage
		CommandUsage="$(usage_raw "${Command}" NoHeading)"
		UsageText="Usage is:\n$(expand <<< "${CommandUsage}" | indent_string_pipe "${Indent}")"
	fi

	local PointerLine
	if [[ ${CaretOffset} -gt 0 ]]; then
		printf -v PointerLine "%*s%s%s" $((Indent + CaretOffset)) "" "{{|UserCommandErrorMarker|}}^" "{{[-]}}"
	fi

	cat << EOF
Error in command line:

${CommandLine}
${PointerLine}

${Message}

${UsageText}
EOF
}

check_display_engine() {
	[[ -n ${DIALOG-} || -n ${WHIPTAIL-} ]] && return
	fatal_notrace \
		"The GUI requires the '{{|UserCommand|}}dialog{{[-]}}' or '{{|UserCommand|}}whiptail{{[-]}}' command to be installed." \
		"'{{|UserCommand|}}dialog{{[-]}}' or '{{|UserCommand|}}whiptail{{[-]}}' command not found. Run '{{|UserCommand|}}${APPLICATION_COMMAND} -i{{[-]}}' to install all dependencies." \
		"" \
		"Unable to start GUI without the '{{|UserCommand|}}dialog{{[-]}}' or '{{|UserCommand|}}whiptail{{[-]}}' command."
}

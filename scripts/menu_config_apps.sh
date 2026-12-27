#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

menu_config_apps() {
	local Title="Configure Applications"

	local AddApplicationText='<ADD APPLICATION>'

	local LastAppChoice=""
	while true; do
		local -a ReferencedApps AddedApps
		run_script 'app_list_referenced_into_array' ReferencedApps
		run_script 'app_nicename_into_array' AddedApps "${ReferencedApps[@]}"
		local -a AppOptions=()
		for AppName in "${AddedApps[@]}"; do
			local AppDescription
			run_script 'app_description_into' AppDescription "${AppName}"
			if run_script 'app_is_user_defined' "${AppName}"; then
				AppOptions+=("${AppName}" "{{|ListAppUserDefined|}}${AppDescription}")
			elif run_script 'app_is_user_template' "${AppName}"; then
				AppOptions+=("${AppName}" "{{|ListAppUserTemplate|}}${AppDescription}")
			else
				AppOptions+=("${AppName}" "{{|ListApp|}}${AppDescription}")
			fi
		done
		AppOptions+=("${AddApplicationText}" "")
		local -a AppChoiceDialog=(
			"${Title}"
			"Select the application to configure"
			--ok-label:Select
			--cancel-label:Back
			--exit-button
			--default-item:"${LastAppChoice}"
			"${AppOptions[@]}"
		)
		local AppChoice
		local -i AppChoiceButtonPressed=0
		tui_menu_into AppChoice "${AppChoiceDialog[@]}" || AppChoiceButtonPressed=$?
		LastAppChoice=${AppChoice}
		case ${DIALOG_BUTTONS[AppChoiceButtonPressed]-} in
			OK) # Select
				if [[ ${AppChoice} == "${AddApplicationText}" ]]; then
					run_script 'menu_add_app'
				else
					run_script 'menu_config_vars' "${AppChoice}"
				fi
				;;
			CANCEL | ESC) # Back
				return
				;;
			EXIT) # Exit
				run_script 'menu_exit'
				;;
			*)
				invalid_tui_button ${AppChoiceButtonPressed}
				;;
		esac
	done
}

test_menu_config_apps() {
	# run_script 'menu_config_apps'
	warn "CI does not test menu_config_apps."
}

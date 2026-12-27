#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

config_display_engine() {
	local -l DisplayEngine=${1-dialog}

	if [[ ! -f ${APPLICATION_TOML_FILE} ]]; then
		run_script 'config_create'
	fi

	case "${DisplayEngine}" in
		dialog | whiptail)
			run_script 'config_set' ui.display_engine "${DisplayEngine}"
			run_script 'config_theme'
			notice "Display engine set to '{{|UserCommand|}}${DisplayEngine}{{[-]}}'."
			return 0
			;;
	esac

	error \
		"Selected display engine '{{|UserCommand|}}${DisplayEngine}{{[-]}}' unknown." \
		"" \
		"Known display engines are:" \
		"\tdialog" \
		"\twhiptail"
	return 1
}

test_config_display_engine() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local -i result=0
	# The chosen engine and the installed ones, separated by '|', and the one that draws the menus
	local -a Test=(
		"dialog|dialog|whiptail" "dialog"
		"whiptail|dialog|whiptail" "whiptail"
		"dialog||whiptail" "whiptail"
		"whiptail|dialog|" "dialog"
	)
	run_unit_tests_pipe "Var" "Var" "${ForcePass}" < <(
		# shellcheck disable=SC2034 # (warning): D, DIALOG and WHIPTAIL are read by use_dialog.
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			local DisplayEngine
			IFS='|' read -r DisplayEngine DIALOG WHIPTAIL <<< "${Test[i]}"
			D["ui.display_engine"]="${DisplayEngine}"
			local Result="whiptail"
			if use_dialog; then
				Result="dialog"
			fi
			printf '%s\n' \
				"${Test[i]}" \
				"${Test[i + 1]}" \
				"${Result}"
		done
	)
	result=$?
	return ${result}
}

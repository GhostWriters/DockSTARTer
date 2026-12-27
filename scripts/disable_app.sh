#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

disable_app() {
	# Disable the list of apps given.  Apps will be separate arguments and/or separated by spaces
	local -a AppList
	IFS=$' \t\n\r' read -d '' -ra AppList <<< "${*^^}" || true
	for APPNAME in "${AppList[@]}"; do
		local AppName
		run_script 'app_nicename_into' AppName "${APPNAME}"
		local StyledAppName
		run_script 'app_styled_name_into' StyledAppName "${APPNAME}" "${AppName}"
		if run_script 'app_is_builtin' "${APPNAME}"; then
			local EnabledVar="${APPNAME}__ENABLED"
			info "Disabling application '${StyledAppName}'"
			notice "Setting variable in {{|File|}}${COMPOSE_ENV}{{[-]}}:"
			notice "   {{|Var|}}${EnabledVar}='false'{{[-]}}"
			run_script 'env_set' "${EnabledVar}" false
		else
			warn "Application '${StyledAppName}' does not exist."
		fi
	done
}

test_disable_app() {
	#run_script 'disable_app' watchtower "samba radarr"
	#cat "${COMPOSE_ENV}"
	warn "CI does not test disable_app."
}

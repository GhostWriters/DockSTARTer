#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=(
	grep
)

app_list_disabled() {
	local APPNAME_REGEX='[A-Z][A-Z0-9]*(__[A-Z0-9]+)?'
	local -a DisabledApps

	readarray -t DisabledApps < <(
		${GREP} --color=never -o -P "^${APPNAME_REGEX}(?=__ENABLED\s*=(?!(?<quote>['|\"]?)(?i:on|true|yes)\k<quote>))" "${COMPOSE_ENV}" | sort -u || true
	)
	for AppName in "${DisabledApps[@]-}"; do
		if run_script 'app_is_builtin' "${AppName}"; then
			echo "${AppName}"
		fi
	done
}

test_app_list_disabled() {
	# run_script 'app_list_disabled'
	warn "CI does not test app_list_disabled."
}

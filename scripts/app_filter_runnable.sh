#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

app_filter_runnable() {
	local -a AppList
	IFS=$' \t\n\r' read -d '' -ra AppList <<< "$*" || true
	for AppName in "${AppList[@]}"; do
		local -l basename
		run_script 'appname_to_baseappname_into' basename "${AppName}"
		local folder
		run_script 'app_template_folder_into' folder "${basename}"
		local main_yml="${folder}/${basename}.yml"
		local arch_yml="${folder}/${basename}.${ARCH}.yml"
		if [[ -f ${main_yml} && -f ${arch_yml} ]]; then
			echo "${AppName}"
		fi
	done
}

test_app_filter_runnable() {
	warn "CI does not test app_filter_runnable."
}

#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=(
	grep
	sed
)

detect_lan_network() {
	local LanAddress LanNetwork
	LanAddress="$(run_script 'detect_lan_address')"
	if [[ -n ${LanAddress} ]]; then
		LanNetwork="$(ip a | ${GREP} -m 1 -Po "inet \K${LanAddress//./\\.}/\d+" | ${SED} 's/[0-9]*\//0\//' || true)"
	fi
	echo "${LanNetwork-}"
}

test_detect_lan_network() {
	run_script 'detect_lan_network'
}

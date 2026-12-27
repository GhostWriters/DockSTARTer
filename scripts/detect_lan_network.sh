#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=(
	grep
	sed
)

detect_lan_network() {
	# https://github.com/tom472/mediabox/commit/d6a3317c9513ac9907715c76fb4459cba426da18
	# https://stackoverflow.com/questions/13322485/how-to-get-the-primary-ip-address-of-the-local-machine-on-linux-and-os-x#comment89955893_25851186
	local LanAddress LanNetwork
	LanAddress="$(ip route get 1 2> /dev/null | ${SED} -n 's/^.*src \([0-9.]*\) .*$/\1/p' || true)"
	if [[ -n ${LanAddress} ]]; then
		LanNetwork="$(ip a | ${GREP} -m 1 -Po "inet \K${LanAddress//./\\.}/\d+" | ${SED} 's/[0-9]*\//0\//' || true)"
	fi
	echo "${LanNetwork-}"
}

test_detect_lan_network() {
	run_script 'detect_lan_network'
}

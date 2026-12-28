#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=(
	sed
)

# Prints this computer's address on the interface that leads to the internet
detect_lan_address() {
	# https://github.com/tom472/mediabox/commit/d6a3317c9513ac9907715c76fb4459cba426da18
	# https://stackoverflow.com/questions/13322485/how-to-get-the-primary-ip-address-of-the-local-machine-on-linux-and-os-x#comment89955893_25851186
	ip route get 1 2> /dev/null | ${SED} -n 's/^.*src \([0-9.]*\) .*$/\1/p' || true
}

test_detect_lan_address() {
	run_script 'detect_lan_address'
}

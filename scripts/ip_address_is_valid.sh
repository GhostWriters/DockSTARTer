#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

# Whether a port can be opened on the address. Accepts IPv4, and IPv6 with or without brackets.
ip_address_is_valid() {
	local Address=${1-}
	local Octet='(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])'
	local IPv4="${Octet}(\.${Octet}){3}"
	if [[ ${Address} =~ ^${IPv4}$ ]]; then
		return 0
	fi

	if [[ ${Address} == "["*"]" ]]; then
		Address="${Address:1:${#Address}-2}"
	fi
	# An IPv4 address at the end stands for two groups
	if [[ ${Address} =~ ^(.*:)${IPv4}$ ]]; then
		Address="${BASH_REMATCH[1]}0:0"
	fi
	local Group='[0-9A-Fa-f]{1,4}'
	if [[ ${Address} != *"::"* ]]; then
		[[ ${Address} =~ ^${Group}(:${Group}){7}$ ]]
		return
	fi
	# "::" stands for one or more groups of zeros
	local Left="${Address%%::*}"
	local Right="${Address#*::}"
	local -i Groups=0
	local Part
	for Part in "${Left}" "${Right}"; do
		if [[ -z ${Part} ]]; then
			continue
		fi
		if [[ ! ${Part} =~ ^${Group}(:${Group})*$ ]]; then
			return 1
		fi
		local Colons="${Part//[!:]/}"
		Groups=$((Groups + ${#Colons} + 1))
	done
	((Groups <= 7))
}

test_ip_address_is_valid() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	local -a Test=(
		0.0.0.0 valid
		127.0.0.1 valid
		192.168.1.10 valid
		255.255.255.255 valid
		256.1.1.1 invalid
		192.168.1 invalid
		192.168.1.10.5 invalid
		192.168.01.10 invalid
		192.168.1.0/24 invalid
		192.168.1.10:80 invalid
		"192.168.1.10 " invalid
		localhost invalid
		myserver.lan invalid
		"" invalid
		:: valid
		::1 valid
		"[::1]" valid
		"[::1" invalid
		"[127.0.0.1]" invalid
		fd00::1:2 valid
		FD00:0:0:0:0:0:0:1 valid
		fd00:0:0:0:0:0:1 invalid
		fd00:0:0:0:0:0:0:0:1 invalid
		1:2:3:4:5:6:7:: valid
		1:2:3:4:5:6:7::8 invalid
		::ffff:192.168.1.10 valid
		::ffff:192.168.1.256 invalid
		1::2::3 invalid
		:::1 invalid
		: invalid
		fd00::12345 invalid
		fd00::1%eth0 invalid
	)
	run_unit_tests_pipe "Var" "Notice" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 2)); do
			local Result='invalid'
			if run_script 'ip_address_is_valid' "${Test[i]}"; then
				Result='valid'
			fi
			printf '%s\n' \
				"${Test[i]}" \
				"${Test[i + 1]}" \
				"${Result}"
		done
	)
}

#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=()

mount_looks_like_file() {
	# mount_looks_like_file Source Target
	#
	# Returns true if Source, and Target, where a container mounts it, are named as a file is.
	local -l Extension=${1##*.} TargetExtension=${2##*.}
	if [[ ${Extension} != "${TargetExtension}" ]]; then
		return 1
	fi
	case "${Extension}" in
		cert | cfg | cnf | conf | crt | css | db | env | html | ini | js | json | key) return 0 ;;
		log | pem | properties | sh | sock | sqlite | toml | txt | xml | yaml | yml) return 0 ;;
	esac
	return 1
}

test_mount_looks_like_file() {
	local ForcePass='' # Force the tests to pass even on failure if set to a non-empty value
	# Source, target, expected result
	local -a Test=(
		"/zz/plex.toml" "/config/plex.toml" "YES"
		"/zz/server.yml" "/etc/server.YML" "YES"
		"/zz/folder.conf" "/config" "no"
		"/zz/conf.d" "/etc/conf.d" "no"
		"/zz/.metadata" "/.metadata" "no"
		"/zz/plex.conf/x" "/plex.conf/x" "no"
		"/zz/plex" "/plex" "no"
	)
	run_unit_tests_pipe "File" "File" "${ForcePass}" < <(
		for ((i = 0; i < ${#Test[@]}; i += 3)); do
			local Result="no"
			if run_script 'mount_looks_like_file' "${Test[i]}" "${Test[i + 1]}"; then
				Result="YES"
			fi
			printf '%s\n' \
				"${Test[i]}:${Test[i + 1]}" \
				"${Test[i + 2]}" \
				"${Result}"
		done
	)
}

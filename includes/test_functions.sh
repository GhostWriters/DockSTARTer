#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

# Test Runner Function
run_test() {
	local script_name=${1-}
	shift

	local function_prefix="test_"
	local script_file="${SCRIPTPATH}/scripts/${script_name}.sh"
	local test_function="${function_prefix}${script_name}"

	notice \
		"Testing '{{|RunningCommand|}}${script_name}{{[-]}}'."
	[[ -f ${script_file} ]] ||
		fatal \
			"Script file '{{|File|}}${script_file}{{[-]}}' not found."

	# shellcheck source=/dev/null
	source "${script_file}"
	declare -F "${test_function}" &> /dev/null ||
		fatal \
			"Function '{{|RunningCommand|}}${test_function}{{[-]}}' not found in script file '{{|File|}}${script_file}{{[-]}}'."
	"${test_function}" "$@" ||
		fatal \
			"Test of '{{|FailingCommand|}}${script_name}{{[-]}}' failed."
	notice \
		"Completed testing '{{|RunningCommand|}}${script_name}{{[-]}}'."
}

run_unit_tests() {
	run_unit_tests_pipe "${1}" "${2}" "${3}" < <(
		printf '%s\n' "${@:4}"
	)
}
run_unit_tests_pipe() {
	local InputColor="{{|${1-Notice}|}}"
	local ExpectedColor="{{|${2-Notice}|}}"
	local ForcePass=${3-}
	local -a Test
	readarray -t Test

	local -i result=0
	local -a Headings=(
		"Input" "Expected Value" "Returned Value"
	)

	local -a TableData
	local -a LeftPointers
	local -a RightPointers

	# Calculate Padding
	local FailLeft="{{|UnitTestFailArrow|}}>{{[-]}}"
	local FailRight="<{{|UnitTestFailArrow|}}{{[-]}}"
	local VisFailLeft
	strip_styles_into VisFailLeft "${FailLeft}"
	local VisFailRight
	strip_styles_into VisFailRight "${FailRight}"
	local -i LeftPadSize=${#VisFailLeft}
	local -i RightPadSize=${#VisFailRight}
	local LeftSpacer
	LeftSpacer="$(printf "%*s" "${LeftPadSize}" "")"
	local RightSpacer
	RightSpacer="$(printf "%*s" "${RightPadSize}" "")"

	# Padding for Top Border, Header, Middle Border
	LeftPointers+=("${LeftSpacer}" "${LeftSpacer}" "${LeftSpacer}")
	RightPointers+=("${RightSpacer}" "${RightSpacer}" "${RightSpacer}")

	local -i i
	for ((i = 0; i < ${#Test[@]}; i += 3)); do
		local Input="${Test[i]-}"
		local ExpectedValue="${Test[i + 1]-}"
		local ReturnedValue="${Test[i + 2]-}"

		if [[ ${ReturnedValue} == "${ExpectedValue}" ]]; then
			LeftPointers+=("${LeftSpacer}")
			RightPointers+=("${RightSpacer}")
			TableData+=(
				"${InputColor}${Input}{{[-]}}"
				"${ExpectedColor}${ExpectedValue}{{[-]}}"
				"{{|UnitTestPass|}}${ReturnedValue}{{[-]}}"
			)
		else
			LeftPointers+=("{{|UnitTestFailArrow|}}>{{[-]}}")
			RightPointers+=("{{|UnitTestFailArrow|}}<{{[-]}}")
			TableData+=(
				"{{|UnitTestFail|}}${Input}{{[-]}}"
				"{{|UnitTestFail|}}${ExpectedValue}{{[-]}}"
				"{{|UnitTestFail|}}${ReturnedValue}{{[-]}}"
			)
			result=1
		fi
	done

	# Padding for Bottom Border
	LeftPointers+=("${LeftSpacer}")
	RightPointers+=("${RightSpacer}")

	# Paste pointers and table together
	paste -d '' \
		<(printf '%s\n' "${LeftPointers[@]}") \
		<(printf '%s\n' "${TableData[@]}" | table_pipe 3 "${Headings[@]}") \
		<(printf '%s\n' "${RightPointers[@]}") |
		while IFS= read -r line; do
			if [[ ${result} != 0 && ${line} == *"{{|UnitTestFailArrow|}}>{{[-]}}"* ]]; then
				error "${line}"
			else
				notice "${line}"
			fi
		done

	if [[ -n ${ForcePass} ]]; then
		warn "The '{{|Var|}}ForcePass{{[-]}}' variable is set."
		if [[ ${result} != 0 ]]; then
			error \
				"Passing test even though an error occurred."
			return 0
		fi
	fi
	return ${result}
}

# Creates a scratch app template named AppName in the templates folder, with image
# source variant files for the image source tests: hotio replaces the main, x86_64
# and hostname files, skips the devices file, and has no aarch64 or armv7l image.
image_variant_test_template_create() {
	local -l AppName=${1-}
	local Folder="${TEMPLATES_FOLDER}/${AppName}"
	mkdir -p "${Folder}"
	local Name
	for Name in "" "-hotio" ".x86_64" ".x86_64-hotio" ".aarch64" ".armv7l" ".ports" ".devices" ".hostname" ".hostname-hotio"; do
		printf 'services: {}\n' > "${Folder}/${AppName}${Name}.yml"
	done
	for Name in ".armv7l-hotio" ".devices-hotio"; do
		: > "${Folder}/${AppName}${Name}.yml"
	done
	for Name in "-database" "___postgres"; do
		: > "${Folder}/.env.app.${AppName}${Name}"
	done
}

# Points USER_APPS_FOLDER at a scratch folder of user app templates and clears
# the template folder cache: radarr bare and in a.d (bare wins), sonarr in a.d
# and b.d (a.d wins), lidarr in b.d, prowlarr in a.d/nested.d, zzusertemplate
# (in no repo) in c.d, bazarr and zzhiddentemplate only in the skipped
# .hidden.d, the skipped .zzdisabledtemplate, and draft with no compose file.
user_template_test_folder_create() {
	declare -g UserTemplateTestSavedFolder=${USER_APPS_FOLDER-}
	USER_APPS_FOLDER="$(mktemp -d -t "${APPLICATION_NAME}.user_apps.XXXXXXXXXX")"
	local App
	for App in radarr a.d/radarr a.d/sonarr b.d/sonarr b.d/lidarr a.d/nested.d/prowlarr c.d/zzusertemplate .hidden.d/bazarr .hidden.d/zzhiddentemplate .zzdisabledtemplate; do
		mkdir -p "${USER_APPS_FOLDER}/${App}"
		printf 'services: {}\n' > "${USER_APPS_FOLDER}/${App}/${App##*/}.yml"
	done
	mkdir -p "${USER_APPS_FOLDER}/draft"
	# shellcheck disable=SC2034 # (warning): APP_TEMPLATE_FOLDER_CACHE is read by app_template_folder_into.
	APP_TEMPLATE_FOLDER_CACHE=()
}

# Removes the scratch folder user_template_test_folder_create made and restores USER_APPS_FOLDER.
user_template_test_folder_remove() {
	rm -rf "${USER_APPS_FOLDER:?}"
	USER_APPS_FOLDER=${UserTemplateTestSavedFolder-}
	# shellcheck disable=SC2034 # (warning): APP_TEMPLATE_FOLDER_CACHE is read by app_template_folder_into.
	APP_TEMPLATE_FOLDER_CACHE=()
}

# Removes the scratch app template image_variant_test_template_create made.
image_variant_test_template_remove() {
	local -l AppName=${1-}
	rm -rf "${TEMPLATES_FOLDER:?}/${AppName:?}"
}

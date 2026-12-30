#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -a _dependencies_list=()

composefolders_confirm() {
	# composefolders_confirm Folder...
	#
	# Asks whether to create the folders, which may be on a disk that isn't mounted.
	local FolderNames
	run_script 'missing_folders_text_into' FolderNames "$@"
	run_script 'question_prompt' N "${FolderNames}\nIf a disk or a network share belongs there, it may not be mounted.\n\nCreate what's missing on the system disk and continue?" "Missing Folders"
}

test_composefolders_confirm() {
	run_script 'composefolders_confirm' "/zzmissing/disk" || true
}

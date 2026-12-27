#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare TargetName="${TEMPLATES_NAME}"

update_templates() {
	local Branch CurrentVersion RemoteVersion
	Branch=${1-}
	shift || true
	local Title="Update ${TargetName}"
	local Question YesNotice NoNotice

	templates_fetch true

	# Resolves to the latest tagged release when Branch lands on the default
	# branch -- see templates_resolve_update_branch_into's doc comment for
	# why.
	if ! templates_resolve_update_branch_into Branch "${Branch}"; then
		error "You need to specify a branch to update to."
		return 1
	fi

	templates_version_into CurrentVersion
	templates_version_into RemoteVersion "${Branch}"
	if [[ ${CurrentVersion-} == "${RemoteVersion-}" ]]; then
		if [[ -n ${FORCE-} ]]; then
			Question="Would you like to forcefully re-apply {{|ApplicationName|}}${TargetName}{{[-]}} update '{{|Version|}}${CurrentVersion}{{[-]}}'?"
			NoNotice="{{|ApplicationName|}}${TargetName}{{[-]}} will not be updated."
			YesNotice="Forcefully re-applying {{|ApplicationName|}}${TargetName}{{[-]}} update '{{|Version|}}${RemoteVersion}{{[-]}}'"
		fi
	else
		Question="Would you like to update {{|ApplicationName|}}${TargetName}{{[-]}} from '{{|Version|}}${CurrentVersion}{{[-]}}' to '{{|Version|}}${RemoteVersion}{{[-]}}' now?"
		NoNotice="{{|ApplicationName|}}${TargetName}{{[-]}} will not be updated."
		YesNotice="Updating {{|ApplicationName|}}${TargetName}{{[-]}} from '{{|Version|}}${CurrentVersion}{{[-]}}' to '{{|Version|}}${RemoteVersion}{{[-]}}'"
	fi

	if ! templates_branch_exists "${Branch}" && ! templates_tag_exists "${Branch}" && ! templates_commit_exists "${Branch}"; then
		local ErrorMessage="{{|ApplicationName|}}${TargetName}{{[-]}} ref '{{|Branch|}}${Branch}{{[-]}}' does not exist on origin."
		#shellcheck disable=SC2034 # (warning): PipePID is passed by name to tui_pipe_open/close via nameref and appears unused to shellcheck.
		local -i PipeFD PipePID
		tui_pipe_open PipeFD PipePID "{{|TitleError|}}${Title}" "{{|CommandLine|}} ${APPLICATION_COMMAND} --update-templates $*"
		error "${ErrorMessage}" >&${PipeFD} 2>&1
		tui_pipe_close PipeFD PipePID
		return 1
	fi

	if [[ -z ${FORCE-} && ${CurrentVersion} == "${RemoteVersion}" ]]; then
		# Names the branch only when the target is one, not a tag or commit.
		local UpToDate="{{|ApplicationName|}}${TargetName}{{[-]}} is already up to date."
		if templates_branch_exists "${Branch}"; then
			UpToDate="{{|ApplicationName|}}${TargetName}{{[-]}} is already up to date on branch '{{|Branch|}}${Branch}{{[-]}}'."
		fi
		#shellcheck disable=SC2034 # (warning): PipePID is passed by name to tui_pipe_open/close via nameref and appears unused to shellcheck.
		local -i PipeFD PipePID
		tui_pipe_open PipeFD PipePID "{{|TitleWarning|}}${Title}" "{{|CommandLine|}} ${APPLICATION_COMMAND} --update-templates $*"
		{
			notice \
				"${UpToDate}" \
				"Current version is '{{|Version|}}${CurrentVersion}{{[-]}}'" || true
		} >&${PipeFD} 2>&1
		tui_pipe_close PipeFD PipePID
		return 0
	fi

	if ! run_script 'question_prompt' Y "${Question}" "${Title}" "${ASSUMEYES:+Y}"; then
		#shellcheck disable=SC2034 # (warning): PipePID is passed by name to tui_pipe_open/close via nameref and appears unused to shellcheck.
		local -i PipeFD PipePID
		tui_pipe_open PipeFD PipePID "{{|TitleError|}}${Title}" "${NoNotice}"
		{ notice "${NoNotice}" || true; } >&${PipeFD} 2>&1
		tui_pipe_close PipeFD PipePID
		return 1
	fi

	#shellcheck disable=SC2034 # (warning): PipePID is passed by name to tui_pipe_open/close via nameref and appears unused to shellcheck.
	local -i PipeFD PipePID
	tui_pipe_open PipeFD PipePID "{{|TitleSuccess|}}${Title}" "${YesNotice}\n{{|CommandLine|}} ${APPLICATION_COMMAND} --update-templates $*"
	{ commands_update_templates "${Branch}" "${YesNotice}" "$@" || true; } >&${PipeFD} 2>&1
	tui_pipe_close PipeFD PipePID
}

commands_update_templates() {
	local Branch=${1-}
	local Notice=${2-}
	shift 2

	notice "${Notice}"
	info "Setting file ownership on current repository files"
	sudo chown -R "$(id -u)":"$(id -g)" "${TEMPLATES_PARENT_FOLDER}/.git" &> /dev/null || true
	sudo chown "$(id -u)":"$(id -g)" "${TEMPLATES_PARENT_FOLDER}" &> /dev/null || true
	git -C "${TEMPLATES_PARENT_FOLDER}" ls-tree -rt --name-only HEAD | xargs sudo chown "$(id -u)":"$(id -g)" &> /dev/null || true

	info "Fetching recent changes from git."
	RunAndLog info "git:info" \
		fatal "Failed to fetch recent changes from git." \
		git -C "${TEMPLATES_PARENT_FOLDER}" fetch --all --prune -v
	if [[ ${CI-} != true ]]; then
		RunAndLog info "git:info" \
			fatal "Failed to switch to github ref '{{|Branch|}}${Branch}{{[-]}}'." \
			git -C "${TEMPLATES_PARENT_FOLDER}" checkout --force "${Branch}"

		# If it's a branch (not a tag or SHA), perform reset and pull
		if templates_branch_exists "${Branch}"; then
			RunAndLog info "git:info" \
				fatal "Failed to reset to branch '{{|Branch|}}origin/${Branch}{{[-]}}'." \
				git -C "${TEMPLATES_PARENT_FOLDER}" reset --hard origin/"${Branch}"
			info "Pulling recent changes from git."
			RunAndLog info "git:info" \
				fatal "Failed to pull recent changes from git." \
				git -C "${TEMPLATES_PARENT_FOLDER}" pull origin "${Branch}"
		fi
	fi
	info "Cleaning up unnecessary files and optimizing the local repository."
	RunAndLog info "git:info" \
		"" "" \
		git -C "${TEMPLATES_PARENT_FOLDER}" gc || true
	info "Setting file ownership on new repository files"
	git -C "${TEMPLATES_PARENT_FOLDER}" ls-tree -rt --name-only "${Branch}" | xargs sudo chown "${DETECTED_PUID}":"${DETECTED_PGID}" &> /dev/null || true
	sudo chown -R "${DETECTED_PUID}":"${DETECTED_PGID}" "${TEMPLATES_PARENT_FOLDER}/.git" &> /dev/null || true
	sudo chown "${DETECTED_PUID}":"${DETECTED_PGID}" "${TEMPLATES_PARENT_FOLDER}" &> /dev/null || true
	local UpdatedVersion
	templates_version_into UpdatedVersion
	notice "Updated ${TargetName} to '{{|Version|}}${UpdatedVersion}{{[-]}}'"
	run_script 'app_template_reference_sync'

	# Resync per-app env files against the (possibly changed) templates.
	# needs_env_update's template-dependency check makes this a no-op for
	# apps whose template didn't actually change -- without this call,
	# though, nothing ever re-checks after a templates update, so an
	# edited default/comment/ordering would sit unnoticed until the user
	# happened to trigger env_update some other way (or reset_needs).
	# Skipped before .env exists, so env_create still sees a new install.
	if [[ -f ${COMPOSE_ENV} ]]; then
		run_script 'env_update' || true
	fi
}

test_update_templates() {
	warn "CI does not test update_templates."
	#@run_script 'update_templates' "${COMMIT_SHA-}"
}

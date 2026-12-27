#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

declare -gx DIALOG
DIALOG=$(command -v dialog) || true
declare -gx WHIPTAIL
WHIPTAIL=$(command -v whiptail) || true

declare -Agx DC
declare -Agx D

declare -rgx DIALOGRC_NAME='.dialogrc'
declare -rgx DIALOG_OPTIONS_NAME='.dialogoptions'

declare -rgx DIALOGRC="${TEMP_FOLDER}/${DIALOGRC_NAME}"
declare -rgx DIALOG_OPTIONS_FILE="${TEMP_FOLDER}/${DIALOG_OPTIONS_NAME}"

declare -rigx DIALOG_CANCEL=1
declare -rigx DIALOGTIMEOUT=3
declare -rigx DIALOG_OK=0
declare -rigx DIALOG_HELP=2
declare -rigx DIALOG_EXTRA=3
declare -rigx DIALOG_ITEM_HELP=4
declare -rigx DIALOG_EXIT=5
declare -rigx DIALOG_ERROR=254
declare -rigx DIALOG_ESC=255
declare -ragx DIALOG_BUTTONS=(
	[DIALOG_OK]="OK"
	[DIALOG_CANCEL]="CANCEL"
	[DIALOG_HELP]="HELP"
	[DIALOG_EXTRA]="EXTRA"
	[DIALOG_ITEM_HELP]="ITEM_HELP"
	[DIALOG_EXIT]="EXIT"
	[DIALOG_ERROR]="ERROR"
	[DIALOG_ESC]="ESC"
)

declare -agx WHIPTAIL_OPTIONS=()

declare -gx BACKTITLE=''

declare -igx LINES COLUMNS

# Whether dialog draws the menus: if it's the chosen one, or if whiptail isn't installed.
use_dialog() {
	[[ -n ${DIALOG-} && (${D["ui.display_engine"]-} == dialog || -z ${WHIPTAIL-}) ]]
}

use_whiptail() {
	[[ ${D["ui.display_engine"]-} == whiptail && -n ${WHIPTAIL-} ]]
}

set_screen_size() {
	if [[ -z ${D["_defined_"]-} ]]; then
		run_script 'config_theme'
	fi
	COLUMNS=$(tput cols)
	LINES=$(tput lines)
}

# _tui_versions_into_ VersionsRef
# Gives the versions for the title line, with a * in front of one that has an update. That
# asks GitHub, so the answer is kept for ten minutes, or until one of the versions changes.
_tui_versions_into_() {
	local -n _tuv_out_="${1}"
	local Commits
	Commits="$(git -C "${SCRIPTPATH}" rev-parse HEAD 2> /dev/null || true) $(git -C "${TEMPLATES_PARENT_FOLDER}" rev-parse HEAD 2> /dev/null || true)"
	if [[ ${Commits} == "${_TUI_VERSIONS_COMMITS_-}" && $((SECONDS - _TUI_VERSIONS_TIME_)) -lt 600 ]]; then
		_tuv_out_="${_TUI_VERSIONS_}"
		return
	fi

	local UpdateFlag="{{|ApplicationUpdate|}}*{{[-]}}"
	local ApplicationUpdateFlag=" "
	local ApplicationVersionColor="{{|ApplicationVersion|}}"
	local TemplatesUpdateFlag=" "
	local TemplatesVersionColor="{{|ApplicationVersion|}}"

	local CurrentVersion
	ds_version_into CurrentVersion
	if [[ -z ${CurrentVersion} ]]; then
		local _ds_br_
		ds_branch_into _ds_br_
		CurrentVersion="${_ds_br_} Unknown Version"
	fi
	local CurrentTemplatesVersion
	templates_version_into CurrentTemplatesVersion
	if [[ -z ${CurrentTemplatesVersion} ]]; then
		local _temp_br_
		templates_branch_into _temp_br_
		CurrentTemplatesVersion="${_temp_br_} Unknown Version"
	fi
	if ds_update_available; then
		ApplicationUpdateFlag=${UpdateFlag}
		ApplicationVersionColor="{{|ApplicationUpdate|}}"
	fi
	if templates_update_available; then
		TemplatesUpdateFlag=${UpdateFlag}
		TemplatesVersionColor="{{|ApplicationUpdate|}}"
	fi
	_TUI_VERSIONS_="${ApplicationUpdateFlag}{{|ApplicationVersionBrackets|}}A:[{{[-]}}${ApplicationVersionColor}${CurrentVersion}{{|ApplicationVersionBrackets|}}]{{[-]}}"
	_TUI_VERSIONS_+="${TemplatesUpdateFlag}{{|ApplicationVersionBrackets|}}T:[{{[-]}}${TemplatesVersionColor}${CurrentTemplatesVersion}{{|ApplicationVersionBrackets|}}]{{[-]}}"
	_TUI_VERSIONS_COMMITS_="${Commits}"
	_TUI_VERSIONS_TIME_=${SECONDS}
	_tuv_out_="${_TUI_VERSIONS_}"
}

_tui_backtitle_() {
	local LC_ALL=${TUI_CTYPE:-C} # count characters, not bytes
	local LeftHeading CenterHeading RightHeading

	local LeftHeading="{{|Hostname|}}${HOSTNAME}{{[-]}}"
	local -A FlagOption=(
		["DEBUG"]="DEBUG"
		["FORCE"]="FORCE"
		["VERBOSE"]="VERBOSE"
		["ASSUMEYES"]="YES"
	)
	local FlagsEnabled
	for Flag in DEBUG FORCE VERBOSE ASSUMEYES; do
		if [[ -n ${!Flag-} ]]; then
			if [[ -n ${FlagsEnabled-} ]]; then
				FlagsEnabled+="{{|ApplicationFlagsSpace|}}|{{[-]}}"
			fi
			FlagsEnabled+="{{|ApplicationFlags|}}${FlagOption["${Flag}"]}{{[-]}}"
		fi
	done
	if [[ -n ${FlagsEnabled-} ]]; then
		LeftHeading+=" {{|ApplicationFlagsBrackets|}}|${FlagsEnabled}{{|ApplicationFlagsBrackets|}}|{{[-]}}"
	fi
	local CenterHeading="{{|ApplicationName|}}${APPLICATION_NAME}{{[-]}}"

	local RightHeading
	_tui_versions_into_ RightHeading

	local -i HeadingLength
	set_screen_size
	HeadingLength=$((COLUMNS - 2))

	local CleanLeftHeading CleanCenterHeading CleanRightHeading
	strip_styles_into CleanLeftHeading "${LeftHeading}"
	strip_styles_into CleanCenterHeading "${CenterHeading}"
	strip_styles_into CleanRightHeading "${RightHeading}"

	# Get the length of each heading
	local -i LeftHeadingLength=${#CleanLeftHeading}
	local -i CenterHeadingLength=${#CleanCenterHeading}
	local -i RightHeadingLength=${#CleanRightHeading}

	# Center the name, or move it left if the right heading needs the room
	local -i FreeLength=$((HeadingLength - LeftHeadingLength - CenterHeadingLength - RightHeadingLength))
	local -i LeftPadding=$(((HeadingLength - CenterHeadingLength) / 2 - LeftHeadingLength))
	if [[ LeftPadding -gt FreeLength ]]; then
		LeftPadding=${FreeLength}
	fi
	if [[ LeftPadding -lt 1 ]]; then
		LeftPadding=1
	fi
	local -i RightPadding=$((FreeLength - LeftPadding))
	if [[ RightPadding -lt 0 ]]; then
		RightPadding=0
	fi

	printf -v BACKTITLE "%s%*s%s%*s%s" \
		"${LeftHeading}" \
		"${LeftPadding}" "" "${CenterHeading}" "${RightPadding}" "" \
		"${RightHeading}"

	if use_dialog; then
		# Using dialog, resolve styles to dialog codes
		resolve_styles_into BACKTITLE DC "${BACKTITLE}"
	else
		# Using whiptail, strip styles
		strip_styles_into BACKTITLE "${BACKTITLE}"
	fi
}

# Runs dialog or whiptail in the user's UTF-8 character set (DS1 itself runs
# under LC_ALL=C), so non-ASCII text draws as characters, not bytes. Not for
# background use: $! would be a bash process, not the program (see
# dialog_show_gauge).
tui_exec() {
	LC_ALL='' LANG=C LC_CTYPE="${TUI_CTYPE:-C}" "$@"
}

_dialog_() {
	local -a Arguments=("$@")
	local -i i
	for ((i = 0; i + 3 < ${#Arguments[@]}; i++)); do
		case "${Arguments[i]}" in
			--checklist | --form | --inputbox | --inputmenu | --menu | --msgbox | --programbox | --radiolist | --yesno)
				# The text, the height and the width follow. dialog's own wrapping loses
				# characters if there are several color codes near the end of a line.
				local -i TextCols=$((Arguments[i + 3] - D["TextColsAdjust"]))
				if [[ TextCols -gt 0 ]]; then
					_tui_wrap_text_into_ Arguments["$((i + 1))"] "${Arguments[i + 1]}" "${TextCols}"
				fi
				break
				;;
		esac
	done
	local -a DialogOptions=()
	local Option _rsi_opt_
	for Option in "${Arguments[@]}"; do
		resolve_styles_into _rsi_opt_ DC "${Option}"
		DialogOptions+=("${_rsi_opt_}")
	done

	_tui_backtitle_
	tui_exec "${DIALOG}" --file "${DIALOG_OPTIONS_FILE}" --backtitle "${BACKTITLE}" "${DialogOptions[@]}"
}
_whiptail_() {
	local -a WhiptailOptions=()
	local Option _ssi_opt_
	for Option in "$@"; do
		strip_styles_into _ssi_opt_ "${Option}"
		WhiptailOptions+=("${_ssi_opt_}")
	done

	_tui_backtitle_
	tui_exec "${WHIPTAIL}" "${WHIPTAIL_OPTIONS[@]}" --backtitle "${BACKTITLE}" "${WhiptailOptions[@]}" 3>&1 1>&2 2>&3
}

tui_box_enter() {
	declare -gx TUI_IN_BOX=$((${TUI_IN_BOX:-0} + 1))
}
tui_box_exit() {
	declare -gx TUI_IN_BOX=$((${TUI_IN_BOX:-0} - 1))
	if [[ ${TUI_IN_BOX:-0} -le 0 ]]; then
		unset TUI_IN_BOX
	fi
}
# Check to see if we are already inside a dialog box
in_tui_box() {
	[[ ${TUI_IN_BOX:-0} -gt 0 || ${TUI_IN_BOX-} == true ]]
}

# Check to see if we should use a dialog box
use_tui_box() {
	[[ ${PROMPT:-CLI} != GUI ]] && return 1

	# TRUE if Ready to start OR already inside one
	if in_tui_box || [[ -t 1 && -t 2 ]]; then
		return 0
	fi
	return 1
}

# Pipe to Dialog Box Function
dialog_pipe() {
	local Title=${1:-}
	local SubTitle=${2:-}
	local TimeOut=${3:-0}
	set_screen_size
	local -i result=0
	strip_strings | _dialog_ \
		--title "{{|Title|}}${Title}" \
		--timeout "${TimeOut}" \
		--programbox "{{|Subtitle|}}${SubTitle}" \
		"$((LINES - D["WindowRowsAdjust"]))" "$((COLUMNS - D["WindowColsAdjust"]))" || result=$?
	echo -n "${S["BS"]}" >&2
	return ${result}
}
whiptail_pipe() {
	if [[ -t 1 ]]; then
		cat
	else
		cat > /dev/tty
	fi
}
tui_pipe() {
	if use_dialog; then
		dialog_pipe "$@"
	else
		whiptail_pipe "$@"
	fi
}

tui_pipe_open() {
	local -n _tpo_fd_="${1}"
	local -n _tpo_pid_="${2}"
	local Title="${3:-}" SubTitle="${4:-}" TimeOut="${5:-0}"
	if use_dialog && use_tui_box; then
		coproc {
			dialog_pipe "${Title}" "${SubTitle}" "${TimeOut}"
		}
		_tpo_fd_=${COPROC[1]}
		_tpo_pid_=${COPROC_PID}
		tui_box_enter
	else
		_tpo_fd_=1
		_tpo_pid_=0
	fi
}
tui_pipe_close() {
	local -n _tpc_fd_="${1}"
	local -n _tpc_pid_="${2}"
	if [[ _tpc_fd_ -ne 1 ]]; then
		local _tpc_fd_val_=${_tpc_fd_}
		# Braces keep the redirect off the shell: a bare exec would apply it to the shell's own stdout and stderr
		{ exec {_tpc_fd_val_}<&-; } 2> /dev/null || true
		wait "${_tpc_pid_}" &> /dev/null || true
		tui_box_exit
	fi
}

dialog_run_script() {
	local Title=${1:-}
	local SubTitle=${2:-}
	local TimeOut=${3:-0}
	local SCRIPTSNAME=${4-}
	shift 4
	if ! in_tui_box; then
		coproc {
			dialog_pipe "${Title}" "${SubTitle}" "${TimeOut}"
		}
		local -i DialogBox_PID=${COPROC_PID}
		local -i DialogBox_FD="${COPROC[1]}"
		local -i result=0
		tui_box_enter
		run_script "${SCRIPTSNAME}" "$@" >&${DialogBox_FD} 2>&1 || result=$?
		tui_box_exit
		{ exec {DialogBox_FD}<&-; } 2> /dev/null || true
		wait ${DialogBox_PID} &> /dev/null || true
		return ${result}
	else
		run_script "${SCRIPTSNAME}" "$@"
	fi
}
whiptail_run_script() {
	local Title=${1:-}
	local SubTitle=${2:-}
	local TimeOut=${3:-0}
	local SCRIPTSNAME=${4-}
	shift 4
	run_script "${SCRIPTSNAME}" "$@"
}
run_script_tui() {
	if use_dialog && use_tui_box; then
		dialog_run_script "$@"
	else
		whiptail_run_script "$@"
	fi
}

dialog_run_command() {
	local Title=${1:-}
	local SubTitle=${2:-}
	local TimeOut=${3:-0}
	local CommandName=${4-}
	shift 4
	if [[ -n ${CommandName-} ]]; then
		TUI_IN_BOX=1 "${CommandName}" "$@" |& dialog_pipe "${Title}" "${SubTitle}" "${TimeOut}"
		return "${PIPESTATUS[0]}"
	fi
}
whiptail_run_command() {
	local Title=${1:-}
	local SubTitle=${2:-}
	local TimeOut=${3:-0}
	local CommandName=${4-}
	shift 4
	if [[ -n ${CommandName-} ]]; then
		"${CommandName}" "$@"
	fi
}
run_command_tui() {
	if use_dialog && use_tui_box; then
		dialog_run_command "$@"
	else
		whiptail_run_command "$@"
	fi
}

# _dialog_parse_options_ DialogOptionsRef MaximizedRef CountRef "$@"
# Parses common --option[:value] flags from positional params into a DialogOptions array.
# Uses namerefs to modify the caller's DialogOptions and Maximized variables directly.
# Saves the count of consumed positional args to CountRef — caller must: shift "${CountRef}"
# Sets _DIALOG_EXIT_BUTTON_ to 1 for --exit-button (Cancel and Exit) or 2 for --exit-only (Exit
# in place of Cancel); the caller remaps the return codes.
# Sets _DIALOG_SHORT_TEXT_ to the text of --short-text:, for windows that are too small for the full one.
_dialog_parse_options_() {
	local -n _dpo_opts_="${1}"
	local -n _dpo_max_="${2}"
	local -n _dpo_cnt_="${3}"
	_dpo_max_=0
	_dpo_cnt_=0
	_DIALOG_EXIT_BUTTON_=0
	_DIALOG_SHORT_TEXT_=''
	local _dpo_exit_btn_=0
	local _dpo_cancel_label_=""
	shift 3
	while [[ ${1-} == --* ]]; do
		case "${1}" in
			--maximized) _dpo_max_=1 ;;
			--short-text:*) _DIALOG_SHORT_TEXT_="${1#*:}" ;;
			--timeout:*) _dpo_opts_+=("--timeout" "${1#*:}") ;;
			--exit-button) _dpo_exit_btn_=1 ;;
			--exit-only) _dpo_exit_btn_=2 ;;
			--extra-label:*) _dpo_opts_+=("--extra-button" "--extra-label" "${1#*:}") ;;
			--help-label:*) _dpo_opts_+=("--help-button" "--help-label" "${1#*:}") ;;
			--cancel-label:*) _dpo_cancel_label_="${1#*:}" ;;
			--ok-label:* | --yes-label:* | --no-label:* | --exit-label:*)
				_dpo_opts_+=("${1%:*}" "${1#*:}")
				;;
			--default-item:*) _dpo_opts_+=("--default-item" "${1#*:}") ;;
			--item-help) _dpo_opts_+=("${1}") ;;
			--*) _dpo_opts_+=("${1}") ;;
			*) break ;;
		esac
		shift
		_dpo_cnt_=$((_dpo_cnt_ + 1))
	done
	if [[ _dpo_exit_btn_ -eq 1 ]]; then
		_DIALOG_EXIT_BUTTON_=1
		_dpo_opts_+=("--extra-button" "--extra-label" "${_dpo_cancel_label_:-Cancel}" "--cancel-label" "Exit")
	elif [[ _dpo_exit_btn_ -eq 2 ]]; then
		_DIALOG_EXIT_BUTTON_=2
		_dpo_opts_+=("--cancel-label" "Exit")
	elif [[ -n ${_dpo_cancel_label_} ]]; then
		_dpo_opts_+=("--cancel-label" "${_dpo_cancel_label_}")
	fi
}

# _whiptail_parse_options_ WhiptailOptionsRef MaximizedRef CountRef "$@"
# Parses common --option[:value] flags from positional params into a WhiptailOptions array.
# Uses namerefs to modify the caller's WhiptailOptions and Maximized variables directly.
# Saves the count of consumed positional args to CountRef — caller must: shift "${CountRef}"
# Sets _DIALOG_EXIT_BUTTON_ to 2 for --exit-only (Exit in place of Cancel); the caller remaps the return code.
# Sets _DIALOG_SHORT_TEXT_ to the text of --short-text:, for windows that are too small for the full one.
_whiptail_parse_options_() {
	local -n _wpo_opts_="${1}"
	local -n _wpo_max_="${2}"
	local -n _wpo_cnt_="${3}"
	_wpo_max_=0
	_wpo_cnt_=0
	_DIALOG_EXIT_BUTTON_=0
	_DIALOG_SHORT_TEXT_=''
	shift 3
	while [[ ${1-} == --* ]]; do
		case "${1}" in
			--maximized) _wpo_max_=1 ;;
			--short-text:*) _DIALOG_SHORT_TEXT_="${1#*:}" ;;
			--timeout:*) ;;     # ignore
			--exit-button) ;;   # ignore — whiptail shows default OK + Cancel
			--extra-button) ;;  # ignore — no third button in whiptail
			--extra-label:*) ;; # ignore
			--help-label:*) ;;  # ignore
			--no-collapse) ;;   # ignore — dialog-only
			--no-hot-list) ;;   # ignore — dialog-only
			--exit-only)
				_DIALOG_EXIT_BUTTON_=2
				_wpo_opts_+=("--cancel-button" "Exit")
				;;
			--ok-label:*) _wpo_opts_+=("--ok-button" "${1#*:}") ;;
			--yes-label:*) _wpo_opts_+=("--yes-button" "${1#*:}") ;;
			--no-label:*) _wpo_opts_+=("--no-button" "${1#*:}") ;;
			--cancel-label:*) _wpo_opts_+=("--cancel-button" "${1#*:}") ;;
			--exit-label:*) ;; # ignore
			--default-item:*) _wpo_opts_+=("--default-item" "${1#*:}") ;;
			--item-help) _wpo_opts_+=("${1}") ;;
			--*) _wpo_opts_+=("${1}") ;;
			*) break ;;
		esac
		shift
		_wpo_cnt_=$((_wpo_cnt_ + 1))
	done
}

# _dialog_calc_list_width_ WindowWidthRef Title SubTitle FieldsPerItem Items...
# Computes WindowWidth for non-maximized list dialogs based on content.
# Sets width to wmax if content overflows, 0 (auto) otherwise.
_dialog_calc_list_width_() {
	local LC_ALL=${TUI_CTYPE:-C} # count characters, not bytes
	local -n _dclw_w_="${1}"
	local _dclw_title_="${2}"
	local _dclw_sub_="${3}"
	local -i _dclw_fpi_="${4}"
	shift 4
	set_screen_size
	local -i _dclw_wmax_=$((COLUMNS - D["WindowColsAdjust"]))
	local -i _dclw_tagw_=0 _dclw_itemw_=0
	local -i _dclw_i_
	for ((_dclw_i_ = 0; _dclw_i_ < $#; _dclw_i_ += _dclw_fpi_)); do
		local _dclw_tag_ _dclw_item_
		strip_styles_into _dclw_tag_ "${@:$((_dclw_i_ + 1)):1}"  # field 1: tag
		strip_styles_into _dclw_item_ "${@:$((_dclw_i_ + 2)):1}" # field 2: description (never item-help)
		[[ ${#_dclw_tag_} -gt _dclw_tagw_ ]] && _dclw_tagw_=${#_dclw_tag_}
		[[ ${#_dclw_item_} -gt _dclw_itemw_ ]] && _dclw_itemw_=${#_dclw_item_}
		[[ $((3 + _dclw_tagw_ + 2 + _dclw_itemw_ + 3)) -ge _dclw_wmax_ ]] && _dclw_w_=${_dclw_wmax_} && return
	done
	local -i _dclw_labelw_=$((3 + _dclw_tagw_ + 2 + _dclw_itemw_ + 3))
	local _dclw_clean_sub_
	strip_styles_into _dclw_clean_sub_ "${_dclw_sub_}"
	local -i _dclw_subw_
	_dclw_subw_="$(tui_exec "${DIALOG}" --output-fd 1 --print-text-size "${_dclw_clean_sub_}" 0 0 2> /dev/null | cut -d ' ' -f 2)"
	local -i _dclw_titlew_=$((3 + 12 + ${#_dclw_title_} + 3))
	local -i _dclw_req_=$((_dclw_labelw_ > _dclw_subw_ ? _dclw_labelw_ : _dclw_subw_))
	_dclw_req_=$((_dclw_req_ > _dclw_titlew_ ? _dclw_req_ : _dclw_titlew_))
	[[ ${_dclw_req_} -ge ${_dclw_wmax_} ]] && _dclw_w_=${_dclw_wmax_} || _dclw_w_=0
}

# _whiptail_calc_list_width_ WindowWidthRef Title SubTitle FieldsPerItem Items...
# Computes WindowWidth for non-maximized list dialogs based on content.
# Sets width to wmax if content overflows, 0 (auto) otherwise.
_whiptail_calc_list_width_() {
	local -n _dclw_w_="${1}"
	local _dclw_title_="${2}"
	local _dclw_sub_="${3}"
	local -i _dclw_fpi_="${4}"
	shift 4
	_dclw_w_=0
}

# _tui_wrap_text_into_ TextRef Text Width
# Wraps the lines of a text at Width, without counting its styles.
_tui_wrap_text_into_() {
	local LC_ALL=${TUI_CTYPE:-C} # count characters, not bytes
	local -n _twt_out_="${1}"
	local -i _twt_width_="${3}"
	local _twt_rest_ _twt_line_ _twt_space_ _twt_word_ _twt_clean_ _twt_wrapped_=""
	while IFS= read -r _twt_rest_; do
		_twt_line_=""
		strip_styles_into _twt_clean_ "${_twt_rest_}"
		if [[ ${#_twt_clean_} -gt _twt_width_ ]]; then
			while [[ ${_twt_rest_} =~ ^(\ *)([^\ ]+)(.*)$ ]]; do
				_twt_space_="${BASH_REMATCH[1]}"
				_twt_word_="${BASH_REMATCH[2]}"
				_twt_rest_="${BASH_REMATCH[3]}"
				strip_styles_into _twt_clean_ "${_twt_line_}${_twt_space_}${_twt_word_}"
				if [[ -n ${_twt_line_} && ${#_twt_clean_} -gt _twt_width_ ]]; then
					_twt_wrapped_+="${_twt_line_}"$'\n'
					_twt_line_="${_twt_word_}"
				else
					_twt_line_+="${_twt_space_}${_twt_word_}"
				fi
			done
		fi
		_twt_wrapped_+="${_twt_line_}${_twt_rest_}"$'\n'
	done <<< "${2//\\n/$'\n'}"
	_twt_out_="${_twt_wrapped_%$'\n'}"
}

# _tui_text_rows_into_ RowsRef Text Width
# Counts the lines of a text that is wrapped at Width.
_tui_text_rows_into_() {
	local -n _ttr_rows_="${1}"
	local _ttr_text_
	_tui_wrap_text_into_ _ttr_text_ "${2}" "${3}"
	local -a _ttr_lines_
	readarray -t _ttr_lines_ <<< "${_ttr_text_}"
	_ttr_rows_=${#_ttr_lines_[@]}
}

# _dialog_list_rows_into_ RowsRef Text
# Counts the lines that a maximized dialog has left for a list below a text.
_dialog_list_rows_into_() {
	local -n _dlr_rows_="${1}"
	local -i _dlr_text_rows_
	set_screen_size
	_tui_text_rows_into_ _dlr_text_rows_ "${2}" "$((COLUMNS - D["WindowColsAdjust"] - D["TextColsAdjust"]))"
	# 7: the borders of the window and of the list, an empty line, a separator and the buttons
	_dlr_rows_=$((LINES - D["WindowRowsAdjust"] - _dlr_text_rows_ - 7))
}

# _whiptail_cut_items_ ItemsRef
# Cuts the texts of a checklist or a radiolist at the width of the screen. whiptail doesn't,
# and long ones cover the border of its window.
_whiptail_cut_items_() {
	local LC_ALL=${TUI_CTYPE:-C} # count characters, not bytes
	local -n _wci_items_="${1}"
	local _wci_clean_
	local -i _wci_i_ _wci_tag_width_=0
	for ((_wci_i_ = 0; _wci_i_ < ${#_wci_items_[@]}; _wci_i_ += 3)); do
		strip_styles_into _wci_clean_ "${_wci_items_[_wci_i_]}"
		if [[ ${#_wci_clean_} -gt _wci_tag_width_ ]]; then
			_wci_tag_width_=${#_wci_clean_}
		fi
	done
	set_screen_size
	# 12: the borders, the checkbox and the spaces
	local -i _wci_width_=$((COLUMNS - _wci_tag_width_ - 12))
	if [[ _wci_width_ -lt 1 ]]; then
		return
	fi
	for ((_wci_i_ = 1; _wci_i_ < ${#_wci_items_[@]}; _wci_i_ += 3)); do
		strip_styles_into _wci_clean_ "${_wci_items_[_wci_i_]}"
		_wci_items_[_wci_i_]="${_wci_clean_:0:_wci_width_}"
	done
}

# _dialog_calc_text_size_ WindowHeightRef WindowWidthRef Message Title Maximized
# Computes WindowHeight and WindowWidth for text-based dialogs (msgbox, inputbox, form, yesno).
# Uses namerefs to set the caller's WindowHeight and WindowWidth variables directly.
_dialog_calc_text_size_() {
	local -n _dcts_h_="${1}"
	local -n _dcts_w_="${2}"
	local _dcts_msg_="${3}"
	local _dcts_title_="${4}"
	local -i _dcts_max_="${5:-0}"
	set_screen_size
	local -i _dcts_hmax_=$((LINES - D["WindowRowsAdjust"]))
	local -i _dcts_wmax_=$((COLUMNS - D["WindowColsAdjust"]))
	if [[ ${_dcts_max_} -eq 1 ]]; then
		_dcts_h_=${_dcts_hmax_}
		_dcts_w_=${_dcts_wmax_}
	else
		_dcts_h_=0
		_dcts_w_=0
	fi
}

# _whiptail_calc_text_size_ WindowHeightRef WindowWidthRef Message Title Maximized
# Computes WindowHeight and WindowWidth for text-based dialogs (msgbox, inputbox, form, yesno).
# Uses namerefs to set the caller's WindowHeight and WindowWidth variables directly.
# Leaves the size to whiptail (0) if the text doesn't fit: it uses the whole screen, and scrolls if that isn't enough.
_whiptail_calc_text_size_() {
	local -n _dcts_h_="${1}"
	local -n _dcts_w_="${2}"
	local _dcts_msg_="${3}"
	local _dcts_title_="${4}"
	local -i _dcts_max_="${5:-0}"
	set_screen_size
	local -i _dcts_hmax_=$((LINES - D["WindowRowsAdjust"]))
	local -i _dcts_wmax_=$((COLUMNS - D["WindowColsAdjust"]))
	_dcts_h_=0
	_dcts_w_=0
	if [[ ${_dcts_max_} -eq 1 ]]; then
		local -i _dcts_rows_
		_tui_text_rows_into_ _dcts_rows_ "${_dcts_msg_}" "$((_dcts_wmax_ - D["TextColsAdjust"]))"
		# 5: the borders and the empty lines
		if [[ _dcts_rows_ -le $((_dcts_hmax_ - D["WhiptailButtonRows"] - 5)) ]]; then
			_dcts_h_=${_dcts_hmax_}
			_dcts_w_=${_dcts_wmax_}
		fi
	fi
}

# _dialog_calc_list_size_ WindowHeightRef WindowWidthRef MenuHeightRef SubTitle Maximized ItemCount
# Computes WindowHeight, WindowWidth, and MenuHeight for list-based dialogs (menu, checklist, radiolist, inputmenu).
# Uses namerefs to set the caller's WindowHeight, WindowWidth, and MenuHeight variables directly.
_dialog_calc_list_size_() {
	local -n _dcls_h_="${1}"
	local -n _dcls_w_="${2}"
	local -n _dcls_m_="${3}"
	local _dcls_sub_="${4}"
	local -i _dcls_max_="${5:-0}"
	set_screen_size
	local -i _dcls_hmax_=$((LINES - D["WindowRowsAdjust"]))
	local -i _dcls_wmax_=$((COLUMNS - D["WindowColsAdjust"]))
	_dcls_h_=0
	_dcls_w_=0
	_dcls_m_=0
	local _dcls_clean_sub_
	strip_styles_into _dcls_clean_sub_ "${_dcls_sub_}"
	if [[ ${_dcls_max_} -eq 1 ]]; then
		_dcls_h_=${_dcls_hmax_}
		_dcls_w_=${_dcls_wmax_}
		local -i _dcls_tr_
		_dcls_tr_="$(tui_exec "${DIALOG}" --output-fd 1 --print-text-size "${_dcls_clean_sub_}" "${_dcls_h_}" "${_dcls_w_}" 2> /dev/null | cut -d ' ' -f 1)"
		_dcls_m_=$((LINES - D["TextRowsAdjust"] - _dcls_tr_))
	else
		local -i _dcls_sh_
		_dcls_sh_="$(tui_exec "${DIALOG}" --output-fd 1 --print-text-size "${_dcls_clean_sub_}" 0 0 2> /dev/null | cut -d ' ' -f 1)"
		local -i _dcls_ic_="${6:-0}"
		local -i _dcls_required_=$((_dcls_sh_ + _dcls_ic_ + 8))
		if [[ ${_dcls_required_} -ge ${_dcls_hmax_} ]]; then
			_dcls_h_=${_dcls_hmax_}
			local -i _dcls_tr_
			_dcls_tr_="$(tui_exec "${DIALOG}" --output-fd 1 --print-text-size "${_dcls_clean_sub_}" "${_dcls_h_}" "${_dcls_w_}" 2> /dev/null | cut -d ' ' -f 1)"
			_dcls_m_=$((LINES - D["TextRowsAdjust"] - _dcls_tr_))
		else
			_dcls_m_=${_dcls_ic_}
		fi
	fi
}

# _whiptail_calc_list_size_ WindowHeightRef WindowWidthRef MenuHeightRef SubTitle Maximized ItemCount
# Computes WindowHeight, WindowWidth, and MenuHeight for list-based dialogs (menu, checklist, radiolist, inputmenu).
# Uses namerefs to set the caller's WindowHeight, WindowWidth, and MenuHeight variables directly.
_whiptail_calc_list_size_() {
	local -n _dcls_h_="${1}"
	local -n _dcls_w_="${2}"
	local -n _dcls_m_="${3}"
	#local _dcls_sub_="${4}"
	#local -i _dcls_max_="${5:-0}"
	_dcls_h_=0
	_dcls_w_=0
	_dcls_m_=0
}

# _strip_helptext_in_place_ <ArrayName> [<Interval>]
# Removes every Nth element from an array, starting from the Nth element.
_strip_helptext_in_place_() {
	local -n _shtip_ref_arr=${1}
	local -i Interval=${2:-3}

	[[ ${#_shtip_ref_arr[@]} -eq 0 ]] && return 0

	local -i ArraySize=${#_shtip_ref_arr[@]}
	for ((i = Interval - 1; i < ArraySize; i += Interval)); do
		unset "_shtip_ref_arr[$i]"
	done
	_shtip_ref_arr=("${_shtip_ref_arr[@]}")
}

dialog_info() {
	local Title="${1-}"
	shift || true
	local Message="${1-}"
	shift || true
	local -a DialogOptions=()
	local -i Maximized=0 _n_=0
	local BoxType="--infobox"

	_dialog_parse_options_ DialogOptions Maximized _n_ "$@"
	shift "${_n_}"
	local -i result=0
	_dialog_ "${DialogOptions[@]}" "${BoxType}" "${Message}" 0 0 || result=$?
	echo -n "${S["BS"]}" >&2
	return ${result}
}
whiptail_info() {
	local Title="${1-}"
	shift || true
	local Message="${1-}"
	shift || true
	local -a WhiptailOptions=()
	local -i Maximized=0 _n_=0
	local BoxType="--infobox"

	_whiptail_parse_options_ WhiptailOptions Maximized _n_ "$@"
	shift "${_n_}"
	[[ -n ${Title} ]] && WhiptailOptions+=(--title "${Title}")
	local -i result=0
	_whiptail_ "${WhiptailOptions[@]}" "${BoxType}" "${Message}" 0 0 || result=$?
	echo -n "${S["BS"]}" >&2
	return ${result}
}
tui_info() {
	if use_dialog; then
		dialog_info "$@"
	else
		whiptail_info "$@"
	fi
}

tui_message() {
	local Title="${1-}"
	shift || true
	local Message="${1-}"
	shift || true
	tui_msgbox "${Title}" "${Message}" "$@"
}

tui_error() {
	tui_msgbox "{{|TitleError|}}${1-}" "${2-}" "--maximized"
}

tui_warning() {
	tui_message "{{|TitleWarning|}}${1-}" "${2-}" "--maximized"
}

tui_success() {
	tui_message "{{|TitleSuccess|}}${1-}" "${2-}" "--maximized"
}

dialog_yesno() {
	local Title="${1-}"
	shift || true
	local Message="${1-}"
	shift || true
	local -a DialogOptions=()
	local -i Maximized=0
	local BoxType="--yesno"

	local -i _n_=0
	_dialog_parse_options_ DialogOptions Maximized _n_ "$@"
	shift "${_n_}"

	[[ -n ${Title} ]] && DialogOptions+=(--title "{{|TitleQuestion|}}${Title}")

	local -i WindowHeight=0 WindowWidth=0
	_dialog_calc_text_size_ WindowHeight WindowWidth "${Message}" "${Title}" "${Maximized}"

	local -i result=0
	_dialog_ "${DialogOptions[@]}" "${BoxType}" "${Message}" "${WindowHeight}" "${WindowWidth}" "$@" || result=$?
	echo -n "${S["BS"]}" >&2
	return ${result}
}
whiptail_yesno() {
	local Title="${1-}"
	shift || true
	local Message="${1-}"
	shift || true
	local -a WhiptailOptions=()
	local -i Maximized=0
	local BoxType="--yesno"

	local -i _n_=0
	_whiptail_parse_options_ WhiptailOptions Maximized _n_ "$@"
	shift "${_n_}"

	[[ -n ${Title} ]] && WhiptailOptions+=(--title "${Title}")

	local -i WindowHeight=0 WindowWidth=0
	_whiptail_calc_text_size_ WindowHeight WindowWidth "${Message}" "${Title}" "${Maximized}"

	local -i result=0
	_whiptail_ "${WhiptailOptions[@]}" "${BoxType}" "${Message}" "${WindowHeight}" "${WindowWidth}" "$@" || result=$?
	echo -n "${S["BS"]}" >&2
	return ${result}
}
tui_yesno() {
	if use_dialog; then
		dialog_yesno "$@"
	else
		whiptail_yesno "$@"
	fi
}

dialog_msgbox() {
	local Title="${1-}"
	shift || true
	local Message="${1-}"
	shift || true
	local -a DialogOptions=()
	local -i Maximized=0
	local BoxType="--msgbox"

	local -i _n_=0
	_dialog_parse_options_ DialogOptions Maximized _n_ "$@"
	shift "${_n_}"

	[[ -n ${Title} ]] && DialogOptions+=(--title "{{|Title|}}${Title}")

	local -i WindowHeight=0 WindowWidth=0
	_dialog_calc_text_size_ WindowHeight WindowWidth "${Message}" "${Title}" "${Maximized}"

	local -i result=0
	_dialog_ "${DialogOptions[@]}" "${BoxType}" "${Message}" "${WindowHeight}" "${WindowWidth}" "$@" || result=$?
	echo -n "${S["BS"]}" >&2
	return ${result}
}
whiptail_msgbox() {
	local Title="${1-}"
	shift || true
	local Message="${1-}"
	shift || true
	local -a WhiptailOptions=()
	local -i Maximized=0
	local BoxType="--msgbox"

	local -i _n_=0
	_whiptail_parse_options_ WhiptailOptions Maximized _n_ "$@"
	shift "${_n_}"

	[[ -n ${Title} ]] && WhiptailOptions+=(--title "${Title}")

	local -i WindowHeight=0 WindowWidth=0
	_whiptail_calc_text_size_ WindowHeight WindowWidth "${Message}" "${Title}" "${Maximized}"

	local -i result=0
	_whiptail_ "${WhiptailOptions[@]}" "${BoxType}" "${Message}" "${WindowHeight}" "${WindowWidth}" "$@" || result=$?
	echo -n "${S["BS"]}" >&2
	return ${result}
}
tui_msgbox() {
	if use_dialog; then
		dialog_msgbox "$@"
	else
		whiptail_msgbox "$@"
	fi
}

dialog_inputbox() {
	local Title="${1-}"
	shift || true
	local Message="${1-}"
	shift || true
	local -a DialogOptions=()
	local -i Maximized=0

	local -i _n_=0
	_dialog_parse_options_ DialogOptions Maximized _n_ "$@"
	shift "${_n_}"

	[[ -n ${Title} ]] && DialogOptions+=(--title "{{|Title|}}${Title}")

	local -i WindowHeight=0 WindowWidth=0
	_dialog_calc_text_size_ WindowHeight WindowWidth "${Message}" "${Title}" "${Maximized}"

	local -i result=0
	_dialog_ "${DialogOptions[@]}" --inputbox "${Message}" "${WindowHeight}" "${WindowWidth}" "$@" || result=$?
	echo -n "${S["BS"]}" >&2
	return ${result}
}
whiptail_inputbox() {
	local Title="${1-}"
	shift || true
	local Message="${1-}"
	shift || true
	local -a WhiptailOptions=()
	local -i Maximized=0

	local -i _n_=0
	local _DIALOG_SHORT_TEXT_=''
	_whiptail_parse_options_ WhiptailOptions Maximized _n_ "$@"
	shift "${_n_}"

	[[ -n ${Title} ]] && WhiptailOptions+=(--title "${Title}")

	local -i WindowHeight=0 WindowWidth=0
	_whiptail_calc_text_size_ WindowHeight WindowWidth "${Message}" "${Title}" "${Maximized}"
	if [[ Maximized -eq 1 && WindowHeight -eq 0 && -n ${_DIALOG_SHORT_TEXT_} ]]; then
		Message="${_DIALOG_SHORT_TEXT_}"
		_whiptail_calc_text_size_ WindowHeight WindowWidth "${Message}" "${Title}" "${Maximized}"
	fi

	local -i result=0
	_whiptail_ "${WhiptailOptions[@]}" --inputbox "${Message}" "${WindowHeight}" "${WindowWidth}" "$@" || result=$?
	echo -n "${S["BS"]}" >&2
	return ${result}
}

dialog_form() {
	local Title="${1-}"
	shift || true
	local Message="${1-}"
	shift || true
	local -a DialogOptions=()
	local -i Maximized=0

	local -i _n_=0
	local -i _DIALOG_EXIT_BUTTON_=0
	_dialog_parse_options_ DialogOptions Maximized _n_ "$@"
	shift "${_n_}"

	[[ -n ${Title} ]] && DialogOptions+=(--title "{{|Title|}}${Title}")

	local -i WindowHeight=0 WindowWidth=0
	_dialog_calc_text_size_ WindowHeight WindowWidth "${Message}" "${Title}" "${Maximized}"

	local -i result=0
	# form_height=0 (auto-size) is always appended before the field definitions in "$@"
	_dialog_ "${DialogOptions[@]}" --form "${Message}" "${WindowHeight}" "${WindowWidth}" 0 "$@" || result=$?
	echo -n "${S["BS"]}" >&2
	[[ _DIALOG_EXIT_BUTTON_ -gt 0 && result -eq DIALOG_CANCEL ]] && return ${DIALOG_EXIT}
	[[ _DIALOG_EXIT_BUTTON_ -eq 1 && result -eq DIALOG_EXTRA ]] && return ${DIALOG_CANCEL}
	return ${result}
}
whiptail_form() {
	local Title="${1-}"
	shift || true
	local Message="${1-}"
	shift || true
	local -a WhiptailOptions=()
	local -i Maximized=0

	local -i _n_=0
	local -i _DIALOG_EXIT_BUTTON_=0
	_whiptail_parse_options_ WhiptailOptions Maximized _n_ "$@"
	shift "${_n_}"

	[[ -n ${Title} ]] && WhiptailOptions+=(--title "${Title}")

	local -i WindowHeight=0 WindowWidth=0
	_whiptail_calc_text_size_ WindowHeight WindowWidth "${Message}" "${Title}" "${Maximized}"

	local -i result=0
	# form_height=0 (auto-size) is always appended before the field definitions in "$@"
	_whiptail_ "${WhiptailOptions[@]}" --form "${Message}" "${WindowHeight}" "${WindowWidth}" 0 "$@" || result=$?
	echo -n "${S["BS"]}" >&2
	[[ _DIALOG_EXIT_BUTTON_ -gt 0 && result -eq DIALOG_CANCEL ]] && return ${DIALOG_EXIT}
	return ${result}
}
tui_form() {
	if use_dialog; then
		dialog_form "$@"
	else
		whiptail_form "$@"
	fi
}

dialog_menu() {
	local Title="${1-}"
	shift || true
	local SubTitle="${1-}"
	shift || true
	local -a DialogOptions=()
	local -i Maximized=0

	local -i _n_=0
	local -i _DIALOG_EXIT_BUTTON_=0
	_dialog_parse_options_ DialogOptions Maximized _n_ "$@"
	shift "${_n_}"
	local -a Items=("$@")

	[[ -n ${Title} ]] && DialogOptions+=(--title "{{|Title|}}${Title}")

	local -i FieldsPerItem=2
	local _opt_
	for _opt_ in "${DialogOptions[@]}"; do
		[[ ${_opt_} == "--item-help" ]] && FieldsPerItem=3 && break
	done
	local -i ItemCount=$((${#Items[@]} / FieldsPerItem))
	local -i WindowHeight=0 WindowWidth=0 MenuHeight=0
	_dialog_calc_list_size_ WindowHeight WindowWidth MenuHeight "${SubTitle}" "${Maximized}" "${ItemCount}"
	[[ ${Maximized} -eq 0 ]] && _dialog_calc_list_width_ WindowWidth "${Title}" "${SubTitle}" "${FieldsPerItem}" "${Items[@]}"

	local StyledSubTitle=""
	[[ -n ${SubTitle} ]] && StyledSubTitle="{{|Subtitle|}}${SubTitle}"

	local -i result=0
	_dialog_ "${DialogOptions[@]}" --menu "${StyledSubTitle}" "${WindowHeight}" "${WindowWidth}" "${MenuHeight}" "${Items[@]}" || result=$?
	echo -n "${S["BS"]}" >&2
	[[ _DIALOG_EXIT_BUTTON_ -gt 0 && result -eq DIALOG_CANCEL ]] && return ${DIALOG_EXIT}
	[[ _DIALOG_EXIT_BUTTON_ -eq 1 && result -eq DIALOG_EXTRA ]] && return ${DIALOG_CANCEL}
	return ${result}
}

whiptail_menu() {
	local Title="${1-}"
	shift || true
	local SubTitle="${1-}"
	shift || true
	local -a WhiptailOptions=()
	local -i Maximized=0

	local -i _n_=0
	local -i _DIALOG_EXIT_BUTTON_=0
	local _DIALOG_SHORT_TEXT_=''
	_whiptail_parse_options_ WhiptailOptions Maximized _n_ "$@"
	shift "${_n_}"
	local -a Items=("$@")

	[[ -n ${Title} ]] && WhiptailOptions+=(--title "${Title}")

	local -i FieldsPerItem=2
	local Option
	local -a FilteredOptions=()
	for Option in "${WhiptailOptions[@]}"; do
		if [[ ${Option} == "--item-help" ]]; then
			FieldsPerItem=3
		else
			FilteredOptions+=("${Option}")
		fi
	done
	WhiptailOptions=("${FilteredOptions[@]}")
	local -i ItemCount=$((${#Items[@]} / FieldsPerItem))
	if [[ FieldsPerItem -eq 3 ]]; then
		_strip_helptext_in_place_ Items 3
		FieldsPerItem=2
	fi
	if [[ -n ${_DIALOG_SHORT_TEXT_} ]]; then
		set_screen_size
		local -i TextRows
		_tui_text_rows_into_ TextRows "${SubTitle}" "$((COLUMNS - D["TextColsAdjust"]))"
		# 8: the borders, the empty lines, and one line above and below the window
		if [[ $((TextRows + ItemCount + D["WhiptailButtonRows"] + 8)) -gt LINES ]]; then
			SubTitle="${_DIALOG_SHORT_TEXT_}"
		fi
	fi
	local -i WindowHeight=0 WindowWidth=0 MenuHeight=0
	_whiptail_calc_list_size_ WindowHeight WindowWidth MenuHeight "${SubTitle}" "${Maximized}" "${ItemCount}"
	[[ ${Maximized} -eq 0 ]] && _whiptail_calc_list_width_ WindowWidth "${Title}" "${SubTitle}" "${FieldsPerItem}" "${Items[@]}"

	local -i result=0
	_whiptail_ "${WhiptailOptions[@]}" --menu "${SubTitle}" "${WindowHeight}" "${WindowWidth}" "${MenuHeight}" "${Items[@]}" || result=$?
	echo -n "${S["BS"]}" >&2
	[[ _DIALOG_EXIT_BUTTON_ -gt 0 && result -eq DIALOG_CANCEL ]] && return ${DIALOG_EXIT}
	return ${result}
}

dialog_checklist() {
	local Title="${1-}"
	shift || true
	local SubTitle="${1-}"
	shift || true
	local -a DialogOptions=()
	local -i Maximized=0

	local -i _n_=0
	local -i _DIALOG_EXIT_BUTTON_=0
	_dialog_parse_options_ DialogOptions Maximized _n_ "$@"
	shift "${_n_}"
	local -a Items=("$@")

	[[ -n ${Title} ]] && DialogOptions+=(--title "{{|Title|}}${Title}")

	local -i FieldsPerItem=3
	local _opt_
	for _opt_ in "${DialogOptions[@]}"; do
		[[ ${_opt_} == "--item-help" ]] && FieldsPerItem=4 && break
	done
	local -i ItemCount=$((${#Items[@]} / FieldsPerItem))
	local -i WindowHeight=0 WindowWidth=0 MenuHeight=0
	_dialog_calc_list_size_ WindowHeight WindowWidth MenuHeight "${SubTitle}" "${Maximized}" "${ItemCount}"
	[[ ${Maximized} -eq 0 ]] && _dialog_calc_list_width_ WindowWidth "${Title}" "${SubTitle}" "${FieldsPerItem}" "${Items[@]}"

	local StyledSubTitle=""
	[[ -n ${SubTitle} ]] && StyledSubTitle="{{|Subtitle|}}${SubTitle}"

	local -i result=0
	_dialog_ "${DialogOptions[@]}" --checklist "${StyledSubTitle}" "${WindowHeight}" "${WindowWidth}" "${MenuHeight}" "${Items[@]}" || result=$?
	echo -n "${S["BS"]}" >&2
	[[ _DIALOG_EXIT_BUTTON_ -gt 0 && result -eq DIALOG_CANCEL ]] && return ${DIALOG_EXIT}
	[[ _DIALOG_EXIT_BUTTON_ -eq 1 && result -eq DIALOG_EXTRA ]] && return ${DIALOG_CANCEL}
	return ${result}
}
whiptail_checklist() {
	local Title="${1-}"
	shift || true
	local SubTitle="${1-}"
	shift || true
	local -a WhiptailOptions=()
	local -i Maximized=0

	local -i _n_=0
	local -i _DIALOG_EXIT_BUTTON_=0
	_whiptail_parse_options_ WhiptailOptions Maximized _n_ "$@"
	shift "${_n_}"
	local -a Items=("$@")

	[[ -n ${Title} ]] && WhiptailOptions+=(--title "${Title}")

	local -i FieldsPerItem=3
	local Option
	local -a FilteredOptions=()
	for Option in "${WhiptailOptions[@]}"; do
		if [[ ${Option} == "--item-help" ]]; then
			FieldsPerItem=4
		else
			FilteredOptions+=("${Option}")
		fi
	done
	WhiptailOptions=("${FilteredOptions[@]}")
	local -i ItemCount=$((${#Items[@]} / FieldsPerItem))
	if [[ FieldsPerItem -eq 4 ]]; then
		_strip_helptext_in_place_ Items 4
		FieldsPerItem=3
	fi
	_whiptail_cut_items_ Items
	local -i WindowHeight=0 WindowWidth=0 MenuHeight=0
	_whiptail_calc_list_size_ WindowHeight WindowWidth MenuHeight "${SubTitle}" "${Maximized}" "${ItemCount}"
	[[ ${Maximized} -eq 0 ]] && _whiptail_calc_list_width_ WindowWidth "${Title}" "${SubTitle}" "${FieldsPerItem}" "${Items[@]}"

	local -i result=0
	_whiptail_ "${WhiptailOptions[@]}" --checklist "${SubTitle}" "${WindowHeight}" "${WindowWidth}" "${MenuHeight}" "${Items[@]}" || result=$?
	echo -n "${S["BS"]}" >&2
	[[ _DIALOG_EXIT_BUTTON_ -gt 0 && result -eq DIALOG_CANCEL ]] && return ${DIALOG_EXIT}
	return ${result}
}

dialog_radiolist() {
	local Title="${1-}"
	shift || true
	local SubTitle="${1-}"
	shift || true
	local -a DialogOptions=()
	local -i Maximized=0

	local -i _n_=0
	local -i _DIALOG_EXIT_BUTTON_=0
	_dialog_parse_options_ DialogOptions Maximized _n_ "$@"
	shift "${_n_}"
	local -a Items=("$@")

	[[ -n ${Title} ]] && DialogOptions+=(--title "{{|Title|}}${Title}")

	local -i FieldsPerItem=3
	local _opt_
	for _opt_ in "${DialogOptions[@]}"; do
		[[ ${_opt_} == "--item-help" ]] && FieldsPerItem=4 && break
	done
	local -i ItemCount=$((${#Items[@]} / FieldsPerItem))
	local -i WindowHeight=0 WindowWidth=0 MenuHeight=0
	_dialog_calc_list_size_ WindowHeight WindowWidth MenuHeight "${SubTitle}" "${Maximized}" "${ItemCount}"
	[[ ${Maximized} -eq 0 ]] && _dialog_calc_list_width_ WindowWidth "${Title}" "${SubTitle}" "${FieldsPerItem}" "${Items[@]}"

	local StyledSubTitle=""
	[[ -n ${SubTitle} ]] && StyledSubTitle="{{|Subtitle|}}${SubTitle}"

	local -i result=0
	_dialog_ "${DialogOptions[@]}" --radiolist "${StyledSubTitle}" "${WindowHeight}" "${WindowWidth}" "${MenuHeight}" "${Items[@]}" || result=$?
	echo -n "${S["BS"]}" >&2
	[[ _DIALOG_EXIT_BUTTON_ -gt 0 && result -eq DIALOG_CANCEL ]] && return ${DIALOG_EXIT}
	[[ _DIALOG_EXIT_BUTTON_ -eq 1 && result -eq DIALOG_EXTRA ]] && return ${DIALOG_CANCEL}
	return ${result}
}
whiptail_radiolist() {
	local Title="${1-}"
	shift || true
	local SubTitle="${1-}"
	shift || true
	local -a WhiptailOptions=()
	local -i Maximized=0

	local -i _n_=0
	local -i _DIALOG_EXIT_BUTTON_=0
	_whiptail_parse_options_ WhiptailOptions Maximized _n_ "$@"
	shift "${_n_}"
	local -a Items=("$@")

	[[ -n ${Title} ]] && WhiptailOptions+=(--title "${Title}")

	local -i FieldsPerItem=3
	local Option
	local -a FilteredOptions=()
	for Option in "${WhiptailOptions[@]}"; do
		if [[ ${Option} == "--item-help" ]]; then
			FieldsPerItem=4
		else
			FilteredOptions+=("${Option}")
		fi
	done
	WhiptailOptions=("${FilteredOptions[@]}")
	local -i ItemCount=$((${#Items[@]} / FieldsPerItem))
	if [[ FieldsPerItem -eq 4 ]]; then
		_strip_helptext_in_place_ Items 4
		FieldsPerItem=3
	fi
	_whiptail_cut_items_ Items
	local -i WindowHeight=0 WindowWidth=0 MenuHeight=0
	_whiptail_calc_list_size_ WindowHeight WindowWidth MenuHeight "${SubTitle}" "${Maximized}" "${ItemCount}"
	[[ ${Maximized} -eq 0 ]] && _whiptail_calc_list_width_ WindowWidth "${Title}" "${SubTitle}" "${FieldsPerItem}" "${Items[@]}"

	local -i result=0
	_whiptail_ "${WhiptailOptions[@]}" --radiolist "${SubTitle}" "${WindowHeight}" "${WindowWidth}" "${MenuHeight}" "${Items[@]}" || result=$?
	echo -n "${S["BS"]}" >&2
	[[ _DIALOG_EXIT_BUTTON_ -gt 0 && result -eq DIALOG_CANCEL ]] && return ${DIALOG_EXIT}
	return ${result}
}

# Shows every item in a box, where it can be edited. If a window has no room for four boxes
# (or all, if there are fewer), the text of --short-text: takes the place of SubTitle. If that
# isn't enough, every item gets one line, and Edit opens it in an input box.
dialog_inputmenu() {
	local Title="${1-}"
	shift || true
	local SubTitle="${1-}"
	shift || true
	local -a DialogOptions=()
	local -i Maximized=0

	local -i _n_=0
	local _DIALOG_SHORT_TEXT_=''
	_dialog_parse_options_ DialogOptions Maximized _n_ "$@"
	local -a MenuOptions=("${@:1:_n_}")
	shift "${_n_}"
	local -a Items=("$@")

	[[ -n ${Title} ]] && DialogOptions+=(--title "{{|Title|}}${Title}")

	local -i FieldsPerItem=2
	local _opt_
	for _opt_ in "${DialogOptions[@]}"; do
		[[ ${_opt_} == "--item-help" ]] && FieldsPerItem=3 && break
	done
	local -i ItemCount=$((${#Items[@]} / FieldsPerItem))
	if [[ ${Maximized} -eq 1 ]]; then
		local -i BoxRows=$((3 * (ItemCount < 4 ? ItemCount : 4)))
		local -i ListRows
		_dialog_list_rows_into_ ListRows "${SubTitle}"
		if [[ ListRows -lt BoxRows && -n ${_DIALOG_SHORT_TEXT_} ]]; then
			SubTitle="${_DIALOG_SHORT_TEXT_}"
			_dialog_list_rows_into_ ListRows "${SubTitle}"
		fi
		if [[ ListRows -lt BoxRows ]]; then
			local -i result=0
			_dialog_inputmenu_lines_ "${Title}" "${SubTitle}" || result=$?
			return ${result}
		fi
	fi
	local -i WindowHeight=0 WindowWidth=0 MenuHeight=0
	_dialog_calc_list_size_ WindowHeight WindowWidth MenuHeight "${SubTitle}" "${Maximized}" "${ItemCount}"
	[[ ${Maximized} -eq 0 ]] && _dialog_calc_list_width_ WindowWidth "${Title}" "${SubTitle}" "${FieldsPerItem}" "${Items[@]}"

	local StyledSubTitle=""
	[[ -n ${SubTitle} ]] && StyledSubTitle="{{|Subtitle|}}${SubTitle}"

	local -i result=0
	_dialog_ "${DialogOptions[@]}" --inputmenu "${StyledSubTitle}" "${WindowHeight}" "${WindowWidth}" "${MenuHeight}" "${Items[@]}" || result=$?
	echo -n "${S["BS"]}" >&2
	return ${result}
}

# _dialog_inputmenu_lines_ Title SubTitle
# Uses the MenuOptions, Items and FieldsPerItem of dialog_inputmenu, and has the same output.
_dialog_inputmenu_lines_() {
	local Title="${1}"
	local SubTitle="${2}"
	local Tag="" Value=""
	local -i i result
	while true; do
		result=0
		tui_menu_into Tag "${Title}" "${SubTitle}" "${MenuOptions[@]}" ${Tag:+"--default-item:${Tag}"} "${Items[@]}" || result=$?
		if [[ result -ne DIALOG_EXTRA ]]; then
			printf '%s\n' "${Tag}"
			return ${result}
		fi
		for ((i = 0; i < ${#Items[@]}; i += FieldsPerItem)); do
			if [[ ${Items[i]} == "${Tag}" ]]; then
				Value="${Items[i + 1]}"
				break
			fi
		done
		if tui_inputbox_into Value "${Title}" "${SubTitle}\n\n${Tag#"${Tag%%[! ]*}"}:" --maximized "${Value}"; then
			printf 'RENAMED %s %s\n' "${Tag}" "${Value}"
			return ${DIALOG_EXTRA}
		fi
	done
}

invalid_tui_button() {
	local -i DialogButtonNumber=${1}
	local -l NoticeType=${2:-fatal}
	local DialogButton="${DIALOG_BUTTONS[DialogButtonNumber]-#${DialogButtonNumber}}"
	${NoticeType} "Unexpected dialog button '{{|ButtonName|}}${DialogButton}{{[-]}}' pressed."
}

tui_inputbox_into() {
	local -n _tibi_out_="${1}"
	assert_nameref_is_string "${1}"
	shift
	local -i result=0
	local temp_file="${TEMP_FOLDER}/${APPLICATION_NAME,,}.${FUNCNAME[0]}.$$.tmp"
	if use_dialog; then
		dialog_inputbox "$@" > "${temp_file}" || result=$?
	else
		whiptail_inputbox "$@" > "${temp_file}" || result=$?
	fi
	read -r _tibi_out_ < "${temp_file}" || true
	rm -f "${temp_file}"
	return ${result}
}

tui_menu_into() {
	local -n _tbmi_out_="${1}"
	assert_nameref_is_string "${1}"
	shift
	local -i result=0
	local temp_file="${TEMP_FOLDER}/${APPLICATION_NAME,,}.${FUNCNAME[0]}.$$.tmp"
	if use_dialog; then
		dialog_menu "$@" > "${temp_file}" || result=$?
	else
		whiptail_menu "$@" > "${temp_file}" || result=$?
	fi
	read -r _tbmi_out_ < "${temp_file}" || true
	rm -f "${temp_file}"
	return ${result}
}

tui_checklist_into_array() {
	local -n _tcia_out_="${1}"
	assert_nameref_is_array "${1}"
	shift
	local -i result=0
	local temp_file="${TEMP_FOLDER}/${APPLICATION_NAME,,}.${FUNCNAME[0]}.$$.tmp"
	if use_dialog; then
		dialog_checklist "$@" > "${temp_file}" || result=$?
	else
		whiptail_checklist "$@" > "${temp_file}" || result=$?
	fi
	readarray -t _tcia_out_ < "${temp_file}"
	rm -f "${temp_file}"
	return ${result}
}

tui_radiolist_into() {
	local -n _tbri_out_="${1}"
	assert_nameref_is_string "${1}"
	shift
	local -i result=0
	local temp_file="${TEMP_FOLDER}/${APPLICATION_NAME,,}.${FUNCNAME[0]}.$$.tmp"
	if use_dialog; then
		dialog_radiolist "$@" > "${temp_file}" || result=$?
	else
		whiptail_radiolist "$@" > "${temp_file}" || result=$?
	fi
	read -r _tbri_out_ < "${temp_file}" || true
	rm -f "${temp_file}"
	return ${result}
}

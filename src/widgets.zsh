typeset -g GIT_NOTICE_REWRITE_STATUS=''

_git_notice_suggestion_for_buffer() {
  emulate -L zsh
  setopt local_options extended_glob

  local buffer="$1"
  local -i cursor="$2"
  local candidate type
  typeset -g REPLY=''

  _git_notice_parse_buffer "$buffer" "$cursor" || return 1
  (( GIT_NOTICE_PARSE_CURSOR_IN_MESSAGE )) || return 1
  (( cursor == ${#buffer} )) || return 1
  (( ! GIT_NOTICE_PARSE_CLOSED )) || return 1

  if [[ -n "$GIT_NOTICE_PARSE_MESSAGE" ]]; then
    _git_notice_candidates "$GIT_NOTICE_PARSE_MESSAGE" || return 1
    (( ${#reply} == 1 )) || return 1
    candidate="${reply[1]}"
  else
    _git_notice_infer_type ''
    [[ "$GIT_NOTICE_INFER_STATUS" == unique ]] || return 1
    type="$REPLY"
    candidate="${type}: ${GIT_NOTICE_EMOJI[$type]} "
  fi

  [[ "$candidate" == "$GIT_NOTICE_PARSE_MESSAGE"* ]] || return 1
  REPLY="${buffer}${candidate#"$GIT_NOTICE_PARSE_MESSAGE"}"
}

_git_notice_rewrite_command() {
  emulate -L zsh

  local buffer="$1"
  local -i cursor="$2"
  local type formatted original="$buffer"
  typeset -g REPLY="$buffer"
  typeset -g GIT_NOTICE_REWRITE_STATUS=delegate

  _git_notice_parse_buffer "$buffer" "$cursor" || return 0

  if (( GIT_NOTICE_PARSE_CLOSED )) && _git_notice_is_complete_message "$GIT_NOTICE_PARSE_MESSAGE"; then
    GIT_NOTICE_REWRITE_STATUS=complete
    REPLY="$original"
    return 0
  fi

  if _git_notice_expected_prefix_type "$GIT_NOTICE_PARSE_MESSAGE"; then
    if [[ -z "${GIT_NOTICE_MESSAGE_SUBJECT//[[:space:]]/}" ]]; then
      GIT_NOTICE_REWRITE_STATUS=incomplete
    fi
    REPLY="$original"
    return 0
  fi

  if _git_notice_has_conventional_prefix "$GIT_NOTICE_PARSE_MESSAGE"; then
    REPLY="$original"
    return 0
  fi

  _git_notice_infer_type "$GIT_NOTICE_PARSE_MESSAGE"
  case "$GIT_NOTICE_INFER_STATUS" in
    (unique)
      type="$REPLY"
      _git_notice_format_message "$type" "$GIT_NOTICE_PARSE_MESSAGE" || {
        REPLY="$original"
        return 0
      }
      formatted="$REPLY"
      REPLY="${GIT_NOTICE_PARSE_BEFORE}${formatted}${GIT_NOTICE_PARSE_AFTER}"
      GIT_NOTICE_REWRITE_STATUS=rewritten
      ;;
    (ambiguous|unknown)
      GIT_NOTICE_REWRITE_STATUS=ambiguous
      ;;
    (empty|unavailable)
      GIT_NOTICE_REWRITE_STATUS=delegate
      ;;
  esac

  [[ "$GIT_NOTICE_REWRITE_STATUS" == rewritten ]] || REPLY="$original"
}

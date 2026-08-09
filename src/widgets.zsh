if (( ! ${+GIT_NOTICE_ENABLED} )); then
  typeset -gi GIT_NOTICE_ENABLED=1
fi
if (( ! ${+GIT_NOTICE_WIDGETS_INITIALIZED} )); then
  typeset -gi GIT_NOTICE_WIDGETS_INITIALIZED=0
fi
typeset -ga GIT_NOTICE_COMPLETION_CANDIDATES
GIT_NOTICE_COMPLETION_CANDIDATES=()
typeset -gi GIT_NOTICE_COMPLETION_STRIP_SMART_QUOTE=0
typeset -gi GIT_NOTICE_COMPLETION_MOVE_INSIDE_QUOTE=0
typeset -gi GIT_NOTICE_COMPLETION_ADD_CLOSING_QUOTE=0
typeset -g GIT_NOTICE_COMPLETION_LEADING_TEXT=''

_git_notice_completion_prefix() {
  emulate -L zsh
  setopt local_options extended_glob

  local message="$1"
  typeset -g REPLY=''
  GIT_NOTICE_COMPLETION_STRIP_SMART_QUOTE=0
  GIT_NOTICE_COMPLETION_LEADING_TEXT=''

  if [[ "$message" == “* ]]; then
    GIT_NOTICE_COMPLETION_STRIP_SMART_QUOTE=1
    message="${message#“}"
  fi

  if [[ -z "$message" || "$message" == [a-z]## ]]; then
    REPLY="$message"
    return 0
  fi

  if [[ "$message" == [0-9]##[[:space:]]##[a-z]# ]]; then
    REPLY="${message##*[[:space:]]}"
    GIT_NOTICE_COMPLETION_LEADING_TEXT="${message%$REPLY}"
    return 0
  fi

  return 1
}

_git_notice_tab_applicable() {
  emulate -L zsh

  GIT_NOTICE_COMPLETION_CANDIDATES=()
  GIT_NOTICE_COMPLETION_STRIP_SMART_QUOTE=0
  GIT_NOTICE_COMPLETION_MOVE_INSIDE_QUOTE=0
  GIT_NOTICE_COMPLETION_ADD_CLOSING_QUOTE=0
  GIT_NOTICE_COMPLETION_LEADING_TEXT=''
  _git_notice_parse_buffer "$BUFFER" "$CURSOR" || return 1

  if (( GIT_NOTICE_PARSE_CLOSED )); then
    [[ "$GIT_NOTICE_PARSE_AFTER" == '"' ]] || return 1
    if (( CURSOR == ${#BUFFER} )); then
      GIT_NOTICE_COMPLETION_MOVE_INSIDE_QUOTE=1
    else
      (( GIT_NOTICE_PARSE_CURSOR_IN_MESSAGE )) || return 1
      (( CURSOR == ${#GIT_NOTICE_PARSE_BEFORE} + ${#GIT_NOTICE_PARSE_MESSAGE} )) || return 1
    fi
  else
    (( GIT_NOTICE_PARSE_CURSOR_IN_MESSAGE )) || return 1
    (( CURSOR == ${#BUFFER} )) || return 1
    GIT_NOTICE_COMPLETION_ADD_CLOSING_QUOTE=1
  fi

  _git_notice_completion_prefix "$GIT_NOTICE_PARSE_MESSAGE" || return 1
  local prefix="$REPLY"
  _git_notice_candidates "$prefix" || return 1
  GIT_NOTICE_COMPLETION_CANDIDATES=("${reply[@]}")
}

_git_notice_completion() {
  emulate -L zsh

  (( ${#GIT_NOTICE_COMPLETION_CANDIDATES} > 0 )) || return 1

  local -a values descriptions
  local value type
  values=()
  descriptions=()
  for value in "${GIT_NOTICE_COMPLETION_CANDIDATES[@]}"; do
    type="${value%%:*}"
    values+=("${GIT_NOTICE_COMPLETION_LEADING_TEXT}${value% }")
    descriptions+=("${type}  ${GIT_NOTICE_EMOJI[$type]}")
  done

  compadd -Q -S ' ' -d descriptions -- "${values[@]}"
}

_git_notice_tab_widget() {
  if (( GIT_NOTICE_ENABLED )) && _git_notice_tab_applicable; then
    if (( GIT_NOTICE_COMPLETION_STRIP_SMART_QUOTE )); then
      BUFFER="${GIT_NOTICE_PARSE_BEFORE}${GIT_NOTICE_PARSE_MESSAGE#“}${GIT_NOTICE_PARSE_AFTER}"
      (( CURSOR -= 1 ))
    fi
    if (( GIT_NOTICE_COMPLETION_ADD_CLOSING_QUOTE )); then
      BUFFER+='"'
    fi
    if (( GIT_NOTICE_COMPLETION_MOVE_INSIDE_QUOTE )); then
      (( CURSOR -= 1 ))
    fi
    zle git-notice-complete
    if (( CURSOR == ${#BUFFER} )) && [[ "$BUFFER" == *'"' ]]; then
      (( CURSOR -= 1 ))
    fi
  else
    zle git-notice-orig-tab
  fi
}

_git_notice_init_widgets() {
  (( GIT_NOTICE_WIDGETS_INITIALIZED )) && return 0

  zmodload zsh/complete || return 1

  local tab_binding tab_widget
  tab_binding="$(bindkey '^I')"
  tab_widget="${tab_binding##* }"
  [[ -n "$tab_widget" && "$tab_widget" != undefined-key ]] || tab_widget=expand-or-complete
  zle -A "$tab_widget" git-notice-orig-tab
  zle -C git-notice-complete complete-word _git_notice_completion
  zle -N git-notice-tab _git_notice_tab_widget
  bindkey '^I' git-notice-tab

  GIT_NOTICE_WIDGETS_INITIALIZED=1
}

git-notice-disable() {
  GIT_NOTICE_ENABLED=0
}

git-notice-enable() {
  GIT_NOTICE_ENABLED=1
}

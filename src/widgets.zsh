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

typeset -gi GIT_NOTICE_ENABLED=1
if (( ! ${+GIT_NOTICE_WIDGETS_INITIALIZED} )); then
  typeset -gi GIT_NOTICE_WIDGETS_INITIALIZED=0
fi
typeset -g GIT_NOTICE_RENDERER=standalone
typeset -g GIT_NOTICE_ACTIVE_SUGGESTION=''
typeset -g GIT_NOTICE_LAST_BUFFER=''
typeset -gi GIT_NOTICE_LAST_CURSOR=-1
typeset -g GIT_NOTICE_LAST_FULL_SUGGESTION=''
typeset -g GIT_NOTICE_HIGHLIGHT_STYLE="${GIT_NOTICE_HIGHLIGHT_STYLE:-fg=8}"
typeset -ga GIT_NOTICE_COMPLETION_CANDIDATES
GIT_NOTICE_COMPLETION_CANDIDATES=()

_git_notice_reset_suggestion_cache() {
  GIT_NOTICE_LAST_BUFFER=''
  GIT_NOTICE_LAST_CURSOR=-1
  GIT_NOTICE_LAST_FULL_SUGGESTION=''
}

_git_notice_clear_display() {
  POSTDISPLAY=''
  GIT_NOTICE_ACTIVE_SUGGESTION=''
  region_highlight=("${(@)region_highlight:#*memo=git-notice}")
}

_git_notice_line_pre_redraw() {
  emulate -L zsh

  if (( ! GIT_NOTICE_ENABLED )) || [[ "$GIT_NOTICE_RENDERER" != standalone ]]; then
    [[ -n "$GIT_NOTICE_ACTIVE_SUGGESTION" ]] && _git_notice_clear_display
    return 0
  fi

  local full
  if [[ "$BUFFER" == "$GIT_NOTICE_LAST_BUFFER" && "$CURSOR" == "$GIT_NOTICE_LAST_CURSOR" ]]; then
    full="$GIT_NOTICE_LAST_FULL_SUGGESTION"
  else
    _git_notice_suggestion_for_buffer "$BUFFER" "$CURSOR"
    full="$REPLY"
    GIT_NOTICE_LAST_BUFFER="$BUFFER"
    GIT_NOTICE_LAST_CURSOR="$CURSOR"
    GIT_NOTICE_LAST_FULL_SUGGESTION="$full"
  fi

  if [[ -n "$full" && "$full" == "$BUFFER"* ]]; then
    POSTDISPLAY="${full#"$BUFFER"}"
    GIT_NOTICE_ACTIVE_SUGGESTION="$POSTDISPLAY"
    region_highlight=("${(@)region_highlight:#*memo=git-notice}")
    region_highlight+=("${#BUFFER} $(( ${#BUFFER} + ${#POSTDISPLAY} )) ${GIT_NOTICE_HIGHLIGHT_STYLE} memo=git-notice")
  else
    _git_notice_clear_display
  fi
}

_git_notice_accept_active_suggestion() {
  emulate -L zsh

  if (( GIT_NOTICE_ENABLED )) \
    && [[ "$GIT_NOTICE_RENDERER" == standalone ]] \
    && [[ -n "$GIT_NOTICE_ACTIVE_SUGGESTION" ]] \
    && [[ "$POSTDISPLAY" == "$GIT_NOTICE_ACTIVE_SUGGESTION" ]] \
    && (( CURSOR == ${#BUFFER} )); then
    BUFFER+="$GIT_NOTICE_ACTIVE_SUGGESTION"
    CURSOR="${#BUFFER}"
    _git_notice_clear_display
    return 0
  fi

  return 1
}

_git_notice_forward_char() {
  emulate -L zsh

  _git_notice_accept_active_suggestion && return 0

  zle git-notice-orig-forward-char
}

_git_notice_vi_forward_char() {
  emulate -L zsh

  _git_notice_accept_active_suggestion && return 0

  zle git-notice-orig-vi-forward-char
}

_git_notice_tab_applicable() {
  emulate -L zsh
  setopt local_options extended_glob

  GIT_NOTICE_COMPLETION_CANDIDATES=()
  _git_notice_parse_buffer "$BUFFER" "$CURSOR" || return 1
  (( GIT_NOTICE_PARSE_CURSOR_IN_MESSAGE )) || return 1
  (( CURSOR == ${#BUFFER} )) || return 1
  (( ! GIT_NOTICE_PARSE_CLOSED )) || return 1
  [[ -z "$GIT_NOTICE_PARSE_MESSAGE" || "$GIT_NOTICE_PARSE_MESSAGE" == [a-z]## ]] || return 1
  _git_notice_candidates "$GIT_NOTICE_PARSE_MESSAGE" || return 1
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
    values+=("${value% }")
    descriptions+=("${type}  ${GIT_NOTICE_EMOJI[$type]}")
  done

  compadd -Q -S ' ' -d descriptions -- "${values[@]}"
}

_git_notice_tab_widget() {
  if (( GIT_NOTICE_ENABLED )) && _git_notice_tab_applicable; then
    zle git-notice-complete
  else
    zle git-notice-orig-tab
  fi
}

_git_notice_accept_line() {
  emulate -L zsh

  if (( ! GIT_NOTICE_ENABLED )); then
    zle git-notice-orig-accept-line
    return
  fi

  _git_notice_rewrite_command "$BUFFER" "$CURSOR"
  case "$GIT_NOTICE_REWRITE_STATUS" in
    (rewritten)
      BUFFER="$REPLY"
      CURSOR="${#BUFFER}"
      _git_notice_reset_suggestion_cache
      _git_notice_clear_display
      zle redisplay
      ;;
    (complete)
      _git_notice_clear_display
      zle git-notice-orig-accept-line
      ;;
    (incomplete)
      zle -M 'git-notice: 请输入非空提交描述'
      ;;
    (ambiguous)
      zle -M 'git-notice: 无法唯一推导，请先用 Tab 选择类型'
      ;;
    (delegate)
      _git_notice_clear_display
      zle git-notice-orig-accept-line
      ;;
  esac
}

_git_notice_line_init() {
  _git_notice_reset_suggestion_cache
  GIT_NOTICE_ACTIVE_SUGGESTION=''
}

_git_notice_init_widgets() {
  (( GIT_NOTICE_WIDGETS_INITIALIZED )) && return 0

  zmodload zsh/complete || return 1
  autoload -Uz add-zle-hook-widget

  zle -A forward-char git-notice-orig-forward-char
  zle -A vi-forward-char git-notice-orig-vi-forward-char
  if (( ! ${+functions[_zsh_autosuggest_fetch_suggestion]} )); then
    zle -N forward-char _git_notice_forward_char
    zle -N vi-forward-char _git_notice_vi_forward_char
  fi

  zle -A accept-line git-notice-orig-accept-line
  zle -N accept-line _git_notice_accept_line

  local tab_binding tab_widget
  tab_binding="$(bindkey '^I')"
  tab_widget="${tab_binding##* }"
  [[ -n "$tab_widget" && "$tab_widget" != undefined-key ]] || tab_widget=expand-or-complete
  zle -A "$tab_widget" git-notice-orig-tab
  zle -C git-notice-complete complete-word _git_notice_completion
  zle -N git-notice-tab _git_notice_tab_widget
  bindkey '^I' git-notice-tab

  add-zle-hook-widget line-pre-redraw _git_notice_line_pre_redraw
  add-zle-hook-widget line-init _git_notice_line_init

  GIT_NOTICE_WIDGETS_INITIALIZED=1
}

git-notice-disable() {
  emulate -L zsh

  GIT_NOTICE_ENABLED=0
  _git_notice_reset_suggestion_cache
  _git_notice_clear_display

  if (( ${+functions[_zsh_autosuggest_fetch_suggestion]} )) \
    && (( ${+widgets[autosuggest-fetch]} )); then
    zle autosuggest-fetch 2>/dev/null || true
  fi
  if [[ -o interactive ]]; then
    zle redisplay 2>/dev/null || true
  fi
}

git-notice-enable() {
  GIT_NOTICE_ENABLED=1
  _git_notice_reset_suggestion_cache
}

_zsh_autosuggest_strategy_git_notice() {
  emulate -L zsh

  local buffer="$1"
  typeset -g suggestion=''
  (( GIT_NOTICE_ENABLED )) || return 0

  _git_notice_suggestion_for_buffer "$buffer" "${#buffer}"
  suggestion="$REPLY"
}

_git_notice_configure_renderer() {
  emulate -L zsh

  if (( ${+functions[_zsh_autosuggest_fetch_suggestion]} )); then
    GIT_NOTICE_RENDERER=zsh-autosuggestions
    local -a existing_strategies
    if (( ${+ZSH_AUTOSUGGEST_STRATEGY} )); then
      if [[ "${(t)ZSH_AUTOSUGGEST_STRATEGY}" == *array* ]]; then
        existing_strategies=("${ZSH_AUTOSUGGEST_STRATEGY[@]}")
      else
        existing_strategies=("$ZSH_AUTOSUGGEST_STRATEGY")
      fi
    else
      existing_strategies=(history)
    fi
    typeset -ga ZSH_AUTOSUGGEST_STRATEGY
    ZSH_AUTOSUGGEST_STRATEGY=(
      git_notice
      "${(@)existing_strategies:#git_notice}"
    )
    if [[ -n "$GIT_NOTICE_ACTIVE_SUGGESTION" ]]; then
      _git_notice_clear_display
    fi
  else
    GIT_NOTICE_RENDERER=standalone
  fi

  if [[ -o interactive ]] && (( GIT_NOTICE_WIDGETS_INITIALIZED )); then
    if [[ "$GIT_NOTICE_RENDERER" == standalone ]]; then
      zle -N forward-char _git_notice_forward_char
      zle -N vi-forward-char _git_notice_vi_forward_char
    fi
    zle -N accept-line _git_notice_accept_line
    bindkey '^I' git-notice-tab
  fi
}

_git_notice_precmd() {
  _git_notice_configure_renderer
}

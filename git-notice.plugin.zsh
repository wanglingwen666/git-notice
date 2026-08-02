if (( ${+GIT_NOTICE_PLUGIN_LOADED} )); then
  return 0
fi

typeset -g GIT_NOTICE_ROOT="${${(%):-%N}:A:h}"
source "${GIT_NOTICE_ROOT}/src/core.zsh" || return $?
source "${GIT_NOTICE_ROOT}/src/infer.zsh" || return $?
source "${GIT_NOTICE_ROOT}/src/widgets.zsh" || return $?

_git_notice_init() {
  [[ -o interactive ]] || return 0

  autoload -Uz add-zsh-hook
  _git_notice_init_widgets || return 1
  _git_notice_configure_renderer
  add-zsh-hook precmd _git_notice_precmd
}

_git_notice_init || return $?
typeset -gi GIT_NOTICE_PLUGIN_LOADED=1

if (( ! ${+GIT_NOTICE_ROOT} )); then
  typeset -gr GIT_NOTICE_ROOT="${${(%):-%N}:A:h}"
fi
source "${GIT_NOTICE_ROOT}/src/core.zsh"
source "${GIT_NOTICE_ROOT}/src/infer.zsh"
source "${GIT_NOTICE_ROOT}/src/widgets.zsh"

_git_notice_init() {
  [[ -o interactive ]] || return 0
  _git_notice_init_widgets
}

_git_notice_init

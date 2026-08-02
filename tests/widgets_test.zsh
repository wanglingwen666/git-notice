source "$TEST_ROOT/src/core.zsh"
source "$TEST_ROOT/src/infer.zsh"
source "$TEST_ROOT/src/widgets.zsh"

typeset -ga WIDGET_TEMP_DIRS
WIDGET_TEMP_DIRS=()

_widget_new_repo() {
  local directory
  directory="$(mktemp -d "${TMPDIR:-/tmp}/git-notice-widget.XXXXXX")" || return 1
  WIDGET_TEMP_DIRS+=("$directory")
  command git -C "$directory" init -q
  command git -C "$directory" config user.name git-notice-test
  command git -C "$directory" config user.email git-notice@example.invalid
  command mkdir -p "$directory/src"
  print -r -- 'export const login = true' > "$directory/src/login.ts"
  command git -C "$directory" add src/login.ts
  command git -C "$directory" checkout -qb fix/login
  REPLY="$directory"
}

_widget_new_repo
widget_repo="$REPLY"
widget_original_directory="$PWD"
cd "$widget_repo"
_git_notice_reset_cache

buffer='git commit -m "'
_git_notice_suggestion_for_buffer "$buffer" "${#buffer}"
assert_equal \
  'git commit -m "fix: :bug: ' \
  "$REPLY" \
  '空消息根据仓库推导完整灰字建议'

buffer='git commit -m "f'
_git_notice_suggestion_for_buffer "$buffer" "${#buffer}"
assert_equal '' "$REPLY" 'f 因 feat 和 fix 歧义不显示灰字'

buffer='git commit -m "fi'
_git_notice_suggestion_for_buffer "$buffer" "${#buffer}"
assert_equal \
  'git commit -m "fix: :bug: ' \
  "$REPLY" \
  'fi 根据唯一前缀显示灰字'

buffer='git commit -m "修复登录状态"'
_git_notice_rewrite_command "$buffer" "${#buffer}"
assert_equal rewritten "$GIT_NOTICE_REWRITE_STATUS" '描述首次回车进入改写状态'
assert_equal \
  'git commit -m "fix: :bug: 修复登录状态"' \
  "$REPLY" \
  '描述改写为完整消息'

buffer='git commit -m "fix: :bug: 修复登录状态"'
_git_notice_rewrite_command "$buffer" "${#buffer}"
assert_equal complete "$GIT_NOTICE_REWRITE_STATUS" '完整消息允许原生回车'
assert_equal "$buffer" "$REPLY" '完整消息保持原命令'

buffer='git commit -m "fix: :bug: 修复登录状态'
_git_notice_rewrite_command "$buffer" "${#buffer}"
assert_equal delegate "$GIT_NOTICE_REWRITE_STATUS" '未闭合完整消息不允许原生提交'
assert_equal "$buffer" "$REPLY" '未闭合消息保持原命令'

buffer='git commit -m "fix: :bug: "'
_git_notice_rewrite_command "$buffer" "${#buffer}"
assert_equal incomplete "$GIT_NOTICE_REWRITE_STATUS" '空描述阻止提交'
assert_equal "$buffer" "$REPLY" '空描述保持原命令'

buffer='git commit -m "fix: :sparkles: 用户主动输入"'
_git_notice_rewrite_command "$buffer" "${#buffer}"
assert_equal delegate "$GIT_NOTICE_REWRITE_STATUS" '不纠正用户主动输入的不同 Gitmoji'
assert_equal "$buffer" "$REPLY" '委托时保持原命令'

buffer='git commit -m "feat(auth): 添加登录"'
_git_notice_rewrite_command "$buffer" "${#buffer}"
assert_equal delegate "$GIT_NOTICE_REWRITE_STATUS" '带 scope 的 feat 前缀不自动改写'
assert_equal "$buffer" "$REPLY" '带 scope 的 feat 保持原命令'

buffer='git commit -m "fix(core): 修复登录"'
_git_notice_rewrite_command "$buffer" "${#buffer}"
assert_equal delegate "$GIT_NOTICE_REWRITE_STATUS" '带 scope 的 fix 前缀不自动改写'
assert_equal "$buffer" "$REPLY" '带 scope 的 fix 保持原命令'

buffer='git commit -m "新增测试"'
_git_notice_rewrite_command "$buffer" "${#buffer}"
assert_equal ambiguous "$GIT_NOTICE_REWRITE_STATUS" '描述多类关键词阻止自动改写'

cd "${TMPDIR:-/tmp}"
_git_notice_reset_cache
buffer='git commit -m "修复登录状态"'
_git_notice_rewrite_command "$buffer" "${#buffer}"
assert_equal delegate "$GIT_NOTICE_REWRITE_STATUS" '非 Git 仓库委托原生回车'
cd "$widget_original_directory"

typeset -ga TEST_ZLE_CALLS
TEST_ZLE_CALLS=()

zle() {
  TEST_ZLE_CALLS+=("$*")
}

typeset -ga region_highlight
region_highlight=()
GIT_NOTICE_ENABLED=1
GIT_NOTICE_RENDERER=standalone
BUFFER='git commit -m "'
CURSOR="${#BUFFER}"
cd "$widget_repo"
_git_notice_reset_cache
_git_notice_line_pre_redraw
cd "$widget_original_directory"
assert_equal 'fix: :bug: ' "$POSTDISPLAY" 'line-pre-redraw 生成灰字'
assert_equal 'fix: :bug: ' "$GIT_NOTICE_ACTIVE_SUGGESTION" '记录当前可接受建议'

CURSOR=$(( ${#BUFFER} - 1 ))
cd "$widget_repo"
_git_notice_line_pre_redraw
cd "$widget_original_directory"
assert_equal '' "$POSTDISPLAY" '仅移动光标也会清理灰字'

CURSOR="${#BUFFER}"
cd "$widget_repo"
_git_notice_line_pre_redraw
cd "$widget_original_directory"
_git_notice_forward_char
assert_equal \
  'git commit -m "fix: :bug: ' \
  "$BUFFER" \
  '右方向键接受 git-notice 灰字'
assert_equal '' "$POSTDISPLAY" '接受后清空 POSTDISPLAY'

TEST_ZLE_CALLS=()
GIT_NOTICE_ACTIVE_SUGGESTION=''
BUFFER='echo hello'
CURSOR="${#BUFFER}"
_git_notice_forward_char
assert_equal \
  'git-notice-orig-forward-char' \
  "${TEST_ZLE_CALLS[-1]}" \
  '非建议场景委托原始 forward-char'

TEST_ZLE_CALLS=()
GIT_NOTICE_ACTIVE_SUGGESTION=''
_git_notice_vi_forward_char
assert_equal \
  'git-notice-orig-vi-forward-char' \
  "${TEST_ZLE_CALLS[-1]}" \
  'vi 非建议场景委托原始 vi-forward-char'

TEST_ZLE_CALLS=()
BUFFER='git commit -m "修复登录状态"'
CURSOR="${#BUFFER}"
cd "$widget_repo"
_git_notice_reset_cache
_git_notice_accept_line
cd "$widget_original_directory"
assert_equal \
  'git commit -m "fix: :bug: 修复登录状态"' \
  "$BUFFER" \
  '第一次回车只改写 BUFFER'
assert_equal redisplay "${TEST_ZLE_CALLS[-1]}" '第一次回车只触发 redisplay'

TEST_ZLE_CALLS=()
_git_notice_accept_line
assert_equal \
  'git-notice-orig-accept-line' \
  "${TEST_ZLE_CALLS[-1]}" \
  '完整消息第二次回车委托原始 accept-line'

TEST_ZLE_CALLS=()
BUFFER='echo hello'
CURSOR="${#BUFFER}"
_git_notice_tab_widget
assert_equal \
  'git-notice-orig-tab' \
  "${TEST_ZLE_CALLS[-1]}" \
  '非目标上下文 Tab 委托原 Widget'

TEST_ZLE_CALLS=()
BUFFER='git commit -m "unknown'
CURSOR="${#BUFFER}"
_git_notice_tab_widget
assert_equal \
  'git-notice-orig-tab' \
  "${TEST_ZLE_CALLS[-1]}" \
  '无候选类型前缀时 Tab 委托原 Widget'

TEST_ZLE_CALLS=()
BUFFER='git commit -m "新增测试"'
CURSOR="${#BUFFER}"
cd "$widget_repo"
_git_notice_reset_cache
_git_notice_accept_line
cd "$widget_original_directory"
assert_equal \
  '-M git-notice: 无法唯一推导，请先用 Tab 选择类型' \
  "${TEST_ZLE_CALLS[-1]}" \
  '歧义描述通过 ZLE 消息阻止执行'

unfunction zle

zmodload zsh/zpty
zmodload zsh/zselect

_widget_zpty_drain() {
  emulate -L zsh

  local chunk
  local -i attempt
  typeset -g WIDGET_ZPTY_OUTPUT=''
  for (( attempt = 1; attempt <= 20; attempt += 1 )); do
    zselect -t 1 -r "$WIDGET_ZPTY_FD" || return 0
    zpty -r -t git_notice_completion_zsh chunk || continue
    WIDGET_ZPTY_OUTPUT+="$chunk"
  done
}

_widget_zpty_drain_pending() {
  emulate -L zsh

  local chunk
  local -i attempt
  for (( attempt = 1; attempt <= 20; attempt += 1 )); do
    zselect -t 1 -r "$WIDGET_ZPTY_FD" || return 0
    zpty -r -t git_notice_completion_zsh chunk || continue
    WIDGET_ZPTY_SCENE_OUTPUT+="$chunk"
  done
}

_widget_zpty_type() {
  emulate -L zsh

  local input="$1" character
  local -i index
  for (( index = 1; index <= ${#input}; index += 1 )); do
    character="${input[index]}"
    zpty -wn git_notice_completion_zsh "$character" || return 1
  done
}

_widget_zpty_wait_for_file() {
  emulate -L zsh

  local file="$1"
  local -i attempt
  for (( attempt = 1; attempt <= 100; attempt += 1 )); do
    [[ -f "$file" ]] && return 0
    command sleep 0.05
  done
  return 1
}

_widget_zpty_read_observation() {
  emulate -L zsh

  [[ -f "$WIDGET_ZPTY_OBSERVATION" ]] || return 1

  local -a lines
  lines=("${(@f)$(<"$WIDGET_ZPTY_OBSERVATION")}")
  [[ "${lines[1]-}" == git-notice-zle-observation-v1 ]] || return 1
  typeset -g WIDGET_ZPTY_BUFFER="${lines[2]-}"
  typeset -g WIDGET_ZPTY_POSTDISPLAY="${lines[3]-}"
  typeset -g WIDGET_ZPTY_REWRITE_STATUS="${lines[4]-}"
  typeset -g WIDGET_ZPTY_KEYMAP="${lines[5]-}"
  typeset -g WIDGET_ZPTY_RIGHT_WIDGET="${lines[6]-}"
  typeset -ga WIDGET_ZPTY_CANDIDATES
  WIDGET_ZPTY_CANDIDATES=("${lines[@]:6}")
}

_widget_zpty_wait_for_observation() {
  emulate -L zsh

  local expected_buffer="$1"
  local required_first="${2-}"
  local required_second="${3-}"
  local candidates
  local -i attempt
  for (( attempt = 1; attempt <= 100; attempt += 1 )); do
    _widget_zpty_drain_pending
    if _widget_zpty_read_observation; then
      candidates="${(j:|:)WIDGET_ZPTY_CANDIDATES}"
      if [[ "$WIDGET_ZPTY_BUFFER" == "$expected_buffer" ]] \
        && [[ -z "$required_first" || "$candidates" == *"$required_first"* ]] \
        && [[ -z "$required_second" || "$candidates" == *"$required_second"* ]]; then
        return 0
      fi
    fi
    command sleep 0.05
  done
  return 1
}

_widget_zpty_wait_for_state() {
  emulate -L zsh

  local expected_buffer="$1"
  local expected_postdisplay="$2"
  local expected_status="$3"
  local expected_right_widget="$4"
  local -i required_stable="${5:-1}" stable=0 attempt
  for (( attempt = 1; attempt <= 200; attempt += 1 )); do
    _widget_zpty_drain_pending
    if _widget_zpty_read_observation \
      && [[ "$WIDGET_ZPTY_BUFFER" == "$expected_buffer" ]] \
      && [[ "$expected_postdisplay" == __any__ || "$WIDGET_ZPTY_POSTDISPLAY" == "$expected_postdisplay" ]] \
      && [[ "$expected_status" == __any__ || "$WIDGET_ZPTY_REWRITE_STATUS" == "$expected_status" ]] \
      && [[ "$expected_right_widget" == __any__ || "$WIDGET_ZPTY_RIGHT_WIDGET" == "$expected_right_widget" ]]; then
      (( stable += 1 ))
      (( stable >= required_stable )) && return 0
    else
      stable=0
    fi
    command sleep 0.05
  done
  return 1
}

_widget_zpty_wait_for_commit() {
  emulate -L zsh

  local expected_subject="$1" head subject
  local -i attempt
  typeset -g WIDGET_ZPTY_HEAD=''
  typeset -g WIDGET_ZPTY_SUBJECT=''
  for (( attempt = 1; attempt <= 200; attempt += 1 )); do
    _widget_zpty_drain_pending
    head="$(command git -C "$widget_repo" rev-parse --verify HEAD 2>/dev/null)" || head=''
    if [[ -n "$head" ]]; then
      subject="$(command git -C "$widget_repo" log -1 --pretty=%s 2>/dev/null)" || subject=''
      if [[ "$subject" == "$expected_subject" ]]; then
        WIDGET_ZPTY_HEAD="$head"
        WIDGET_ZPTY_SUBJECT="$subject"
        return 0
      fi
    fi
    command sleep 0.05
  done
  return 1
}

_widget_zpty_reset_line() {
  zpty -wn git_notice_completion_zsh $'\x03'
}

WIDGET_ZPTY_OBSERVATION="$widget_repo/.git-notice-zle-observation"
WIDGET_ZPTY_READY="$widget_repo/.git-notice-zle-ready"
WIDGET_ZPTY_SETUP="$widget_repo/.git-notice-zle-setup.zsh"
WIDGET_ZPTY_ZDOTDIR="$widget_repo/.git-notice-zdotdir"
WIDGET_ZPTY_HOOK_STATUS="$widget_repo/.git-notice-zle-hook-status"
WIDGET_ZPTY_RELOAD_STATUS="$widget_repo/.git-notice-zle-reload-status"
WIDGET_ZPTY_ORIGINAL_TAB="$widget_repo/.git-notice-zle-original-tab"
WIDGET_ZPTY_PROMPT="GIT_NOTICE_READY_${$}_${RANDOM}"
command mkdir -p "$WIDGET_ZPTY_ZDOTDIR"
{
  print -r -- '_git_notice_test_observe() {'
  print -r -- "  local observation=${(q)WIDGET_ZPTY_OBSERVATION}"
  print -r -- '  local temporary="${observation}.tmp"'
  print -r -- '  local right_binding="$(bindkey -M main "^[[C")"'
  print -r -- '  {'
  print -r -- '    print -r -- git-notice-zle-observation-v1'
  print -r -- '    print -r -- "$BUFFER"'
  print -r -- '    print -r -- "$POSTDISPLAY"'
  print -r -- '    print -r -- "$GIT_NOTICE_REWRITE_STATUS"'
  print -r -- '    print -r -- "$KEYMAP"'
  print -r -- '    print -r -- "${right_binding##* }"'
  print -r -- '    print -rl -- "${GIT_NOTICE_COMPLETION_CANDIDATES[@]}"'
  print -r -- '  } >| "$temporary"'
  print -r -- '  command mv -f -- "$temporary" "$observation"'
  print -r -- '}'
  print -r -- 'autoload -Uz add-zle-hook-widget'
  print -r -- 'add-zle-hook-widget line-pre-redraw _git_notice_test_observe'
  print -r -- 'typeset -a reload_pre_before reload_line_init_before'
  print -r -- 'zstyle -a zle-line-pre-redraw widgets reload_pre_before'
  print -r -- 'zstyle -a zle-line-init widgets reload_line_init_before'
  print -r -- 'reload_initialized_before="$GIT_NOTICE_WIDGETS_INITIALIZED"'
  print -r -- 'reload_tab_before="$(bindkey "^I")"'
  print -r -- 'reload_forward_before="${widgets[git-notice-orig-forward-char]-}"'
  print -r -- 'reload_vi_forward_before="${widgets[git-notice-orig-vi-forward-char]-}"'
  print -r -- 'reload_accept_before="${widgets[git-notice-orig-accept-line]-}"'
  print -r -- 'reload_orig_tab_before="${widgets[git-notice-orig-tab]-}"'
  print -r -- "source ${(q)TEST_ROOT}/git-notice.plugin.zsh"
  print -r -- 'reload_status=$?'
  print -r -- 'typeset -a reload_pre_after reload_line_init_after'
  print -r -- 'zstyle -a zle-line-pre-redraw widgets reload_pre_after'
  print -r -- 'zstyle -a zle-line-init widgets reload_line_init_after'
  print -r -- 'reload_initialized_after="$GIT_NOTICE_WIDGETS_INITIALIZED"'
  print -r -- 'reload_tab_after="$(bindkey "^I")"'
  print -r -- 'reload_forward_after="${widgets[git-notice-orig-forward-char]-}"'
  print -r -- 'reload_vi_forward_after="${widgets[git-notice-orig-vi-forward-char]-}"'
  print -r -- 'reload_accept_after="${widgets[git-notice-orig-accept-line]-}"'
  print -r -- 'reload_orig_tab_after="${widgets[git-notice-orig-tab]-}"'
  print -r -- '{'
  print -r -- '  print -r -- git-notice-zle-reload-v1'
  print -r -- '  print -r -- "$reload_status"'
  print -r -- '  print -r -- "$reload_initialized_before"'
  print -r -- '  print -r -- "$reload_initialized_after"'
  print -r -- '  print -r -- "$reload_tab_before"'
  print -r -- '  print -r -- "$reload_tab_after"'
  print -r -- '  print -r -- "$reload_forward_before"'
  print -r -- '  print -r -- "$reload_forward_after"'
  print -r -- '  print -r -- "$reload_vi_forward_before"'
  print -r -- '  print -r -- "$reload_vi_forward_after"'
  print -r -- '  print -r -- "$reload_accept_before"'
  print -r -- '  print -r -- "$reload_accept_after"'
  print -r -- '  print -r -- "$reload_orig_tab_before"'
  print -r -- '  print -r -- "$reload_orig_tab_after"'
  print -r -- '  print -r -- "${(j:|:)reload_pre_before}"'
  print -r -- '  print -r -- "${(j:|:)reload_pre_after}"'
  print -r -- '  print -r -- "${(j:|:)reload_line_init_before}"'
  print -r -- '  print -r -- "${(j:|:)reload_line_init_after}"'
  print -r -- "} >| ${(q)WIDGET_ZPTY_RELOAD_STATUS}"
  print -r -- "zstyle -L zle-line-pre-redraw widgets >| ${(q)WIDGET_ZPTY_HOOK_STATUS}"
  print -r -- "PS1=${(q)WIDGET_ZPTY_PROMPT}"
  print -r -- ": >| ${(q)WIDGET_ZPTY_READY}"
} > "$WIDGET_ZPTY_SETUP"

{
  print -r -- "cd -- ${(q)widget_repo}"
  print -r -- '_git_notice_test_original_tab() {'
  print -r -- "  : >| ${(q)WIDGET_ZPTY_ORIGINAL_TAB}"
  print -r -- '}'
  print -r -- 'zle -N git-notice-test-original-tab _git_notice_test_original_tab'
  print -r -- "bindkey '^I' git-notice-test-original-tab"
  print -r -- "source ${(q)TEST_ROOT}/git-notice.plugin.zsh"
  print -r -- "source ${(q)WIDGET_ZPTY_SETUP}"
} > "$WIDGET_ZPTY_ZDOTDIR/.zshrc"

zpty -e git_notice_completion_zsh \
  "ZDOTDIR=${(q)WIDGET_ZPTY_ZDOTDIR}" \
  /bin/zsh -d -i
WIDGET_ZPTY_FD="$REPLY"
_widget_zpty_wait_for_file "$WIDGET_ZPTY_READY"
zpty_status=$?
_widget_zpty_drain
if (( zpty_status != 0 )); then
  print -u2 -r -- "  zpty startup output: ${(qqq)WIDGET_ZPTY_OUTPUT}"
  if [[ -f "$WIDGET_ZPTY_HOOK_STATUS" ]]; then
    print -u2 -r -- "  zpty hook status: $(<"$WIDGET_ZPTY_HOOK_STATUS")"
  fi
fi
assert_status 0 "$zpty_status" 'zpty 初始化完成'

typeset -a WIDGET_ZPTY_RELOAD_LINES
WIDGET_ZPTY_RELOAD_LINES=("${(@f)$(command cat -- "$WIDGET_ZPTY_RELOAD_STATUS")}")
assert_equal \
  git-notice-zle-reload-v1 \
  "${WIDGET_ZPTY_RELOAD_LINES[1]-}" \
  '重复 source 生成完整状态快照'
assert_equal 0 "${WIDGET_ZPTY_RELOAD_LINES[2]-}" '重复 source 插件不报错'
assert_equal 1 "${WIDGET_ZPTY_RELOAD_LINES[3]-}" '首次加载已完成 Widget 初始化'
assert_equal \
  "${WIDGET_ZPTY_RELOAD_LINES[3]-}" \
  "${WIDGET_ZPTY_RELOAD_LINES[4]-}" \
  '重复 source 保留初始化标记'
assert_equal \
  "${WIDGET_ZPTY_RELOAD_LINES[5]-}" \
  "${WIDGET_ZPTY_RELOAD_LINES[6]-}" \
  '重复 source 保持 Tab 绑定'
assert_equal \
  "${WIDGET_ZPTY_RELOAD_LINES[7]-}" \
  "${WIDGET_ZPTY_RELOAD_LINES[8]-}" \
  '重复 source 保持原 forward-char Widget'
assert_equal \
  "${WIDGET_ZPTY_RELOAD_LINES[9]-}" \
  "${WIDGET_ZPTY_RELOAD_LINES[10]-}" \
  '重复 source 保持原 vi-forward-char Widget'
assert_equal builtin "${WIDGET_ZPTY_RELOAD_LINES[9]-}" '首次保存 vi-forward-char Widget'
assert_equal \
  "${WIDGET_ZPTY_RELOAD_LINES[11]-}" \
  "${WIDGET_ZPTY_RELOAD_LINES[12]-}" \
  '重复 source 保持原 accept-line Widget'
assert_equal \
  "${WIDGET_ZPTY_RELOAD_LINES[13]-}" \
  "${WIDGET_ZPTY_RELOAD_LINES[14]-}" \
  '重复 source 保持原 Tab Widget'
assert_equal \
  "${WIDGET_ZPTY_RELOAD_LINES[15]-}" \
  "${WIDGET_ZPTY_RELOAD_LINES[16]-}" \
  '重复 source 保持 line-pre-redraw hooks'
assert_equal \
  "${WIDGET_ZPTY_RELOAD_LINES[17]-}" \
  "${WIDGET_ZPTY_RELOAD_LINES[18]-}" \
  '重复 source 保持 line-init hooks'

command rm -f -- "$WIDGET_ZPTY_OBSERVATION"
WIDGET_ZPTY_SCENE_OUTPUT=''
_widget_zpty_type 'git commit -m "' &&
  _widget_zpty_wait_for_state 'git commit -m "' 'fix: :bug: ' __any__ __any__ &&
  zpty -wn git_notice_completion_zsh $'\e[C' &&
  _widget_zpty_wait_for_state 'git commit -m "fix: :bug: ' '' __any__ __any__
zpty_status=$?
if (( zpty_status != 0 )); then
  _widget_zpty_drain_pending
  print -u2 -r -- "  zpty emacs right output: ${(qqq)WIDGET_ZPTY_SCENE_OUTPUT}"
fi
assert_status 0 "$zpty_status" 'standalone 灰字由真实 emacs 右方向键接受'
_widget_zpty_reset_line

command rm -f -- "$WIDGET_ZPTY_OBSERVATION" "$WIDGET_ZPTY_ORIGINAL_TAB"
WIDGET_ZPTY_SCENE_OUTPUT=''
_widget_zpty_type 'echo hello' &&
  _widget_zpty_wait_for_observation 'echo hello' &&
  zpty -wn git_notice_completion_zsh $'\t' &&
  _widget_zpty_wait_for_file "$WIDGET_ZPTY_ORIGINAL_TAB"
zpty_status="$?"
assert_status 0 "$zpty_status" '重复 source 后非目标 Tab 委托首次保存 Widget'
_widget_zpty_reset_line

command rm -f -- "$WIDGET_ZPTY_OBSERVATION"
WIDGET_ZPTY_SCENE_OUTPUT=''
_widget_zpty_type 'git commit -m "f' &&
  _widget_zpty_wait_for_observation 'git commit -m "f' &&
  zpty -wn git_notice_completion_zsh $'\t' &&
  _widget_zpty_wait_for_observation \
    'git commit -m "f' \
    'feat: :sparkles: ' \
    'fix: :bug: '
zpty_status=$?
if (( zpty_status != 0 )); then
  _widget_zpty_drain_pending
  print -u2 -r -- "  zpty f output: ${(qqq)WIDGET_ZPTY_SCENE_OUTPUT}"
fi
assert_status 0 "$zpty_status" 'zpty f Tab 后可观测真实 ZLE 状态'
[[ "${(j:|:)WIDGET_ZPTY_CANDIDATES}" == *'feat: :sparkles: '* ]]
assert_status 0 "$?" 'zpty Tab 输出包含 feat'
[[ "${(j:|:)WIDGET_ZPTY_CANDIDATES}" == *'fix: :bug: '* ]]
assert_status 0 "$?" 'zpty Tab 输出包含 fix'

_widget_zpty_reset_line
command rm -f -- "$WIDGET_ZPTY_OBSERVATION"
WIDGET_ZPTY_SCENE_OUTPUT=''
_widget_zpty_type 'git commit -m "fe' &&
  _widget_zpty_wait_for_observation 'git commit -m "fe' &&
  zpty -wn git_notice_completion_zsh $'\t' &&
  _widget_zpty_wait_for_observation 'git commit -m "feat: :sparkles: '
zpty_status="$?"
if (( zpty_status != 0 )); then
  _widget_zpty_drain_pending
  print -u2 -r -- "  zpty fe output: ${(qqq)WIDGET_ZPTY_SCENE_OUTPUT}"
fi
assert_status 0 "$zpty_status" 'zpty fe Tab 已唯一补全'
[[ "$WIDGET_ZPTY_BUFFER" == 'git commit -m "feat: :sparkles: ' ]]
assert_status 0 "$?" 'zpty fe Tab 唯一补全 feat'

_widget_zpty_reset_line
command rm -f -- "$WIDGET_ZPTY_OBSERVATION"
WIDGET_ZPTY_SCENE_OUTPUT=''
_widget_zpty_type 'git commit -m "fi' &&
  _widget_zpty_wait_for_observation 'git commit -m "fi' &&
  zpty -wn git_notice_completion_zsh $'\t' &&
  _widget_zpty_wait_for_observation 'git commit -m "fix: :bug: '
zpty_status="$?"
if (( zpty_status != 0 )); then
  _widget_zpty_drain_pending
  print -u2 -r -- "  zpty fi output: ${(qqq)WIDGET_ZPTY_SCENE_OUTPUT}"
fi
assert_status 0 "$zpty_status" 'zpty fi Tab 已唯一补全'
[[ "$WIDGET_ZPTY_BUFFER" == 'git commit -m "fix: :bug: ' ]]
assert_status 0 "$?" 'zpty fi Tab 唯一补全 fix'

_widget_zpty_reset_line
command rm -f -- "$WIDGET_ZPTY_OBSERVATION"
WIDGET_ZPTY_SCENE_OUTPUT=''
_widget_zpty_type 'bindkey -v' &&
  _widget_zpty_wait_for_state 'bindkey -v' __any__ __any__ __any__ &&
  zpty -wn git_notice_completion_zsh $'\r'
zpty_status=$?
assert_status 0 "$zpty_status" '真实 ZLE 执行 bindkey -v'
command sleep 0.1
_widget_zpty_drain_pending

command rm -f -- "$WIDGET_ZPTY_OBSERVATION"
WIDGET_ZPTY_SCENE_OUTPUT=''
_widget_zpty_type 'git commit -m "' &&
  _widget_zpty_wait_for_state 'git commit -m "' 'fix: :bug: ' __any__ vi-forward-char
zpty_status=$?
assert_status 0 "$zpty_status" '真实 ZLE vi keymap 显示 standalone 灰字'
zpty -wn git_notice_completion_zsh $'\e[C' &&
  _widget_zpty_wait_for_state 'git commit -m "fix: :bug: ' '' __any__ vi-forward-char
zpty_status=$?
if (( zpty_status != 0 )); then
  _widget_zpty_drain_pending
  print -u2 -r -- "  zpty vi right output: ${(qqq)WIDGET_ZPTY_SCENE_OUTPUT}"
fi
assert_status 0 "$zpty_status" 'standalone 灰字由真实 vi 右方向键接受'

_widget_zpty_reset_line
command rm -f -- "$WIDGET_ZPTY_OBSERVATION"
WIDGET_ZPTY_SCENE_OUTPUT=''
_widget_zpty_type 'git commit -m "修复登录状态"' &&
  _widget_zpty_wait_for_state 'git commit -m "修复登录状态"' __any__ __any__ vi-forward-char
zpty_status=$?
assert_status 0 "$zpty_status" '真实 ZLE 输入待改写提交命令'

command git -C "$widget_repo" rev-parse --verify HEAD >/dev/null 2>&1
(( $? != 0 ))
assert_status 0 "$?" '第一次 Enter 前 HEAD 不存在'
zpty -wn git_notice_completion_zsh $'\r' &&
  _widget_zpty_wait_for_state \
    'git commit -m "fix: :bug: 修复登录状态"' \
    '' \
    rewritten \
    vi-forward-char \
    3
zpty_status=$?
assert_status 0 "$zpty_status" '第一次 Enter 真实改写 BUFFER 并稳定可观测'
command git -C "$widget_repo" rev-parse --verify HEAD >/dev/null 2>&1
(( $? != 0 ))
assert_status 0 "$?" '第一次 Enter 后仍未创建 commit'

zpty -wn git_notice_completion_zsh $'\r' &&
  _widget_zpty_wait_for_commit 'fix: :bug: 修复登录状态'
zpty_status=$?
if (( zpty_status != 0 )); then
  _widget_zpty_drain_pending
  print -u2 -r -- "  zpty second enter output: ${(qqq)WIDGET_ZPTY_SCENE_OUTPUT}"
fi
assert_status 0 "$zpty_status" '第二次 Enter 真实创建 commit'
assert_equal \
  'fix: :bug: 修复登录状态' \
  "$WIDGET_ZPTY_SUBJECT" \
  '第二次 Enter 创建精确 subject'

zpty -d git_notice_completion_zsh
unfunction _widget_zpty_drain
unfunction _widget_zpty_drain_pending
unfunction _widget_zpty_type
unfunction _widget_zpty_wait_for_file
unfunction _widget_zpty_read_observation
unfunction _widget_zpty_wait_for_observation
unfunction _widget_zpty_wait_for_state
unfunction _widget_zpty_wait_for_commit
unfunction _widget_zpty_reset_line

print -r -- 'export const login = false' > "$widget_repo/src/login.ts"
command git -C "$widget_repo" add src/login.ts

GIT_NOTICE_ENABLED=1
GIT_NOTICE_LAST_BUFFER='git commit -m "'
GIT_NOTICE_LAST_CURSOR=15
GIT_NOTICE_LAST_FULL_SUGGESTION='git commit -m "fix: :bug: '
GIT_NOTICE_ACTIVE_SUGGESTION='fix: :bug: '
POSTDISPLAY='fix: :bug: '
BUFFER='git commit -m "draft'
git-notice-disable
assert_equal 0 "$GIT_NOTICE_ENABLED" 'disable 关闭当前会话功能'
assert_equal '' "$GIT_NOTICE_LAST_BUFFER" 'disable 清理 BUFFER 建议缓存'
assert_equal -1 "$GIT_NOTICE_LAST_CURSOR" 'disable 清理 CURSOR 建议缓存'
assert_equal '' "$GIT_NOTICE_LAST_FULL_SUGGESTION" 'disable 清理完整建议缓存'
assert_equal '' "$GIT_NOTICE_ACTIVE_SUGGESTION" 'disable 清理活动建议'
assert_equal '' "$POSTDISPLAY" 'disable 清理 POSTDISPLAY'
assert_equal 'git commit -m "draft' "$BUFFER" 'disable 不清空当前 BUFFER'

git-notice-enable
assert_equal 1 "$GIT_NOTICE_ENABLED" 'enable 恢复当前会话功能'

_zsh_autosuggest_fetch_suggestion() {
  return 0
}

_zsh_autosuggest_fetch() {
  return 0
}
zle -N autosuggest-fetch _zsh_autosuggest_fetch

typeset -g ZSH_AUTOSUGGEST_STRATEGY=history
_git_notice_configure_renderer
assert_equal \
  'git_notice|history' \
  "${(j:|:)ZSH_AUTOSUGGEST_STRATEGY}" \
  '保留标量 history strategy'

unset ZSH_AUTOSUGGEST_STRATEGY
typeset -ga ZSH_AUTOSUGGEST_STRATEGY
ZSH_AUTOSUGGEST_STRATEGY=(history completion)
_git_notice_configure_renderer
assert_equal zsh-autosuggestions "$GIT_NOTICE_RENDERER" '检测 zsh-autosuggestions'
assert_equal \
  'git_notice|history|completion' \
  "${(j:|:)ZSH_AUTOSUGGEST_STRATEGY}" \
  'git_notice strategy 位于首位'

_git_notice_configure_renderer
assert_equal \
  'git_notice|history|completion' \
  "${(j:|:)ZSH_AUTOSUGGEST_STRATEGY}" \
  '重复配置不追加 strategy'

TEST_ZLE_CALLS=()
zle() {
  TEST_ZLE_CALLS+=("$*")
}
GIT_NOTICE_ENABLED=1
git-notice-disable
assert_equal autosuggest-fetch "${TEST_ZLE_CALLS[1]}" 'disable 通知 autosuggestions 刷新建议'
unfunction zle

BUFFER='git commit -m "'
CURSOR="${#BUFFER}"
POSTDISPLAY='fix: :bug: '
GIT_NOTICE_ACTIVE_SUGGESTION='fix: :bug: '
TEST_ZLE_CALLS=()
zle() {
  TEST_ZLE_CALLS+=("$*")
}
_git_notice_line_pre_redraw
assert_equal '' "$POSTDISPLAY" 'autosuggestions 模式停用独立灰字'
_git_notice_forward_char
assert_equal \
  'git-notice-orig-forward-char' \
  "${TEST_ZLE_CALLS[-1]}" \
  'autosuggestions 模式停用独立右键接受'
unfunction zle

cd "$widget_repo"
_git_notice_reset_cache
GIT_NOTICE_ENABLED=1
_zsh_autosuggest_strategy_git_notice 'git commit -m "'
assert_equal \
  'git commit -m "fix: :bug: ' \
  "$suggestion" \
  'autosuggestions strategy 返回完整前缀建议'

GIT_NOTICE_ENABLED=0
_zsh_autosuggest_strategy_git_notice 'git commit -m "'
assert_equal '' "$suggestion" '禁用后 strategy 返回空建议'
cd "$widget_original_directory"

unfunction _zsh_autosuggest_fetch_suggestion
unfunction _zsh_autosuggest_fetch
unset ZSH_AUTOSUGGEST_STRATEGY
GIT_NOTICE_RENDERER=zsh-autosuggestions
_git_notice_configure_renderer
assert_equal standalone "$GIT_NOTICE_RENDERER" '移除 autosuggestions 后恢复独立渲染'

load_order_output="$(
  GIT_NOTICE_TEST_ROOT="$TEST_ROOT" /bin/zsh -dfic '
    _zsh_autosuggest_fetch_suggestion() { return 0; }
    _git_notice_autosuggest_accept() { return 0; }
    _git_notice_autosuggest_forward() { return 0; }
    zle -N accept-line _git_notice_autosuggest_accept
    zle -N forward-char _git_notice_autosuggest_forward
    typeset -g ZSH_AUTOSUGGEST_STRATEGY=history
    source "$GIT_NOTICE_TEST_ROOT/git-notice.plugin.zsh"
    autosuggest_forward="${widgets[forward-char]}"
    saved_forward="${widgets[git-notice-orig-forward-char]}"
    source "$GIT_NOTICE_TEST_ROOT/git-notice.plugin.zsh"
    hook_matches=("${(M)precmd_functions:#_git_notice_precmd}")
    print -r -- "$GIT_NOTICE_RENDERER|${(j:,:)ZSH_AUTOSUGGEST_STRATEGY}|$autosuggest_forward|${widgets[accept-line]}|$(bindkey "^I")"
    print -r -- "$saved_forward=${widgets[git-notice-orig-forward-char]}"
    print -r -- "${#hook_matches}"
    unfunction _zsh_autosuggest_fetch_suggestion
    _git_notice_configure_renderer
    print -r -- "$GIT_NOTICE_RENDERER|${widgets[forward-char]}|${widgets[git-notice-orig-forward-char]}"
  ' 2>&1
)"
typeset -a LOAD_ORDER_LINES
LOAD_ORDER_LINES=("${(@f)load_order_output}")
assert_equal \
  'zsh-autosuggestions|git_notice,history|user:_git_notice_autosuggest_forward|user:_git_notice_accept_line|"^I" git-notice-tab' \
  "${LOAD_ORDER_LINES[1]-}" \
  'autosuggestions 先加载时保留其 forward-char 并由 git-notice 接管 Tab 和回车'
assert_equal \
  'user:_git_notice_autosuggest_forward=user:_git_notice_autosuggest_forward' \
  "${LOAD_ORDER_LINES[2]-}" \
  '重复 source 不覆盖首次保存的 forward-char Widget'
assert_equal 1 "${LOAD_ORDER_LINES[3]-}" '重复 source 只注册一次 precmd hook'
assert_equal \
  'standalone|user:_git_notice_forward_char|user:_git_notice_autosuggest_forward' \
  "${LOAD_ORDER_LINES[4]-}" \
  '切回 standalone 安装 git-notice forward-char 且保留首次原 Widget'

load_order_output="$(
  GIT_NOTICE_TEST_ROOT="$TEST_ROOT" /bin/zsh -dfic '
    source "$GIT_NOTICE_TEST_ROOT/git-notice.plugin.zsh"
    saved_forward="${widgets[git-notice-orig-forward-char]}"
    saved_accept="${widgets[git-notice-orig-accept-line]}"
    saved_tab="${widgets[git-notice-orig-tab]}"
    _zsh_autosuggest_fetch_suggestion() { return 0; }
    _git_notice_autosuggest_accept() { return 0; }
    _git_notice_autosuggest_forward() { return 0; }
    zle -N accept-line _git_notice_autosuggest_accept
    zle -N forward-char _git_notice_autosuggest_forward
    bindkey "^I" expand-or-complete
    typeset -g ZSH_AUTOSUGGEST_STRATEGY=history
    _git_notice_precmd
    print -r -- "$GIT_NOTICE_RENDERER|${(j:,:)ZSH_AUTOSUGGEST_STRATEGY}|${widgets[accept-line]}|${widgets[forward-char]}|$(bindkey "^I")|$saved_forward=${widgets[git-notice-orig-forward-char]}|$saved_accept=${widgets[git-notice-orig-accept-line]}|$saved_tab=${widgets[git-notice-orig-tab]}"
  ' 2>&1
)"
assert_equal \
  'zsh-autosuggestions|git_notice,history|user:_git_notice_accept_line|user:_git_notice_autosuggest_forward|"^I" git-notice-tab|builtin=builtin|builtin=builtin|builtin=builtin' \
  "$load_order_output" \
  'git-notice 先加载时 precmd 切换 renderer 且不覆盖首次保存 Widget'

vi_load_order_output="$(
  GIT_NOTICE_TEST_ROOT="$TEST_ROOT" /bin/zsh -dfic '
    _zsh_autosuggest_fetch_suggestion() { return 0; }
    _git_notice_autosuggest_vi_forward() { return 0; }
    zle -N vi-forward-char _git_notice_autosuggest_vi_forward
    source "$GIT_NOTICE_TEST_ROOT/git-notice.plugin.zsh"
    autosuggest_vi="${widgets[vi-forward-char]}"
    saved_vi="${widgets[git-notice-orig-vi-forward-char]-}"
    source "$GIT_NOTICE_TEST_ROOT/git-notice.plugin.zsh"
    unfunction _zsh_autosuggest_fetch_suggestion
    _git_notice_configure_renderer
    print -r -- "$autosuggest_vi|$saved_vi|${widgets[vi-forward-char]}|${widgets[git-notice-orig-vi-forward-char]-}"
  ' 2>&1
)"
assert_equal \
  'user:_git_notice_autosuggest_vi_forward|user:_git_notice_autosuggest_vi_forward|user:_git_notice_vi_forward_char|user:_git_notice_autosuggest_vi_forward' \
  "$vi_load_order_output" \
  'autosuggestions 先加载时保留 vi-forward-char 并在 standalone 恢复 wrapper'

vi_load_order_output="$(
  GIT_NOTICE_TEST_ROOT="$TEST_ROOT" /bin/zsh -dfic '
    source "$GIT_NOTICE_TEST_ROOT/git-notice.plugin.zsh"
    saved_vi="${widgets[git-notice-orig-vi-forward-char]-}"
    _zsh_autosuggest_fetch_suggestion() { return 0; }
    _git_notice_autosuggest_vi_forward() { return 0; }
    zle -N vi-forward-char _git_notice_autosuggest_vi_forward
    _git_notice_precmd
    print -r -- "$GIT_NOTICE_RENDERER|${widgets[vi-forward-char]}|$saved_vi=${widgets[git-notice-orig-vi-forward-char]-}"
  ' 2>&1
)"
assert_equal \
  'zsh-autosuggestions|user:_git_notice_autosuggest_vi_forward|builtin=builtin' \
  "$vi_load_order_output" \
  'git-notice 先加载时 autosuggestions renderer 不覆盖 vi 绑定'

plugin_retry_dir="$widget_repo/plugin-retry"
command mkdir -p "$plugin_retry_dir/src"
command cp "$TEST_ROOT/git-notice.plugin.zsh" "$plugin_retry_dir/git-notice.plugin.zsh"
command cp "$TEST_ROOT/src/infer.zsh" "$plugin_retry_dir/src/infer.zsh"
command cp "$TEST_ROOT/src/widgets.zsh" "$plugin_retry_dir/src/widgets.zsh"
plugin_retry_output="$(
  GIT_NOTICE_TEST_PLUGIN="$plugin_retry_dir/git-notice.plugin.zsh" \
  GIT_NOTICE_TEST_CORE="$TEST_ROOT/src/core.zsh" \
    /bin/zsh -dfc '
      source "$GIT_NOTICE_TEST_PLUGIN" 2>/dev/null
      first_status=$?
      (( first_status != 0 ))
      first_failed=$?
      first_guard="${+GIT_NOTICE_PLUGIN_LOADED}"
      command cp "$GIT_NOTICE_TEST_CORE" "${GIT_NOTICE_TEST_PLUGIN:h}/src/core.zsh"
      source "$GIT_NOTICE_TEST_PLUGIN" 2>/dev/null
      second_status=$?
      print -r -- "$first_failed|$first_guard|$second_status|${GIT_NOTICE_PLUGIN_LOADED-}"
    '
)"
assert_equal \
  '0|0|0|1' \
  "$plugin_retry_output" \
  '源码加载失败后可在同一 Shell 重试且成功设置 guard'

for directory in "${WIDGET_TEMP_DIRS[@]}"; do
  if [[ "$directory" == "${TMPDIR:-/tmp}/git-notice-widget."* ]]; then
    command rm -rf -- "$directory"
  fi
done

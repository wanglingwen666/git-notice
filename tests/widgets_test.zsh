source "$TEST_ROOT/src/core.zsh"
source "$TEST_ROOT/src/widgets.zsh"

typeset -ga TEST_ZLE_CALLS
TEST_ZLE_CALLS=()

zle() {
  TEST_ZLE_CALLS+=("$*")
}

GIT_NOTICE_ENABLED=1
BUFFER='git commit -m "'
CURSOR="${#BUFFER}"
_git_notice_tab_applicable
assert_status 0 "$?" '空消息可以触发 Gitmoji Tab 补全'
assert_equal 11 "${#GIT_NOTICE_COMPLETION_CANDIDATES}" '空消息提供全部类型候选'
assert_equal 1 "$GIT_NOTICE_COMPLETION_ADD_CLOSING_QUOTE" '未闭合消息标记为需要补充右引号'
TEST_ZLE_CALLS=()
_git_notice_tab_widget
assert_equal 'git commit -m ""' "$BUFFER" '未闭合空消息 Tab 自动补充右引号'
assert_equal "$(( ${#BUFFER} - 1 ))" "$CURSOR" '未闭合空消息补全光标位于两个引号之间'
assert_equal git-notice-complete "${TEST_ZLE_CALLS[-1]}" '未闭合空消息进入 Gitmoji completion'

BUFFER='git commit -m ""'
CURSOR="${#BUFFER}"
_git_notice_tab_applicable
assert_status 0 "$?" '闭合空消息末尾可以触发 Gitmoji Tab 补全'
assert_equal 1 "$GIT_NOTICE_COMPLETION_MOVE_INSIDE_QUOTE" '闭合空消息会将补全位置移入引号'
TEST_ZLE_CALLS=()
_git_notice_tab_widget
assert_equal "$(( ${#BUFFER} - 1 ))" "$CURSOR" '闭合空消息的补全光标位于两个引号之间'
assert_equal git-notice-complete "${TEST_ZLE_CALLS[-1]}" '闭合空消息进入 Gitmoji completion'

BUFFER='git commit -m "f'
CURSOR="${#BUFFER}"
_git_notice_tab_applicable
assert_status 0 "$?" '普通类型前缀可以触发 Tab 补全'
assert_equal \
  'feat: :sparkles: |fix: :bug: ' \
  "${(j:|:)GIT_NOTICE_COMPLETION_CANDIDATES}" \
  'f 返回 feat 和 fix'

BUFFER='git commit -m "fi'
CURSOR="${#BUFFER}"
_git_notice_tab_applicable
assert_equal \
  'fix: :bug: ' \
  "${(j:|:)GIT_NOTICE_COMPLETION_CANDIDATES}" \
  'fi 唯一补全 fix Gitmoji'

BUFFER='git commit -m "50971 '
CURSOR="${#BUFFER}"
_git_notice_tab_applicable
assert_status 0 "$?" '任务编号后可以触发全部类型补全'
assert_equal 11 "${#GIT_NOTICE_COMPLETION_CANDIDATES}" '任务编号后提供全部类型候选'

BUFFER='git commit -m "50971 f'
CURSOR="${#BUFFER}"
_git_notice_tab_applicable
assert_equal \
  'feat: :sparkles: |fix: :bug: ' \
  "${(j:|:)GIT_NOTICE_COMPLETION_CANDIDATES}" \
  '任务编号后的 f 返回 feat 和 fix'

BUFFER='git commit -m "50971 fi'
CURSOR="${#BUFFER}"
_git_notice_tab_applicable
assert_equal \
  'fix: :bug: ' \
  "${(j:|:)GIT_NOTICE_COMPLETION_CANDIDATES}" \
  '任务编号后的 fi 唯一补全 fix'

BUFFER='git commit -m "“'
CURSOR="${#BUFFER}"
_git_notice_tab_applicable
assert_status 0 "$?" '中文左引号可以触发 Gitmoji Tab 补全'
assert_equal 1 "$GIT_NOTICE_COMPLETION_STRIP_SMART_QUOTE" '中文左引号标记为待移除'
assert_equal 11 "${#GIT_NOTICE_COMPLETION_CANDIDATES}" '中文左引号提供全部候选'

TEST_ZLE_CALLS=()
_git_notice_tab_widget
assert_equal 'git commit -m ""' "$BUFFER" 'Tab 会移除中文左引号并补充 ASCII 右引号'
assert_equal "$(( ${#BUFFER} - 1 ))" "$CURSOR" '中文左引号场景的光标位于两个引号之间'
assert_equal git-notice-complete "${TEST_ZLE_CALLS[-1]}" '中文左引号场景进入 Gitmoji completion'

TEST_ZLE_CALLS=()
BUFFER='git commit -m "支持产品不允许票号检票'
CURSOR="${#BUFFER}"
_git_notice_tab_widget
assert_equal git-notice-orig-tab "${TEST_ZLE_CALLS[-1]}" '普通描述不接管 Tab'

TEST_ZLE_CALLS=()
BUFFER='echo hello'
CURSOR="${#BUFFER}"
_git_notice_tab_widget
assert_equal git-notice-orig-tab "${TEST_ZLE_CALLS[-1]}" '非目标命令委托原 Tab'

git-notice-disable
assert_equal 0 "$GIT_NOTICE_ENABLED" 'disable 只关闭 Gitmoji Tab 补全'
TEST_ZLE_CALLS=()
BUFFER='git commit -m "fi'
CURSOR="${#BUFFER}"
_git_notice_tab_widget
assert_equal git-notice-orig-tab "${TEST_ZLE_CALLS[-1]}" '禁用后 Tab 委托原 Widget'

git-notice-enable
assert_equal 1 "$GIT_NOTICE_ENABLED" 'enable 恢复 Gitmoji Tab 补全'

unfunction zle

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
  REPLY="$directory"
}

zmodload zsh/zpty
zmodload zsh/zselect

_widget_zpty_drain_pending() {
  local chunk
  while zselect -t 1 -r "$WIDGET_ZPTY_FD"; do
    zpty -r -t git_notice_completion_zsh chunk || return 0
    WIDGET_ZPTY_SCENE_OUTPUT+="$chunk"
  done
}

_widget_zpty_type() {
  local input="$1" character
  local -i index
  for (( index = 1; index <= ${#input}; index += 1 )); do
    character="${input[index]}"
    zpty -wn git_notice_completion_zsh "$character" || return 1
  done
}

_widget_zpty_wait_for_file() {
  local file="$1"
  local -i attempt
  for (( attempt = 1; attempt <= 100; attempt += 1 )); do
    _widget_zpty_drain_pending
    [[ -f "$file" ]] && return 0
    command sleep 0.05
  done
  return 1
}

_widget_zpty_read_observation() {
  [[ -f "$WIDGET_ZPTY_OBSERVATION" ]] || return 1

  local -a lines
  lines=("${(@f)$(<"$WIDGET_ZPTY_OBSERVATION")}")
  [[ "${lines[1]-}" == git-notice-completion-observation-v1 ]] || return 1
  typeset -g WIDGET_ZPTY_BUFFER="${lines[2]-}"
  typeset -gi WIDGET_ZPTY_CURSOR="${lines[3]:-0}"
  typeset -ga WIDGET_ZPTY_CANDIDATES
  WIDGET_ZPTY_CANDIDATES=("${lines[@]:3}")
}

_widget_zpty_wait_for_observation() {
  local expected_buffer="$1"
  local required_first="${2-}"
  local required_second="${3-}"
  local candidates
  local -i attempt
  for (( attempt = 1; attempt <= 200; attempt += 1 )); do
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

_widget_zpty_wait_for_commit() {
  local expected_subject="$1" subject
  local -i attempt
  for (( attempt = 1; attempt <= 200; attempt += 1 )); do
    _widget_zpty_drain_pending
    subject="$(command git -C "$widget_repo" log -1 --pretty=%s 2>/dev/null)" || subject=''
    [[ "$subject" == "$expected_subject" ]] && return 0
    command sleep 0.05
  done
  return 1
}

_widget_zpty_reset_line() {
  zpty -wn git_notice_completion_zsh $'\x03'
}

_widget_new_repo
widget_repo="$REPLY"

WIDGET_ZPTY_OBSERVATION="$widget_repo/.git-notice-completion-observation"
WIDGET_ZPTY_READY="$widget_repo/.git-notice-completion-ready"
WIDGET_ZPTY_STATUS="$widget_repo/.git-notice-completion-status"
WIDGET_ZPTY_ORIGINAL_TAB="$widget_repo/.git-notice-original-tab"
WIDGET_ZPTY_ZDOTDIR="$widget_repo/.git-notice-zdotdir"
command mkdir -p "$WIDGET_ZPTY_ZDOTDIR"

{
  print -r -- "cd -- ${(q)widget_repo}"
  print -r -- '_git_notice_test_original_tab() {'
  print -r -- "  : >| ${(q)WIDGET_ZPTY_ORIGINAL_TAB}"
  print -r -- '}'
  print -r -- 'zle -N git-notice-test-original-tab _git_notice_test_original_tab'
  print -r -- "bindkey '^I' git-notice-test-original-tab"
  print -r -- '_zsh_autosuggest_fetch_suggestion() { return 0; }'
  print -r -- 'typeset -g ZSH_AUTOSUGGEST_STRATEGY=history'
  print -r -- 'before_forward="${widgets[forward-char]}"'
  print -r -- 'before_vi_forward="${widgets[vi-forward-char]}"'
  print -r -- 'before_accept="${widgets[accept-line]}"'
  print -r -- "source ${(q)TEST_ROOT}/git-notice.plugin.zsh"
  print -r -- 'first_status=$?'
  print -r -- 'after_forward="${widgets[forward-char]}"'
  print -r -- 'after_vi_forward="${widgets[vi-forward-char]}"'
  print -r -- 'after_accept="${widgets[accept-line]}"'
  print -r -- 'after_tab="$(bindkey "^I")"'
  print -r -- "source ${(q)TEST_ROOT}/git-notice.plugin.zsh"
  print -r -- 'reload_status=$?'
  print -r -- 'reload_tab="$(bindkey "^I")"'
  print -r -- 'typeset -a pre_hooks init_hooks precmd_matches'
  print -r -- 'zstyle -a zle-line-pre-redraw widgets pre_hooks'
  print -r -- 'zstyle -a zle-line-init widgets init_hooks'
  print -r -- 'precmd_matches=("${(M)precmd_functions:#_git_notice_precmd}")'
  print -r -- '{'
  print -r -- '  print -r -- git-notice-completion-status-v1'
  print -r -- '  print -r -- "$first_status"'
  print -r -- '  print -r -- "$reload_status"'
  print -r -- '  print -r -- "$before_forward|$after_forward"'
  print -r -- '  print -r -- "$before_vi_forward|$after_vi_forward"'
  print -r -- '  print -r -- "$before_accept|$after_accept"'
  print -r -- '  print -r -- "$after_tab"'
  print -r -- '  print -r -- "$reload_tab"'
  print -r -- '  print -r -- "$ZSH_AUTOSUGGEST_STRATEGY"'
  print -r -- '  print -r -- "${(j:|:)precmd_matches}"'
  print -r -- '  print -r -- "${(j:|:)pre_hooks}"'
  print -r -- '  print -r -- "${(j:|:)init_hooks}"'
  print -r -- "} >| ${(q)WIDGET_ZPTY_STATUS}"
  print -r -- '_git_notice_test_observe() {'
  print -r -- "  local observation=${(q)WIDGET_ZPTY_OBSERVATION}"
  print -r -- '  local temporary="${observation}.tmp"'
  print -r -- '  {'
  print -r -- '    print -r -- git-notice-completion-observation-v1'
  print -r -- '    print -r -- "$BUFFER"'
  print -r -- '    print -r -- "$CURSOR"'
  print -r -- '    print -rl -- "${GIT_NOTICE_COMPLETION_CANDIDATES[@]}"'
  print -r -- '  } >| "$temporary"'
  print -r -- '  command mv -f -- "$temporary" "$observation"'
  print -r -- '}'
  print -r -- 'autoload -Uz add-zle-hook-widget'
  print -r -- 'add-zle-hook-widget line-pre-redraw _git_notice_test_observe'
  print -r -- ": >| ${(q)WIDGET_ZPTY_READY}"
} > "$WIDGET_ZPTY_ZDOTDIR/.zshrc"

zpty -e git_notice_completion_zsh \
  "ZDOTDIR=${(q)WIDGET_ZPTY_ZDOTDIR}" \
  /bin/zsh -d -i
WIDGET_ZPTY_FD="$REPLY"
_widget_zpty_wait_for_file "$WIDGET_ZPTY_READY"
zpty_status=$?
assert_status 0 "$zpty_status" '隔离 ZLE 初始化完成'

typeset -a WIDGET_ZPTY_STATUS_LINES
WIDGET_ZPTY_STATUS_LINES=("${(@f)$(<"$WIDGET_ZPTY_STATUS")}")
assert_equal git-notice-completion-status-v1 "${WIDGET_ZPTY_STATUS_LINES[1]-}" '生成完整初始化状态'
assert_equal 0 "${WIDGET_ZPTY_STATUS_LINES[2]-}" '首次 source 插件成功'
assert_equal 0 "${WIDGET_ZPTY_STATUS_LINES[3]-}" '重复 source 插件成功'
assert_equal 'builtin|builtin' "${WIDGET_ZPTY_STATUS_LINES[4]-}" '不接管 forward-char'
assert_equal 'builtin|builtin' "${WIDGET_ZPTY_STATUS_LINES[5]-}" '不接管 vi-forward-char'
assert_equal 'builtin|builtin' "${WIDGET_ZPTY_STATUS_LINES[6]-}" '不接管 accept-line'
assert_equal '"^I" git-notice-tab' "${WIDGET_ZPTY_STATUS_LINES[7]-}" '只绑定 Gitmoji Tab Widget'
assert_equal "${WIDGET_ZPTY_STATUS_LINES[7]-}" "${WIDGET_ZPTY_STATUS_LINES[8]-}" '重复 source 保持 Tab 绑定'
assert_equal history "${WIDGET_ZPTY_STATUS_LINES[9]-}" '不修改 autosuggestions strategy'
assert_equal '' "${WIDGET_ZPTY_STATUS_LINES[10]-}" '不注册 precmd renderer hook'
assert_equal '' "${WIDGET_ZPTY_STATUS_LINES[11]-}" '不注册灰字 redraw hook'
assert_equal '' "${WIDGET_ZPTY_STATUS_LINES[12]-}" '不注册 line-init hook'

command rm -f -- "$WIDGET_ZPTY_OBSERVATION" "$WIDGET_ZPTY_ORIGINAL_TAB"
WIDGET_ZPTY_SCENE_OUTPUT=''
_widget_zpty_type 'echo hello' &&
  _widget_zpty_wait_for_observation 'echo hello' &&
  zpty -wn git_notice_completion_zsh $'\t' &&
  _widget_zpty_wait_for_file "$WIDGET_ZPTY_ORIGINAL_TAB"
assert_status 0 "$?" '非目标 Tab 委托首次保存 Widget'
_widget_zpty_reset_line

command rm -f -- "$WIDGET_ZPTY_OBSERVATION"
_widget_zpty_type 'git commit -m "' &&
  _widget_zpty_wait_for_observation 'git commit -m "' &&
  zpty -wn git_notice_completion_zsh $'\t' &&
  _widget_zpty_wait_for_observation \
    'git commit -m ""' \
    'feat: :sparkles: ' \
    'fix: :bug: '
assert_status 0 "$?" '空消息 Tab 显示 Gitmoji 候选'
assert_equal "$(( ${#WIDGET_ZPTY_BUFFER} - 1 ))" "$WIDGET_ZPTY_CURSOR" '空消息 Tab 后光标位于引号内'
_widget_zpty_reset_line

command rm -f -- "$WIDGET_ZPTY_OBSERVATION"
_widget_zpty_type 'git commit -m ""' &&
  _widget_zpty_wait_for_observation 'git commit -m ""' &&
  zpty -wn git_notice_completion_zsh $'\t' &&
  _widget_zpty_wait_for_observation \
    'git commit -m ""' \
    'feat: :sparkles: ' \
    'fix: :bug: '
assert_status 0 "$?" '闭合空消息末尾 Tab 显示 Gitmoji 候选'
assert_equal "$(( ${#WIDGET_ZPTY_BUFFER} - 1 ))" "$WIDGET_ZPTY_CURSOR" '闭合空消息 Tab 后光标位于引号内'
_widget_zpty_reset_line

command rm -f -- "$WIDGET_ZPTY_OBSERVATION"
_widget_zpty_type 'git commit -m "f' &&
  _widget_zpty_wait_for_observation 'git commit -m "f' &&
  zpty -wn git_notice_completion_zsh $'\t' &&
  _widget_zpty_wait_for_observation \
    'git commit -m "f"' \
    'feat: :sparkles: ' \
    'fix: :bug: '
assert_status 0 "$?" 'f Tab 同时显示 feat 和 fix'
_widget_zpty_reset_line

command rm -f -- "$WIDGET_ZPTY_OBSERVATION"
_widget_zpty_type 'git commit -m "fe' &&
  _widget_zpty_wait_for_observation 'git commit -m "fe' &&
  zpty -wn git_notice_completion_zsh $'\t' &&
  _widget_zpty_wait_for_observation 'git commit -m "feat: :sparkles: "'
assert_status 0 "$?" 'fe Tab 唯一补全 feat Gitmoji'
assert_equal "$(( ${#WIDGET_ZPTY_BUFFER} - 1 ))" "$WIDGET_ZPTY_CURSOR" 'feat 补全后光标位于右引号前'
_widget_zpty_reset_line

command rm -f -- "$WIDGET_ZPTY_OBSERVATION"
_widget_zpty_type 'git commit -m "fi' &&
  _widget_zpty_wait_for_observation 'git commit -m "fi' &&
  zpty -wn git_notice_completion_zsh $'\t' &&
  _widget_zpty_wait_for_observation 'git commit -m "fix: :bug: "'
assert_status 0 "$?" 'fi Tab 唯一补全 fix Gitmoji'
_widget_zpty_reset_line

command rm -f -- "$WIDGET_ZPTY_OBSERVATION"
_widget_zpty_type 'git commit -m "50971 fi' &&
  _widget_zpty_wait_for_observation 'git commit -m "50971 fi' &&
  zpty -wn git_notice_completion_zsh $'\t' &&
  _widget_zpty_wait_for_observation 'git commit -m "50971 fix: :bug: "'
assert_status 0 "$?" '任务编号后的 fi Tab 唯一补全 fix Gitmoji'
assert_equal "$(( ${#WIDGET_ZPTY_BUFFER} - 1 ))" "$WIDGET_ZPTY_CURSOR" '任务编号补全后光标位于右引号前'
_widget_zpty_reset_line

command rm -f -- "$WIDGET_ZPTY_OBSERVATION"
_widget_zpty_type 'git commit -m "“' &&
  _widget_zpty_wait_for_observation 'git commit -m "“' &&
  zpty -wn git_notice_completion_zsh $'\t' &&
  _widget_zpty_wait_for_observation \
    'git commit -m ""' \
    'feat: :sparkles: ' \
    'fix: :bug: '
assert_status 0 "$?" '中文左引号 Tab 会归一化并显示 Gitmoji 候选'
assert_equal "$(( ${#WIDGET_ZPTY_BUFFER} - 1 ))" "$WIDGET_ZPTY_CURSOR" '中文左引号归一化后光标位于引号内'
_widget_zpty_reset_line

command rm -f -- "$WIDGET_ZPTY_OBSERVATION"
commit_subject='50971 feat: :sparkles: 支持产品不允许票号检票'
_widget_zpty_type "git commit -m \"${commit_subject}\"" &&
  _widget_zpty_wait_for_observation "git commit -m \"${commit_subject}\"" &&
  zpty -wn git_notice_completion_zsh $'\r' &&
  _widget_zpty_wait_for_commit "$commit_subject"
assert_status 0 "$?" '一次回车原样提交任务编号 Commit Message'

zpty -d git_notice_completion_zsh
unfunction _widget_zpty_drain_pending
unfunction _widget_zpty_type
unfunction _widget_zpty_wait_for_file
unfunction _widget_zpty_read_observation
unfunction _widget_zpty_wait_for_observation
unfunction _widget_zpty_wait_for_commit
unfunction _widget_zpty_reset_line

plugin_retry_dir="$widget_repo/plugin-retry"
command mkdir -p "$plugin_retry_dir/src"
command cp "$TEST_ROOT/git-notice.plugin.zsh" "$plugin_retry_dir/git-notice.plugin.zsh"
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
  '源码加载失败后可在同一 Shell 重试'

for directory in "${WIDGET_TEMP_DIRS[@]}"; do
  if [[ "$directory" == "${TMPDIR:-/tmp}/git-notice-widget."* ]]; then
    command rm -rf -- "$directory"
  fi
done

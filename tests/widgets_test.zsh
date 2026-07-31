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

for directory in "${WIDGET_TEMP_DIRS[@]}"; do
  if [[ "$directory" == "${TMPDIR:-/tmp}/git-notice-widget."* ]]; then
    command rm -rf -- "$directory"
  fi
done

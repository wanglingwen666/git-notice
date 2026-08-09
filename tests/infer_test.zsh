source "$TEST_ROOT/src/core.zsh"
source "$TEST_ROOT/src/infer.zsh"

_git_notice_subject_types '修复登录异常'
assert_equal fix "${(j:|:)reply}" '中文描述推导 fix'

_git_notice_subject_types '新增测试'
assert_equal 'feat|test' "${(j:|:)reply}" '多类关键词保持歧义'

_git_notice_subject_types '调整登录页面'
assert_equal 0 "${#reply}" '无明确关键词不推导'

_git_notice_branch_type 'feature/export-report'
assert_equal feat "$REPLY" 'feature 分支映射 feat'

_git_notice_branch_type 'hotfix-login-timeout'
assert_equal fix "$REPLY" 'hotfix 分支映射 fix'

_git_notice_branch_type 'main'
assert_status 1 "$?" '普通分支不推导'

_git_notice_path_category 'docs/setup.md'
assert_equal docs "$REPLY" 'docs 路径分类'

_git_notice_path_category 'src/auth/login.spec.ts'
assert_equal test "$REPLY" 'spec 文件分类'

_git_notice_path_category '.github/workflows/ci.yml'
assert_equal ci "$REPLY" 'GitHub Actions 分类'

_git_notice_path_category 'pnpm-lock.yaml'
assert_equal build "$REPLY" '锁文件分类'

_git_notice_path_category 'src/auth/login.ts'
assert_status 1 "$?" '业务源码不做路径分类'

typeset -ga INFER_TEMP_DIRS
INFER_TEMP_DIRS=()

_infer_new_repo() {
  local directory
  directory="$(mktemp -d "${TMPDIR:-/tmp}/git-notice-test.XXXXXX")" || return 1
  INFER_TEMP_DIRS+=("$directory")
  command git -C "$directory" init -q
  command git -C "$directory" config user.name git-notice-test
  command git -C "$directory" config user.email git-notice@example.invalid
  REPLY="$directory"
}

_infer_write() {
  local root="$1"
  local relative_path="$2"
  local content="$3"
  command mkdir -p "${root}/${relative_path:h}"
  print -r -- "$content" > "${root}/${relative_path}"
}

_infer_new_repo
empty_repo="$REPLY"
infer_original_directory="$PWD"
cd "$empty_repo"
_git_notice_reset_cache
_git_notice_infer_type ''
assert_equal empty "$GIT_NOTICE_INFER_STATUS" '空暂存区返回 empty'
assert_equal '' "$REPLY" '空暂存区不返回默认类型'
cd "$infer_original_directory"

_infer_new_repo
docs_repo="$REPLY"
_infer_write "$docs_repo" README.md '# 文档'
command git -C "$docs_repo" add README.md
cd "$docs_repo"
_git_notice_reset_cache
_git_notice_infer_type ''
assert_equal unique "$GIT_NOTICE_INFER_STATUS" 'docs 仓库得到唯一结果'
assert_equal docs "$REPLY" '仅文档暂存推导 docs'
cd "$infer_original_directory"

_infer_new_repo
test_repo="$REPLY"
_infer_write "$test_repo" tests/login.test.ts 'export const ok = true'
command git -C "$test_repo" add tests/login.test.ts
cd "$test_repo"
_git_notice_reset_cache
_git_notice_infer_type ''
assert_equal test "$REPLY" '仅测试暂存推导 test'
cd "$infer_original_directory"

_infer_new_repo
ci_repo="$REPLY"
_infer_write "$ci_repo" .github/workflows/ci.yml 'name: ci'
command git -C "$ci_repo" add .github/workflows/ci.yml
cd "$ci_repo"
_git_notice_reset_cache
_git_notice_infer_type ''
assert_equal ci "$REPLY" '仅 CI 暂存推导 ci'
cd "$infer_original_directory"

_infer_new_repo
build_repo="$REPLY"
_infer_write "$build_repo" package.json '{"name":"fixture"}'
command git -C "$build_repo" add package.json
cd "$build_repo"
_git_notice_reset_cache
_git_notice_infer_type ''
assert_equal build "$REPLY" '仅构建文件暂存推导 build'
cd "$infer_original_directory"

_infer_new_repo
style_repo="$REPLY"
_infer_write "$style_repo" src/value.js 'export const value=1'
command git -C "$style_repo" add src/value.js
command git -C "$style_repo" commit -qm 'initial'
_infer_write "$style_repo" src/value.js 'export const value = 1'
command git -C "$style_repo" add src/value.js
cd "$style_repo"
_git_notice_reset_cache
_git_notice_infer_type ''
assert_equal style "$REPLY" '纯空白变化推导 style'
cd "$infer_original_directory"

_infer_new_repo
unknown_repo="$REPLY"
_infer_write "$unknown_repo" src/login.ts 'export const login = true'
command git -C "$unknown_repo" add src/login.ts
cd "$unknown_repo"
_git_notice_reset_cache
_git_notice_infer_type ''
assert_equal unknown "$GIT_NOTICE_INFER_STATUS" '普通源码保持未知'
assert_equal '' "$REPLY" '未知结果不返回默认类型'
cd "$infer_original_directory"

_infer_new_repo
mixed_repo="$REPLY"
_infer_write "$mixed_repo" docs/setup.md '# Setup'
_infer_write "$mixed_repo" tests/setup.test.ts 'export const ok = true'
command git -C "$mixed_repo" add docs/setup.md tests/setup.test.ts
cd "$mixed_repo"
_git_notice_reset_cache
_git_notice_infer_type ''
assert_equal unknown "$GIT_NOTICE_INFER_STATUS" '混合专用类别保持未知'
cd "$infer_original_directory"

_infer_new_repo
branch_repo="$REPLY"
_infer_write "$branch_repo" src/login.ts 'export const login = true'
command git -C "$branch_repo" add src/login.ts
command git -C "$branch_repo" checkout -qb fix/login
cd "$branch_repo"
_git_notice_reset_cache
_git_notice_infer_type ''
assert_equal fix "$REPLY" '路径未知时使用分支前缀'
_git_notice_infer_type '新增测试'
assert_equal ambiguous "$GIT_NOTICE_INFER_STATUS" '描述歧义不降级到分支'
cd "$infer_original_directory"

_infer_new_repo
cache_repo="$REPLY"
_infer_write "$cache_repo" README.md '# First'
command git -C "$cache_repo" add README.md
cd "$cache_repo"
_git_notice_reset_cache
_git_notice_infer_type ''
assert_equal docs "$REPLY" '缓存首次推导 docs'
command git commit -qm 'docs'
_infer_write "$cache_repo" tests/cache.test.ts 'export const ok = true'
command git add tests/cache.test.ts
_git_notice_infer_type ''
assert_equal test "$REPLY" '暂存 raw diff 变化使缓存失效'
cd "$infer_original_directory"

_infer_new_repo
unstaged_repo="$REPLY"
_infer_write "$unstaged_repo" README.md '# Staged'
_infer_write "$unstaged_repo" src/unstaged.ts 'export const value = 1'
command git -C "$unstaged_repo" add README.md
cd "$unstaged_repo"
_git_notice_reset_cache
_git_notice_infer_type ''
assert_equal docs "$REPLY" '未暂存源码不参与推导'
cd "$infer_original_directory"

_infer_new_repo
special_paths_repo="$REPLY"
_infer_write "$special_paths_repo" 'docs/说明.md' '# 中文文档'
_infer_write "$special_paths_repo" 'docs/space guide.md' '# Space'
newline_doc_path=$'docs/line\nbreak.md'
_infer_write "$special_paths_repo" "$newline_doc_path" '# Newline'
command git -C "$special_paths_repo" add -- \
  'docs/说明.md' \
  'docs/space guide.md' \
  "$newline_doc_path"
cd "$special_paths_repo"
_git_notice_reset_cache
_git_notice_infer_type ''
assert_equal unique "$GIT_NOTICE_INFER_STATUS" 'NUL 路径读取保持唯一类别'
assert_equal docs "$REPLY" '中文、空格和换行文档路径推导 docs'
cd "$infer_original_directory"

_infer_new_repo
recovery_repo="$REPLY"
_infer_write "$recovery_repo" README.md '# Recovery'
command git -C "$recovery_repo" add README.md
non_repo="$(mktemp -d "${TMPDIR:-/tmp}/git-notice-test.XXXXXX")"
INFER_TEMP_DIRS+=("$non_repo")
cd "$recovery_repo"
_git_notice_reset_cache
_git_notice_infer_type ''
assert_equal docs "$REPLY" '恢复场景先缓存仓库推导'
cd "$non_repo"
_git_notice_infer_type ''
assert_equal unavailable "$GIT_NOTICE_INFER_STATUS" '离开仓库后读取不可用'
cd "$recovery_repo"
_git_notice_infer_type ''
assert_equal unique "$GIT_NOTICE_INFER_STATUS" '返回原仓库后重新推导'
assert_equal docs "$REPLY" '返回原仓库后恢复 docs'

command cp .git/index .git/index.git-notice-backup
print -r -- invalid-index > .git/index
_git_notice_infer_type ''
assert_equal unavailable "$GIT_NOTICE_INFER_STATUS" '一次性 Git 读取失败返回 unavailable'
command mv -f .git/index.git-notice-backup .git/index
_git_notice_infer_type ''
assert_equal unique "$GIT_NOTICE_INFER_STATUS" '一次性 Git 读取失败后重新计算'
assert_equal docs "$REPLY" '一次性 Git 读取失败后恢复 docs'

real_git="${commands[git]}"
git_wrapper_dir="$(mktemp -d "${TMPDIR:-/tmp}/git-notice-test.XXXXXX")"
INFER_TEMP_DIRS+=("$git_wrapper_dir")
{
  print -r -- '#!/bin/zsh'
  print -r -- 'if [[ "$1" == diff && "$2" == --cached && "$3" == --name-only && "$4" == -z && "$5" == --no-ext-diff ]]; then'
  print -r -- '  exit 42'
  print -r -- 'fi'
  print -r -- 'exec "$GIT_NOTICE_TEST_REAL_GIT" "$@"'
} > "$git_wrapper_dir/git"
command chmod +x "$git_wrapper_dir/git"
infer_original_path="$PATH"
PATH="$git_wrapper_dir:$PATH"
export GIT_NOTICE_TEST_REAL_GIT="$real_git"
rehash
_git_notice_reset_cache
_git_notice_infer_type ''
assert_equal unavailable "$GIT_NOTICE_INFER_STATUS" 'name-only -z 命令失败状态不被吞掉'
PATH="$infer_original_path"
unset GIT_NOTICE_TEST_REAL_GIT
rehash
_git_notice_infer_type ''
assert_equal unique "$GIT_NOTICE_INFER_STATUS" 'name-only -z 失败后恢复时重新计算'
assert_equal docs "$REPLY" 'name-only -z 失败后恢复 docs'
cd "$infer_original_directory"

for directory in "${INFER_TEMP_DIRS[@]}"; do
  if [[ "$directory" == "${TMPDIR:-/tmp}/git-notice-test."* ]]; then
    command rm -rf -- "$directory"
  fi
done

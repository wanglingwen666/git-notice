# git-notice Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 构建一个零第三方依赖的 Zsh 插件，根据 Git 暂存区、分支名和用户描述推导 Conventional Commit 类型，并提供 Gitmoji 灰字建议、右方向键接受、原生风格 Tab 补全和回车兜底改写。

**Architecture:** 插件由纯逻辑核心、本地 Git 推导和 ZLE 适配三部分组成。核心函数通过命名空间全局变量返回多值结果，ZLE 层只负责读取和修改 `BUFFER`、`CURSOR`、`POSTDISPLAY`，所有非目标上下文都委托初始化前保存的原生 Widget。`zsh-autosuggestions` 通过可选 strategy 接入，不成为运行依赖。

**Tech Stack:** Zsh 5.9、Git、ZLE、`zsh/zpty`、`zsh/complete`

## Global Constraints

- 目标运行环境为 macOS、Zsh 5.9 和 Git。
- 运行时只依赖 Zsh 和 Git，不添加 Node.js、Python或第三方 Shell 测试框架。
- 只支持 `git commit -m "消息"`、`git commit --message "消息"`，以及 `commit` 与消息参数之间存在其他参数的形式。
- 第一版不支持 scope、多个 `-m`、`git commit -am`、`git -C`、Git 别名、单引号、无引号、紧邻参数的消息写法或 AI。
- 只读取 `git diff --cached`，不修改工作区、暂存区或 Git 配置。
- Gitmoji 使用设计规范中固定的 11 项映射。
- 改写后的命令必须再次按回车才可执行。
- 不替换系统 `_git` completion，不修改用户的全局 `zstyle`。
- 未经用户单独确认，不修改 `/Users/wanglingwen/.zshrc`。
- 设计依据：`docs/superpowers/specs/2026-07-31-git-notice-design.md`。

---

## File Map

- `git-notice.plugin.zsh`：插件入口、启停、加载和交互初始化。
- `src/core.zsh`：类型映射、命令解析、候选、格式校验与消息格式化。
- `src/infer.zsh`：关键词、路径、分支和暂存区推导及缓存。
- `src/widgets.zsh`：建议计算、命令改写、ZLE Widget、Tab completion 与渲染兼容。
- `tests/run.zsh`：无依赖测试运行器和断言。
- `tests/core_test.zsh`：核心纯逻辑测试。
- `tests/infer_test.zsh`：临时 Git 仓库中的本地推导测试。
- `tests/widgets_test.zsh`：缓冲区改写、Widget 委托和 `zpty` 交互测试。
- `README.md`：安装、使用、规则、兼容和卸载说明。

---

### Task 1: Commit Message 核心模型与命令解析

**Files:**
- Create: `tests/run.zsh`
- Create: `tests/core_test.zsh`
- Create: `src/core.zsh`
- Create: `git-notice.plugin.zsh`

**Interfaces:**
- Produces: `GIT_NOTICE_TYPES`、`GIT_NOTICE_EMOJI`。
- Produces: `_git_notice_parse_buffer <buffer> <cursor>`，设置 `GIT_NOTICE_PARSE_BEFORE`、`GIT_NOTICE_PARSE_MESSAGE`、`GIT_NOTICE_PARSE_AFTER`、`GIT_NOTICE_PARSE_CLOSED`、`GIT_NOTICE_PARSE_CURSOR_IN_MESSAGE`。
- Produces: `_git_notice_candidates <prefix>`，设置数组 `reply`。
- Produces: `_git_notice_expected_prefix_type <message>`，设置 `REPLY` 和 `GIT_NOTICE_MESSAGE_SUBJECT`。
- Produces: `_git_notice_is_complete_message <message>`、`_git_notice_has_conventional_prefix <message>`。
- Produces: `_git_notice_format_message <type> <subject>`，设置 `REPLY`。

- [ ] **Step 1: 写入失败的核心测试和测试运行器**

Create `tests/run.zsh`:

```zsh
#!/usr/bin/env zsh

emulate -L zsh
setopt local_options pipe_fail

typeset -gi TEST_ASSERTIONS=0
typeset -gi TEST_FAILURES=0
typeset -gr TEST_ROOT="${0:A:h:h}"

assert_equal() {
  local expected="$1"
  local actual="$2"
  local label="$3"
  (( TEST_ASSERTIONS += 1 ))
  if [[ "$actual" == "$expected" ]]; then
    print -r -- "ok ${TEST_ASSERTIONS} - ${label}"
  else
    print -u2 -r -- "not ok ${TEST_ASSERTIONS} - ${label}"
    print -u2 -r -- "  expected: ${(qqq)expected}"
    print -u2 -r -- "  actual:   ${(qqq)actual}"
    (( TEST_FAILURES += 1 ))
  fi
}

assert_status() {
  local expected="$1"
  local actual="$2"
  local label="$3"
  assert_equal "$expected" "$actual" "$label"
}

for test_file in "${0:A:h}"/*_test.zsh(N); do
  source "$test_file"
done

print -r -- "1..${TEST_ASSERTIONS}"
if (( TEST_FAILURES > 0 )); then
  print -u2 -r -- "${TEST_FAILURES} assertion(s) failed"
  exit 1
fi
```

Create `tests/core_test.zsh`:

```zsh
source "$TEST_ROOT/src/core.zsh"

assert_equal \
  'feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert' \
  "${(j:|:)GIT_NOTICE_TYPES}" \
  '固定 Conventional Commit 类型顺序'

assert_equal ':sparkles:' "${GIT_NOTICE_EMOJI[feat]}" 'feat 映射 sparkles'
assert_equal ':bug:' "${GIT_NOTICE_EMOJI[fix]}" 'fix 映射 bug'
assert_equal ':memo:' "${GIT_NOTICE_EMOJI[docs]}" 'docs 映射 memo'
assert_equal ':art:' "${GIT_NOTICE_EMOJI[style]}" 'style 映射 art'
assert_equal ':recycle:' "${GIT_NOTICE_EMOJI[refactor]}" 'refactor 映射 recycle'
assert_equal ':zap:' "${GIT_NOTICE_EMOJI[perf]}" 'perf 映射 zap'
assert_equal ':white_check_mark:' "${GIT_NOTICE_EMOJI[test]}" 'test 映射 white_check_mark'
assert_equal ':hammer_and_wrench:' "${GIT_NOTICE_EMOJI[build]}" 'build 映射 hammer_and_wrench'
assert_equal ':construction_worker:' "${GIT_NOTICE_EMOJI[ci]}" 'ci 映射 construction_worker'
assert_equal ':package:' "${GIT_NOTICE_EMOJI[chore]}" 'chore 映射 package'
assert_equal ':rewind:' "${GIT_NOTICE_EMOJI[revert]}" 'revert 映射 rewind'

buffer='git commit -m "f'
_git_notice_parse_buffer "$buffer" "${#buffer}"
parse_status=$?
assert_status 0 "$parse_status" '解析未闭合的 -m 双引号'
assert_equal 'git commit -m "' "$GIT_NOTICE_PARSE_BEFORE" '保留消息前缀'
assert_equal 'f' "$GIT_NOTICE_PARSE_MESSAGE" '提取未闭合消息'
assert_equal '' "$GIT_NOTICE_PARSE_AFTER" '未闭合消息没有尾部'
assert_equal 0 "$GIT_NOTICE_PARSE_CLOSED" '标记未闭合消息'
assert_equal 1 "$GIT_NOTICE_PARSE_CURSOR_IN_MESSAGE" '识别消息内光标'

buffer='git commit --no-verify --message "修复登录" --quiet'
_git_notice_parse_buffer "$buffer" "${#buffer}"
parse_status=$?
assert_status 0 "$parse_status" '解析 --message 及后置参数'
assert_equal '修复登录' "$GIT_NOTICE_PARSE_MESSAGE" '提取闭合消息'
assert_equal '" --quiet' "$GIT_NOTICE_PARSE_AFTER" '保留闭合引号和后置参数'
assert_equal 1 "$GIT_NOTICE_PARSE_CLOSED" '标记闭合消息'

buffer='git commit -am "修复登录"'
_git_notice_parse_buffer "$buffer" "${#buffer}"
assert_status 1 "$?" '拒绝 git commit -am'

buffer='git tag -m "v1.0.0"'
_git_notice_parse_buffer "$buffer" "${#buffer}"
assert_status 1 "$?" '不接管其他 Git 子命令'

buffer="git commit -m '修复登录'"
_git_notice_parse_buffer "$buffer" "${#buffer}"
assert_status 1 "$?" '拒绝单引号消息'

buffer='git commit -m 修复登录'
_git_notice_parse_buffer "$buffer" "${#buffer}"
assert_status 1 "$?" '拒绝无引号消息'

buffer='git commit -m"修复登录"'
_git_notice_parse_buffer "$buffer" "${#buffer}"
assert_status 1 "$?" '拒绝紧邻的 -m 消息'

buffer='git commit --message="修复登录"'
_git_notice_parse_buffer "$buffer" "${#buffer}"
assert_status 1 "$?" '拒绝等号形式的 --message'

buffer='git commit -m "标题" -m "正文"'
_git_notice_parse_buffer "$buffer" "${#buffer}"
assert_status 1 "$?" '拒绝多个消息参数'

_git_notice_candidates 'f'
assert_equal \
  'feat: :sparkles: |fix: :bug: ' \
  "${(j:|:)reply}" \
  'f 返回 feat 和 fix'

_git_notice_candidates 'fi'
assert_equal 'fix: :bug: ' "${(j:|:)reply}" 'fi 唯一补全 fix'

_git_notice_candidates ''
assert_equal 11 "${#reply}" '空前缀返回全部 11 个类型'

_git_notice_format_message fix '修复登录状态'
assert_equal 'fix: :bug: 修复登录状态' "$REPLY" '格式化完整消息'

_git_notice_format_message unknown '内容'
assert_status 1 "$?" '拒绝白名单外类型'

_git_notice_is_complete_message 'fix: :bug: 修复登录状态'
assert_status 0 "$?" '接受完整消息'

_git_notice_is_complete_message 'fix: :bug: '
assert_status 1 "$?" '拒绝空描述'

_git_notice_is_complete_message 'fix: :sparkles: 修复登录状态'
assert_status 1 "$?" '拒绝类型与 Gitmoji 不一致'

_git_notice_expected_prefix_type 'feat: :sparkles: 新增导出'
assert_status 0 "$?" '识别合法前缀'
assert_equal feat "$REPLY" '返回合法前缀类型'
assert_equal '新增导出' "$GIT_NOTICE_MESSAGE_SUBJECT" '返回合法前缀描述'

_git_notice_has_conventional_prefix 'fix: :sparkles: 用户主动输入'
assert_status 0 "$?" '识别已有 Conventional 前缀'
```

- [ ] **Step 2: 运行测试并确认失败**

Run:

```bash
zsh tests/run.zsh
```

Expected: FAIL，输出包含 `no such file or directory: /Users/wanglingwen/AI-creator/git-notice/src/core.zsh`。

- [ ] **Step 3: 实现核心映射、解析、候选与格式化**

Create `src/core.zsh`:

```zsh
typeset -ga GIT_NOTICE_TYPES
GIT_NOTICE_TYPES=(
  feat
  fix
  docs
  style
  refactor
  perf
  test
  build
  ci
  chore
  revert
)

typeset -gA GIT_NOTICE_EMOJI
GIT_NOTICE_EMOJI=(
  feat ':sparkles:'
  fix ':bug:'
  docs ':memo:'
  style ':art:'
  refactor ':recycle:'
  perf ':zap:'
  test ':white_check_mark:'
  build ':hammer_and_wrench:'
  ci ':construction_worker:'
  chore ':package:'
  revert ':rewind:'
)

_git_notice_parse_buffer() {
  emulate -L zsh
  setopt local_options extended_glob

  local buffer="$1"
  local -i cursor="${2:-${#1}}"
  local -a words
  words=("${(@z)buffer}")

  (( ${#words} >= 4 )) || return 1
  [[ "${words[1]}" == git && "${words[2]}" == commit ]] || return 1

  local -i index option_index=0 option_count=0
  for (( index = 3; index <= ${#words}; index += 1 )); do
    case "${words[index]}" in
      (-a|-am|-ma|--all)
        return 1
        ;;
      (-m|--message)
        (( option_count += 1 ))
        option_index=$index
        ;;
    esac
  done

  (( option_count == 1 && option_index < ${#words} )) || return 1
  [[ "${words[option_index + 1]}" == \"* ]] || return 1

  local option="${words[option_index]}"
  local expression="(^|[[:space:]])${option}[[:space:]]+\""
  [[ "$buffer" =~ $expression ]] || return 1

  local -i opening_end=$MEND
  local -i closing_index=0
  local -i escaped=0
  local character

  for (( index = opening_end + 1; index <= ${#buffer}; index += 1 )); do
    character="${buffer[index]}"
    if (( escaped )); then
      escaped=0
      continue
    fi
    if [[ "$character" == \\ ]]; then
      escaped=1
      continue
    fi
    if [[ "$character" == '"' ]]; then
      closing_index=$index
      break
    fi
  done

  typeset -g GIT_NOTICE_PARSE_BEFORE="${buffer[1,opening_end]}"
  typeset -g GIT_NOTICE_PARSE_MESSAGE
  typeset -g GIT_NOTICE_PARSE_AFTER
  typeset -gi GIT_NOTICE_PARSE_CLOSED=0
  typeset -gi GIT_NOTICE_PARSE_CURSOR_IN_MESSAGE=0

  if (( closing_index > 0 )); then
    GIT_NOTICE_PARSE_MESSAGE="${buffer[opening_end + 1,closing_index - 1]}"
    GIT_NOTICE_PARSE_AFTER="${buffer[closing_index,-1]}"
    GIT_NOTICE_PARSE_CLOSED=1
    if (( cursor >= opening_end && cursor <= closing_index - 1 )); then
      GIT_NOTICE_PARSE_CURSOR_IN_MESSAGE=1
    fi
  else
    GIT_NOTICE_PARSE_MESSAGE="${buffer[opening_end + 1,-1]}"
    GIT_NOTICE_PARSE_AFTER=''
    if (( cursor >= opening_end && cursor <= ${#buffer} )); then
      GIT_NOTICE_PARSE_CURSOR_IN_MESSAGE=1
    fi
  fi
}

_git_notice_candidates() {
  emulate -L zsh
  setopt local_options extended_glob

  local prefix="$1"
  typeset -ga reply
  reply=()

  [[ -z "$prefix" || "$prefix" == [a-z]## ]] || return 1

  local type
  for type in "${GIT_NOTICE_TYPES[@]}"; do
    if [[ "$type" == "$prefix"* ]]; then
      reply+=("${type}: ${GIT_NOTICE_EMOJI[$type]} ")
    fi
  done

  (( ${#reply} > 0 ))
}

_git_notice_expected_prefix_type() {
  emulate -L zsh

  local message="$1"
  local type prefix
  typeset -g REPLY=''
  typeset -g GIT_NOTICE_MESSAGE_SUBJECT=''

  for type in "${GIT_NOTICE_TYPES[@]}"; do
    prefix="${type}: ${GIT_NOTICE_EMOJI[$type]} "
    if [[ "$message" == "$prefix"* ]]; then
      REPLY="$type"
      GIT_NOTICE_MESSAGE_SUBJECT="${message#"$prefix"}"
      return 0
    fi
  done

  return 1
}

_git_notice_is_complete_message() {
  _git_notice_expected_prefix_type "$1" || return 1
  [[ -n "${GIT_NOTICE_MESSAGE_SUBJECT//[[:space:]]/}" ]]
}

_git_notice_has_conventional_prefix() {
  emulate -L zsh

  local message="$1"
  local type
  for type in "${GIT_NOTICE_TYPES[@]}"; do
    [[ "$message" == "${type}:"* ]] && return 0
  done
  return 1
}

_git_notice_format_message() {
  emulate -L zsh

  local type="$1"
  local subject="$2"
  [[ -n "${GIT_NOTICE_EMOJI[$type]-}" ]] || return 1
  typeset -g REPLY="${type}: ${GIT_NOTICE_EMOJI[$type]} ${subject}"
}
```

Create the initial `git-notice.plugin.zsh`:

```zsh
typeset -gr GIT_NOTICE_ROOT="${${(%):-%N}:A:h}"
source "${GIT_NOTICE_ROOT}/src/core.zsh"
```

- [ ] **Step 4: 运行核心测试并确认通过**

Run:

```bash
zsh tests/run.zsh
zsh -n git-notice.plugin.zsh src/core.zsh tests/run.zsh tests/core_test.zsh
```

Expected: 全部断言输出 `ok`，结尾为 `1..41`；语法检查退出码为 `0`。

- [ ] **Step 5: 提交核心模型**

```bash
git add git-notice.plugin.zsh src/core.zsh tests/run.zsh tests/core_test.zsh
git commit -m "feat: :sparkles: add commit message core"
```

---

### Task 2: 纯本地 Git 类型推导

**Files:**
- Create: `src/infer.zsh`
- Create: `tests/infer_test.zsh`
- Modify: `git-notice.plugin.zsh`

**Interfaces:**
- Consumes: `GIT_NOTICE_TYPES`、`GIT_NOTICE_EMOJI`。
- Produces: `_git_notice_subject_types <subject>`，设置数组 `reply`。
- Produces: `_git_notice_branch_type <branch>`、`_git_notice_path_category <path>`，设置 `REPLY`。
- Produces: `_git_notice_infer_type <subject>`，设置 `REPLY` 与 `GIT_NOTICE_INFER_STATUS`，状态值为 `unique`、`ambiguous`、`unknown`、`empty` 或 `unavailable`。
- Produces: `_git_notice_reset_cache`。

- [ ] **Step 1: 写入本地推导失败测试**

Create `tests/infer_test.zsh`:

```zsh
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

for directory in "${INFER_TEMP_DIRS[@]}"; do
  if [[ "$directory" == "${TMPDIR:-/tmp}/git-notice-test."* ]]; then
    command rm -rf -- "$directory"
  fi
done
```

- [ ] **Step 2: 运行测试并确认缺少推导实现**

Run:

```bash
zsh tests/run.zsh
```

Expected: FAIL，输出包含 `no such file or directory: /Users/wanglingwen/AI-creator/git-notice/src/infer.zsh`。

- [ ] **Step 3: 实现关键词、路径、分支和 Git 暂存区推导**

Create `src/infer.zsh`:

```zsh
typeset -g GIT_NOTICE_CACHE_ROOT=''
typeset -g GIT_NOTICE_CACHE_BRANCH=''
typeset -g GIT_NOTICE_CACHE_RAW=''
typeset -g GIT_NOTICE_CACHE_TYPE=''
typeset -g GIT_NOTICE_CACHE_STATUS=''
typeset -g GIT_NOTICE_INFER_STATUS=''

_git_notice_subject_types() {
  emulate -L zsh

  local subject="$1"
  local lower="${(L)subject}"
  local expression
  typeset -ga reply
  reply=()

  expression='(^|[^[:alnum:]_])(add|implement)[[:space:]]+feature([^[:alnum:]_]|$)'
  if [[ "$subject" == *新增* || "$subject" == *新功能* || "$subject" == *实现新功能* || "$lower" =~ $expression ]]; then
    reply+=(feat)
  fi

  expression='(^|[^[:alnum:]_])(bug|fix)([^[:alnum:]_]|$)'
  if [[ "$subject" == *修复* || "$subject" == *解决错误* || "$subject" == *解决异常* || "$lower" =~ $expression ]]; then
    reply+=(fix)
  fi

  expression='(^|[^[:alnum:]_])(readme|documentation|docs)([^[:alnum:]_]|$)'
  if [[ "$subject" == *文档* || "$lower" =~ $expression ]]; then
    reply+=(docs)
  fi

  expression='(^|[^[:alnum:]_])(formatting|format[[:space:]]+code)([^[:alnum:]_]|$)'
  if [[ "$subject" == *格式化* || "$subject" == *代码格式* || "$subject" == *空白* || "$lower" =~ $expression ]]; then
    reply+=(style)
  fi

  expression='(^|[^[:alnum:]_])refactor([^[:alnum:]_]|$)'
  if [[ "$subject" == *重构* || "$lower" =~ $expression ]]; then
    reply+=(refactor)
  fi

  expression='(^|[^[:alnum:]_])(performance|speed[[:space:]]+up)([^[:alnum:]_]|$)'
  if [[ "$subject" == *性能* || "$subject" == *提速* || "$subject" == *降低耗时* || "$lower" =~ $expression ]]; then
    reply+=(perf)
  fi

  expression='(^|[^[:alnum:]_])test([^[:alnum:]_]|$)'
  if [[ "$subject" == *测试* || "$lower" =~ $expression ]]; then
    reply+=(test)
  fi

  expression='(^|[^[:alnum:]_])(build|dependency|deps)([^[:alnum:]_]|$)'
  if [[ "$subject" == *构建* || "$subject" == *依赖* || "$lower" =~ $expression ]]; then
    reply+=(build)
  fi

  expression='(^|[^[:alnum:]_])(ci|workflow|pipeline)([^[:alnum:]_]|$)'
  if [[ "$subject" == *持续集成* || "$subject" == *流水线* || "$lower" =~ $expression ]]; then
    reply+=(ci)
  fi

  expression='(^|[^[:alnum:]_])(chore|maintenance)([^[:alnum:]_]|$)'
  if [[ "$subject" == *维护* || "$subject" == *杂项* || "$lower" =~ $expression ]]; then
    reply+=(chore)
  fi

  expression='(^|[^[:alnum:]_])(revert|rollback)([^[:alnum:]_]|$)'
  if [[ "$subject" == *回滚* || "$subject" == *撤销* || "$lower" =~ $expression ]]; then
    reply+=(revert)
  fi

  reply=("${(@u)reply}")
}

_git_notice_branch_type() {
  emulate -L zsh

  local branch="${(L)1}"
  typeset -g REPLY=''
  case "$branch" in
    (feat/*|feat-*|feature/*|feature-*) REPLY=feat ;;
    (fix/*|fix-*|bugfix/*|bugfix-*|hotfix/*|hotfix-*) REPLY=fix ;;
    (docs/*|docs-*) REPLY=docs ;;
    (style/*|style-*) REPLY=style ;;
    (refactor/*|refactor-*) REPLY=refactor ;;
    (perf/*|perf-*) REPLY=perf ;;
    (test/*|test-*) REPLY=test ;;
    (build/*|build-*) REPLY=build ;;
    (ci/*|ci-*) REPLY=ci ;;
    (chore/*|chore-*) REPLY=chore ;;
    (revert/*|revert-*) REPLY=revert ;;
    (*) return 1 ;;
  esac
}

_git_notice_path_category() {
  emulate -L zsh
  setopt local_options extended_glob

  local relative_path="$1"
  local base="${relative_path:t}"
  typeset -g REPLY=''

  if [[ "$relative_path" == docs/* || "$relative_path" == doc/* || "$base" == README* || "$base" == CHANGELOG* || "$base" == *.md || "$base" == *.mdx ]]; then
    REPLY=docs
    return 0
  fi

  if [[ "$relative_path" == test/* || "$relative_path" == tests/* || "$relative_path" == __tests__/* || "$relative_path" == */test/* || "$relative_path" == */tests/* || "$relative_path" == */__tests__/* || "$base" == *.test.* || "$base" == *.spec.* ]]; then
    REPLY=test
    return 0
  fi

  if [[ "$relative_path" == .github/workflows/* || "$relative_path" == .circleci/* || "$base" == .gitlab-ci.yml || "$base" == Jenkinsfile || "$base" == azure-pipelines.yml ]]; then
    REPLY=ci
    return 0
  fi

  case "$base" in
    (package.json|package-lock.json|npm-shrinkwrap.json|yarn.lock|pnpm-lock.yaml|bun.lock|bun.lockb|Cargo.toml|Cargo.lock|go.mod|go.sum|pom.xml|build.gradle|build.gradle.kts|gradle.properties|Gemfile|Gemfile.lock|requirements.txt|requirements-dev.txt|pyproject.toml|poetry.lock|Pipfile|Pipfile.lock|Makefile|CMakeLists.txt|Dockerfile|docker-compose.yml|docker-compose.yaml)
      REPLY=build
      return 0
      ;;
  esac

  if [[ "$relative_path" == gradle/* || "$base" == vite.config.* || "$base" == webpack.config.* || "$base" == rollup.config.* ]]; then
    REPLY=build
    return 0
  fi

  return 1
}

_git_notice_infer_paths() {
  emulate -L zsh

  local expected=''
  local relative_path category
  typeset -g REPLY=''

  (( $# > 0 )) || return 1
  for relative_path in "$@"; do
    _git_notice_path_category "$relative_path" || return 1
    category="$REPLY"
    if [[ -z "$expected" ]]; then
      expected="$category"
    elif [[ "$category" != "$expected" ]]; then
      return 1
    fi
  done

  REPLY="$expected"
  [[ -n "$REPLY" ]]
}

_git_notice_reset_cache() {
  GIT_NOTICE_CACHE_ROOT=''
  GIT_NOTICE_CACHE_BRANCH=''
  GIT_NOTICE_CACHE_RAW=''
  GIT_NOTICE_CACHE_TYPE=''
  GIT_NOTICE_CACHE_STATUS=''
}

_git_notice_repository_inference() {
  emulate -L zsh

  local root branch raw
  root="$(command git rev-parse --show-toplevel 2>/dev/null)" || {
    GIT_NOTICE_CACHE_STATUS=unavailable
    GIT_NOTICE_CACHE_TYPE=''
    return 0
  }

  raw="$(command git diff --cached --raw --no-ext-diff 2>/dev/null)" || {
    GIT_NOTICE_CACHE_STATUS=unavailable
    GIT_NOTICE_CACHE_TYPE=''
    return 0
  }

  branch="$(command git symbolic-ref --quiet --short HEAD 2>/dev/null)" || branch=''

  if [[ "$root" == "$GIT_NOTICE_CACHE_ROOT" && "$branch" == "$GIT_NOTICE_CACHE_BRANCH" && "$raw" == "$GIT_NOTICE_CACHE_RAW" && -n "$GIT_NOTICE_CACHE_STATUS" ]]; then
    return 0
  fi

  GIT_NOTICE_CACHE_ROOT="$root"
  GIT_NOTICE_CACHE_BRANCH="$branch"
  GIT_NOTICE_CACHE_RAW="$raw"
  GIT_NOTICE_CACHE_TYPE=''

  if [[ -z "$raw" ]]; then
    GIT_NOTICE_CACHE_STATUS=empty
    return 0
  fi

  command git diff --cached --no-ext-diff -w --quiet
  local -i whitespace_status=$?
  if (( whitespace_status == 0 )); then
    GIT_NOTICE_CACHE_TYPE=style
    GIT_NOTICE_CACHE_STATUS=unique
    return 0
  elif (( whitespace_status > 1 )); then
    GIT_NOTICE_CACHE_STATUS=unavailable
    return 0
  fi

  local names
  names="$(command git diff --cached --name-only --no-ext-diff 2>/dev/null)" || {
    GIT_NOTICE_CACHE_STATUS=unavailable
    return 0
  }
  local -a paths
  paths=("${(@f)names}")

  if _git_notice_infer_paths "${paths[@]}"; then
    GIT_NOTICE_CACHE_TYPE="$REPLY"
    GIT_NOTICE_CACHE_STATUS=unique
    return 0
  fi

  if _git_notice_branch_type "$branch"; then
    GIT_NOTICE_CACHE_TYPE="$REPLY"
    GIT_NOTICE_CACHE_STATUS=unique
    return 0
  fi

  GIT_NOTICE_CACHE_STATUS=unknown
}

_git_notice_infer_type() {
  emulate -L zsh

  local subject="$1"
  typeset -g REPLY=''
  typeset -g GIT_NOTICE_INFER_STATUS=''

  _git_notice_repository_inference
  if [[ "$GIT_NOTICE_CACHE_STATUS" == empty || "$GIT_NOTICE_CACHE_STATUS" == unavailable ]]; then
    GIT_NOTICE_INFER_STATUS="$GIT_NOTICE_CACHE_STATUS"
    return 0
  fi

  _git_notice_subject_types "$subject"
  if (( ${#reply} > 1 )); then
    GIT_NOTICE_INFER_STATUS=ambiguous
    return 0
  elif (( ${#reply} == 1 )); then
    REPLY="${reply[1]}"
    GIT_NOTICE_INFER_STATUS=unique
    return 0
  fi

  REPLY="$GIT_NOTICE_CACHE_TYPE"
  GIT_NOTICE_INFER_STATUS="$GIT_NOTICE_CACHE_STATUS"
}
```

Modify `git-notice.plugin.zsh`:

```zsh
typeset -gr GIT_NOTICE_ROOT="${${(%):-%N}:A:h}"
source "${GIT_NOTICE_ROOT}/src/core.zsh"
source "${GIT_NOTICE_ROOT}/src/infer.zsh"
```

- [ ] **Step 4: 运行推导测试并确认通过**

Run:

```bash
zsh tests/run.zsh
zsh -n src/infer.zsh tests/infer_test.zsh git-notice.plugin.zsh
```

Expected: 所有核心和推导断言通过；语法检查退出码为 `0`。

- [ ] **Step 5: 提交本地推导**

```bash
git add git-notice.plugin.zsh src/infer.zsh tests/infer_test.zsh
git commit -m "feat: :sparkles: add local type inference"
```

---

### Task 3: 灰字建议与回车改写纯逻辑

**Files:**
- Create: `src/widgets.zsh`
- Create: `tests/widgets_test.zsh`
- Modify: `git-notice.plugin.zsh`

**Interfaces:**
- Consumes: Task 1 的解析、候选和格式化函数。
- Consumes: Task 2 的 `_git_notice_infer_type`。
- Produces: `_git_notice_suggestion_for_buffer <buffer> <cursor>`，设置 `REPLY` 为完整建议命令行。
- Produces: `_git_notice_rewrite_command <buffer> <cursor>`，设置 `REPLY` 与 `GIT_NOTICE_REWRITE_STATUS`；状态为 `rewritten`、`complete`、`incomplete`、`ambiguous` 或 `delegate`。

- [ ] **Step 1: 写入建议和改写失败测试**

Create `tests/widgets_test.zsh`:

```zsh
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

buffer='git commit -m "fix: :bug: "'
_git_notice_rewrite_command "$buffer" "${#buffer}"
assert_equal incomplete "$GIT_NOTICE_REWRITE_STATUS" '空描述阻止提交'

buffer='git commit -m "fix: :sparkles: 用户主动输入"'
_git_notice_rewrite_command "$buffer" "${#buffer}"
assert_equal delegate "$GIT_NOTICE_REWRITE_STATUS" '不纠正用户主动输入的不同 Gitmoji'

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
```

- [ ] **Step 2: 运行测试并确认缺少 Widget 纯逻辑**

Run:

```bash
zsh tests/run.zsh
```

Expected: FAIL，输出包含 `no such file or directory: /Users/wanglingwen/AI-creator/git-notice/src/widgets.zsh`。

- [ ] **Step 3: 实现建议计算和回车改写状态机**

Create `src/widgets.zsh`:

```zsh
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
  local type formatted
  typeset -g REPLY="$buffer"
  typeset -g GIT_NOTICE_REWRITE_STATUS=delegate

  _git_notice_parse_buffer "$buffer" "$cursor" || return 0

  if _git_notice_is_complete_message "$GIT_NOTICE_PARSE_MESSAGE"; then
    GIT_NOTICE_REWRITE_STATUS=complete
    return 0
  fi

  if _git_notice_expected_prefix_type "$GIT_NOTICE_PARSE_MESSAGE"; then
    if [[ -z "${GIT_NOTICE_MESSAGE_SUBJECT//[[:space:]]/}" ]]; then
      GIT_NOTICE_REWRITE_STATUS=incomplete
    fi
    return 0
  fi

  if _git_notice_has_conventional_prefix "$GIT_NOTICE_PARSE_MESSAGE"; then
    return 0
  fi

  _git_notice_infer_type "$GIT_NOTICE_PARSE_MESSAGE"
  case "$GIT_NOTICE_INFER_STATUS" in
    (unique)
      type="$REPLY"
      _git_notice_format_message "$type" "$GIT_NOTICE_PARSE_MESSAGE" || return 0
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
}
```

Modify `git-notice.plugin.zsh`:

```zsh
typeset -gr GIT_NOTICE_ROOT="${${(%):-%N}:A:h}"
source "${GIT_NOTICE_ROOT}/src/core.zsh"
source "${GIT_NOTICE_ROOT}/src/infer.zsh"
source "${GIT_NOTICE_ROOT}/src/widgets.zsh"
```

- [ ] **Step 4: 运行建议与改写测试并确认通过**

Run:

```bash
zsh tests/run.zsh
zsh -n src/widgets.zsh tests/widgets_test.zsh git-notice.plugin.zsh
```

Expected: 所有断言通过；语法检查退出码为 `0`。

- [ ] **Step 5: 提交建议和改写引擎**

```bash
git add git-notice.plugin.zsh src/widgets.zsh tests/widgets_test.zsh
git commit -m "feat: :sparkles: add suggestion and rewrite engine"
```

---

### Task 4: ZLE 灰字、右方向键、Tab 和回车 Widget

**Files:**
- Modify: `src/widgets.zsh`
- Modify: `tests/widgets_test.zsh`
- Modify: `git-notice.plugin.zsh`

**Interfaces:**
- Consumes: `_git_notice_suggestion_for_buffer` 和 `_git_notice_rewrite_command`。
- Produces: `_git_notice_init_widgets`、`_git_notice_line_pre_redraw`、`_git_notice_forward_char`、`_git_notice_tab_widget`、`_git_notice_completion`、`_git_notice_accept_line`。
- Produces: `_git_notice_init`，仅在交互 Shell 中注册 Widget 和 hook。

- [ ] **Step 1: 添加 ZLE 委托和交互失败测试**

Append to `tests/widgets_test.zsh` before its temporary-directory cleanup loop:

```zsh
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
zpty -e git_notice_completion_zsh zsh -dfi
zpty -w git_notice_completion_zsh "cd ${(q)widget_repo}; PS1='GIT_NOTICE_READY> '; source ${(q)TEST_ROOT}/git-notice.plugin.zsh"
typeset zpty_output
zpty -r -m git_notice_completion_zsh zpty_output '*GIT_NOTICE_READY> *'
zpty -wn git_notice_completion_zsh 'git commit -m "f'
zpty -wn git_notice_completion_zsh $'\t'
zpty -wn git_notice_completion_zsh $'\x03'
zpty -r -m git_notice_completion_zsh zpty_output '*GIT_NOTICE_READY> *'
[[ "$zpty_output" == *feat* ]]
assert_status 0 "$?" 'zpty Tab 输出包含 feat'
[[ "$zpty_output" == *fix* ]]
assert_status 0 "$?" 'zpty Tab 输出包含 fix'

zpty -wn git_notice_completion_zsh 'git commit -m "fe'
zpty -wn git_notice_completion_zsh $'\t'
zpty -wn git_notice_completion_zsh $'\x03'
zpty -r -m git_notice_completion_zsh zpty_output '*GIT_NOTICE_READY> *'
[[ "$zpty_output" == *'feat: :sparkles:'* ]]
assert_status 0 "$?" 'zpty fe Tab 唯一补全 feat'

zpty -wn git_notice_completion_zsh 'git commit -m "fi'
zpty -wn git_notice_completion_zsh $'\t'
zpty -wn git_notice_completion_zsh $'\x03'
zpty -r -m git_notice_completion_zsh zpty_output '*GIT_NOTICE_READY> *'
[[ "$zpty_output" == *'fix: :bug:'* ]]
assert_status 0 "$?" 'zpty fi Tab 唯一补全 fix'
zpty -d git_notice_completion_zsh
```

- [ ] **Step 2: 运行测试并确认缺少 ZLE 函数**

Run:

```bash
zsh tests/run.zsh
```

Expected: FAIL，至少包含 `_git_notice_forward_char: command not found`。

- [ ] **Step 3: 实现 ZLE 渲染、按键委托和原生风格 completion**

Append to `src/widgets.zsh`:

```zsh
typeset -gi GIT_NOTICE_ENABLED=1
typeset -gi GIT_NOTICE_WIDGETS_INITIALIZED=0
typeset -g GIT_NOTICE_RENDERER=standalone
typeset -g GIT_NOTICE_ACTIVE_SUGGESTION=''
typeset -g GIT_NOTICE_LAST_BUFFER=''
typeset -gi GIT_NOTICE_LAST_CURSOR=-1
typeset -g GIT_NOTICE_LAST_FULL_SUGGESTION=''
typeset -g GIT_NOTICE_HIGHLIGHT_STYLE="${GIT_NOTICE_HIGHLIGHT_STYLE:-fg=8}"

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

_git_notice_forward_char() {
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

  zle git-notice-orig-forward-char
}

_git_notice_tab_applicable() {
  emulate -L zsh
  setopt local_options extended_glob

  _git_notice_parse_buffer "$BUFFER" "$CURSOR" || return 1
  (( GIT_NOTICE_PARSE_CURSOR_IN_MESSAGE )) || return 1
  (( CURSOR == ${#BUFFER} )) || return 1
  (( ! GIT_NOTICE_PARSE_CLOSED )) || return 1
  [[ -z "$GIT_NOTICE_PARSE_MESSAGE" || "$GIT_NOTICE_PARSE_MESSAGE" == [a-z]## ]] || return 1
  _git_notice_candidates "$GIT_NOTICE_PARSE_MESSAGE"
}

_git_notice_completion() {
  emulate -L zsh

  _git_notice_parse_buffer "$BUFFER" "$CURSOR" || return 1
  _git_notice_candidates "$GIT_NOTICE_PARSE_MESSAGE" || return 1

  local -a values descriptions
  local value type
  values=()
  descriptions=()
  for value in "${reply[@]}"; do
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
      GIT_NOTICE_LAST_BUFFER=''
      GIT_NOTICE_LAST_CURSOR=-1
      GIT_NOTICE_LAST_FULL_SUGGESTION=''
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
  GIT_NOTICE_LAST_BUFFER=''
  GIT_NOTICE_LAST_CURSOR=-1
  GIT_NOTICE_LAST_FULL_SUGGESTION=''
  GIT_NOTICE_ACTIVE_SUGGESTION=''
}

_git_notice_init_widgets() {
  (( GIT_NOTICE_WIDGETS_INITIALIZED )) && return 0

  zmodload zsh/complete || return 1
  autoload -Uz add-zle-hook-widget

  zle -A forward-char git-notice-orig-forward-char
  zle -N forward-char _git_notice_forward_char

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
```

Replace `git-notice.plugin.zsh` with:

```zsh
typeset -gr GIT_NOTICE_ROOT="${${(%):-%N}:A:h}"
source "${GIT_NOTICE_ROOT}/src/core.zsh"
source "${GIT_NOTICE_ROOT}/src/infer.zsh"
source "${GIT_NOTICE_ROOT}/src/widgets.zsh"

_git_notice_init() {
  [[ -o interactive ]] || return 0
  _git_notice_init_widgets
}

_git_notice_init
```

- [ ] **Step 4: 运行 ZLE 单元和 zpty 交互测试**

Run:

```bash
zsh tests/run.zsh
zsh -n git-notice.plugin.zsh src/widgets.zsh tests/widgets_test.zsh
```

Expected: 所有断言通过；`zpty` 断言同时找到 `feat` 和 `fix`；语法检查退出码为 `0`。

- [ ] **Step 5: 提交 ZLE 交互**

```bash
git add git-notice.plugin.zsh src/widgets.zsh tests/widgets_test.zsh
git commit -m "feat: :sparkles: add ZLE completion widgets"
```

---

### Task 5: 启停、重复加载与 zsh-autosuggestions 兼容

**Files:**
- Modify: `src/widgets.zsh`
- Modify: `tests/widgets_test.zsh`
- Modify: `git-notice.plugin.zsh`

**Interfaces:**
- Produces: `git-notice-enable`、`git-notice-disable`。
- Produces: `_zsh_autosuggest_strategy_git_notice <buffer>`。
- Produces: `_git_notice_configure_renderer`，将 `GIT_NOTICE_RENDERER` 设置为 `standalone` 或 `zsh-autosuggestions`。
- Produces: `_git_notice_precmd`，在两种加载顺序下幂等配置 renderer。

- [ ] **Step 1: 添加兼容和幂等失败测试**

Append to `tests/widgets_test.zsh` before its temporary-directory cleanup loop:

```zsh
GIT_NOTICE_ENABLED=1
git-notice-disable
assert_equal 0 "$GIT_NOTICE_ENABLED" 'disable 关闭当前会话功能'

git-notice-enable
assert_equal 1 "$GIT_NOTICE_ENABLED" 'enable 恢复当前会话功能'

_zsh_autosuggest_fetch_suggestion() {
  return 0
}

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
unset ZSH_AUTOSUGGEST_STRATEGY
GIT_NOTICE_RENDERER=zsh-autosuggestions
_git_notice_configure_renderer
assert_equal standalone "$GIT_NOTICE_RENDERER" '移除 autosuggestions 后恢复独立渲染'
```

- [ ] **Step 2: 运行测试并确认兼容函数不存在**

Run:

```bash
zsh tests/run.zsh
```

Expected: FAIL，至少包含 `git-notice-disable: command not found`。

- [ ] **Step 3: 实现启停和 zsh-autosuggestions strategy**

Append to `src/widgets.zsh`:

```zsh
git-notice-disable() {
  GIT_NOTICE_ENABLED=0
  GIT_NOTICE_LAST_BUFFER=''
  GIT_NOTICE_LAST_CURSOR=-1
  GIT_NOTICE_LAST_FULL_SUGGESTION=''
  if [[ -o interactive ]]; then
    _git_notice_clear_display
    zle redisplay 2>/dev/null || true
  fi
}

git-notice-enable() {
  GIT_NOTICE_ENABLED=1
  GIT_NOTICE_LAST_BUFFER=''
  GIT_NOTICE_LAST_CURSOR=-1
  GIT_NOTICE_LAST_FULL_SUGGESTION=''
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
}

_git_notice_precmd() {
  _git_notice_configure_renderer
}
```

Replace `git-notice.plugin.zsh` with:

```zsh
if (( ${+GIT_NOTICE_PLUGIN_LOADED} )); then
  return 0
fi
typeset -gi GIT_NOTICE_PLUGIN_LOADED=1

typeset -gr GIT_NOTICE_ROOT="${${(%):-%N}:A:h}"
source "${GIT_NOTICE_ROOT}/src/core.zsh"
source "${GIT_NOTICE_ROOT}/src/infer.zsh"
source "${GIT_NOTICE_ROOT}/src/widgets.zsh"

_git_notice_init() {
  [[ -o interactive ]] || return 0

  autoload -Uz add-zsh-hook
  _git_notice_init_widgets || return 1
  _git_notice_configure_renderer
  add-zsh-hook precmd _git_notice_precmd
}

_git_notice_init
```

- [ ] **Step 4: 运行完整兼容测试**

Run:

```bash
zsh tests/run.zsh
zsh -dfc 'source ./git-notice.plugin.zsh; source ./git-notice.plugin.zsh; print -r -- "$GIT_NOTICE_PLUGIN_LOADED"'
zsh -n git-notice.plugin.zsh src/core.zsh src/infer.zsh src/widgets.zsh
```

Expected:

- 所有测试断言通过。
- 重复 source 命令仅输出 `1`。
- 所有语法检查退出码为 `0`。

- [ ] **Step 5: 提交兼容层**

```bash
git add git-notice.plugin.zsh src/widgets.zsh tests/widgets_test.zsh
git commit -m "feat: :sparkles: add autosuggestions compatibility"
```

---

### Task 6: README、端到端验证与安装交接

**Files:**
- Create: `README.md`
- Verify: `git-notice.plugin.zsh`
- Verify: `src/core.zsh`
- Verify: `src/infer.zsh`
- Verify: `src/widgets.zsh`
- Verify: `tests/run.zsh`

**Interfaces:**
- Consumes: 前五项任务生成的完整插件。
- Produces: 用户可执行的安装、使用、排错与卸载文档。

- [ ] **Step 1: 编写 README**

Create `README.md`:

````markdown
# git-notice

`git-notice` 是一个纯本地 Zsh 插件，为 `git commit -m` 提供 Conventional Commit 类型与 Gitmoji 补全。

## 要求

- Zsh 5.9
- Git

不需要 Oh My Zsh、uTools、Node.js、Python、AI 服务或网络连接。

## 安装

在 `.zshrc` 中 source 插件入口：

```zsh
source "/Users/wanglingwen/AI-creator/git-notice/git-notice.plugin.zsh"
```

如果以后移动仓库，请同步修改该路径。重新启动 Zsh，或手动 source 修改后的 `.zshrc`。

## 使用

暂存改动后输入：

```zsh
git commit -m "
```

推导结果唯一时，终端会显示灰色类型与 Gitmoji。按右方向键接受，再输入自定义描述。

Tab 使用原生候选语义：

```text
f<Tab>  -> 显示 feat、fix
fe<Tab> -> feat: :sparkles:
fi<Tab> -> fix: :bug:
```

如果先输入描述：

```zsh
git commit -m "修复登录状态"
```

第一次回车改写为：

```zsh
git commit -m "fix: :bug: 修复登录状态"
```

第二次回车才执行提交。

## 类型映射

| 类型 | Gitmoji |
|---|---|
| `feat` | `:sparkles:` |
| `fix` | `:bug:` |
| `docs` | `:memo:` |
| `style` | `:art:` |
| `refactor` | `:recycle:` |
| `perf` | `:zap:` |
| `test` | `:white_check_mark:` |
| `build` | `:hammer_and_wrench:` |
| `ci` | `:construction_worker:` |
| `chore` | `:package:` |
| `revert` | `:rewind:` |

## 本地推导

推导顺序为：

1. 用户手动选择的合法类型。
2. 用户描述中的明确关键词。
3. 全部暂存文件所属的单一专用类别。
4. 分支名前缀。

存在歧义时不会选择默认类型，也不会自动执行提交。

插件只读取暂存区。未暂存修改不参与推导。

## 支持范围

支持：

```zsh
git commit -m "消息"
git commit --message "消息"
git commit --no-verify -m "消息"
```

第一版不支持 scope、多个 `-m`、`git commit -am`、Git 别名、单引号或 AI 推导。

## zsh-autosuggestions

`zsh-autosuggestions` 是可选依赖。检测到它时，`git-notice` 注册自己的 suggestion strategy；其他命令仍使用原有 history 或 completion 策略。

## 当前会话启停

```zsh
git-notice-disable
git-notice-enable
```

## 测试

```bash
zsh tests/run.zsh
```

## 排错

- 没有灰字：确认当前目录属于 Git 仓库，并且存在暂存改动。
- 没有自动选择：当前改动可能同时匹配多个类型，使用 Tab 明确选择。
- Tab 行为异常：执行 `bindkey '^I'`，确认插件已加载，并使用 `git-notice-disable` 对比原生行为。
- 类型未识别：业务源码变更不会仅凭新增、删除或修改动作猜测 `feat`、`fix` 或 `refactor`。

## 卸载

从 `.zshrc` 删除 source 行并重新启动 Zsh。插件不会写入 Git 配置或仓库文件。
````

- [ ] **Step 2: 运行自动验证**

Run:

```bash
zsh tests/run.zsh
zsh -n git-notice.plugin.zsh src/core.zsh src/infer.zsh src/widgets.zsh tests/run.zsh tests/core_test.zsh tests/infer_test.zsh tests/widgets_test.zsh
git diff --check
```

Expected:

- 所有断言通过。
- 所有 Zsh 文件语法检查退出码为 `0`。
- `git diff --check` 无输出。

- [ ] **Step 3: 在干净交互 Shell 中验证绑定**

Run:

```bash
zsh -dfi
```

在该 Shell 内运行：

```zsh
source /Users/wanglingwen/AI-creator/git-notice/git-notice.plugin.zsh
bindkey '^I'
print -r -- "$widgets[forward-char]"
print -r -- "$widgets[accept-line]"
```

Expected:

- `bindkey '^I'` 输出 `git-notice-tab`。
- `forward-char` 对应 `_git_notice_forward_char`。
- `accept-line` 对应 `_git_notice_accept_line`。

退出干净 Shell 后，再运行一次只读的当前配置兼容检查：

```bash
zsh -ic 'source "/Users/wanglingwen/AI-creator/git-notice/git-notice.plugin.zsh"; bindkey "^I"; print -r -- "$widgets[forward-char]"; print -r -- "$widgets[accept-line]"'
```

Expected: 当前配置中同样显示 `git-notice-tab`、`_git_notice_forward_char` 和 `_git_notice_accept_line`。检查过程中不编辑 `.zshrc`。

- [ ] **Step 4: 在临时 Git 仓库中手工验证完整交互**

Run:

```bash
tmp_repo="$(mktemp -d /tmp/git-notice-manual.XXXXXX)"
git -C "$tmp_repo" init -q
git -C "$tmp_repo" config user.name git-notice-test
git -C "$tmp_repo" config user.email git-notice@example.invalid
mkdir -p "$tmp_repo/src"
printf '%s\n' 'export const login = true' > "$tmp_repo/src/login.ts"
git -C "$tmp_repo" add src/login.ts
git -C "$tmp_repo" checkout -qb fix/login
cd "$tmp_repo"
zsh -dfi
```

在隔离 Shell 中 source 插件并验证：

1. `git commit -m "` 显示 `fix: :bug: ` 灰字。
2. 右方向键接受灰字。
3. `f<Tab>` 显示 `feat` 和 `fix`。
4. `fi<Tab>` 补全为 `fix: :bug: `。
5. `git commit -m "修复登录状态"` 第一次回车只改写。
6. 第二次回车创建提交。
7. `git log -1 --pretty=%s` 输出 `fix: :bug: 修复登录状态`。

退出隔离 Shell 后，验证路径前缀再清理：

```zsh
if [[ -d "$tmp_repo" && "$tmp_repo" == /tmp/git-notice-manual.* ]]; then
  command rm -rf -- "$tmp_repo"
fi
```

- [ ] **Step 5: 提交 README**

```bash
git add README.md
git commit -m "docs: :memo: document installation and usage"
```

- [ ] **Step 6: 最终仓库检查**

Run:

```bash
git status --short --branch
git log --oneline --decorate -7
```

Expected:

- `git status` 仅显示分支行且工作区干净。
- 日志包含设计、实施计划和六个实施任务对应的提交。

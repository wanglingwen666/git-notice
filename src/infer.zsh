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

_git_notice_mark_unavailable() {
  _git_notice_reset_cache
  GIT_NOTICE_CACHE_STATUS=unavailable
}

_git_notice_repository_inference() {
  emulate -L zsh

  local root branch raw
  root="$(command git rev-parse --show-toplevel 2>/dev/null)" || {
    _git_notice_mark_unavailable
    return 0
  }

  raw="$(command git diff --cached --raw --no-ext-diff 2>/dev/null)" || {
    _git_notice_mark_unavailable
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
    _git_notice_mark_unavailable
    return 0
  fi

  local relative_path
  local -a paths name_status
  paths=()
  command git diff --cached --name-only -z --no-ext-diff 2>/dev/null |
    while IFS= read -r -d $'\0' relative_path; do
      paths+=("$relative_path")
    done
  name_status=("${pipestatus[@]}")
  if (( name_status[1] != 0 || name_status[2] != 0 )); then
    _git_notice_mark_unavailable
    return 0
  fi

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

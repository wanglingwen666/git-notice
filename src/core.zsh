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
      (--)
        break
        ;;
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

  if (( closing_index > 0 && closing_index < ${#buffer} )); then
    [[ "${buffer[closing_index + 1]}" == [[:space:]] ]] || return 1
  fi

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
  local type expression
  for type in "${GIT_NOTICE_TYPES[@]}"; do
    [[ "$message" == "${type}:"* ]] && return 0
    expression="^${type}\\([^)]+\\):"
    [[ "$message" =~ $expression ]] && return 0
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

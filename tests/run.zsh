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

typeset -a test_files
test_files=("${0:A:h}"/*_test.zsh(N))
if (( ${#test_files} == 0 )); then
  print -u2 -r -- 'no test files found'
  exit 1
fi

for test_file in "${test_files[@]}"; do
  if ! source "$test_file"; then
    print -u2 -r -- "test file failed to load: ${test_file}"
    (( TEST_FAILURES += 1 ))
  fi
done

print -r -- "1..${TEST_ASSERTIONS}"
if (( TEST_FAILURES > 0 )); then
  print -u2 -r -- "${TEST_FAILURES} assertion(s) failed"
  exit 1
fi

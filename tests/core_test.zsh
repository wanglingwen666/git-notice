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

buffer='git commit -- -m "修复"'
_git_notice_parse_buffer "$buffer" "${#buffer}"
assert_status 1 "$?" '忽略 -- 后的 pathspec 消息参数'

buffer='git commit -m "修复""拼接"'
_git_notice_parse_buffer "$buffer" "${#buffer}"
assert_status 1 "$?" '拒绝相邻拼接的双引号消息'

buffer='git commit -m "修复"拼接'
_git_notice_parse_buffer "$buffer" "${#buffer}"
assert_status 1 "$?" '拒绝闭合引号后的裸文本拼接'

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

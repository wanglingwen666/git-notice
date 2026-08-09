# git-notice

`git-notice` 是一个纯本地 Zsh 插件，只为 `git commit -m` 提供 Conventional Commit 类型与 Gitmoji 的 Tab 补全。

它不会分析暂存改动或分支，不会猜测提交类型，不显示灰字，也不会接管方向键或回车。

## 要求

- Zsh 5.9
- Git

运行时不需要 Oh My Zsh、uTools、Node.js、Python、AI 服务或网络连接，也不依赖 `zsh-autosuggestions`。

## 安装

克隆仓库：

```zsh
git clone https://github.com/wanglingwen666/git-notice.git "$HOME/.git-notice"
```

然后在 `~/.zshrc` 中 source 插件入口：

```zsh
source "$HOME/.git-notice/git-notice.plugin.zsh"
```

启动一个新的 Zsh：

```zsh
exec zsh
```

插件可独立运行，不要求安装 Oh My Zsh 或其他插件管理器。

## 使用

输入到消息开头后按 Tab：

```text
git commit -m "<Tab>       -> git commit -m "|"，显示全部类型
git commit -m ""<Tab>      -> git commit -m "|"，显示全部类型
git commit -m "f<Tab>      -> git commit -m "f|"，显示 feat、fix
git commit -m "fe<Tab>     -> git commit -m "feat: :sparkles: |"
git commit -m "fi<Tab>     -> git commit -m "fix: :bug: |"
```

上面的 `|` 只表示光标位置。插件会自动保留或补充 ASCII 右双引号，光标始终位于消息引号内部。

支持先写任务编号，再补全类型：

```text
git commit -m "50971 fi<Tab>
                     ↓
git commit -m "50971 fix: :bug: |"
```

补全后继续输入描述并闭合双引号，例如：

```zsh
git commit -m "50971 fix: :bug: 支持产品不允许票号检票"
```

如果中文输入法在 ASCII 双引号后额外输入了中文左引号 `“`，也可以直接按 Tab：

```text
git commit -m "“<Tab>      -> git commit -m "|"，移除 “ 并显示全部类型
```

回车始终保持 Zsh 原有行为，一次回车就会原样执行命令；插件不会改写 Commit Message。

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

## 支持范围

支持由空格分隔、使用双引号包裹且只包含一个消息参数的命令，例如：

```zsh
git commit -m "消息"
git commit --message "消息"
git commit --no-verify -m "消息"
```

不支持 scope、多 `-m`、`-am`、`git -C`、Git alias、单引号、无引号或 attached message。超出范围时，Tab 会交回原有 ZLE 补全行为。

## zsh-autosuggestions（可选）

`zsh-autosuggestions` 不是运行依赖。两者可以同时加载；`git-notice` 不修改 `ZSH_AUTOSUGGEST_STRATEGY`，也不接管其灰字或方向键行为。

插件不会替换系统 `_git` 补全函数，也不会修改全局 `zstyle`。

## 当前会话启停

```zsh
git-notice-disable
git-notice-enable
```

这两个命令只控制 Gitmoji Tab 补全，不编辑 `~/.zshrc`。

## 测试

在仓库根目录运行：

```bash
zsh tests/run.zsh
```

也可检查所有 Zsh 文件语法及补丁空白错误：

```bash
zsh -n git-notice.plugin.zsh src/core.zsh src/infer.zsh src/widgets.zsh tests/run.zsh tests/core_test.zsh tests/infer_test.zsh tests/widgets_test.zsh
git diff --check
```

## 排错

- 新行为未生效：当前 Shell 可能仍保留旧 Widget，执行 `exec zsh` 或打开新终端。
- Tab 行为异常：执行 `bindkey '^I'`，确认输出包含 `git-notice-tab`；再使用 `git-notice-disable` 对比原始 Tab。
- 输入未补全：确认光标位于双引号消息的类型前缀末尾，并使用受支持的命令格式。

## 卸载

从 `~/.zshrc` 删除 source 行并重新启动 Zsh。插件不会写入 Git 配置或仓库文件，无需额外清理。

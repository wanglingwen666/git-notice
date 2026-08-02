# git-notice

`git-notice` 是一个纯本地 Zsh 插件，为 `git commit -m` 提供 Conventional Commit 类型与 Gitmoji 补全。

## 要求

- Zsh 5.9
- Git

运行时不需要 Oh My Zsh、uTools、Node.js、Python、AI 服务或网络连接。

## 安装

在 `~/.zshrc` 中 source 插件入口：

```zsh
source "/Users/wanglingwen/AI-creator/git-notice/git-notice.plugin.zsh"
```

如果以后移动仓库，请同步修改该路径。重新启动 Zsh，或在当前会话手动 source 修改后的 `~/.zshrc`：

```zsh
source ~/.zshrc
```

插件可独立运行，不要求安装 Oh My Zsh 或其他插件管理器。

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

第一次回车只改写为：

```zsh
git commit -m "fix: :bug: 修复登录状态"
```

此时不会创建 commit；第二次回车才执行提交。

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
3. 暂存差异忽略空白后无实质变化时推导为 `style`；此规则优先于路径分类。
4. 全部暂存文件所属的单一专用类别。
5. 分支名前缀。

存在歧义时不会选择默认类型，也不会自动执行提交。

插件只执行只读 Git 命令；仓库根和分支来自只读元数据，暂存内容只来自 `git diff --cached`。未暂存修改不参与推导。插件不会修改工作区、暂存区或 Git 配置。

## 支持范围

支持由空格分隔、使用双引号包裹且只包含一个消息参数的命令，例如：

```zsh
git commit -m "消息"
git commit --message "消息"
git commit --no-verify -m "消息"
```

第一版不支持：

- Conventional Commit scope，例如 `feat(auth): ...`。
- 多个 `-m` 或 `--message` 参数。
- `git commit -am`（以及 `-a`、`--all`）。
- `git -C`。
- Git alias。
- 单引号消息，例如 `git commit -m '消息'`。
- 无引号消息，例如 `git commit -m 消息`。
- attached message，例如 `git commit -m"消息"` 或 `git commit --message="消息"`。
- AI 推导或任何 AI 服务。

超出支持范围的命令会交回原有 ZLE/Git 行为，插件不会改写它们。

## zsh-autosuggestions（可选）

`zsh-autosuggestions` 只是可选集成，不是 `git-notice` 的运行依赖。检测到它时，`git-notice` 会注册自己的 suggestion strategy；其他命令仍使用原有 history 或 completion 策略。不安装时，插件使用自身的灰字渲染与右方向键接受逻辑。

插件不会替换系统 `_git` 补全函数，也不会修改全局 `zstyle`。

## 当前会话启停

```zsh
git-notice-disable
git-notice-enable
```

这两个命令只影响当前 Zsh 会话，不编辑 `~/.zshrc`。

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

- 没有灰字：确认当前目录属于 Git 仓库，并且存在暂存改动。
- 没有自动选择：当前改动可能同时匹配多个类型，使用 Tab 明确选择。
- Tab 行为异常：执行 `bindkey '^I'`，确认输出包含 `git-notice-tab`；再使用 `git-notice-disable` 对比原生行为。
- 类型未识别：业务源码变更不会仅凭新增、删除或修改动作猜测 `feat`、`fix` 或 `refactor`；可通过描述关键词、分支前缀或 Tab 明确类型。
- 输入命令未被改写：确认命令使用支持的 `git commit -m "消息"` 形式，并且不属于上面的不支持范围。

## 卸载

从 `~/.zshrc` 删除 source 行并重新启动 Zsh。插件不会写入 Git 配置或仓库文件，无需额外清理。

# git-notice 终端 Commit Message 补全插件设计

- 日期：2026-07-31
- 状态：设计已确认，等待实施计划
- 目标环境：macOS、Zsh 5.9、Git

## 1. 背景

本机安装的 uTools `gitCommit` 插件版本为 `0.0.21`。该插件提供 Conventional Commit 类型、Gitmoji 搜索、表单编辑、复制和自动粘贴功能，但不会读取 Git 暂存区，也不会在终端输入过程中推导提交类型。

本项目在终端中提供相同风格的 Commit Message：

```text
feat: :sparkles: 用户自定义内容
fix: :bug: 用户自定义内容
```

插件根据暂存区、分支名和用户描述进行纯本地、确定性推导，并提供灰色建议、右方向键接受、原生风格 Tab 候选以及回车兜底改写。

## 2. 目标

1. 输入 `git commit -m "` 或 `git commit --message "` 时，在可唯一推导类型的情况下显示灰色建议。
2. 按右方向键接受灰色建议。
3. 在消息类型位置按 Tab 时，按照 Zsh 原生补全语义显示或插入候选。
4. 用户先输入描述时，第一次回车补充类型和 Gitmoji，第二次回车才执行提交。
5. 只在目标 Git Commit 上下文接管按键，其他场景保持原生行为。
6. 第一版只做纯本地推导，不联网、不调用 AI、不依赖 Oh My Zsh 或 uTools。
7. 可与 `zsh-autosuggestions` 共存，但不将其作为必需依赖。

## 3. 非目标

第一版不包含以下能力：

- AI 模型或云端 API。
- 根据 diff 自动生成用户描述。
- Conventional Commit scope，例如 `feat(auth): ...`。
- 多个 `-m` 参数。
- `git commit -am`、`git -C` 和 Git 命令别名。
- 单引号、无引号、`-m"..."` 或 `--message="..."` 形式的消息参数。
- 自动安装 Oh My Zsh 或 `zsh-autosuggestions`。
- 未经用户再次确认直接执行改写后的提交。
- 项目级可执行配置文件，避免自动加载仓库中的不受信代码。

AI 推导作为后续扩展记录。第一版不包含 AI 配置项、Provider、API Key、网络请求或模型依赖。

## 4. 支持的命令形式

支持以下形式，其中其他 Git 参数可以位于 `commit` 与消息参数之间：

```text
git commit -m "消息"
git commit --message "消息"
git commit --no-verify -m "消息"
```

命令解析器只修改双引号内的 Commit Message，不改动命令中的其他参数。

## 5. 总体架构

插件名称为 `git-notice`，仅依赖 Zsh 和 Git。

```text
git-notice/
├── git-notice.plugin.zsh
├── src/
│   ├── core.zsh
│   ├── infer.zsh
│   └── widgets.zsh
├── tests/
│   ├── run.zsh
│   ├── core_test.zsh
│   ├── infer_test.zsh
│   └── widgets_test.zsh
├── docs/
│   └── superpowers/specs/
└── README.md
```

### 5.1 `git-notice.plugin.zsh`

负责：

- 解析插件自身路径并加载 `src` 文件。
- 初始化全局只读映射。
- 注册或恢复 ZLE Widget。
- 提供 `git-notice-enable` 和 `git-notice-disable`。
- 防止重复 source 时重复绑定。
- 检测并接入 `zsh-autosuggestions`。

### 5.2 `src/core.zsh`

负责无 Git 副作用的纯逻辑：

- 识别目标命令上下文。
- 提取消息内容及其在 `BUFFER` 中的位置。
- 根据输入前缀生成 Tab 候选。
- 校验完整 Commit Message。
- 将推导类型、Gitmoji 和用户描述组合为最终消息。

### 5.3 `src/infer.zsh`

负责：

- 检查当前目录是否属于 Git 工作树。
- 获取当前分支名。
- 获取 `git diff --cached` 的文件状态和摘要。
- 判断是否为纯空白或格式变化。
- 应用本地推导规则。
- 缓存当前仓库、分支和暂存区摘要对应的推导结果。

该模块只读取 Git 状态，不执行 `git add`、`git commit`、`git write-tree`，也不修改暂存区或工作区。

### 5.4 `src/widgets.zsh`

负责：

- 灰色建议渲染。
- 右方向键接受建议。
- Tab 候选生成与原生 Widget 委托。
- 回车兜底改写与二次确认。
- 在非目标上下文中调用初始化前保存的原始 Widget。

## 6. 类型与 Gitmoji 映射

第一版使用以下固定映射：

| 类型 | Gitmoji 代码 | 含义 |
|---|---|---|
| `feat` | `:sparkles:` | 新功能 |
| `fix` | `:bug:` | 修复问题 |
| `docs` | `:memo:` | 文档变更 |
| `style` | `:art:` | 不影响逻辑的格式调整 |
| `refactor` | `:recycle:` | 重构 |
| `perf` | `:zap:` | 性能优化 |
| `test` | `:white_check_mark:` | 测试变更 |
| `build` | `:hammer_and_wrench:` | 构建或依赖变更 |
| `ci` | `:construction_worker:` | CI 配置变更 |
| `chore` | `:package:` | 维护性变更 |
| `revert` | `:rewind:` | 回退变更 |

格式化函数只接受此白名单中的类型。Gitmoji 始终由本地映射给出，不由外部输入推导。

## 7. 本地推导

### 7.1 推导优先级

按照以下顺序选择类型：

1. 用户已经手动输入或通过 Tab 唯一选择的合法类型。
2. 用户描述中的明确关键词。
3. 暂存内容全部属于某个专用类别。
4. 当前分支名中的明确类型前缀。
5. 无法唯一判断时返回“无推导结果”。

同一优先级命中多个不同类型时视为歧义，不继续使用该级别中的任意结果，也不自动降级选择默认类型。

### 7.2 用户描述关键词

关键词匹配不区分英文大小写，并以词或明确中文短语为边界：

| 类型 | 关键词示例 |
|---|---|
| `feat` | `新增`、`新功能`、`实现新功能`、`add feature`、`implement feature` |
| `fix` | `修复`、`解决错误`、`解决异常`、`bug`、`fix` |
| `docs` | `文档`、`README`、`documentation`、`docs` |
| `style` | `格式化`、`代码格式`、`空白`、`formatting` |
| `refactor` | `重构`、`refactor` |
| `perf` | `性能`、`提速`、`降低耗时`、`performance`、`speed up` |
| `test` | `测试`、`test` |
| `build` | `构建`、`依赖`、`build`、`dependency`、`deps` |
| `ci` | `持续集成`、`流水线`、`workflow`、`pipeline` |
| `chore` | `维护`、`杂项`、`chore`、`maintenance` |
| `revert` | `回滚`、`撤销`、`revert`、`rollback` |

例如“新增测试”同时命中 `feat` 和 `test`，因此保持歧义，由用户通过 Tab 明确选择。

### 7.3 暂存路径类别

只有所有暂存文件都属于同一专用类别时才使用路径推导。

`docs`：

- `docs/**`
- `doc/**`
- `README*`
- `CHANGELOG*`
- `*.md`
- `*.mdx`

`test`：

- `test/**`
- `tests/**`
- `__tests__/**`
- `*.test.*`
- `*.spec.*`

`ci`：

- `.github/workflows/**`
- `.gitlab-ci.yml`
- `.circleci/**`
- `Jenkinsfile`
- `azure-pipelines.yml`

`build`：

- `package.json`
- `package-lock.json`
- `npm-shrinkwrap.json`
- `yarn.lock`
- `pnpm-lock.yaml`
- `bun.lock`
- `bun.lockb`
- `Cargo.toml`
- `Cargo.lock`
- `go.mod`
- `go.sum`
- `pom.xml`
- `build.gradle`
- `build.gradle.kts`
- `gradle.properties`
- `gradle/**`
- `Gemfile`
- `Gemfile.lock`
- `requirements.txt`
- `requirements-dev.txt`
- `pyproject.toml`
- `poetry.lock`
- `Pipfile`
- `Pipfile.lock`
- `Makefile`
- `CMakeLists.txt`
- `Dockerfile`
- `docker-compose.yml`
- `docker-compose.yaml`
- `vite.config.*`
- `webpack.config.*`
- `rollup.config.*`

`style` 不根据 CSS、样式文件扩展名判断。只有普通暂存 diff 存在，而 `git diff --cached -w --quiet` 判断忽略空白后没有实质变化时，才推导为 `style`。该规则优先于路径类别规则。

源码新增、删除、重命名或修改本身不作为 `feat`、`fix`、`refactor`、`perf` 或 `chore` 的充分依据。

### 7.4 分支名前缀

识别以下以 `/` 或 `-` 分隔的前缀：

```text
feat, feature
fix, bugfix, hotfix
docs
style
refactor
perf
test
build
ci
chore
revert
```

其中 `feature` 映射为 `feat`，`bugfix` 和 `hotfix` 映射为 `fix`。

### 7.5 缓存

缓存只存在于当前 Zsh 会话中，不写入仓库：

- 缓存键包含仓库根目录、当前分支和 `git diff --cached --raw` 摘要。
- raw diff 中的暂存 blob ID 或文件状态变化后重新推导。
- 用户描述关键词在每次相关 `BUFFER` 变化时重新匹配。
- 缓存失败只会导致本次不显示建议，不影响终端输入。

## 8. 终端交互

### 8.1 灰色建议

当输入以下内容且推导结果唯一时：

```text
git commit -m "
```

光标后显示：

```text
fix: :bug:
```

灰色建议只包含类型、Gitmoji 和一个尾随空格，不生成用户描述，也不自动补齐结束双引号。

如果消息中已经输入唯一前缀，则建议剩余部分：

```text
fi
```

建议：

```text
x: :bug:
```

如果输入为 `f`，由于同时匹配 `feat` 和 `fix`，不显示灰色建议。

### 8.2 右方向键

- 光标位于行尾且存在灰色建议时，接受完整建议。
- 没有建议或光标不在行尾时，调用原来的 `forward-char` 或对应 Widget。
- 接受建议只修改命令行缓冲区，不执行命令。

### 8.3 Tab

Tab 只在目标消息的类型前缀位置提供自定义候选。

类型前缀为空时，Tab 按第 6 节的固定顺序展示全部 11 个类型；存在前缀时只展示匹配项。

```text
f<Tab>
```

显示：

```text
feat  :sparkles:
fix   :bug:
```

```text
fe<Tab> -> feat: :sparkles:
fi<Tab> -> fix: :bug:
```

存在多个候选时使用当前 Zsh 的原生列表或菜单样式，不强制修改用户的 `zstyle`。消息类型位置之外的 Tab 调用初始化前保存的原生补全 Widget。

### 8.4 回车

用户先输入描述：

```text
git commit -m "修复登录状态"
```

若本地推导唯一，第一次回车改写为：

```text
git commit -m "fix: :bug: 修复登录状态"
```

第一次回车只改写并重新显示命令行，不执行 Git。用户再次按回车时，若格式完整且描述非空，则调用原生 `accept-line`。

如果推导存在歧义，第一次回车不改写、不执行，并通过 ZLE 消息提示：

```text
git-notice: 无法唯一推导，请先用 Tab 选择类型
```

如果已经存在不符合本插件完整格式的 Conventional Commit 前缀，插件不自动纠正，以避免覆盖用户的主动输入。

### 8.5 完整格式

满足以下结构时视为完整：

```text
<白名单类型>: <该类型对应的 Gitmoji 代码> <非空用户描述>
```

例如：

```text
fix: :bug: 修复登录状态
```

## 9. 原生功能委托

初始化时保存当前按键对应的原始 Widget，并使用带 `git-notice` 命名空间的 Widget 名称进行委托。

只有同时满足以下条件时才执行自定义逻辑：

- 插件处于启用状态。
- 当前命令为受支持的 `git commit` 形式。
- 光标位于目标消息参数的相应位置。

其他情况全部调用原始 Widget。插件不替换系统 `_git` 补全函数，不修改全局 Git completion 定义。

重复 source 插件时：

- 不重复保存已包装的 Widget。
- 不重复注册补全。
- 不重复追加 hook 或 autosuggestion strategy。

## 10. `zsh-autosuggestions` 兼容

`zsh-autosuggestions` 不是依赖。

未安装时：

- `git-notice` 使用自己的 `POSTDISPLAY` 灰字渲染。
- `git-notice` 自己处理右方向键接受。

已安装时：

- 注册 `_zsh_autosuggest_strategy_git_notice`。
- 将 `git_notice` 幂等地放到 `ZSH_AUTOSUGGEST_STRATEGY` 首位。
- 该策略只对目标 Git Commit 上下文返回以当前 `BUFFER` 为前缀的完整建议。
- 没有 Git 建议时返回空结果，后续 history、completion 等策略继续工作。
- 灰字渲染和右方向键接受交给 `zsh-autosuggestions`。
- Tab 和回车仍由 `git-notice` 处理。

插件通过幂等的 `precmd` 检测兼容先加载 `git-notice` 或先加载 `zsh-autosuggestions` 两种顺序。检测到 `zsh-autosuggestions` 后，先停用自身的 `POSTDISPLAY` 和右方向键接受逻辑，再注册策略，保证同一时刻只有一个灰字渲染器。

## 11. 启停

提供：

```text
git-notice-enable
git-notice-disable
```

启停只影响当前 Zsh 会话：

- `disable` 清理当前灰色建议并将按键行为委托给原 Widget。
- `enable` 恢复上下文检测。
- 不修改 Git 配置、仓库文件或 `.zshrc`。

## 12. 错误和降级

以下情况均不自动推导，并保留原生终端行为：

- 当前目录不在 Git 工作树中。
- 暂存区为空。
- Git 读取命令返回错误。
- 类型信号存在歧义。
- 命令格式不受支持。
- 光标不在消息参数的有效位置。
- 插件内部解析失败。

额外约束：

- 不执行 `eval` 拼接用户描述。
- 不执行用户描述中的命令替换。
- 不修改用户描述正文。
- 不吞掉 Git 或 Zsh 原生错误。
- 不以 `chore` 作为无法判断时的默认值。

## 13. 测试策略

测试使用 Zsh 自身能力和 Git，不引入第三方测试框架。

### 13.1 纯逻辑测试

覆盖：

- 11 种类型与 Gitmoji 映射。
- 合法和非法完整消息。
- `-m`、`--message` 命令解析。
- 不支持的消息写法保持未识别。
- 类型前缀候选。
- 用户描述关键词唯一、冲突和无匹配。
- 分支名前缀映射。

### 13.2 Git 推导测试

在隔离临时仓库中覆盖：

- 仅文档文件推导 `docs`。
- 仅测试文件推导 `test`。
- 仅 CI 文件推导 `ci`。
- 仅依赖或构建文件推导 `build`。
- 纯空白变化推导 `style`。
- 业务源码变更在无其他信号时保持未知。
- 混合专用类别保持未知。
- 暂存区变化使缓存失效。
- 未暂存修改不参与推导。

### 13.3 ZLE 交互测试

通过隔离 Zsh 会话和 `zsh/zpty` 覆盖：

- 灰色建议显示。
- 右方向键接受。
- `f<Tab>` 同时出现 `feat`、`fix`。
- `fe<Tab>` 和 `fi<Tab>` 唯一补全。
- 第一次回车改写、第二次回车执行。
- 歧义时阻止自动改写并显示提示。
- 非目标命令调用原 Widget。
- 重复加载保持幂等。
- 有无 `zsh-autosuggestions` 两种路径。

### 13.4 实机验证

自动测试通过后：

1. 使用 `zsh -df` 启动干净交互会话加载插件。
2. 在临时 Git 仓库验证完整交互。
3. 在当前用户 Zsh 配置的隔离子 Shell 中验证兼容性。
4. 未经用户再次确认，不修改 `/Users/wanglingwen/.zshrc`。

## 14. 安装形式

独立使用：

```zsh
source "/absolute/path/to/git-notice/git-notice.plugin.zsh"
```

Oh My Zsh 用户可以把仓库放入自定义插件目录并加载，但 Oh My Zsh 不是安装或运行前提。

## 15. 后续 AI 扩展

后续若纯本地规则不足，可以在保持现有优先级的前提下增加可选推导 Provider：

1. 本地规则先运行。
2. 仅在结果未知或歧义时调用显式启用的 Provider。
3. Provider 只返回白名单类型；Gitmoji 仍由本地映射生成。
4. 未配置 Provider 时绝不联网。

第一版只保持 `infer.zsh` 的推导边界清晰，不提前实现 Provider 抽象、配置或依赖。

## 16. 验收标准

第一版完成需同时满足：

1. 当前 Zsh 5.9 环境可以直接 source 插件。
2. `git commit -m "` 能在唯一推导时显示正确灰色类型与 Gitmoji。
3. 右方向键能接受建议，且其他场景的右方向键行为不变。
4. `f<Tab>` 显示 `feat` 和 `fix`，`fe<Tab>`、`fi<Tab>` 唯一补全。
5. 用户描述能够在第一次回车时被安全地加上推导前缀，且不会立即提交。
6. 完整消息在第二次回车时执行原生 Git Commit。
7. 歧义、无暂存内容、非 Git 仓库和 Git 错误均安全降级。
8. 不依赖 Oh My Zsh、uTools、AI、Node.js、Python或网络。
9. 自动测试和隔离交互验证全部通过。

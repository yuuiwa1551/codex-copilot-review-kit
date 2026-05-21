# Codex Copilot Review Kit
***天杀的copilot把pro版的opus使用权限关了，用不了claude的opus我开你copilot pro干嘛？还只留个负提升的4.7不给4.6，你之前4.6的时候还留个4.5干嘛？我现在拿copilot的gpt5.4审codex的gpt5.4吗？***

Portable installer bundle for the Codex + Copilot review workflow.

> This started as a personal workflow for my own setup. It is published as-is, and compatibility with other machines, shells, Codex builds, or Copilot CLI setups is not guaranteed.
>
> 自用工作流，不保证能无缝适配其他人的机器、Shell、Codex 版本或 Copilot CLI 环境。

## What's new in v0.1.2 / v0.1.2 更新

- Upgraded the `opus-review` agent prompt to a much stricter principal-engineer-style review persona.
- Upgraded the Copilot CLI prompt layer so the review output is more critical, more structured, and always ends with merge-gating advice.
- Kept the review scope constrained to the generated handoff diff range and read-only git context.
- Improved release readability by adding a changelog and shipping more metadata in the release bundle.

- 将 `opus-review` 的 agent prompt 升级为更挑剔、更严格的 Principal Engineer 风格。
- 将 Copilot CLI 的 prompt 层同步升级，让 review 输出更尖锐、更结构化，并强制给出 merge 前必须修复项。
- 继续保持 review 作用域严格限制在 handoff 指定的 diff 与只读 git 上下文。
- 补充 changelog，并让 release bundle 携带更多说明文件，提升公开发布后的可读性。

## Review stack / Review 叠层

This kit does **not** rely on a single prompt. The final review behavior comes from four layers working together:

1. the generated handoff file (`copilot-review-handoff.md`)
2. the Copilot CLI `--prompt` text from `run-copilot-review-session.ps1`
3. the Copilot agent `opus-review`
4. the Copilot skill `diff-review`

这套 workflow **不是只靠一段 prompt**。最终 review 行为由四层共同决定：

1. 动态生成的 handoff 文件（`copilot-review-handoff.md`）
2. `run-copilot-review-session.ps1` 里传给 Copilot CLI 的 `--prompt`
3. Copilot agent：`opus-review`
4. Copilot skill：`diff-review`

If you want a different review tone, you usually need to adjust more than one layer.

如果你想调整 review 风格，通常需要同时修改不止一层。

## English

### What it installs

- The `codex-copilot-review` skill into `%CODEX_HOME%\skills\codex-copilot-review`
- The Copilot agent `opus-review` into `%USERPROFILE%\.copilot\agents`
- The Copilot skill `diff-review` into `%USERPROFILE%\.copilot\skills`
- Two command wrappers on PATH when `%APPDATA%\npm` is already on PATH:
  - `codex-review`
  - `codex-copilot-review`

### Prerequisites

- PowerShell 7 (`pwsh`)
- Codex CLI
- Copilot CLI
- Git

### Install

From a GitHub release:

1. Download `codex-copilot-review-kit-<version>.zip`
2. Extract it to any folder
3. Run `install.ps1` from the extracted folder

From a cloned repository checkout:

```powershell
pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
```

Replace an existing installation:

```powershell
pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File .\install.ps1 -Force
```

Install into custom roots for testing or portable setups:

```powershell
pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File .\install.ps1 -CodexHome C:\Tools\.codex -CopilotRoot C:\Tools\.copilot -BinRoot C:\Tools\bin -Force
```

### Usage

Review the latest change:

```powershell
codex-review -Mode review-current
```

Push, review, and let Codex continue:

```powershell
codex-review -Mode push-review-followup
```

Review without pushing, then let Codex continue:

```powershell
codex-review -Mode review-followup
```

Continue the latest review only:

```powershell
codex-copilot-review -Mode followup
```

Model selection:

- Copilot review defaults to `gpt-5.4`.
- Codex follow-up does not pass `-m` by default, so Codex CLI uses its current default model.
- Natural-language aliases are accepted by the single-command wrapper:

```powershell
codex-review "use 5.5 for cr"
codex-review "review with 4.7opus then follow up with 5.5"
codex-review "codex use mini to fix"
```

Common aliases:

- `5.5`, `gpt5.5` -> `gpt-5.5`
- `5.4`, `gpt5.4` -> `gpt-5.4`
- `mini`, `gpt5mini` -> `gpt-5.4-mini`
- `4.7opus`, `opus4.7`, `claude4.7opus` -> `claude-opus-4.7`

### Customize the review prompt

Installed copies live in:

- `%CODEX_HOME%\skills\codex-copilot-review\scripts\run-copilot-review-session.ps1`
- `%USERPROFILE%\.copilot\agents\opus-review.agent.md`
- `%USERPROFILE%\.copilot\skills\diff-review\SKILL.md`

If you only want to tweak the review tone, edit the agent first.
If you want to change the review scope or mandatory output requirements, also edit the CLI prompt layer.

### Package a release zip

```powershell
pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File .\pack-release.ps1 -Version 0.1.0
```

That creates:

- `artifacts\codex-copilot-review-kit-<version>.zip`
- `artifacts\codex-copilot-review-kit-<version>.zip.sha256`

The zip now also includes:

- `LICENSE`
- `CHANGELOG.md`
- `README.md`
- `package\`

### GitHub Releases

This repository includes a GitHub Actions workflow that builds and publishes release assets on Windows when you push a tag like `v0.1.1`.

You can also run it manually from the Actions tab with a version input.

Release notes are sourced from `CHANGELOG.md` when possible.

### Uninstall

```powershell
pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File .\uninstall.ps1
```

## 中文

### 会安装什么

- 把 `codex-copilot-review` skill 安装到 `%CODEX_HOME%\skills\codex-copilot-review`
- 把 Copilot agent `opus-review` 安装到 `%USERPROFILE%\.copilot\agents`
- 把 Copilot skill `diff-review` 安装到 `%USERPROFILE%\.copilot\skills`
- 如果 `%APPDATA%\npm` 已在 PATH 中，还会放两个命令包装器：
  - `codex-review`
  - `codex-copilot-review`

### 前置依赖

- PowerShell 7（`pwsh`）
- Codex CLI
- Copilot CLI
- Git

### 安装

如果是从 GitHub Release 下载：

1. 下载 `codex-copilot-review-kit-<version>.zip`
2. 解压到任意目录
3. 在解压后的目录里运行 `install.ps1`

如果是从仓库源码安装：

```powershell
pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
```

覆盖已有安装：

```powershell
pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File .\install.ps1 -Force
```

安装到自定义目录，适合测试或便携环境：

```powershell
pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File .\install.ps1 -CodexHome C:\Tools\.codex -CopilotRoot C:\Tools\.copilot -BinRoot C:\Tools\bin -Force
```

### 使用方式

审查最近一次改动：

```powershell
codex-review -Mode review-current
```

执行 push、review，并让 Codex 继续处理 review 结果：

```powershell
codex-review -Mode push-review-followup
```

不 push，只审查当前改动并让 Codex 继续处理：

```powershell
codex-review -Mode review-followup
```

只继续处理最近一次 review：

```powershell
codex-copilot-review -Mode followup
```

模型选择：

- Copilot review 默认使用 `gpt-5.4`。
- Codex follow-up 默认不传 `-m`，让 Codex CLI 使用当前默认模型。
- 单命令入口支持自然语言别名：

```powershell
codex-review "用5.5做cr"
codex-review "用4.7opus做review然后用5.5跟进"
codex-review "codex用mini修"
```

常用别名：

- `5.5`、`gpt5.5` -> `gpt-5.5`
- `5.4`、`gpt5.4` -> `gpt-5.4`
- `mini`、`gpt5mini` -> `gpt-5.4-mini`
- `4.7opus`、`opus4.7`、`claude4.7opus` -> `claude-opus-4.7`

### 如何自定义 review prompt

安装后的关键文件在：

- `%CODEX_HOME%\skills\codex-copilot-review\scripts\run-copilot-review-session.ps1`
- `%USERPROFILE%\.copilot\agents\opus-review.agent.md`
- `%USERPROFILE%\.copilot\skills\diff-review\SKILL.md`

如果你只是想改 review 口吻，优先改 agent。
如果你想改审查范围、强制输出格式或 merge gate 条件，还要一起改 CLI prompt 那层。

### 打 release 压缩包

```powershell
pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File .\pack-release.ps1 -Version 0.1.0
```

会生成：

- `artifacts\codex-copilot-review-kit-<version>.zip`
- `artifacts\codex-copilot-review-kit-<version>.zip.sha256`

压缩包里现在还会额外附带：

- `LICENSE`
- `CHANGELOG.md`
- `README.md`
- `package\`

### GitHub Release 自动发布

仓库里已经带了 GitHub Actions 工作流。以后只要 push 一个像 `v0.1.1` 这样的 tag，就会在 Windows runner 上自动打包并发布 release 资产。

你也可以在 GitHub Actions 页面手动触发，并输入版本号。

如果 `CHANGELOG.md` 里存在当前版本对应的小节，workflow 会优先把那一节作为 release notes。

### 卸载

```powershell
pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File .\uninstall.ps1
```

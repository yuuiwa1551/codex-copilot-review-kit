# Codex Copilot Review Kit

Portable installer bundle for the Codex + Copilot review workflow.

> This started as a personal workflow for my own setup. It is published as-is, and compatibility with other machines, shells, Codex builds, or Copilot CLI setups is not guaranteed.
>
> 这套东西最初是给我自己的开发环境用的工作流，现按原样公开发布。不保证能无缝适配其他人的机器、Shell、Codex 版本或 Copilot CLI 环境。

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

Continue the latest review only:

```powershell
codex-copilot-review -Mode followup
```

### Package a release zip

```powershell
pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File .\pack-release.ps1 -Version 0.1.0
```

That creates:

- `artifacts\codex-copilot-review-kit-<version>.zip`
- `artifacts\codex-copilot-review-kit-<version>.zip.sha256`

### GitHub Releases

This repository includes a GitHub Actions workflow that builds and publishes release assets on Windows when you push a tag like `v0.1.1`.

You can also run it manually from the Actions tab with a version input.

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

只继续处理最近一次 review：

```powershell
codex-copilot-review -Mode followup
```

### 打 release 压缩包

```powershell
pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File .\pack-release.ps1 -Version 0.1.0
```

会生成：

- `artifacts\codex-copilot-review-kit-<version>.zip`
- `artifacts\codex-copilot-review-kit-<version>.zip.sha256`

### GitHub Release 自动发布

仓库里已经带了 GitHub Actions 工作流。以后只要 push 一个像 `v0.1.1` 这样的 tag，就会在 Windows runner 上自动打包并发布 release 资产。

你也可以在 GitHub Actions 页面手动触发，并输入版本号。

### 卸载

```powershell
pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File .\uninstall.ps1
```

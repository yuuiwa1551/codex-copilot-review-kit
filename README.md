# Codex Copilot Review Kit

Portable installer bundle for the Codex + Copilot review workflow.

> This started as a personal workflow for my own setup. It is published as-is, and compatibility with other machines, shells, Codex builds, or Copilot CLI setups is not guaranteed.

## What it installs

- The `codex-copilot-review` skill into `%CODEX_HOME%\skills\codex-copilot-review`
- The Copilot agent `opus-review` into `%USERPROFILE%\.copilot\agents`
- The Copilot skill `diff-review` into `%USERPROFILE%\.copilot\skills`
- Two command wrappers on PATH when `%APPDATA%\npm` is already on PATH:
  - `codex-review`
  - `codex-copilot-review`

## Prerequisites

- PowerShell 7 (`pwsh`)
- Codex CLI
- Copilot CLI

## Install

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

## Usage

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

## Package a release zip

```powershell
pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File .\pack-release.ps1 -Version 0.1.0
```

That creates:

- `artifacts\codex-copilot-review-kit-<version>.zip`
- `artifacts\codex-copilot-review-kit-<version>.zip.sha256`

## Publish to GitHub

1. Run `pack-release.ps1` with the version you want to ship.
2. Create a GitHub release for the same version tag.
3. Upload the generated `.zip` and `.zip.sha256` from `artifacts\`.
4. Tell users to download the zip, extract it, and run `install.ps1`.

## Uninstall

```powershell
pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File .\uninstall.ps1
```

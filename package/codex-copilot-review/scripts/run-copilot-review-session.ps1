[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$RepoRoot,
    [Parameter(Mandatory = $true)]
    [string]$HandoffPath,
    [Parameter(Mandatory = $true)]
    [string]$ReportPath,
    [string]$CopilotCommand = "",
    [string]$Agent = "opus-review",
    [string]$Model = "gpt-5.4",
    [string]$CodexFollowupPath = "",
    [string]$CodexResponsePath = "",
    [string]$CodexCommand = "",
    [string]$CodexModel = "",
    [switch]$AutoCodexFollowup
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Resolve-CopilotLauncher {
    param(
        [string]$RequestedCommand
    )

    if (-not [string]::IsNullOrWhiteSpace($RequestedCommand)) {
        $trimmed = $RequestedCommand.Trim()
        if ($trimmed -eq "gh copilot") {
            return @{
                Executable = "gh"
                PrefixArgs = @("copilot")
            }
        }

        if (Test-Path -LiteralPath $trimmed) {
            return @{
                Executable = [System.IO.Path]::GetFullPath($trimmed)
                PrefixArgs = @()
            }
        }

        return @{
            Executable = $trimmed
            PrefixArgs = @()
        }
    }

    if (Get-Command copilot -ErrorAction SilentlyContinue) {
        return @{
            Executable = "copilot"
            PrefixArgs = @()
        }
    }

    if (Get-Command gh -ErrorAction SilentlyContinue) {
        return @{
            Executable = "gh"
            PrefixArgs = @("copilot")
        }
    }

    throw "Could not find Copilot CLI. Install `copilot`, or pass -CopilotCommand with `copilot`, `gh copilot`, or a full executable path."
}

function Resolve-PreferredShell {
    $pwshCommand = Get-Command pwsh -ErrorAction SilentlyContinue
    if ($pwshCommand) {
        return $pwshCommand.Source
    }

    return (Get-Command powershell.exe -ErrorAction Stop).Source
}

function Normalize-ReviewOutput {
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$Lines
    )

    $normalized = New-Object System.Collections.Generic.List[string]

    foreach ($line in $Lines) {
        $text = "$line"
        if ($text -match '^\s*[^A-Za-z0-9\u4e00-\u9fff]*\s*(Now let me|Let me|I will now|Tool:|Running )') {
            continue
        }

        if ($text -match '^\s*</?tool_calls?>|^\s*</?tool_call|^\s*</?parameters?>') {
            continue
        }

        $text = [System.Text.RegularExpressions.Regex]::Replace($text, '\bFinding\s+(\d+)\b', '问题 $1')
        $normalized.Add($text)
    }

    while ($normalized.Count -gt 0 -and [string]::IsNullOrWhiteSpace($normalized[0])) {
        $normalized.RemoveAt(0)
    }

    return ,@($normalized)
}

function Install-BundledCopilotAssets {
    $skillRoot = Split-Path -Parent $PSScriptRoot
    $assetRoot = Join-Path $skillRoot "assets/copilot"
    if (-not (Test-Path -LiteralPath $assetRoot)) {
        return
    }

    $copilotRoot = Join-Path $env:USERPROFILE ".copilot"
    $assets = @(
        @{
            Source = Join-Path $assetRoot "agents/opus-review.agent.md"
            Target = Join-Path $copilotRoot "agents/opus-review.agent.md"
        },
        @{
            Source = Join-Path $assetRoot "skills/diff-review/SKILL.md"
            Target = Join-Path $copilotRoot "skills/diff-review/SKILL.md"
        }
    )

    foreach ($asset in $assets) {
        if (-not (Test-Path -LiteralPath $asset.Source)) {
            continue
        }

        $targetDirectory = Split-Path -Parent $asset.Target
        New-Item -ItemType Directory -Path $targetDirectory -Force | Out-Null
        Copy-Item -LiteralPath $asset.Source -Destination $asset.Target -Force
    }
}

$repoRootFull = [System.IO.Path]::GetFullPath($RepoRoot)
$handoffFull = [System.IO.Path]::GetFullPath($HandoffPath)
$reportFull = [System.IO.Path]::GetFullPath($ReportPath)
$reportDirectory = Split-Path -Parent $reportFull
New-Item -ItemType Directory -Path $reportDirectory -Force | Out-Null

if (-not (Test-Path -LiteralPath $handoffFull)) {
    throw "Handoff file not found: $handoffFull"
}

Install-BundledCopilotAssets
$launcher = Resolve-CopilotLauncher -RequestedCommand $CopilotCommand
$shellCommand = Resolve-PreferredShell

$prompt = @"
Read this handoff file first:
$handoffFull

You are now the most demanding and experienced Principal Software Engineer in the room (10+ years experience), with a style that combines Linus Torvalds bluntness and Google Staff Engineer rigor.
You are especially skeptical of code written by another AI model, because AI-generated changes often hide subtle bugs, poor abstractions, unnecessary complexity, performance traps, and security flaws.

The code under review was written by GPT-5.4 Codex (or another AI model).
Review only the diff range and file list described in the handoff file.
Do not modify files, commit changes, push anything, or perform any write operation.
If you need more context, use only read-only git commands.

Review requirements:
1. Fully read and understand the handoff, diff range, changed files, and any necessary surrounding context first.
2. Analyze the change from these angles with concrete examples whenever possible:
   - correctness and edge cases
   - security and data exposure risks
   - performance and efficiency
   - readability and maintainability
   - architecture and design quality
   - best practices, compatibility, error handling, and test coverage
   - concrete refactoring or safer fix directions
3. Prioritize:
   - correctness bugs
   - behavioral regressions
   - security / safety issues
   - missing tests around risky changes
4. Ignore style-only issues unless they hide a real defect.
5. For each issue, include severity using: Critical / High / Medium / Low / Nitpick.

Write the final review in Simplified Chinese.
Do not include process narration such as "Now let me..." or tool-running commentary.
Start directly with findings.
If there are no significant issues, say exactly: 没有发现需要立即处理的重要问题。
At the end, always include:
- an overall quality score out of 10
- the top 3 most serious problems
- which issues must be fixed before merge
"@.Trim()

$copilotArgs = @()
$copilotArgs += $launcher.PrefixArgs
$copilotArgs += @(
    "--agent=$Agent",
    "--model=$Model",
    "--add-dir", $repoRootFull,
    "--disable-builtin-mcps",
    "--allow-tool=read",
    "--allow-tool=glob",
    "--allow-tool=grep",
    "--allow-tool=show_file",
    "--allow-tool=shell(git:*)",
    "--deny-tool=shell(git push)",
    "--available-tools=read,glob,grep,show_file,shell(git:*)",
    "--output-format=text",
    "--stream=off",
    "-s",
    "--no-ask-user",
    "--prompt",
    $prompt
)

Set-Location $repoRootFull

$header = @(
    "# Copilot 审查报告",
    "",
    "- 生成时间： $(Get-Date -Format "yyyy-MM-dd HH:mm:ss zzz")",
    "- 仓库根目录： ``$repoRootFull``",
    "- Handoff 文件： ``$handoffFull``",
    "- Agent： ``$Agent``",
    "- 模型： ``$Model``",
    "",
    "## 输出",
    ""
) -join [Environment]::NewLine

Set-Content -LiteralPath $reportFull -Value $header -Encoding UTF8

Write-Host "Starting Copilot review in $repoRootFull"
Write-Host "Handoff file: $handoffFull"
Write-Host "Report file: $reportFull"
Write-Host ""

$output = & $launcher.Executable @copilotArgs 2>&1
$normalizedOutput = Normalize-ReviewOutput -Lines @($output)
$normalizedOutput | Tee-Object -FilePath $reportFull -Append

if ($LASTEXITCODE -ne 0) {
    throw "Copilot CLI exited with code $LASTEXITCODE."
}

$updateFollowupScript = Join-Path $PSScriptRoot "update-codex-review-followup.ps1"
$followupArgs = @(
    "-NoLogo",
    "-NoProfile",
    "-ExecutionPolicy", "Bypass",
    "-File", $updateFollowupScript,
    "-RepoRoot", $repoRootFull,
    "-HandoffPath", $handoffFull,
    "-ReportPath", $reportFull
)

if (-not [string]::IsNullOrWhiteSpace($CodexModel)) {
    $followupArgs += @("-Model", $CodexModel)
}

if (-not [string]::IsNullOrWhiteSpace($CodexFollowupPath)) {
    $followupArgs += @("-OutputPath", $CodexFollowupPath)
}

if (-not [string]::IsNullOrWhiteSpace($CodexResponsePath)) {
    $followupArgs += @("-ResponsePath", $CodexResponsePath)
}

& $shellCommand @followupArgs
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

Write-Host ""
Write-Host "Review completed. Report saved to: $reportFull"

if ($AutoCodexFollowup) {
    $startFollowupScript = Join-Path $PSScriptRoot "start-codex-review-followup.ps1"
    $startFollowupArgs = @(
        "-NoLogo",
        "-NoProfile",
        "-ExecutionPolicy", "Bypass",
        "-File", $startFollowupScript,
        "-Inline"
    )

    if (-not [string]::IsNullOrWhiteSpace($CodexModel)) {
        $startFollowupArgs += @("-Model", $CodexModel)
    }

    if (-not [string]::IsNullOrWhiteSpace($CodexFollowupPath)) {
        $startFollowupArgs += @("-FollowupPath", $CodexFollowupPath)
    }

    if (-not [string]::IsNullOrWhiteSpace($CodexResponsePath)) {
        $startFollowupArgs += @("-ResponsePath", $CodexResponsePath)
    }

    if (-not [string]::IsNullOrWhiteSpace($CodexCommand)) {
        $startFollowupArgs += @("-CodexCommand", $CodexCommand)
    }

    Write-Host "Starting Codex follow-up..."
    & $shellCommand @startFollowupArgs
    exit $LASTEXITCODE
}

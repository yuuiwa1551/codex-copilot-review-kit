[CmdletBinding()]
param(
    [string]$HandoffPath = "",
    [string]$ReportPath = "",
    [string]$CopilotCommand = "",
    [string]$Agent = "opus-review",
    [string]$Model = "gpt-5.4",
    [string]$CodexFollowupPath = "",
    [string]$CodexResponsePath = "",
    [string]$CodexCommand = "",
    [string]$CodexModel = "",
    [switch]$AutoCodexFollowup,
    [switch]$Inline
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Invoke-Git {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Arguments
    )

    $result = & git @Arguments 2>&1
    if ($LASTEXITCODE -ne 0) {
        $joined = $Arguments -join " "
        throw "git $joined failed.`n$result"
    }

    $cleaned = @($result | ForEach-Object { "$_".TrimEnd() } | Where-Object { $_ -ne "" })
    return ,$cleaned
}

function Resolve-PreferredShell {
    $pwshCommand = Get-Command pwsh -ErrorAction SilentlyContinue
    if ($pwshCommand) {
        return $pwshCommand.Source
    }

    return (Get-Command powershell.exe -ErrorAction Stop).Source
}

function Resolve-RepoPath {
    param(
        [Parameter(Mandatory = $true)]
        [string]$RepoRoot,
        [string]$PathValue,
        [Parameter(Mandatory = $true)]
        [string]$DefaultRelativePath
    )

    $effectivePath = $PathValue
    if ([string]::IsNullOrWhiteSpace($effectivePath)) {
        $effectivePath = $DefaultRelativePath
    }

    if ([System.IO.Path]::IsPathRooted($effectivePath)) {
        return [System.IO.Path]::GetFullPath($effectivePath)
    }

    return [System.IO.Path]::GetFullPath((Join-Path $RepoRoot $effectivePath))
}

$repoRoot = (Invoke-Git -Arguments @("rev-parse", "--show-toplevel"))[0]
$shellCommand = Resolve-PreferredShell
$ensureIgnoreScript = Join-Path $PSScriptRoot "ensure-local-ignore.ps1"
& $shellCommand -NoLogo -NoProfile -ExecutionPolicy Bypass -File $ensureIgnoreScript -RepoRoot $repoRoot | Out-Null
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}
$handoffFull = Resolve-RepoPath -RepoRoot $repoRoot -PathValue $HandoffPath -DefaultRelativePath ".codex-workflows/copilot-review/copilot-review-handoff.md"

if (-not (Test-Path -LiteralPath $handoffFull)) {
    throw "Handoff file not found: $handoffFull"
}

if ([string]::IsNullOrWhiteSpace($ReportPath)) {
    $timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $ReportPath = ".codex-workflows/copilot-review/reports/copilot-review-$timestamp.md"
}

$reportFull = Resolve-RepoPath -RepoRoot $repoRoot -PathValue $ReportPath -DefaultRelativePath ".codex-workflows/copilot-review/reports/copilot-review.md"
$reportDirectory = Split-Path -Parent $reportFull
New-Item -ItemType Directory -Path $reportDirectory -Force | Out-Null

$codexFollowupFull = Resolve-RepoPath -RepoRoot $repoRoot -PathValue $CodexFollowupPath -DefaultRelativePath ".codex-workflows/copilot-review/codex-review-followup.md"
$sessionScript = Join-Path $PSScriptRoot "run-copilot-review-session.ps1"
$inlineArgs = @(
    "-NoLogo",
    "-NoProfile",
    "-ExecutionPolicy", "Bypass",
    "-File", $sessionScript,
    "-RepoRoot", $repoRoot,
    "-HandoffPath", $handoffFull,
    "-ReportPath", $reportFull,
    "-Agent", $Agent,
    "-Model", $Model,
    "-CodexFollowupPath", $codexFollowupFull
)

if (-not [string]::IsNullOrWhiteSpace($CopilotCommand)) {
    $inlineArgs += @("-CopilotCommand", $CopilotCommand)
}

if (-not [string]::IsNullOrWhiteSpace($CodexModel)) {
    $inlineArgs += @("-CodexModel", $CodexModel)
}

if (-not [string]::IsNullOrWhiteSpace($CodexResponsePath)) {
    $inlineArgs += @("-CodexResponsePath", $CodexResponsePath)
}

if (-not [string]::IsNullOrWhiteSpace($CodexCommand)) {
    $inlineArgs += @("-CodexCommand", $CodexCommand)
}

if ($AutoCodexFollowup) {
    $inlineArgs += "-AutoCodexFollowup"
}

if ($Inline -or -not (Get-Command wt.exe -ErrorAction SilentlyContinue)) {
    & $shellCommand @inlineArgs
    exit $LASTEXITCODE
}

$windowArgs = @("-NoExit") + $inlineArgs

$wtArgs = @(
    "new-tab",
    "--title", "Copilot Review",
    $shellCommand
) + $windowArgs

Start-Process -FilePath "wt.exe" -ArgumentList $wtArgs | Out-Null

Write-Host "Opened a new Windows Terminal tab for Copilot review."
Write-Host "Handoff: $handoffFull"
Write-Host "Report: $reportFull"

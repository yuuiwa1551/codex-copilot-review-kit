[CmdletBinding()]
param(
    [string]$FollowupPath = "",
    [string]$ResponsePath = "",
    [string]$CodexCommand = "",
    [string]$Model = "",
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
$followupFull = Resolve-RepoPath -RepoRoot $repoRoot -PathValue $FollowupPath -DefaultRelativePath ".codex-workflows/copilot-review/codex-review-followup.md"

if (-not (Test-Path -LiteralPath $followupFull)) {
    throw "Follow-up file not found: $followupFull"
}

if ([string]::IsNullOrWhiteSpace($ResponsePath)) {
    $timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $ResponsePath = ".codex-workflows/copilot-review/followups/codex-review-response-$timestamp.md"
}

$responseFull = Resolve-RepoPath -RepoRoot $repoRoot -PathValue $ResponsePath -DefaultRelativePath ".codex-workflows/copilot-review/followups/codex-review-response.md"
$responseDirectory = Split-Path -Parent $responseFull
New-Item -ItemType Directory -Path $responseDirectory -Force | Out-Null

$sessionScript = Join-Path $PSScriptRoot "run-codex-review-followup-session.ps1"
$inlineArgs = @(
    "-NoLogo",
    "-NoProfile",
    "-ExecutionPolicy", "Bypass",
    "-File", $sessionScript,
    "-RepoRoot", $repoRoot,
    "-FollowupPath", $followupFull,
    "-ResponsePath", $responseFull
)

if (-not [string]::IsNullOrWhiteSpace($Model)) {
    $inlineArgs += @("-Model", $Model)
}

if (-not [string]::IsNullOrWhiteSpace($CodexCommand)) {
    $inlineArgs += @("-CodexCommand", $CodexCommand)
}

if ($Inline -or -not (Get-Command wt.exe -ErrorAction SilentlyContinue)) {
    & $shellCommand @inlineArgs
    exit $LASTEXITCODE
}

$windowArgs = @("-NoExit") + $inlineArgs

$wtArgs = @(
    "new-tab",
    "--title", "Codex Follow-up",
    $shellCommand
) + $windowArgs

Start-Process -FilePath "wt.exe" -ArgumentList $wtArgs | Out-Null

Write-Host "Opened a new Windows Terminal tab for Codex follow-up."
Write-Host "Follow-up: $followupFull"
Write-Host "Response: $responseFull"

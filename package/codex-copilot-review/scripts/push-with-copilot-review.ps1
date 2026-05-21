[CmdletBinding()]
param(
    [string]$Remote = "origin",
    [string]$RefSpec = "HEAD",
    [string]$BaseRef = "",
    [string]$HandoffPath = "",
    [string]$ReportPath = "",
    [string]$CodexFollowupPath = "",
    [string]$CodexResponsePath = "",
    [string]$Summary = "",
    [string[]]$ReviewFocus = @(),
    [string[]]$ValidationNote = @(),
    [string]$CopilotCommand = "",
    [string]$CodexCommand = "",
    [string]$Model = "gpt-5.4",
    [string]$CodexModel = "",
    [switch]$AutoCodexFollowup,
    [switch]$InlineReview,
    [switch]$SkipPush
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

    return $result
}

function Resolve-PreferredShell {
    $pwshCommand = Get-Command pwsh -ErrorAction SilentlyContinue
    if ($pwshCommand) {
        return $pwshCommand.Source
    }

    return (Get-Command powershell.exe -ErrorAction Stop).Source
}

$repoRoot = (& git rev-parse --show-toplevel).Trim()
if ($LASTEXITCODE -ne 0) {
    throw "This script must be run inside a git repository."
}

$updateScript = Join-Path $PSScriptRoot "update-copilot-review-handoff.ps1"
$startScript = Join-Path $PSScriptRoot "start-copilot-review.ps1"
$shellCommand = Resolve-PreferredShell

$updateArgs = @(
    "-NoLogo",
    "-NoProfile",
    "-ExecutionPolicy", "Bypass",
    "-File", $updateScript
)

if (-not [string]::IsNullOrWhiteSpace($BaseRef)) {
    $updateArgs += @("-BaseRef", $BaseRef)
}

if (-not [string]::IsNullOrWhiteSpace($HandoffPath)) {
    $updateArgs += @("-OutputPath", $HandoffPath)
}

if (-not [string]::IsNullOrWhiteSpace($Summary)) {
    $updateArgs += @("-Summary", $Summary)
}

foreach ($focusItem in $ReviewFocus) {
    $updateArgs += @("-ReviewFocus", $focusItem)
}

foreach ($validationItem in $ValidationNote) {
    $updateArgs += @("-ValidationNote", $validationItem)
}

& $shellCommand @updateArgs
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

if (-not $SkipPush) {
    Invoke-Git -Arguments @("push", $Remote, $RefSpec) | Out-Host
}

$startArgs = @(
    "-NoLogo",
    "-NoProfile",
    "-ExecutionPolicy", "Bypass",
    "-File", $startScript,
    "-Model", $Model
)

if (-not [string]::IsNullOrWhiteSpace($CodexModel)) {
    $startArgs += @("-CodexModel", $CodexModel)
}

if (-not [string]::IsNullOrWhiteSpace($HandoffPath)) {
    $startArgs += @("-HandoffPath", $HandoffPath)
}

if (-not [string]::IsNullOrWhiteSpace($ReportPath)) {
    $startArgs += @("-ReportPath", $ReportPath)
}

if (-not [string]::IsNullOrWhiteSpace($CodexFollowupPath)) {
    $startArgs += @("-CodexFollowupPath", $CodexFollowupPath)
}

if (-not [string]::IsNullOrWhiteSpace($CodexResponsePath)) {
    $startArgs += @("-CodexResponsePath", $CodexResponsePath)
}

if (-not [string]::IsNullOrWhiteSpace($CopilotCommand)) {
    $startArgs += @("-CopilotCommand", $CopilotCommand)
}

if (-not [string]::IsNullOrWhiteSpace($CodexCommand)) {
    $startArgs += @("-CodexCommand", $CodexCommand)
}

if ($AutoCodexFollowup) {
    $startArgs += "-AutoCodexFollowup"
}

if ($InlineReview) {
    $startArgs += "-Inline"
}

& $shellCommand @startArgs
exit $LASTEXITCODE

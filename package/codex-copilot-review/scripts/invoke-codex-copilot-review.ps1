[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string[]]$Intent = @(),
    [ValidateSet("review-current", "push-review", "followup", "push-review-followup")]
    [string]$Mode = "",
    [string]$BaseRef = "",
    [string]$HandoffPath = "",
    [string]$ReportPath = "",
    [string]$FollowupPath = "",
    [string]$ResponsePath = "",
    [string]$Summary = "",
    [string[]]$ReviewFocus = @(),
    [string[]]$ValidationNote = @(),
    [string]$CopilotCommand = "copilot",
    [string]$CodexCommand = "codex",
    [string]$CodexModel = "gpt-5.4",
    [string]$Remote = "origin",
    [string]$RefSpec = "HEAD",
    [switch]$Inline,
    [switch]$SkipPush,
    [switch]$AllowEmpty
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Resolve-PreferredShell {
    $pwshCommand = Get-Command pwsh -ErrorAction SilentlyContinue
    if ($pwshCommand) {
        return $pwshCommand.Source
    }

    return (Get-Command powershell.exe -ErrorAction Stop).Source
}

function Resolve-ModeFromIntent {
    param(
        [string]$IntentText
    )

    if ([string]::IsNullOrWhiteSpace($IntentText)) {
        return "review-current"
    }

    $normalized = $IntentText.ToLowerInvariant()
    $hasPush = $normalized.Contains("push") -or $normalized.Contains("publish")
    $hasFollowup = $normalized.Contains("follow") -or $normalized.Contains("fix") -or $normalized.Contains("repair") -or $normalized.Contains("address") -or $normalized.Contains("optimiz")

    if ($hasPush -and $hasFollowup) {
        return "push-review-followup"
    }

    if ($hasPush) {
        return "push-review"
    }

    if ($hasFollowup) {
        return "followup"
    }

    return "review-current"
}

function Resolve-DefaultSummary {
    param(
        [string]$ResolvedMode
    )

    switch ($ResolvedMode) {
        "push-review-followup" { return "Push the current branch, run Copilot review, and let Codex continue with accepted fixes." }
        "push-review" { return "Push the current branch and run a Copilot review on the resulting diff." }
        "followup" { return "Continue the latest Copilot review with Codex follow-up work." }
        default { return "Review the latest local change with Copilot Opus." }
    }
}

$repoRoot = (& git rev-parse --show-toplevel 2>$null).Trim()
if ($LASTEXITCODE -ne 0) {
    throw "This command must be run inside a git repository."
}

$shellCommand = Resolve-PreferredShell
$resolvedMode = if ([string]::IsNullOrWhiteSpace($Mode)) {
    Resolve-ModeFromIntent -IntentText (($Intent -join " ").Trim())
} else {
    $Mode
}

$resolvedSummary = if ([string]::IsNullOrWhiteSpace($Summary)) {
    Resolve-DefaultSummary -ResolvedMode $resolvedMode
} else {
    $Summary
}

$ensureIgnoreScript = Join-Path $PSScriptRoot "ensure-local-ignore.ps1"
& $shellCommand -NoLogo -NoProfile -ExecutionPolicy Bypass -File $ensureIgnoreScript -RepoRoot $repoRoot
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

switch ($resolvedMode) {
    "review-current" {
        $updateScript = Join-Path $PSScriptRoot "update-copilot-review-handoff.ps1"
        $startScript = Join-Path $PSScriptRoot "start-copilot-review.ps1"

        $updateArgs = @(
            "-NoLogo",
            "-NoProfile",
            "-ExecutionPolicy", "Bypass",
            "-File", $updateScript,
            "-Summary", $resolvedSummary
        )

        if (-not [string]::IsNullOrWhiteSpace($BaseRef)) {
            $updateArgs += @("-BaseRef", $BaseRef)
        } else {
            $updateArgs += @("-BaseRef", "HEAD~1")
        }

        if (-not [string]::IsNullOrWhiteSpace($HandoffPath)) {
            $updateArgs += @("-OutputPath", $HandoffPath)
        }

        foreach ($focusItem in $ReviewFocus) {
            $updateArgs += @("-ReviewFocus", $focusItem)
        }

        foreach ($validationItem in $ValidationNote) {
            $updateArgs += @("-ValidationNote", $validationItem)
        }

        if ($AllowEmpty) {
            $updateArgs += "-AllowEmpty"
        }

        & $shellCommand @updateArgs
        if ($LASTEXITCODE -ne 0) {
            exit $LASTEXITCODE
        }

        $startArgs = @(
            "-NoLogo",
            "-NoProfile",
            "-ExecutionPolicy", "Bypass",
            "-File", $startScript,
            "-CopilotCommand", $CopilotCommand,
            "-CodexModel", $CodexModel
        )

        if (-not [string]::IsNullOrWhiteSpace($HandoffPath)) {
            $startArgs += @("-HandoffPath", $HandoffPath)
        }

        if (-not [string]::IsNullOrWhiteSpace($ReportPath)) {
            $startArgs += @("-ReportPath", $ReportPath)
        }

        if (-not [string]::IsNullOrWhiteSpace($FollowupPath)) {
            $startArgs += @("-CodexFollowupPath", $FollowupPath)
        }

        if (-not [string]::IsNullOrWhiteSpace($ResponsePath)) {
            $startArgs += @("-CodexResponsePath", $ResponsePath)
        }

        if (-not [string]::IsNullOrWhiteSpace($CodexCommand)) {
            $startArgs += @("-CodexCommand", $CodexCommand)
        }

        if ($Inline) {
            $startArgs += "-Inline"
        }

        & $shellCommand @startArgs
        exit $LASTEXITCODE
    }

    "push-review" {
        $pushScript = Join-Path $PSScriptRoot "push-with-copilot-review.ps1"
        $pushArgs = @(
            "-NoLogo",
            "-NoProfile",
            "-ExecutionPolicy", "Bypass",
            "-File", $pushScript,
            "-Remote", $Remote,
            "-RefSpec", $RefSpec,
            "-Summary", $resolvedSummary,
            "-CopilotCommand", $CopilotCommand,
            "-CodexModel", $CodexModel
        )

        if (-not [string]::IsNullOrWhiteSpace($BaseRef)) {
            $pushArgs += @("-BaseRef", $BaseRef)
        }

        if (-not [string]::IsNullOrWhiteSpace($HandoffPath)) {
            $pushArgs += @("-HandoffPath", $HandoffPath)
        }

        if (-not [string]::IsNullOrWhiteSpace($ReportPath)) {
            $pushArgs += @("-ReportPath", $ReportPath)
        }

        if (-not [string]::IsNullOrWhiteSpace($FollowupPath)) {
            $pushArgs += @("-CodexFollowupPath", $FollowupPath)
        }

        if (-not [string]::IsNullOrWhiteSpace($ResponsePath)) {
            $pushArgs += @("-CodexResponsePath", $ResponsePath)
        }

        if (-not [string]::IsNullOrWhiteSpace($CodexCommand)) {
            $pushArgs += @("-CodexCommand", $CodexCommand)
        }

        foreach ($focusItem in $ReviewFocus) {
            $pushArgs += @("-ReviewFocus", $focusItem)
        }

        foreach ($validationItem in $ValidationNote) {
            $pushArgs += @("-ValidationNote", $validationItem)
        }

        if ($Inline) {
            $pushArgs += "-InlineReview"
        }

        if ($SkipPush) {
            $pushArgs += "-SkipPush"
        }

        & $shellCommand @pushArgs
        exit $LASTEXITCODE
    }

    "followup" {
        $followupScript = Join-Path $PSScriptRoot "start-codex-review-followup.ps1"
        $followupArgs = @(
            "-NoLogo",
            "-NoProfile",
            "-ExecutionPolicy", "Bypass",
            "-File", $followupScript,
            "-CodexCommand", $CodexCommand,
            "-Model", $CodexModel
        )

        if (-not [string]::IsNullOrWhiteSpace($FollowupPath)) {
            $followupArgs += @("-FollowupPath", $FollowupPath)
        }

        if (-not [string]::IsNullOrWhiteSpace($ResponsePath)) {
            $followupArgs += @("-ResponsePath", $ResponsePath)
        }

        if ($Inline) {
            $followupArgs += "-Inline"
        }

        & $shellCommand @followupArgs
        exit $LASTEXITCODE
    }

    "push-review-followup" {
        $pushScript = Join-Path $PSScriptRoot "push-with-copilot-review.ps1"
        $pushArgs = @(
            "-NoLogo",
            "-NoProfile",
            "-ExecutionPolicy", "Bypass",
            "-File", $pushScript,
            "-Remote", $Remote,
            "-RefSpec", $RefSpec,
            "-Summary", $resolvedSummary,
            "-CopilotCommand", $CopilotCommand,
            "-CodexCommand", $CodexCommand,
            "-CodexModel", $CodexModel,
            "-AutoCodexFollowup"
        )

        if (-not [string]::IsNullOrWhiteSpace($BaseRef)) {
            $pushArgs += @("-BaseRef", $BaseRef)
        }

        if (-not [string]::IsNullOrWhiteSpace($HandoffPath)) {
            $pushArgs += @("-HandoffPath", $HandoffPath)
        }

        if (-not [string]::IsNullOrWhiteSpace($ReportPath)) {
            $pushArgs += @("-ReportPath", $ReportPath)
        }

        if (-not [string]::IsNullOrWhiteSpace($FollowupPath)) {
            $pushArgs += @("-CodexFollowupPath", $FollowupPath)
        }

        if (-not [string]::IsNullOrWhiteSpace($ResponsePath)) {
            $pushArgs += @("-CodexResponsePath", $ResponsePath)
        }

        foreach ($focusItem in $ReviewFocus) {
            $pushArgs += @("-ReviewFocus", $focusItem)
        }

        foreach ($validationItem in $ValidationNote) {
            $pushArgs += @("-ValidationNote", $validationItem)
        }

        if ($Inline) {
            $pushArgs += "-InlineReview"
        }

        if ($SkipPush) {
            $pushArgs += "-SkipPush"
        }

        & $shellCommand @pushArgs
        exit $LASTEXITCODE
    }
}

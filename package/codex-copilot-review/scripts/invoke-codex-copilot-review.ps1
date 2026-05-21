[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string[]]$Intent = @(),
    [ValidateSet("review-current", "review-followup", "push-review", "followup", "push-review-followup")]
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
    [string]$Model = "",
    [string]$CodexModel = "",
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

function Find-ModelMentions {
    param(
        [string]$Text
    )

    if ([string]::IsNullOrWhiteSpace($Text)) {
        return ,@()
    }

    $rules = @(
        @{
            Pattern = "(?i)(?:claude[\s_-]*)?(?:opus[\s_-]*4\.7|4\.7[\s_-]*opus)"
            Model = "claude-opus-4.7"
        },
        @{
            Pattern = "(?i)(?:claude[\s_-]*)?(?:opus[\s_-]*4\.6|4\.6[\s_-]*opus)"
            Model = "claude-opus-4.6"
        },
        @{
            Pattern = "(?i)(?:(?:claude[\s_-]*)?(?:sonnet[\s_-]*4\.5|4\.5[\s_-]*sonnet)|\bsonnet\b)"
            Model = "claude-sonnet-4.5"
        },
        @{
            Pattern = "(?i)(?:(?:gpt[\s_-]*)?5(?:\.4)?[\s_-]*mini|\bmini\b)"
            Model = "gpt-5.4-mini"
        },
        @{
            Pattern = "(?i)(?:gpt[\s_-]*)?5\.5"
            Model = "gpt-5.5"
        },
        @{
            Pattern = "(?i)(?:gpt[\s_-]*)?5\.4"
            Model = "gpt-5.4"
        }
    )

    $mentions = New-Object System.Collections.Generic.List[object]

    foreach ($rule in $rules) {
        $matches = [System.Text.RegularExpressions.Regex]::Matches($Text, $rule.Pattern)
        foreach ($match in $matches) {
            $matchEnd = $match.Index + $match.Length
            $overlaps = $false

            foreach ($existing in $mentions) {
                $existingEnd = $existing.Index + $existing.Length
                if ($match.Index -lt $existingEnd -and $matchEnd -gt $existing.Index) {
                    $overlaps = $true
                    break
                }
            }

            if (-not $overlaps) {
                $mentions.Add([pscustomobject]@{
                    Index = $match.Index
                    Length = $match.Length
                    Model = $rule.Model
                    Text = $match.Value
                })
            }
        }
    }

    return ,@($mentions | Sort-Object Index)
}

function Resolve-ModelAlias {
    param(
        [string]$Value
    )

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return ""
    }

    $mentions = Find-ModelMentions -Text $Value
    if ($mentions.Count -gt 0) {
        return $mentions[0].Model
    }

    return $Value.Trim()
}

function Find-ModelTargetMentions {
    param(
        [string]$Text
    )

    $targets = New-Object System.Collections.Generic.List[object]
    $rules = @(
        @{
            Pattern = "(?i)copilot|code\s*review|review|cr|审查|评审|审"
            Target = "copilot"
        },
        @{
            Pattern = "(?i)codex|follow[\s_-]*up|followup|跟进|修复|修|处理"
            Target = "codex"
        }
    )

    foreach ($rule in $rules) {
        $matches = [System.Text.RegularExpressions.Regex]::Matches($Text, $rule.Pattern)
        foreach ($match in $matches) {
            $targets.Add([pscustomobject]@{
                Index = $match.Index
                Length = $match.Length
                Target = $rule.Target
            })
        }
    }

    return ,@($targets | Sort-Object Index)
}

function Resolve-NearestModelTarget {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Mention,
        [object[]]$Targets,
        [string]$ResolvedMode
    )

    if ($Targets.Count -eq 0) {
        if ($ResolvedMode -eq "followup") {
            return "codex"
        }

        return "copilot"
    }

    $mentionCenter = $Mention.Index + [Math]::Floor($Mention.Length / 2)
    $nearestTarget = ""
    $nearestDistance = [int]::MaxValue

    foreach ($target in $Targets) {
        $targetCenter = $target.Index + [Math]::Floor($target.Length / 2)
        $distance = [Math]::Abs($mentionCenter - $targetCenter)
        if ($distance -lt $nearestDistance) {
            $nearestDistance = $distance
            $nearestTarget = $target.Target
        }
    }

    if ([string]::IsNullOrWhiteSpace($nearestTarget)) {
        return "copilot"
    }

    return $nearestTarget
}

function Resolve-ModelSelectionFromIntent {
    param(
        [string]$IntentText,
        [string]$ResolvedMode
    )

    $selection = @{
        CopilotModel = ""
        CodexModel = ""
    }

    $mentions = Find-ModelMentions -Text $IntentText
    if ($mentions.Count -eq 0) {
        return $selection
    }

    $targets = Find-ModelTargetMentions -Text $IntentText

    foreach ($mention in $mentions) {
        $target = Resolve-NearestModelTarget -Mention $mention -Targets $targets -ResolvedMode $ResolvedMode
        if ($target -eq "codex") {
            if ([string]::IsNullOrWhiteSpace($selection.CodexModel)) {
                $selection.CodexModel = $mention.Model
            }
            continue
        }

        if ([string]::IsNullOrWhiteSpace($selection.CopilotModel)) {
            $selection.CopilotModel = $mention.Model
        }
    }

    return $selection
}

function Resolve-ModeFromIntent {
    param(
        [string]$IntentText
    )

    if ([string]::IsNullOrWhiteSpace($IntentText)) {
        return "review-current"
    }

    $normalized = $IntentText.ToLowerInvariant()
    $hasPush = $normalized.Contains("push") -or $normalized.Contains("publish") -or $normalized.Contains("推送")
    $hasReview = $normalized.Contains("review") -or $normalized.Contains("cr") -or $normalized.Contains("审查") -or $normalized.Contains("评审") -or $normalized.Contains("审")
    $hasFollowup = $normalized.Contains("follow") -or $normalized.Contains("fix") -or $normalized.Contains("repair") -or $normalized.Contains("address") -or $normalized.Contains("optimiz") -or $normalized.Contains("codex") -or $normalized.Contains("跟进") -or $normalized.Contains("修复") -or $normalized.Contains("处理") -or $normalized.Contains("优化") -or $normalized.Contains("修")

    if ($hasPush -and $hasFollowup) {
        return "push-review-followup"
    }

    if ($hasPush) {
        return "push-review"
    }

    if ($hasReview -and $hasFollowup) {
        return "review-followup"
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
        "review-followup" { return "Review the latest local change and let Codex continue with accepted fixes." }
        "followup" { return "Continue the latest Copilot review with Codex follow-up work." }
        default { return "Review the latest local change with Copilot." }
    }
}

$repoRoot = (& git rev-parse --show-toplevel 2>$null).Trim()
if ($LASTEXITCODE -ne 0) {
    throw "This command must be run inside a git repository."
}

$shellCommand = Resolve-PreferredShell
$intentText = (($Intent -join " ").Trim())
$resolvedMode = if ([string]::IsNullOrWhiteSpace($Mode)) {
    Resolve-ModeFromIntent -IntentText $intentText
} else {
    $Mode
}

$resolvedSummary = if ([string]::IsNullOrWhiteSpace($Summary)) {
    Resolve-DefaultSummary -ResolvedMode $resolvedMode
} else {
    $Summary
}

$modelSelection = Resolve-ModelSelectionFromIntent -IntentText $intentText -ResolvedMode $resolvedMode
$resolvedCopilotModel = if (-not [string]::IsNullOrWhiteSpace($Model)) {
    Resolve-ModelAlias -Value $Model
} elseif (-not [string]::IsNullOrWhiteSpace($modelSelection.CopilotModel)) {
    $modelSelection.CopilotModel
} else {
    "gpt-5.4"
}

$resolvedCodexModel = if (-not [string]::IsNullOrWhiteSpace($CodexModel)) {
    Resolve-ModelAlias -Value $CodexModel
} elseif (-not [string]::IsNullOrWhiteSpace($modelSelection.CodexModel)) {
    $modelSelection.CodexModel
} else {
    ""
}

$ensureIgnoreScript = Join-Path $PSScriptRoot "ensure-local-ignore.ps1"
& $shellCommand -NoLogo -NoProfile -ExecutionPolicy Bypass -File $ensureIgnoreScript -RepoRoot $repoRoot
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

switch ($resolvedMode) {
    { $_ -eq "review-current" -or $_ -eq "review-followup" } {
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
            "-Model", $resolvedCopilotModel
        )

        if (-not [string]::IsNullOrWhiteSpace($resolvedCodexModel)) {
            $startArgs += @("-CodexModel", $resolvedCodexModel)
        }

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

        if ($resolvedMode -eq "review-followup") {
            $startArgs += "-AutoCodexFollowup"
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
            "-Model", $resolvedCopilotModel
        )

        if (-not [string]::IsNullOrWhiteSpace($resolvedCodexModel)) {
            $pushArgs += @("-CodexModel", $resolvedCodexModel)
        }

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
            "-CodexCommand", $CodexCommand
        )

        if (-not [string]::IsNullOrWhiteSpace($resolvedCodexModel)) {
            $followupArgs += @("-Model", $resolvedCodexModel)
        }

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
            "-Model", $resolvedCopilotModel,
            "-AutoCodexFollowup"
        )

        if (-not [string]::IsNullOrWhiteSpace($resolvedCodexModel)) {
            $pushArgs += @("-CodexModel", $resolvedCodexModel)
        }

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

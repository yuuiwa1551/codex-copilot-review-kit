[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$RepoRoot,
    [Parameter(Mandatory = $true)]
    [string]$HandoffPath,
    [Parameter(Mandatory = $true)]
    [string]$ReportPath,
    [string]$OutputPath = "",
    [string]$ResponsePath = "",
    [string]$Model = ""
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Resolve-RepoPath {
    param(
        [Parameter(Mandatory = $true)]
        [string]$RepoRootValue,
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

    return [System.IO.Path]::GetFullPath((Join-Path $RepoRootValue $effectivePath))
}

function ConvertTo-YamlScalar {
    param(
        [AllowNull()]
        [string]$Value
    )

    if ($null -eq $Value) {
        $safe = ""
    } else {
        $safe = $Value.Replace("'", "''")
    }

    return "'$safe'"
}

function Resolve-PreferredShell {
    $pwshCommand = Get-Command pwsh -ErrorAction SilentlyContinue
    if ($pwshCommand) {
        return $pwshCommand.Source
    }

    return (Get-Command powershell.exe -ErrorAction Stop).Source
}

$repoRootFull = [System.IO.Path]::GetFullPath($RepoRoot)
$ensureIgnoreScript = Join-Path $PSScriptRoot "ensure-local-ignore.ps1"
$shellCommand = Resolve-PreferredShell
& $shellCommand -NoLogo -NoProfile -ExecutionPolicy Bypass -File $ensureIgnoreScript -RepoRoot $repoRootFull | Out-Null
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}
$handoffFull = Resolve-RepoPath -RepoRootValue $repoRootFull -PathValue $HandoffPath -DefaultRelativePath ".codex-workflows/copilot-review/copilot-review-handoff.md"
$reportFull = Resolve-RepoPath -RepoRootValue $repoRootFull -PathValue $ReportPath -DefaultRelativePath ".codex-workflows/copilot-review/reports/copilot-review.md"
$outputFull = Resolve-RepoPath -RepoRootValue $repoRootFull -PathValue $OutputPath -DefaultRelativePath ".codex-workflows/copilot-review/codex-review-followup.md"
$responseFull = Resolve-RepoPath -RepoRootValue $repoRootFull -PathValue $ResponsePath -DefaultRelativePath ".codex-workflows/copilot-review/followups/codex-review-response.md"

if (-not (Test-Path -LiteralPath $handoffFull)) {
    throw "Handoff file not found: $handoffFull"
}

if (-not (Test-Path -LiteralPath $reportFull)) {
    throw "Review report not found: $reportFull"
}

$outputDirectory = Split-Path -Parent $outputFull
New-Item -ItemType Directory -Path $outputDirectory -Force | Out-Null

$responseDirectory = Split-Path -Parent $responseFull
New-Item -ItemType Directory -Path $responseDirectory -Force | Out-Null
$recommendedModel = if ([string]::IsNullOrWhiteSpace($Model)) {
    "Codex CLI default"
} else {
    $Model
}

$content = @(
    "---",
    "generated_at_utc: $(ConvertTo-YamlScalar -Value ([DateTime]::UtcNow.ToString("o")))",
    "repo_root: $(ConvertTo-YamlScalar -Value $repoRootFull)",
    "handoff_path: $(ConvertTo-YamlScalar -Value $handoffFull)",
    "report_path: $(ConvertTo-YamlScalar -Value $reportFull)",
    "response_path: $(ConvertTo-YamlScalar -Value $responseFull)",
    "recommended_model: $(ConvertTo-YamlScalar -Value $recommendedModel)",
    "---",
    "",
    "# Codex Review Follow-up",
    "",
    "Read these files in full before changing code:",
    "",
    "- Copilot review handoff: ``$handoffFull``",
    "- Copilot review report: ``$reportFull``",
    "",
    "Your task:",
    "",
    "1. Fix only findings that are genuinely valid. Do not change correct code just to match the review.",
    "2. For each accepted finding, make the smallest safe fix that matches the repository's existing style and architecture.",
    "3. If you reject a finding, explain why in the final summary.",
    "4. Run the most relevant validation for the accepted fixes. If validation cannot run, state why and note the remaining risk.",
    "5. Do not create commits, push changes, or open a PR.",
    "6. Write the final summary in Simplified Chinese to ``$responseFull``.",
    "",
    "The final summary must include:",
    "",
    "- Accepted and fixed findings",
    "- Rejected findings and the reason for rejecting them",
    "- Validation that was run",
    "- Remaining risks or worthwhile next improvements"
) -join [Environment]::NewLine

Set-Content -LiteralPath $outputFull -Value $content -Encoding UTF8

Write-Host "Updated Codex review follow-up: $outputFull"

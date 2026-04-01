[CmdletBinding()]
param(
    [string]$CodexHome = "",
    [string]$CopilotRoot = "",
    [string]$BinRoot = "",
    [switch]$RemoveCopilotAssets
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Resolve-FullPath {
    param(
        [Parameter(Mandatory = $true)]
        [string]$PathValue
    )

    if ([System.IO.Path]::IsPathRooted($PathValue)) {
        return [System.IO.Path]::GetFullPath($PathValue)
    }

    return [System.IO.Path]::GetFullPath((Join-Path (Get-Location) $PathValue))
}

function Resolve-DefaultCodexHome {
    if (-not [string]::IsNullOrWhiteSpace($env:CODEX_HOME)) {
        return [System.IO.Path]::GetFullPath($env:CODEX_HOME)
    }

    return [System.IO.Path]::GetFullPath((Join-Path $env:USERPROFILE ".codex"))
}

$resolvedCodexHome = if ([string]::IsNullOrWhiteSpace($CodexHome)) {
    Resolve-DefaultCodexHome
} else {
    Resolve-FullPath -PathValue $CodexHome
}

$resolvedCopilotRoot = if ([string]::IsNullOrWhiteSpace($CopilotRoot)) {
    [System.IO.Path]::GetFullPath((Join-Path $env:USERPROFILE ".copilot"))
} else {
    Resolve-FullPath -PathValue $CopilotRoot
}

$resolvedBinRoot = if ([string]::IsNullOrWhiteSpace($BinRoot)) {
    [System.IO.Path]::GetFullPath((Join-Path $env:APPDATA "npm"))
} else {
    Resolve-FullPath -PathValue $BinRoot
}

$skillTarget = Join-Path $resolvedCodexHome "skills\codex-copilot-review"
if (Test-Path -LiteralPath $skillTarget) {
    Remove-Item -LiteralPath $skillTarget -Recurse -Force
    Write-Host "Removed skill: $skillTarget"
}

foreach ($name in @("codex-review", "codex-copilot-review")) {
    foreach ($extension in @(".ps1", ".cmd")) {
        $path = Join-Path $resolvedBinRoot "$name$extension"
        if (Test-Path -LiteralPath $path) {
            Remove-Item -LiteralPath $path -Force
            Write-Host "Removed wrapper: $path"
        }
    }
}

if ($RemoveCopilotAssets) {
    foreach ($path in @(
        (Join-Path $resolvedCopilotRoot "agents\opus-review.agent.md"),
        (Join-Path $resolvedCopilotRoot "skills\diff-review\SKILL.md")
    )) {
        if (Test-Path -LiteralPath $path) {
            Remove-Item -LiteralPath $path -Force
            Write-Host "Removed Copilot asset: $path"
        }
    }
}

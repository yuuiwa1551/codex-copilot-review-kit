[CmdletBinding()]
param(
    [string]$CodexHome = "",
    [string]$CopilotRoot = "",
    [string]$BinRoot = "",
    [switch]$Force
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

function Test-CommandAvailable {
    param(
        [Parameter(Mandatory = $true)]
        [string]$CommandName
    )

    return $null -ne (Get-Command $CommandName -ErrorAction SilentlyContinue)
}

function New-CommandWrappers {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ResolvedBinRoot,
        [Parameter(Mandatory = $true)]
        [string]$InvokeScriptPath
    )

    $wrapperNames = @("codex-review", "codex-copilot-review")
    $escapedScript = $InvokeScriptPath.Replace("'", "''")

    foreach ($name in $wrapperNames) {
        $ps1Path = Join-Path $ResolvedBinRoot "$name.ps1"
        $cmdPath = Join-Path $ResolvedBinRoot "$name.cmd"

        $ps1Content = @(
            "#!/usr/bin/env pwsh",
            '$basedir = Split-Path $MyInvocation.MyCommand.Definition -Parent',
            '$pwsh = Join-Path $basedir "pwsh.exe"',
            ('$script = ''{0}''' -f $escapedScript),
            "",
            'if (Test-Path $pwsh) {',
            '  & $pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File $script @args',
            '} else {',
            '  & "pwsh" -NoLogo -NoProfile -ExecutionPolicy Bypass -File $script @args',
            '}',
            "",
            'exit $LASTEXITCODE'
        ) -join [Environment]::NewLine

        $cmdContent = @(
            "@ECHO off",
            "SETLOCAL",
            'SET "_pwsh=%~dp0pwsh.exe"',
            ('SET "_script={0}"' -f $InvokeScriptPath),
            "",
            'IF EXIST "%_pwsh%" (',
            '  "%_pwsh%" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%_script%" %*',
            ') ELSE (',
            '  pwsh -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%_script%" %*',
            ')'
        ) -join [Environment]::NewLine

        Set-Content -LiteralPath $ps1Path -Value $ps1Content -Encoding UTF8
        Set-Content -LiteralPath $cmdPath -Value $cmdContent -Encoding ASCII
    }
}

$packageRoot = Join-Path $PSScriptRoot "package"
$skillSource = Join-Path $packageRoot "codex-copilot-review"
if (-not (Test-Path -LiteralPath $skillSource)) {
    throw "Skill package not found: $skillSource"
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
$agentTarget = Join-Path $resolvedCopilotRoot "agents\opus-review.agent.md"
$copilotSkillTarget = Join-Path $resolvedCopilotRoot "skills\diff-review\SKILL.md"
$invokeScriptTarget = Join-Path $skillTarget "scripts\invoke-codex-copilot-review.ps1"

if ((Test-Path -LiteralPath $skillTarget) -and -not $Force) {
    throw "Target skill already exists at $skillTarget. Re-run with -Force to replace it."
}

if (Test-Path -LiteralPath $skillTarget) {
    Remove-Item -LiteralPath $skillTarget -Recurse -Force
}

New-Item -ItemType Directory -Path (Split-Path -Parent $skillTarget) -Force | Out-Null
Copy-Item -LiteralPath $skillSource -Destination $skillTarget -Recurse -Force

New-Item -ItemType Directory -Path (Split-Path -Parent $agentTarget) -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $skillTarget "assets\copilot\agents\opus-review.agent.md") -Destination $agentTarget -Force

New-Item -ItemType Directory -Path (Split-Path -Parent $copilotSkillTarget) -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $skillTarget "assets\copilot\skills\diff-review\SKILL.md") -Destination $copilotSkillTarget -Force

New-Item -ItemType Directory -Path $resolvedBinRoot -Force | Out-Null
New-CommandWrappers -ResolvedBinRoot $resolvedBinRoot -InvokeScriptPath $invokeScriptTarget

$pathEntries = @($env:PATH -split ';' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object { [System.IO.Path]::GetFullPath($_) })
$binOnPath = $pathEntries -contains $resolvedBinRoot

Write-Host "Installed Codex skill to: $skillTarget"
Write-Host "Installed Copilot agent to: $agentTarget"
Write-Host "Installed Copilot skill to: $copilotSkillTarget"
Write-Host "Installed command wrappers to: $resolvedBinRoot"

if (-not $binOnPath) {
    Write-Warning "$resolvedBinRoot is not on PATH for this shell. Add it to PATH or call the wrapper scripts directly."
}

foreach ($requiredCommand in @("git", "codex", "copilot")) {
    if (-not (Test-CommandAvailable -CommandName $requiredCommand)) {
        Write-Warning "Required command '$requiredCommand' was not found on PATH. Install it before running the review workflow."
    }
}

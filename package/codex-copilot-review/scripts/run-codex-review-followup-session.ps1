[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$RepoRoot,
    [Parameter(Mandatory = $true)]
    [string]$FollowupPath,
    [Parameter(Mandatory = $true)]
    [string]$ResponsePath,
    [string]$CodexCommand = "",
    [string]$Model = ""
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Resolve-CodexLauncher {
    param(
        [string]$RequestedCommand
    )

    if (-not [string]::IsNullOrWhiteSpace($RequestedCommand)) {
        $trimmed = $RequestedCommand.Trim()
        if (Test-Path -LiteralPath $trimmed) {
            return [System.IO.Path]::GetFullPath($trimmed)
        }

        return $trimmed
    }

    $codexCommand = Get-Command codex -ErrorAction SilentlyContinue
    if ($codexCommand) {
        return $codexCommand.Source
    }

    throw "Could not find Codex CLI. Install `codex`, or pass -CodexCommand with `codex` or a full executable path."
}

$repoRootFull = [System.IO.Path]::GetFullPath($RepoRoot)
$followupFull = [System.IO.Path]::GetFullPath($FollowupPath)
$responseFull = [System.IO.Path]::GetFullPath($ResponsePath)
$responseDirectory = Split-Path -Parent $responseFull
New-Item -ItemType Directory -Path $responseDirectory -Force | Out-Null

if (-not (Test-Path -LiteralPath $followupFull)) {
    throw "Follow-up file not found: $followupFull"
}

$launcher = Resolve-CodexLauncher -RequestedCommand $CodexCommand
$prompt = Get-Content -LiteralPath $followupFull -Raw
$lastMessagePath = [System.IO.Path]::Combine($responseDirectory, ([System.IO.Path]::GetFileNameWithoutExtension($responseFull) + ".last-message.tmp"))
$displayModel = if ([string]::IsNullOrWhiteSpace($Model)) {
    "Codex CLI default"
} else {
    $Model
}

Set-Location $repoRootFull

$header = @(
    "# Codex 审查跟进结果",
    "",
    "- 生成时间： $(Get-Date -Format "yyyy-MM-dd HH:mm:ss zzz")",
    "- 仓库根目录： ``$repoRootFull``",
    "- 跟进任务文件： ``$followupFull``",
    "- 模型： ``$displayModel``",
    "",
    "## 输出",
    ""
) -join [Environment]::NewLine

Set-Content -LiteralPath $responseFull -Value $header -Encoding UTF8

Write-Host "Starting Codex follow-up in $repoRootFull"
Write-Host "Follow-up file: $followupFull"
Write-Host "Response file: $responseFull"
Write-Host ""

$null = Set-Content -LiteralPath $lastMessagePath -Value "" -Encoding UTF8
$codexArgs = @(
    "exec",
    "-C", $repoRootFull
)

if (-not [string]::IsNullOrWhiteSpace($Model)) {
    $codexArgs += @("-m", $Model)
}

$codexArgs += @("--full-auto", "--output-last-message", $lastMessagePath, "-")

try {
    $output = $prompt | & $launcher @codexArgs 2>&1
    $output | Out-Host

    if ($LASTEXITCODE -ne 0) {
        throw "Codex CLI exited with code $LASTEXITCODE."
    }

    $lastMessage = Get-Content -LiteralPath $lastMessagePath -Raw
    Add-Content -LiteralPath $responseFull -Value $lastMessage -Encoding UTF8
} finally {
    Remove-Item -LiteralPath $lastMessagePath -Force -ErrorAction SilentlyContinue
}

Write-Host ""
Write-Host "Codex follow-up completed. Response saved to: $responseFull"

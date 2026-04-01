[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$RepoRoot,
    [Parameter(Mandatory = $true)]
    [string]$FollowupPath,
    [Parameter(Mandatory = $true)]
    [string]$ResponsePath,
    [string]$CodexCommand = "",
    [string]$Model = "gpt-5.4"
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

Set-Location $repoRootFull

$header = @(
    "# Codex 审查跟进结果",
    "",
    "- 生成时间： $(Get-Date -Format "yyyy-MM-dd HH:mm:ss zzz")",
    "- 仓库根目录： ``$repoRootFull``",
    "- 跟进任务文件： ``$followupFull``",
    "- 模型： ``$Model``",
    "",
    "## 输出",
    ""
) -join [Environment]::NewLine

Set-Content -Path $responseFull -Value $header -Encoding UTF8

Write-Host "Starting Codex follow-up in $repoRootFull"
Write-Host "Follow-up file: $followupFull"
Write-Host "Response file: $responseFull"
Write-Host ""

$null = Set-Content -Path $lastMessagePath -Value "" -Encoding UTF8
$output = $prompt | & $launcher exec -C $repoRootFull -m $Model --full-auto --output-last-message $lastMessagePath - 2>&1
$output | Out-Host

if ($LASTEXITCODE -ne 0) {
    throw "Codex CLI exited with code $LASTEXITCODE."
}

$lastMessage = Get-Content -LiteralPath $lastMessagePath -Raw
Add-Content -Path $responseFull -Value $lastMessage -Encoding UTF8
Remove-Item -LiteralPath $lastMessagePath -Force -ErrorAction SilentlyContinue

Write-Host ""
Write-Host "Codex follow-up completed. Response saved to: $responseFull"

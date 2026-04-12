[CmdletBinding()]
param(
    [string]$Version = "0.1.0",
    [string]$OutputRoot = ""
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

$kitRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$resolvedOutputRoot = if ([string]::IsNullOrWhiteSpace($OutputRoot)) {
    Join-Path $kitRoot "artifacts"
} else {
    Resolve-FullPath -PathValue $OutputRoot
}

$stageRoot = Join-Path $resolvedOutputRoot "stage"
$archiveBaseName = "codex-copilot-review-kit-$Version"
$archiveRoot = Join-Path $stageRoot $archiveBaseName
$archivePath = Join-Path $resolvedOutputRoot "$archiveBaseName.zip"
$checksumPath = "$archivePath.sha256"

if (Test-Path -LiteralPath $archiveRoot) {
    Remove-Item -LiteralPath $archiveRoot -Recurse -Force
}

if (Test-Path -LiteralPath $archivePath) {
    Remove-Item -LiteralPath $archivePath -Force
}

if (Test-Path -LiteralPath $checksumPath) {
    Remove-Item -LiteralPath $checksumPath -Force
}

New-Item -ItemType Directory -Path $archiveRoot -Force | Out-Null

foreach ($relative in @("install.ps1", "uninstall.ps1", "README.md", "CHANGELOG.md", "LICENSE", "package")) {
    Copy-Item -LiteralPath (Join-Path $kitRoot $relative) -Destination (Join-Path $archiveRoot $relative) -Recurse -Force
}

Compress-Archive -Path (Join-Path $archiveRoot "*") -DestinationPath $archivePath -CompressionLevel Optimal
$hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $archivePath).Hash
Set-Content -LiteralPath $checksumPath -Value "$hash  $(Split-Path -Leaf $archivePath)" -Encoding ASCII

Write-Host "Created archive: $archivePath"
Write-Host "Created checksum: $checksumPath"

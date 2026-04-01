[CmdletBinding()]
param(
    [string]$RepoRoot = ""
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

    if ($result -is [System.Array]) {
        $cleaned = @($result | ForEach-Object { "$_".TrimEnd() } | Where-Object { $_ -ne "" })
        return ,$cleaned
    }

    $text = "$result".Trim()
    if ($text.Length -eq 0) {
        return ,@()
    }

    return ,@($text)
}

$repoRootFull = if ([string]::IsNullOrWhiteSpace($RepoRoot)) {
    (Invoke-Git -Arguments @("rev-parse", "--show-toplevel"))[0]
} else {
    [System.IO.Path]::GetFullPath($RepoRoot)
}

$excludePath = Join-Path $repoRootFull ".git\info\exclude"
$excludeDirectory = Split-Path -Parent $excludePath
New-Item -ItemType Directory -Path $excludeDirectory -Force | Out-Null

$pattern = "/.codex-workflows/"
$existingContent = if (Test-Path -LiteralPath $excludePath) {
    Get-Content -LiteralPath $excludePath
} else {
    @()
}

if ($existingContent -contains $pattern) {
    Write-Host "Local git exclude already contains: $pattern"
    exit 0
}

$newLines = New-Object System.Collections.Generic.List[string]
foreach ($line in $existingContent) {
    $newLines.Add($line)
}

if ($newLines.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace($newLines[$newLines.Count - 1])) {
    $newLines.Add("")
}

$newLines.Add("# codex-copilot-review runtime outputs")
$newLines.Add($pattern)

Set-Content -LiteralPath $excludePath -Value $newLines -Encoding UTF8
Write-Host "Updated local git exclude: $excludePath"

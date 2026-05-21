[CmdletBinding()]
param(
    [string]$BaseRef = "",
    [string]$HeadRef = "HEAD",
    [string]$OutputPath = "",
    [string]$Summary = "",
    [string[]]$ReviewFocus = @(),
    [string[]]$ValidationNote = @(),
    [switch]$AllowEmpty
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

function Test-GitRefExists {
    param(
        [Parameter(Mandatory = $true)]
        [string]$RefName
    )

    $null = & git rev-parse --verify --quiet $RefName 2>$null
    return $LASTEXITCODE -eq 0
}

function Resolve-PreferredShell {
    $pwshCommand = Get-Command pwsh -ErrorAction SilentlyContinue
    if ($pwshCommand) {
        return $pwshCommand.Source
    }

    return (Get-Command powershell.exe -ErrorAction Stop).Source
}

function Resolve-RepoPath {
    param(
        [Parameter(Mandatory = $true)]
        [string]$RepoRoot,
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

    return [System.IO.Path]::GetFullPath((Join-Path $RepoRoot $effectivePath))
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

function New-BulletLines {
    param(
        [string[]]$Items,
        [string]$Fallback
    )

    if ($Items.Count -eq 0) {
        return @("- $Fallback")
    }

    return @($Items | ForEach-Object { "- $_" })
}

function Resolve-DefaultBaseRef {
    $candidates = New-Object System.Collections.Generic.List[string]
    $originHead = (& git rev-parse --abbrev-ref origin/HEAD 2>$null)
    if ($LASTEXITCODE -eq 0) {
        $originHeadValue = "$originHead".Trim()
        if (-not [string]::IsNullOrWhiteSpace($originHeadValue) -and $originHeadValue -ne "origin/HEAD") {
            $candidates.Add($originHeadValue)
        }
    }

    foreach ($candidate in @("origin/main", "origin/master", "main", "master")) {
        if (-not $candidates.Contains($candidate)) {
            $candidates.Add($candidate)
        }
    }

    foreach ($candidate in $candidates) {
        if (Test-GitRefExists -RefName $candidate) {
            return $candidate
        }
    }

    throw "Could not determine a default base ref. Pass -BaseRef explicitly."
}

$repoRoot = (Invoke-Git -Arguments @("rev-parse", "--show-toplevel"))[0]
$ensureIgnoreScript = Join-Path $PSScriptRoot "ensure-local-ignore.ps1"
$shellCommand = Resolve-PreferredShell
& $shellCommand -NoLogo -NoProfile -ExecutionPolicy Bypass -File $ensureIgnoreScript -RepoRoot $repoRoot | Out-Null
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}
$resolvedBaseRef = if ([string]::IsNullOrWhiteSpace($BaseRef)) {
    Resolve-DefaultBaseRef
} else {
    $BaseRef.Trim()
}

$branchName = (Invoke-Git -Arguments @("rev-parse", "--abbrev-ref", $HeadRef))[0]
$headSha = (Invoke-Git -Arguments @("rev-parse", $HeadRef))[0]
$mergeBase = (Invoke-Git -Arguments @("merge-base", $resolvedBaseRef, $HeadRef))[0]
$changedFiles = Invoke-Git -Arguments @("diff", "--name-only", $mergeBase, $headSha)

if (-not $AllowEmpty -and $changedFiles.Count -eq 0) {
    throw "No changed files were found between $mergeBase and $headSha."
}

$outputFullPath = Resolve-RepoPath -RepoRoot $repoRoot -PathValue $OutputPath -DefaultRelativePath ".codex-workflows/copilot-review/copilot-review-handoff.md"
$outputDirectory = Split-Path -Parent $outputFullPath
New-Item -ItemType Directory -Path $outputDirectory -Force | Out-Null

$summaryText = if ([string]::IsNullOrWhiteSpace($Summary)) {
    "No explicit summary was supplied for this handoff."
} else {
    $Summary.Trim()
}

$focusLines = New-BulletLines -Items $ReviewFocus -Fallback "No extra focus items were supplied. Prioritize correctness, regressions, security, and test gaps."
$validationLines = New-BulletLines -Items $ValidationNote -Fallback "No explicit validation note was supplied."
$fileLines = New-BulletLines -Items $changedFiles -Fallback "No changed files detected."

$frontmatter = @(
    "---",
    "generated_at_utc: $(ConvertTo-YamlScalar -Value ([DateTime]::UtcNow.ToString("o")))",
    "repo_root: $(ConvertTo-YamlScalar -Value $repoRoot)",
    "branch: $(ConvertTo-YamlScalar -Value $branchName)",
    "base_ref: $(ConvertTo-YamlScalar -Value $resolvedBaseRef)",
    "head_ref: $(ConvertTo-YamlScalar -Value $HeadRef)",
    "merge_base: $(ConvertTo-YamlScalar -Value $mergeBase)",
    "head_sha: $(ConvertTo-YamlScalar -Value $headSha)",
    "diff_range: $(ConvertTo-YamlScalar -Value "$mergeBase..$headSha")",
    "changed_files:"
)

foreach ($file in $changedFiles) {
    $frontmatter += "  - $(ConvertTo-YamlScalar -Value $file)"
}

if ($changedFiles.Count -eq 0) {
    $frontmatter += "  - $(ConvertTo-YamlScalar -Value ([string]::Empty))"
}

$frontmatter += "---"

$body = @(
    "# Copilot Review Handoff",
    "",
    "This file is generated by the global Codex Copilot Review skill.",
    "",
    "## Summary",
    "",
    $summaryText,
    "",
    "## Diff Range",
    "",
    "- Base ref: ``$resolvedBaseRef``",
    "- Head ref: ``$HeadRef``",
    "- Merge base: ``$mergeBase``",
    "- Head SHA: ``$headSha``",
    "- Review diff: ``$mergeBase..$headSha``",
    "",
    "## Files To Read",
    ""
)

$body += $fileLines
$body += @(
    "",
    "## Review Focus",
    ""
)
$body += $focusLines
$body += @(
    "",
    "## Validation Notes",
    ""
)
$body += $validationLines
$body += @(
    "",
    "## Reviewer Instructions",
    "",
    "1. Read this handoff file first.",
    "2. Review only the diff range above.",
    "3. Focus on real bugs, regressions, security issues, and missing tests.",
    "4. Do not modify code during review."
)

$content = ($frontmatter + @("") + $body) -join [Environment]::NewLine
Set-Content -LiteralPath $outputFullPath -Value $content -Encoding UTF8

Write-Host "Updated Copilot review handoff: $outputFullPath"

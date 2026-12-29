#requires -Version 5.1
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$scratch = Join-Path ([IO.Path]::GetTempPath()) "LowBarUAT-$([guid]::NewGuid().ToString('N'))"
$null = New-Item -ItemType Directory -Path $scratch

$release = & (Join-Path $PSScriptRoot 'Build/New-LowBarRelease.ps1') `
    -OutputPath (Join-Path $scratch 'Release')

Set-Location -LiteralPath $scratch
Import-Module -Name $release.StagedModulePath -Force

$result = Invoke-LowBar `
    -ModuleRoot $release.StagedModulePath `
    -TestsPath (Join-Path $PSScriptRoot 'Tests') `
    -ReportFormat Html `
    -Passthru

$reportRoot = Join-Path $release.StagedModulePath 'Tests'
$xmlReport = Get-ChildItem -LiteralPath $reportRoot -Filter 'LowBar.StandardTests.*.xml' -File |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 1
$htmlReport = Get-ChildItem -LiteralPath $reportRoot -Filter 'LowBar.StandardTests.*.html' -File |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 1

[xml]$xml = Get-Content -LiteralPath $xmlReport.FullName -Raw
$failures = @($xml.SelectNodes('//test-case/failure/message'))
$recommendations = @(
    $failures | Where-Object { $_.InnerText -match 'Recommendation: ' }
)
$available = [bool](Get-Command Invoke-LowBar -ErrorAction SilentlyContinue)
$pass = $result.FailedCount -eq 0 -and
    $failures.Count -eq 0 -and
    $recommendations.Count -eq 0 -and
    $available
$outcome = if ($pass) { 'PASS' } else { 'FAIL' }

open $htmlReport.FullName

[pscustomobject]@{
    Result                = $outcome
    Passed                = $result.PassedCount
    Failed                = $result.FailedCount
    Skipped               = $result.SkippedCount
    XmlFailures           = $failures.Count
    Recommendations       = $recommendations.Count
    InvokeLowBarAvailable = $available
    HtmlReport            = $htmlReport.FullName
    XmlReport             = $xmlReport.FullName
    Scratch               = $scratch
}

if (-not $pass) {
    throw "Self-scan UAT failed. Inspect the reports under '$scratch'."
}

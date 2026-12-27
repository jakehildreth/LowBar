#requires -Version 5.1
<#
.SYNOPSIS
    Validates one published LowBar distribution channel and captures release evidence.
.DESCRIPTION
    Installs LowBar from PowerShell Gallery or a GitHub release ZIP, imports it by name
    from an unrelated directory, and exercises both public commands against a clean
    scratch target. The run proves explicit HTML overrides the generated configuration,
    target-rooted XML and HTML output, embedded fonts and license notices, and an
    interactive offline report review. Evidence is written outside the repository.
.PARAMETER Channel
    Gallery installs the published Gallery package with its declared dependencies.
    Zip downloads the published GitHub release and installs Pester and PSScriptAnalyzer
    separately before manually installing LowBar.
.PARAMETER Version
    Published CalVer version in yyyy.M.dHHmm format.
.PARAMETER EvidencePath
    New directory outside the LowBar repository for evidence.json, a transcript,
    the generated configuration, and copies of the XML and HTML reports.
.EXAMPLE
    ./Build/Test-LowBarPublishedChannel.ps1 -Channel Gallery -Version '2026.12.271530' -EvidencePath "$HOME/LowBarUAT/2026.12.271530/Gallery"

    Runs Gallery UAT in Windows PowerShell 5.1.
.EXAMPLE
    ./Build/Test-LowBarPublishedChannel.ps1 -Channel Zip -Version '2026.12.271530' -EvidencePath "$HOME/LowBarUAT/2026.12.271530/Zip"

    Runs GitHub ZIP UAT in PowerShell 7.
.OUTPUTS
    System.Management.Automation.PSCustomObject
.NOTES
    Gallery requires Windows PowerShell 5.1. Zip requires PowerShell 7.
    The reviewer must disable network access when prompted, inspect the opened report,
    and enter PASS or FAIL. No live result is inferred without that review.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('Gallery', 'Zip')]
    [string]$Channel,

    [Parameter(Mandatory)]
    [ValidatePattern('^\d{4}\.\d{1,2}\.\d{1,2}\d{4}$')]
    [string]$Version,

    [Parameter(Mandatory)]
    [string]$EvidencePath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repositoryRoot = Split-Path $PSScriptRoot -Parent
$EvidencePath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($EvidencePath)
$repositoryFullPath = [IO.Path]::GetFullPath($repositoryRoot).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
$evidenceFullPath = [IO.Path]::GetFullPath($EvidencePath).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
$pathComparison = if ($env:OS -eq 'Windows_NT') {
    [StringComparison]::OrdinalIgnoreCase
} else {
    [StringComparison]::Ordinal
}
$repositoryPrefix = $repositoryFullPath + [IO.Path]::DirectorySeparatorChar
if ($evidenceFullPath.Equals($repositoryFullPath, $pathComparison) -or
    $evidenceFullPath.StartsWith($repositoryPrefix, $pathComparison)) {
    throw 'EvidencePath must be outside the repository so UAT leaves the checkout unchanged.'
}
if (Test-Path -LiteralPath $evidenceFullPath) {
    throw "EvidencePath '$evidenceFullPath' already exists. Choose a new directory to preserve earlier evidence."
}

$EvidencePath = $evidenceFullPath
$null = New-Item -ItemType Directory -Path $EvidencePath
$evidence = [ordered]@{
    SchemaVersion = 1
    Channel       = $Channel
    Version       = $Version
    StartedUtc    = (Get-Date).ToUniversalTime().ToString('o')
    Host          = [ordered]@{
        PSVersion = $PSVersionTable.PSVersion.ToString()
        PSEdition = $PSVersionTable.PSEdition
        OS        = [Environment]::OSVersion.VersionString
    }
    Overall       = 'Failed'
    Checks        = [ordered]@{}
}

$currentStep = 'Runtime'
$transcriptStarted = $false
$originalLocation = Get-Location
$originalModulePath = $env:PSModulePath
$scratchRoot = $null

try {
    $isWindowsPowerShell51 = $env:OS -eq 'Windows_NT' -and
        $PSVersionTable.PSEdition -eq 'Desktop' -and
        $PSVersionTable.PSVersion -eq [version]'5.1'
    $isPowerShell7 = $PSVersionTable.PSEdition -eq 'Core' -and
        $PSVersionTable.PSVersion.Major -ge 7
    if ($Channel -eq 'Gallery' -and -not $isWindowsPowerShell51) {
        throw 'Gallery UAT requires Windows PowerShell 5.1.'
    }
    if ($Channel -eq 'Zip' -and -not $isPowerShell7) {
        throw 'GitHub ZIP UAT requires PowerShell 7 or later.'
    }
    $evidence.Checks.Runtime = 'Passed'

    $currentStep = 'Repository baseline'
    $beforeStatus = @(& git -C $repositoryRoot status --porcelain)
    if ($LASTEXITCODE -ne 0) {
        throw 'Could not capture the repository status before UAT.'
    }
    $evidence.Checks.'Repository baseline' = 'Passed'

    $scratchRoot = Join-Path ([IO.Path]::GetTempPath()) "LowBar-UAT-$Channel-$([guid]::NewGuid().ToString('N'))"
    $unrelatedPath = Join-Path $scratchRoot 'Elsewhere'
    $null = New-Item -ItemType Directory -Path $unrelatedPath -Force
    $evidence.ScratchRoot = $scratchRoot
    Set-Location -LiteralPath $unrelatedPath

    $currentStep = 'Installation'
    $null = Start-Transcript -Path (Join-Path $EvidencePath 'transcript.txt')
    $transcriptStarted = $true
    Set-PSRepository -Name PSGallery -InstallationPolicy Trusted
    if ($Channel -eq 'Gallery') {
        Install-Module -Name LowBar -Repository PSGallery -RequiredVersion $Version -Scope CurrentUser -Force -AllowClobber
    } else {
        Install-Module -Name Pester -MinimumVersion '5.2.0' -Scope CurrentUser
        Install-Module -Name PSScriptAnalyzer -MinimumVersion '1.25.0' -Scope CurrentUser

        $zipPath = Join-Path $scratchRoot "LowBar.$Version.zip"
        $releaseUri = "https://github.com/jakehildreth/LowBar/releases/download/$Version/LowBar.$Version.zip"
        Invoke-WebRequest -Uri $releaseUri -OutFile $zipPath
        $extractRoot = Join-Path $scratchRoot 'Extracted'
        Expand-Archive -LiteralPath $zipPath -DestinationPath $extractRoot
        $installRoot = Join-Path $scratchRoot 'Modules'
        $null = New-Item -ItemType Directory -Path $installRoot
        Copy-Item -LiteralPath (Join-Path $extractRoot 'LowBar') -Destination $installRoot -Recurse
        $env:PSModulePath = @($installRoot, $originalModulePath) -join [IO.Path]::PathSeparator
        $evidence.ZipInstallRoot = $installRoot
    }
    $evidence.Checks.Installation = 'Passed'

    $currentStep = 'Exports'
    Import-Module -Name LowBar -RequiredVersion $Version -Force
    $module = Get-Module -Name LowBar | Select-Object -First 1
    if ($null -eq $module -or $module.Version -ne [version]$Version) {
        throw "Imported LowBar does not match published version '$Version'."
    }
    $exportedFunctions = @($module.ExportedFunctions.Keys | Sort-Object)
    $exportedCmdlets = @($module.ExportedCmdlets.Keys | Sort-Object)
    $exportedAliases = @($module.ExportedAliases.Keys | Sort-Object)
    $exportedVariables = @($module.ExportedVariables.Keys | Sort-Object)
    if (($exportedFunctions -join ',') -ne 'Invoke-LowBar,New-LowBarConfig' -or
        $exportedCmdlets.Count -ne 0 -or $exportedAliases.Count -ne 0 -or $exportedVariables.Count -ne 0) {
        throw "Unexpected LowBar exports: functions=$($exportedFunctions -join ','); cmdlets=$($exportedCmdlets -join ','); aliases=$($exportedAliases -join ','); variables=$($exportedVariables -join ',')."
    }
    $evidence.Exports = [ordered]@{
        Functions = $exportedFunctions
        Cmdlets   = $exportedCmdlets
        Aliases   = $exportedAliases
        Variables = $exportedVariables
    }
    $evidence.ModuleBase = $module.ModuleBase
    $evidence.Checks.Exports = 'Passed'

    $currentStep = 'Scratch target'
    $targetRoot = Join-Path $scratchRoot 'Target'
    $targetTests = Join-Path $targetRoot 'Tests'
    $null = New-Item -ItemType Directory -Path (Join-Path $targetRoot 'Public') -Force
    $null = New-Item -ItemType Directory -Path $targetTests -Force
    Set-Content -LiteralPath (Join-Path $targetRoot 'Public/Get-Target.ps1') -Encoding UTF8 -Value @'
function Get-Target {
    <#
    .SYNOPSIS
        Gets a target value.
    .DESCRIPTION
        Returns the supplied target value.
    .PARAMETER Value
        Value to return.
    .EXAMPLE
        Get-Target -Value 1
    .OUTPUTS
        System.Int32
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param([int]$Value)
    $Value
}
'@
    Set-Content -LiteralPath (Join-Path $targetRoot 'Target.psm1') -Encoding UTF8 -Value @'
. (Join-Path $PSScriptRoot 'Public/Get-Target.ps1')
Export-ModuleMember -Function Get-Target
'@
    Set-Content -LiteralPath (Join-Path $targetTests 'Get-Target.Tests.ps1') -Encoding UTF8 -Value @'
Describe 'Get-Target' {
    It 'returns the supplied value' {
        Get-Target -Value 1 | Should -Be 1
    }
}
'@
    New-ModuleManifest -Path (Join-Path $targetRoot 'Target.psd1') `
        -RootModule 'Target.psm1' `
        -ModuleVersion '1.0.0' `
        -Author 'LowBar UAT' `
        -Description 'Clean published-channel UAT target' `
        -PowerShellVersion '5.1' `
        -CompatiblePSEditions Desktop,Core `
        -FunctionsToExport Get-Target
    $evidence.TargetRoot = $targetRoot
    $evidence.Checks.'Scratch target' = 'Passed'

    $currentStep = 'Configuration'
    $null = New-LowBarConfig -ModuleRoot $targetRoot
    $configPath = Join-Path $targetRoot 'LowBarConfig.psd1'
    $generatedConfig = Import-PowerShellDataFile -LiteralPath $configPath
    if (@($generatedConfig.ReportFormat).Count -ne 0) {
        throw 'The generated default configuration unexpectedly enables a human-readable report.'
    }
    Copy-Item -LiteralPath $configPath -Destination (Join-Path $EvidencePath 'LowBarConfig.psd1')
    $evidence.Checks.Configuration = 'Passed'

    $currentStep = 'Invocation and target-rooted reports'
    $result = Invoke-LowBar -ModuleRoot $targetRoot -ReportFormat Html -Passthru
    if ($result.FailedContainersCount -ne 0 -or $result.FailedCount -ne 0) {
        throw "LowBar reported $($result.FailedCount) failed checks in $($result.FailedContainersCount) failed containers."
    }
    $xmlReports = @(Get-ChildItem -LiteralPath $targetTests -Filter 'Target.StandardTests.*.xml' -File)
    $htmlReports = @(Get-ChildItem -LiteralPath $targetTests -Filter 'Target.StandardTests.*.html' -File)
    if ($xmlReports.Count -ne 1 -or $htmlReports.Count -ne 1) {
        throw "Expected one target-rooted XML and HTML report; found $($xmlReports.Count) XML and $($htmlReports.Count) HTML."
    }
    if ($xmlReports[0].BaseName -ne $htmlReports[0].BaseName) {
        throw 'The XML and HTML reports do not share one run timestamp.'
    }
    $evidenceXmlPath = Join-Path $EvidencePath $xmlReports[0].Name
    $evidenceHtmlPath = Join-Path $EvidencePath $htmlReports[0].Name
    Copy-Item -LiteralPath $xmlReports[0].FullName -Destination $evidenceXmlPath
    Copy-Item -LiteralPath $htmlReports[0].FullName -Destination $evidenceHtmlPath
    $evidence.Reports = [ordered]@{
        ExpectedDirectory = $targetTests
        Xml               = $xmlReports[0].FullName
        Html              = $htmlReports[0].FullName
        EvidenceXml       = $evidenceXmlPath
        EvidenceHtml      = $evidenceHtmlPath
        ExplicitOverride  = 'Generated ReportFormat was empty; invocation explicitly selected Html.'
    }
    $evidence.Checks.'Invocation and target-rooted reports' = 'Passed'

    $currentStep = 'Offline HTML assets'
    $html = Get-Content -LiteralPath $evidenceHtmlPath -Raw
    $fontData = @([regex]::Matches($html, 'data:font/woff2;base64,([A-Za-z0-9+/=]+)'))
    if ($fontData.Count -ne 2) {
        throw "Expected two embedded WOFF2 fonts; found $($fontData.Count)."
    }
    foreach ($font in $fontData) {
        $bytes = [Convert]::FromBase64String($font.Groups[1].Value)
        if ([Text.Encoding]::ASCII.GetString($bytes, 0, 4) -ne 'wOF2') {
            throw 'An embedded font is not a valid WOFF2 payload.'
        }
    }
    foreach ($noticeName in @('OFL-Inter.txt', 'OFL-CommitMono.txt')) {
        $noticePath = Join-Path $module.ModuleBase "Private/Fonts/$noticeName"
        $notice = [Net.WebUtility]::HtmlEncode([IO.File]::ReadAllText($noticePath))
        if (-not $html.Contains($notice)) {
            throw "HTML report does not contain the complete '$noticeName' notice."
        }
    }
    if ($html -match 'url\(["'']?(?:https?:|file:)' -or
        $html -match '<(?:script|link)[^>]+(?:src|href)=') {
        throw 'HTML report contains an external asset reference.'
    }
    $evidence.Checks.'Offline HTML assets' = 'Passed'

    $currentStep = 'Offline report review'
    $null = Read-Host -Prompt 'Disable all network access, then press Enter to open the evidence HTML report'
    Start-Process -FilePath $evidenceHtmlPath
    $review = Read-Host -Prompt 'Confirm readable Inter and Commit Mono text and both copyright notices in page source; enter PASS or FAIL'
    if ($review -notin @('PASS', 'FAIL')) {
        throw 'Offline review must be recorded explicitly as PASS or FAIL.'
    }
    $evidence.OfflineReview = [ordered]@{
        Result     = $review.ToUpperInvariant()
        Attestation = 'Reviewer disabled network access, opened the report, found embedded fonts readable, and checked both license notices in page source.'
    }
    if ($review -eq 'FAIL') {
        throw 'Offline report review failed.'
    }
    $evidence.Checks.'Offline report review' = 'Passed'

    $currentStep = 'Repository unchanged'
    $afterStatus = @(& git -C $repositoryRoot status --porcelain)
    if ($LASTEXITCODE -ne 0) {
        throw 'Could not capture the repository status after UAT.'
    }
    if (($beforeStatus -join "`n") -cne ($afterStatus -join "`n")) {
        throw 'The LowBar repository changed during UAT. Inspect the before/after status and evidence path.'
    }
    $evidence.Checks.'Repository unchanged' = 'Passed'
    $evidence.Overall = 'Passed'

    [pscustomobject]@{
        Channel      = $Channel
        Version      = $Version
        Overall      = $evidence.Overall
        EvidencePath = $EvidencePath
        XmlReport    = $evidenceXmlPath
        HtmlReport   = $evidenceHtmlPath
    }
} catch {
    $evidence.Checks[$currentStep] = 'Failed'
    $evidence.Error = $_.ToString()
    throw
} finally {
    if ($transcriptStarted) {
        $null = Stop-Transcript
    }
    $env:PSModulePath = $originalModulePath
    Set-Location -LiteralPath $originalLocation.Path
    $evidence.FinishedUtc = (Get-Date).ToUniversalTime().ToString('o')
    $evidence | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $EvidencePath 'evidence.json') -Encoding UTF8
}

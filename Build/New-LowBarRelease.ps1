#requires -Version 5.1
#requires -Modules Microsoft.PowerShell.PSResourceGet
<#
.SYNOPSIS
    Builds equivalent LowBar Gallery and GitHub release artifacts.
.DESCRIPTION
    Stages the complete runtime module, applies one CalVer version, and builds both distribution archives from that stage.
.PARAMETER Version
    CalVer version in yyyy.M.dHHmm format. Defaults to the current UTC minute.
.PARAMETER OutputPath
    New scratch directory for the stage and release artifacts.
.EXAMPLE
    ./Build/New-LowBarRelease.ps1 -OutputPath "$env:TEMP/LowBarRelease"
.OUTPUTS
    System.Management.Automation.PSCustomObject
.NOTES
    Both channels are verified before the release object is returned.
#>
[CmdletBinding()]
param(
    [string]$Version = (Get-Date).ToUniversalTime().ToString('yyyy.M.dHHmm', [Globalization.CultureInfo]::InvariantCulture),
    [Parameter(Mandatory)]
    [string]$OutputPath
)

$ErrorActionPreference = 'Stop'
if ($Version -notmatch '^\d{4}\.(?:[1-9]|1[0-2])\.(?:[1-9]|[12]\d|3[01])(?:[01]\d|2[0-3])[0-5]\d$') {
    $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
        [System.ArgumentException]::new("Version '$Version' must use CalVer yyyy.M.dHHmm format."),
        'InvalidCalVer', 'InvalidArgument', $Version
    ))
}
if (Test-Path -LiteralPath $OutputPath) {
    $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
        [System.InvalidOperationException]::new("Release output path '$OutputPath' already exists. Use a new scratch directory."),
        'ReleaseOutputExists', 'ResourceExists', $OutputPath
    ))
}

$repositoryRoot = Split-Path $PSScriptRoot -Parent
$stagedModulePath = Join-Path $OutputPath 'Stage/LowBar'
$galleryPath = Join-Path $OutputPath 'Gallery'
$gitHubPath = Join-Path $OutputPath 'GitHub'
$null = New-Item -ItemType Directory -Path $stagedModulePath, $galleryPath, $gitHubPath -Force

foreach ($fileName in 'LowBar.psd1', 'LowBar.psm1', 'LICENSE') {
    Copy-Item -LiteralPath (Join-Path $repositoryRoot $fileName) -Destination $stagedModulePath
}
foreach ($directoryName in 'Public', 'Private') {
    Copy-Item -LiteralPath (Join-Path $repositoryRoot $directoryName) -Destination $stagedModulePath -Recurse
}

$stagedManifestPath = Join-Path $stagedModulePath 'LowBar.psd1'
Update-ModuleManifest -Path $stagedManifestPath -ModuleVersion $Version
$null = Test-ModuleManifest -Path $stagedManifestPath

$repositoryName = "LowBarLocal$([guid]::NewGuid().ToString('N'))"
Register-PSResourceRepository -Name $repositoryName -Uri $galleryPath -Trusted
try {
    Publish-PSResource -Path $stagedModulePath -Repository $repositoryName -DestinationPath $galleryPath -SkipDependenciesCheck
} finally {
    Unregister-PSResourceRepository -Name $repositoryName
}

$galleryPackagePath = Join-Path $galleryPath "LowBar.$Version.nupkg"
$zipPath = Join-Path $gitHubPath "LowBar.$Version.zip"
Compress-Archive -LiteralPath $stagedModulePath -DestinationPath $zipPath

& (Join-Path $PSScriptRoot 'Test-LowBarReleaseArtifact.ps1') -StagedModulePath $stagedModulePath `
    -GalleryPackagePath $galleryPackagePath -ZipPath $zipPath

[pscustomobject]@{
    PSTypeName = 'LowBar.Release'
    Version = $Version
    StagedModulePath = $stagedModulePath
    GalleryPackagePath = $galleryPackagePath
    ZipPath = $zipPath
}

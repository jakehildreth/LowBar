#requires -Version 5.1
$repositoryRoot = Split-Path $PSScriptRoot -Parent
$engine = (Get-Process -Id $PID).Path
$pesterBase = (Get-Module Pester).ModuleBase
$analyzerBase = (Get-Module -ListAvailable PSScriptAnalyzer |
    Sort-Object Version -Descending |
    Select-Object -First 1).ModuleBase
$pesterRoot = if ((Split-Path $pesterBase -Leaf) -eq 'Pester') {
    Split-Path $pesterBase -Parent
} else {
    Split-Path (Split-Path $pesterBase -Parent) -Parent
}
$analyzerRoot = if ((Split-Path $analyzerBase -Leaf) -eq 'PSScriptAnalyzer') {
    Split-Path $analyzerBase -Parent
} else {
    Split-Path (Split-Path $analyzerBase -Parent) -Parent
}

function Get-LowBarTestArtifact {
    <#
    .SYNOPSIS
        Gets the staged module used by installed-artifact tests.
    .DESCRIPTION
        Uses LOWBAR_STAGE when CI supplies a stage and otherwise builds one local release artifact.
    .EXAMPLE
        $artifactPath = Get-LowBarTestArtifact
    .OUTPUTS
        System.String
    .NOTES
        Local builds are written below the current Pester TestDrive.
    #>
    param()

    if ($env:LOWBAR_STAGE) {
        return (Resolve-Path -LiteralPath $env:LOWBAR_STAGE).Path
    }

    $release = & (Join-Path $repositoryRoot 'Build/New-LowBarRelease.ps1') `
        -OutputPath (Join-Path $TestDrive "LowBarArtifact$([guid]::NewGuid().ToString('N'))")
    $release.StagedModulePath
}

function Install-LowBar {
    <#
    .SYNOPSIS
        Copies the staged module artifact into an isolated installation root.
    .DESCRIPTION
        Installs the complete built module for public-interface testing.
    .PARAMETER InstallRoot
        Directory that becomes the child process's only LowBar PSModulePath entry.
    .PARAMETER ArtifactPath
        Complete staged LowBar module directory.
    .EXAMPLE
        Install-LowBar -InstallRoot $installRoot -ArtifactPath $artifactPath
    .OUTPUTS
        System.String
    .NOTES
        The caller supplies an artifact from Get-LowBarTestArtifact.
    #>
    param(
        [string]$InstallRoot,
        [string]$ArtifactPath
    )

    $null = New-Item -ItemType Directory -Path $InstallRoot -Force
    Copy-Item -LiteralPath $ArtifactPath -Destination (Join-Path $InstallRoot 'LowBar') -Recurse
    $InstallRoot
}

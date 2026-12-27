#requires -Version 5.1
<#
.SYNOPSIS
    Verifies equivalent module contents in LowBar release artifacts.
.DESCRIPTION
    Compares every staged module file with the Gallery package and GitHub ZIP by relative path and SHA-256. Only NuGet metadata and the ZIP's LowBar container directory are excluded.
.PARAMETER StagedModulePath
    Complete staged LowBar module directory.
.PARAMETER GalleryPackagePath
    Gallery NuGet package built from the staged module.
.PARAMETER ZipPath
    GitHub release ZIP built from the staged module.
.EXAMPLE
    ./Build/Test-LowBarReleaseArtifact.ps1 -StagedModulePath $stage -GalleryPackagePath $package -ZipPath $zip
.OUTPUTS
    None
.NOTES
    Verification failures are terminating errors and prevent publication.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$StagedModulePath,
    [Parameter(Mandatory)]
    [string]$GalleryPackagePath,
    [Parameter(Mandatory)]
    [string]$ZipPath
)

$ErrorActionPreference = 'Stop'
$StagedModulePath = (Resolve-Path -LiteralPath $StagedModulePath).Path
$GalleryPackagePath = (Resolve-Path -LiteralPath $GalleryPackagePath).Path
$ZipPath = (Resolve-Path -LiteralPath $ZipPath).Path

function Get-ModuleFileHashTable {
    <#
    .SYNOPSIS
        Hashes the module files in one release channel.
    .DESCRIPTION
        Normalizes module-relative paths and removes only channel container metadata.
    .PARAMETER Root
        Extracted channel root.
    .PARAMETER Channel
        Release channel represented by the root.
    .EXAMPLE
        Get-ModuleFileHashTable -Root $stage -Channel Stage
    .OUTPUTS
        System.Object[]
    .NOTES
        Paths always use forward slashes for channel-independent comparison.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [string]$Root,
        [Parameter(Mandatory)]
        [ValidateSet('Stage', 'Gallery', 'Zip')]
        [string]$Channel
    )

    $hashes = [Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
    foreach ($file in Get-ChildItem -LiteralPath $Root -Recurse -File) {
        $relativePath = $file.FullName.Substring($Root.Length).TrimStart(
            [IO.Path]::DirectorySeparatorChar,
            [IO.Path]::AltDirectorySeparatorChar
        ).Replace('\', '/')

        if ($Channel -eq 'Gallery') {
            if ($relativePath -eq '[Content_Types].xml' -or $relativePath -eq 'LowBar.nuspec' -or
                $relativePath -like '_rels/*' -or $relativePath -like 'package/*') {
                continue
            }
        } elseif ($Channel -eq 'Zip') {
            if (-not $relativePath.StartsWith('LowBar/', [StringComparison]::Ordinal)) {
                $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
                    [System.IO.InvalidDataException]::new("ZIP contains a file outside its LowBar container: '$relativePath'."),
                    'ZipFileOutsideModule', 'InvalidData', $relativePath
                ))
            }
            $relativePath = $relativePath.Substring('LowBar/'.Length)
        }

        $hashes.Add($relativePath, (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash)
    }
    return ,$hashes
}

$scratchPath = Join-Path ([IO.Path]::GetTempPath()) "LowBarReleaseVerification$([guid]::NewGuid().ToString('N'))"
$galleryRoot = Join-Path $scratchPath 'Gallery'
$zipRoot = Join-Path $scratchPath 'Zip'
$null = New-Item -ItemType Directory -Path $galleryRoot, $zipRoot -Force
try {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($GalleryPackagePath, $galleryRoot)
    [IO.Compression.ZipFile]::ExtractToDirectory($ZipPath, $zipRoot)

    $stageHashes = Get-ModuleFileHashTable -Root $StagedModulePath -Channel Stage
    $galleryHashes = Get-ModuleFileHashTable -Root $galleryRoot -Channel Gallery
    $zipHashes = Get-ModuleFileHashTable -Root $zipRoot -Channel Zip

    $allPaths = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($hashes in $stageHashes, $galleryHashes, $zipHashes) {
        foreach ($relativePath in $hashes.Keys) {
            $null = $allPaths.Add($relativePath)
        }
    }

    $failures = [Collections.Generic.List[string]]::new()
    foreach ($relativePath in $allPaths | Sort-Object) {
        $inStage = $stageHashes.ContainsKey($relativePath)
        $inGallery = $galleryHashes.ContainsKey($relativePath)
        $inZip = $zipHashes.ContainsKey($relativePath)
        if (-not ($inStage -and $inGallery -and $inZip)) {
            $failures.Add("Module file '$relativePath' is missing from one or more channels (Stage=$inStage, Gallery=$inGallery, ZIP=$inZip).")
            continue
        }
        if ($stageHashes[$relativePath] -ne $galleryHashes[$relativePath] -or
            $stageHashes[$relativePath] -ne $zipHashes[$relativePath]) {
            $failures.Add("SHA-256 mismatch for '$relativePath' (Stage=$($stageHashes[$relativePath]), Gallery=$($galleryHashes[$relativePath]), ZIP=$($zipHashes[$relativePath])).")
        }
    }

    if ($failures.Count -gt 0) {
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
            [System.IO.InvalidDataException]::new("Release artifact verification failed before publication:`n$($failures -join [Environment]::NewLine)"),
            'ReleaseArtifactMismatch', 'InvalidData', $failures
        ))
    }
} finally {
    Remove-Item -LiteralPath $scratchPath -Recurse -Force -ErrorAction SilentlyContinue
}

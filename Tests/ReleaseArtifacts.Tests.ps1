#requires -Version 5.1
BeforeAll {
    $repositoryRoot = Split-Path $PSScriptRoot -Parent
    $buildScript = Join-Path $repositoryRoot 'Build/New-LowBarRelease.ps1'
    $verifyScript = Join-Path $repositoryRoot 'Build/Test-LowBarReleaseArtifact.ps1'

    function Expand-ReleaseArchive {
        <#
        .SYNOPSIS
            Extracts a release archive into a scratch directory.
        .DESCRIPTION
            Opens NuGet and ZIP containers through the same ZIP reader.
        .PARAMETER Path
            Archive to extract.
        .PARAMETER DestinationPath
            Empty extraction destination.
        .EXAMPLE
            Expand-ReleaseArchive -Path $package -DestinationPath $extracted
        .OUTPUTS
            None
        #>
        param(
            [string]$Path,
            [string]$DestinationPath
        )

        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::ExtractToDirectory($Path, $DestinationPath)
    }

    function Get-RelativeModulePath {
        <#
        .SYNOPSIS
            Gets a portable module-relative path.
        .DESCRIPTION
            Removes the module root and normalizes directory separators.
        .PARAMETER Root
            Module root to remove.
        .PARAMETER Path
            File path below the module root.
        .EXAMPLE
            Get-RelativeModulePath -Root $stage -Path $file.FullName
        .OUTPUTS
            System.String
        #>
        param(
            [string]$Root,
            [string]$Path
        )

        $Path.Substring($Root.Length).TrimStart([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar).Replace('\', '/')
    }
}

Describe 'CalVer release artifacts' {
    BeforeEach {
        $releaseRoot = Join-Path $TestDrive "Release$([guid]::NewGuid().ToString('N'))"
        $version = '2026.12.271530'
    }

    It 'stages one complete module and builds equivalent Gallery and ZIP artifacts' {
        $release = & $buildScript -Version $version -OutputPath $releaseRoot

        $release.Version | Should -Be $version
        $release.StagedModulePath | Should -Be (Join-Path $releaseRoot 'Stage/LowBar')
        $release.GalleryPackagePath | Should -Be (Join-Path $releaseRoot "Gallery/LowBar.$version.nupkg")
        $release.ZipPath | Should -Be (Join-Path $releaseRoot "GitHub/LowBar.$version.zip")
        Test-Path -LiteralPath $release.GalleryPackagePath -PathType Leaf | Should -BeTrue
        Test-Path -LiteralPath $release.ZipPath -PathType Leaf | Should -BeTrue

        $manifest = Import-PowerShellDataFile -LiteralPath (Join-Path $release.StagedModulePath 'LowBar.psd1')
        $manifest.ModuleVersion | Should -Be $version
        { Test-ModuleManifest -Path (Join-Path $release.StagedModulePath 'LowBar.psd1') -ErrorAction Stop } |
            Should -Not -Throw

        $expectedPaths = @(
            'LICENSE'
            'LowBar.psd1'
            'LowBar.psm1'
            'Private/Fonts/CommitMono-Variable.woff2'
            'Private/Fonts/Inter-Variable.woff2'
            'Private/Fonts/OFL-CommitMono.txt'
            'Private/Fonts/OFL-Inter.txt'
            'Private/Reporting.ps1'
            'Private/Tests/Module.AdvancedFunction.Tests.ps1'
            'Private/Tests/Module.CBH.Tests.ps1'
            'Private/Tests/Module.Formatting.Tests.ps1'
            'Private/Tests/Module.FunctionConventions.Tests.ps1'
            'Private/Tests/Module.Manifest.Tests.ps1'
            'Private/Tests/Module.ScriptAnalyzer.Tests.ps1'
            'Private/Tests/Module.Structure.Tests.ps1'
            'Public/Invoke-LowBar.ps1'
            'Public/New-LowBarConfig.ps1'
        ) | Sort-Object
        $stageHashes = @{}
        foreach ($file in Get-ChildItem -LiteralPath $release.StagedModulePath -Recurse -File) {
            $relativePath = Get-RelativeModulePath -Root $release.StagedModulePath -Path $file.FullName
            $stageHashes[$relativePath] = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
        }
        @($stageHashes.Keys | Sort-Object) | Should -Be $expectedPaths

        $galleryRoot = Join-Path $TestDrive 'GalleryExtracted'
        $zipRoot = Join-Path $TestDrive 'ZipExtracted'
        Expand-ReleaseArchive -Path $release.GalleryPackagePath -DestinationPath $galleryRoot
        Expand-ReleaseArchive -Path $release.ZipPath -DestinationPath $zipRoot

        $galleryHashes = @{}
        foreach ($file in Get-ChildItem -LiteralPath $galleryRoot -Recurse -File) {
            $relativePath = Get-RelativeModulePath -Root $galleryRoot -Path $file.FullName
            if ($relativePath -eq '[Content_Types].xml' -or $relativePath -eq 'LowBar.nuspec' -or
                $relativePath -like '_rels/*' -or $relativePath -like 'package/*') {
                continue
            }
            $galleryHashes[$relativePath] = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
        }
        @($galleryHashes.Keys | Sort-Object) | Should -Be $expectedPaths

        $zipModuleRoot = Join-Path $zipRoot 'LowBar'
        $zipHashes = @{}
        foreach ($file in Get-ChildItem -LiteralPath $zipModuleRoot -Recurse -File) {
            $relativePath = Get-RelativeModulePath -Root $zipModuleRoot -Path $file.FullName
            $zipHashes[$relativePath] = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
        }
        @($zipHashes.Keys | Sort-Object) | Should -Be $expectedPaths

        foreach ($relativePath in $expectedPaths) {
            $galleryHashes[$relativePath] | Should -Be $stageHashes[$relativePath] -Because "Gallery must preserve $relativePath"
            $zipHashes[$relativePath] | Should -Be $stageHashes[$relativePath] -Because "ZIP must preserve $relativePath"
        }

        [xml]$nuspec = Get-Content -LiteralPath (Join-Path $galleryRoot 'LowBar.nuspec') -Raw
        $nuspec.package.metadata.version | Should -Be $version
        $dependencies = @($nuspec.package.metadata.dependencies.dependency)
        $dependencies.Count | Should -Be 2
        @($dependencies | ForEach-Object id | Sort-Object) | Should -Be @('Pester', 'PSScriptAnalyzer')
        @($dependencies | Where-Object id -eq 'Pester').version | Should -Be '5.2.0'
        @($dependencies | Where-Object id -eq 'PSScriptAnalyzer').version | Should -Be '1.25.0'
    }

    It 'fails verification when a module file differs between channels' {
        $release = & $buildScript -Version $version -OutputPath $releaseRoot
        $zipRoot = Join-Path $TestDrive 'MismatchZip'
        Expand-ReleaseArchive -Path $release.ZipPath -DestinationPath $zipRoot
        $changedFile = Join-Path $zipRoot 'LowBar/Public/Invoke-LowBar.ps1'
        Add-Content -LiteralPath $changedFile -Value '# Channel-specific drift'
        Remove-Item -LiteralPath $release.ZipPath
        Compress-Archive -LiteralPath (Join-Path $zipRoot 'LowBar') -DestinationPath $release.ZipPath

        $failure = $null
        try {
            & $verifyScript -StagedModulePath $release.StagedModulePath `
                -GalleryPackagePath $release.GalleryPackagePath -ZipPath $release.ZipPath
        } catch {
            $failure = $_
        }

        $failure | Should -Not -BeNullOrEmpty
        $failure.Exception.Message | Should -BeLike '*Public/Invoke-LowBar.ps1*'
        $failure.Exception.Message | Should -BeLike '*SHA-256*'
    }
}

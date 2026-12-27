#requires -Version 5.1
BeforeAll {
    $repositoryRoot = Split-Path $PSScriptRoot -Parent

    function New-CompatibilityModule {
        <#
        .SYNOPSIS
            Creates a module manifest for compatibility tests.
        .DESCRIPTION
            Writes the smallest valid module needed by the manifest test container.
        .PARAMETER Path
            Directory in which to create the module.
        .PARAMETER PowerShellVersion
            Minimum PowerShell version declared by the manifest.
        .PARAMETER CompatiblePSEditions
            Editions declared by the manifest.
        .EXAMPLE
            New-CompatibilityModule -Path $TestDrive -PowerShellVersion '5.1' -CompatiblePSEditions Desktop, Core
        .OUTPUTS
            System.String
        #>
        param(
            [string]$Path,
            [version]$PowerShellVersion,
            [string[]]$CompatiblePSEditions
        )

        $null = New-Item -ItemType Directory -Path (Join-Path $Path 'Public') -Force
        Set-Content -LiteralPath (Join-Path $Path 'Public\Get-Fixture.ps1') -Value 'function Get-Fixture { [CmdletBinding()] param() $true }'
        Set-Content -LiteralPath (Join-Path $Path 'Fixture.psm1') -Value ". (Join-Path `$PSScriptRoot 'Public\Get-Fixture.ps1')"
        $manifestPath = Join-Path $Path 'Fixture.psd1'
        New-ModuleManifest -Path $manifestPath `
            -RootModule 'Fixture.psm1' `
            -ModuleVersion '1.0.0' `
            -Author 'Fixture' `
            -Description 'Compatibility fixture' `
            -PowerShellVersion $PowerShellVersion `
            -FunctionsToExport 'Get-Fixture'
        $editionLiteral = ($CompatiblePSEditions | ForEach-Object { "'$_'" }) -join ', '
        (Get-Content -LiteralPath $manifestPath -Raw) -replace '# CompatiblePSEditions = @\(\)', "CompatiblePSEditions = @($editionLiteral)" |
            Set-Content -LiteralPath $manifestPath
        $Path
    }

    function Invoke-ManifestCompatibility {
        <#
        .SYNOPSIS
            Runs only the manifest compatibility checks.
        .DESCRIPTION
            Exercises Module.Manifest.Tests.ps1 through its public Pester container interface.
        .PARAMETER ModuleRoot
            Fixture module root.
        .PARAMETER CompatibilityData
            Optional compatibility range values for the container.
        .EXAMPLE
            Invoke-ManifestCompatibility -ModuleRoot $moduleRoot
        .OUTPUTS
            Pester.Run
        #>
        param(
            [string]$ModuleRoot,
            [hashtable]$CompatibilityData = @{}
        )

        $CompatibilityData.ModuleRoot = $ModuleRoot
        $container = New-PesterContainer -Path (Join-Path $repositoryRoot 'Module.Manifest.Tests.ps1') -Data $CompatibilityData
        Invoke-Pester -Container $container -FullNameFilter '*PowerShell compatibility*' -Output None -PassThru
    }
}

Describe 'Manifest PowerShell compatibility ranges' {
    It 'accepts a later manifest version with the default unlimited range' {
        $moduleRoot = New-CompatibilityModule -Path (Join-Path $TestDrive 'DefaultRange') -PowerShellVersion '7.4' -CompatiblePSEditions Desktop, Core

        $result = Invoke-ManifestCompatibility -ModuleRoot $moduleRoot

        $result.FailedCount | Should -Be 0
        $result.PassedCount | Should -Be 3
    }

    It 'derives edition requirements for <Name>' -ForEach @(
        @{
            Name = 'an exact Desktop range with additional editions'
            Minimum = '5.1'
            Maximum = '5.1'
            ManifestVersion = '5.1'
            Editions = @('Desktop')
            ExpectedPassed = 2
        }
        @{
            Name = 'an exact Core range with additional editions'
            Minimum = '7.4'
            Maximum = '7.4'
            ManifestVersion = '7.4'
            Editions = @('Core')
            ExpectedPassed = 2
        }
        @{
            Name = 'a range crossing PowerShell 6'
            Minimum = '5.1'
            Maximum = '7.4'
            ManifestVersion = '7.4'
            Editions = @('Desktop', 'Core')
            ExpectedPassed = 3
        }
        @{
            Name = 'an exact PowerShell 6 Core range'
            Minimum = '6.0'
            Maximum = '6.0'
            ManifestVersion = '6.0'
            Editions = @('Core')
            ExpectedPassed = 2
        }
        @{
            Name = 'additional editions in an exact Desktop range'
            Minimum = '5.1'
            Maximum = '5.1'
            ManifestVersion = '5.1'
            Editions = @('Desktop', 'Core')
            ExpectedPassed = 2
        }
    ) {
        $fixturePath = Join-Path $TestDrive ([guid]::NewGuid().ToString())
        $moduleRoot = New-CompatibilityModule -Path $fixturePath -PowerShellVersion $ManifestVersion -CompatiblePSEditions $Editions

        $result = Invoke-ManifestCompatibility -ModuleRoot $moduleRoot -CompatibilityData @{
            MinimumPowerShellVersion = $Minimum
            MaximumPowerShellVersion = $Maximum
        }

        $result.FailedCount | Should -Be 0
        $result.PassedCount | Should -Be $ExpectedPassed
    }

    It 'enforces <Name>' -ForEach @(
        @{
            Name = 'the configured minimum'
            Minimum = '5.1'
            Maximum = $null
            ManifestVersion = '5.0'
            Editions = @('Desktop', 'Core')
            ExpectedFailed = 1
            ExpectedPassed = 2
        }
        @{
            Name = 'the configured maximum'
            Minimum = '5.0'
            Maximum = '5.0'
            ManifestVersion = '5.1'
            Editions = @('Desktop')
            ExpectedFailed = 1
            ExpectedPassed = 1
        }
        @{
            Name = 'a null maximum without an upper limit'
            Minimum = '7.4'
            Maximum = $null
            ManifestVersion = '7.5'
            Editions = @('Core')
            ExpectedFailed = 0
            ExpectedPassed = 2
        }
    ) {
        $fixturePath = Join-Path $TestDrive ([guid]::NewGuid().ToString())
        $moduleRoot = New-CompatibilityModule -Path $fixturePath -PowerShellVersion $ManifestVersion -CompatiblePSEditions $Editions

        $result = Invoke-ManifestCompatibility -ModuleRoot $moduleRoot -CompatibilityData @{
            MinimumPowerShellVersion = $Minimum
            MaximumPowerShellVersion = $Maximum
        }

        $result.FailedCount | Should -Be $ExpectedFailed
        $result.PassedCount | Should -Be $ExpectedPassed
    }

    It 'rejects a maximum below the minimum with a clear error' {
        $fixturePath = Join-Path $TestDrive ([guid]::NewGuid().ToString())
        $moduleRoot = New-CompatibilityModule -Path $fixturePath -PowerShellVersion '5.1' -CompatiblePSEditions Desktop, Core

        $result = Invoke-ManifestCompatibility -ModuleRoot $moduleRoot -CompatibilityData @{
            MinimumPowerShellVersion = '7.4'
            MaximumPowerShellVersion = '5.1'
        }

        $result.FailedContainersCount | Should -Be 1
        $result.FailedContainers[0].ErrorRecord[0].ToString() | Should -BeLike "*MaximumPowerShellVersion '5.1' cannot be less than MinimumPowerShellVersion '7.4'*"
    }
}

Describe 'Compatibility configuration through the standard runner' {
    It 'passes a Core-only unlimited range from module configuration' {
        $moduleRoot = New-CompatibilityModule -Path (Join-Path $TestDrive 'Deck') -PowerShellVersion '7.4' -CompatiblePSEditions Core
        Set-Content -LiteralPath (Join-Path $moduleRoot 'StandardModuleTestConfig.psd1') -Value @'
@{
    MinimumPowerShellVersion = '7.4'
    MaximumPowerShellVersion = $null
}
'@

        $result = & (Join-Path $repositoryRoot 'Invoke-StandardModuleTests.ps1') `
            -ModuleRoot $moduleRoot `
            -OutputPath (Join-Path $TestDrive 'Reports') `
            -Tag Manifest `
            -Passthru

        $result.FailedContainersCount | Should -Be 0
        $result.FailedCount | Should -Be 0
    }

    It 'passes explicit minimum and maximum parameters to the manifest tests' {
        $moduleRoot = New-CompatibilityModule -Path (Join-Path $TestDrive 'ExplicitRange') -PowerShellVersion '5.1' -CompatiblePSEditions Desktop

        $result = & (Join-Path $repositoryRoot 'Invoke-StandardModuleTests.ps1') `
            -ModuleRoot $moduleRoot `
            -OutputPath (Join-Path $TestDrive 'ExplicitReports') `
            -Tag Manifest `
            -MinimumPowerShellVersion '5.1' `
            -MaximumPowerShellVersion '5.1' `
            -Passthru

        $result.FailedContainersCount | Should -Be 0
        $result.FailedCount | Should -Be 0
    }

    It 'prefers explicit parameters including a null maximum over conflicting config' {
        $moduleRoot = New-CompatibilityModule -Path (Join-Path $TestDrive 'ExplicitPrecedence') -PowerShellVersion '7.4' -CompatiblePSEditions Core
        Set-Content -LiteralPath (Join-Path $moduleRoot 'StandardModuleTestConfig.psd1') -Value @'
@{
    MinimumPowerShellVersion = '5.1'
    MaximumPowerShellVersion = '5.1'
}
'@

        $result = & (Join-Path $repositoryRoot 'Invoke-StandardModuleTests.ps1') `
            -ModuleRoot $moduleRoot `
            -OutputPath (Join-Path $TestDrive 'PrecedenceReports') `
            -Tag Manifest `
            -MinimumPowerShellVersion '7.4' `
            -MaximumPowerShellVersion $null `
            -Passthru

        $result.FailedContainersCount | Should -Be 0
        $result.FailedCount | Should -Be 0
    }
}

Describe 'Generated compatibility configuration' {
    It 'writes the default minimum and null maximum' {
        $moduleRoot = New-CompatibilityModule -Path (Join-Path $TestDrive 'DefaultConfig') -PowerShellVersion '5.1' -CompatiblePSEditions Desktop, Core

        $null = & (Join-Path $repositoryRoot 'New-StandardModuleTestConfig.ps1') -ModuleRoot $moduleRoot
        $config = Import-PowerShellDataFile -LiteralPath (Join-Path $moduleRoot 'StandardModuleTestConfig.psd1')

        $config.MinimumPowerShellVersion | Should -Be '5.1'
        $config.MaximumPowerShellVersion | Should -BeNullOrEmpty
    }

    It 'writes a custom exact range' {
        $moduleRoot = New-CompatibilityModule -Path (Join-Path $TestDrive 'CustomConfig') -PowerShellVersion '7.4' -CompatiblePSEditions Core

        $null = & (Join-Path $repositoryRoot 'New-StandardModuleTestConfig.ps1') `
            -ModuleRoot $moduleRoot `
            -MinimumPowerShellVersion '7.4' `
            -MaximumPowerShellVersion '7.4'
        $config = Import-PowerShellDataFile -LiteralPath (Join-Path $moduleRoot 'StandardModuleTestConfig.psd1')

        $config.MinimumPowerShellVersion | Should -Be '7.4'
        $config.MaximumPowerShellVersion | Should -Be '7.4'
    }

    It 'rejects a maximum below the minimum without writing a config' {
        $moduleRoot = New-CompatibilityModule -Path (Join-Path $TestDrive 'InvalidConfig') -PowerShellVersion '5.1' -CompatiblePSEditions Desktop, Core

        {
            & (Join-Path $repositoryRoot 'New-StandardModuleTestConfig.ps1') `
                -ModuleRoot $moduleRoot `
                -MinimumPowerShellVersion '7.4' `
                -MaximumPowerShellVersion '5.1'
        } | Should -Throw "*MaximumPowerShellVersion '5.1' cannot be less than MinimumPowerShellVersion '7.4'*"
        Test-Path -LiteralPath (Join-Path $moduleRoot 'StandardModuleTestConfig.psd1') | Should -BeFalse
    }
}

#requires -Version 5.1

Describe 'Module structure standards' {
    BeforeEach {
        $moduleRoot = Join-Path $TestDrive 'EmptyModule'
        $null = New-Item -ItemType Directory -Path (Join-Path $moduleRoot 'Public') -Force
        Set-Content -LiteralPath (Join-Path $moduleRoot 'EmptyModule.psm1') -Value ''
        New-ModuleManifest -Path (Join-Path $moduleRoot 'EmptyModule.psd1') `
            -RootModule 'EmptyModule.psm1' `
            -ModuleVersion '1.0' `
            -Author 'Fixture' `
            -Description 'Module with no public functions' `
            -FunctionsToExport @()
    }

    It 'skips generated contexts when the module has no public functions' {
        $container = New-PesterContainer -Path (Join-Path (Split-Path $PSScriptRoot -Parent) 'Private/Tests/Module.Structure.Tests.ps1') `
            -Data @{ ModuleRoot = $moduleRoot }
        $configuration = New-PesterConfiguration
        $configuration.Run.Container = $container
        $configuration.Run.PassThru = $true
        $configuration.Output.Verbosity = 'None'

        $result = Invoke-Pester -Configuration $configuration

        $result.Result | Should -Be 'Passed'
        $result.FailedCount | Should -Be 0
        $result.TotalCount | Should -Be 0
    }
}

#requires -Version 5.1
BeforeAll {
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

    function Install-LowBar {
        <#
        .SYNOPSIS
            Copies the module artifact into an isolated installation root.
        .DESCRIPTION
            Installs only shipped module files for public-interface testing.
        .PARAMETER InstallRoot
            Directory that becomes the child process's only PSModulePath entry.
        .EXAMPLE
            Install-LowBar -InstallRoot $installRoot
        .OUTPUTS
            System.String
        #>
        param([string]$InstallRoot)

        $modulePath = Join-Path $InstallRoot 'LowBar'
        $null = New-Item -ItemType Directory -Path $modulePath -Force
        Copy-Item -LiteralPath (Join-Path $repositoryRoot 'LowBar.psd1') -Destination $modulePath
        Copy-Item -LiteralPath (Join-Path $repositoryRoot 'LowBar.psm1') -Destination $modulePath
        Copy-Item -LiteralPath (Join-Path $repositoryRoot 'Public') -Destination $modulePath -Recurse
        Copy-Item -LiteralPath (Join-Path $repositoryRoot 'Private') -Destination $modulePath -Recurse
        $InstallRoot
    }

    function Invoke-InstalledConfig {
        <#
        .SYNOPSIS
            Generates configuration through an installed module in a fresh process.
        .DESCRIPTION
            Imports LowBar by name with an isolated PSModulePath from an unrelated directory.
        .PARAMETER Parameters
            Parameters passed to New-LowBarConfig.
        .EXAMPLE
            Invoke-InstalledConfig -Parameters @{ ModuleRoot = $moduleRoot }
        .OUTPUTS
            System.Management.Automation.PSCustomObject
        #>
        param([hashtable]$Parameters)

        $installRoot = Join-Path $caseRoot 'Modules'
        if (-not (Test-Path -LiteralPath (Join-Path $installRoot 'LowBar/LowBar.psd1'))) {
            $null = Install-LowBar -InstallRoot $installRoot
        }
        $runRoot = Join-Path $caseRoot ([guid]::NewGuid().ToString())
        $null = New-Item -ItemType Directory -Path $runRoot -Force
        $parameterPath = Join-Path $runRoot 'parameters.clixml'
        $resultPath = Join-Path $runRoot 'result.clixml'
        $statePath = Join-Path $runRoot 'state.clixml'
        $Parameters | Export-Clixml -LiteralPath $parameterPath
        @{
            ParameterPath = $parameterPath
            ResultPath = $resultPath
            ModulePath = @($installRoot, $pesterRoot, $analyzerRoot) -join [IO.Path]::PathSeparator
            UnrelatedPath = $unrelatedPath
        } | Export-Clixml -LiteralPath $statePath

        $command = (@'
$ErrorActionPreference = 'Stop'
$state = Import-Clixml -Path '__STATE_PATH__'
$commands = @()
try {
    $env:PSModulePath = [string]$state.ModulePath
    Set-Location -LiteralPath $state.UnrelatedPath
    Import-Module -Name LowBar -Force
    $commands = @(Get-Command -Module LowBar | ForEach-Object Name)
    $parameters = Import-Clixml -Path $state.ParameterPath
    $objects = @(New-LowBarConfig @parameters)
    @{ Objects = $objects; Commands = $commands; Error = $null; ErrorId = $null } |
        Export-Clixml -LiteralPath $state.ResultPath
} catch {
    @{ Objects = @(); Commands = $commands; Error = $_.ToString(); ErrorId = $_.FullyQualifiedErrorId } |
        Export-Clixml -LiteralPath $state.ResultPath
}
'@).Replace('__STATE_PATH__', $statePath.Replace("'", "''"))
        $encodedCommand = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command))
        $console = & $engine -NoProfile -NonInteractive -OutputFormat Text -EncodedCommand $encodedCommand 2>&1 | Out-String
        $snapshot = Import-Clixml -Path $resultPath
        [pscustomobject]@{
            Objects = @($snapshot.Objects)
            Commands = @($snapshot.Commands)
            Error = $snapshot.Error
            ErrorId = $snapshot.ErrorId
            Console = $console
        }
    }
}

Describe 'Installed LowBar module' {
    BeforeEach {
        $caseRoot = Join-Path $TestDrive ([guid]::NewGuid().ToString())
        $moduleRoot = Join-Path $caseRoot 'Target'
        $unrelatedPath = Join-Path $caseRoot 'Elsewhere'
        $null = New-Item -ItemType Directory -Path $moduleRoot -Force
        $null = New-Item -ItemType Directory -Path $unrelatedPath -Force
        New-ModuleManifest -Path (Join-Path $moduleRoot 'Target.psd1') `
            -ModuleVersion '1.0.0' -Author 'Fixture' -Description 'Config generation fixture'
    }

    It 'declares the supported runtime, editions, exports, and open dependency minimums' {
        $manifest = Import-PowerShellDataFile -LiteralPath (Join-Path $repositoryRoot 'LowBar.psd1')

        $manifest.RootModule | Should -Be 'LowBar.psm1'
        $manifest.PowerShellVersion | Should -Be '5.1'
        @($manifest.CompatiblePSEditions) | Should -Be @('Desktop', 'Core')
        @($manifest.FunctionsToExport) | Should -Be @('New-LowBarConfig')
        @($manifest.CmdletsToExport).Count | Should -Be 0
        @($manifest.AliasesToExport).Count | Should -Be 0
        @($manifest.VariablesToExport).Count | Should -Be 0

        $pester = @($manifest.RequiredModules | Where-Object { $_.ModuleName -eq 'Pester' })
        $pester.Count | Should -Be 1
        $pester[0].ModuleVersion | Should -Be '5.2.0'
        $pester[0].ContainsKey('RequiredVersion') | Should -BeFalse
        $pester[0].ContainsKey('MaximumVersion') | Should -BeFalse

        $analyzer = @($manifest.RequiredModules | Where-Object { $_.ModuleName -eq 'PSScriptAnalyzer' })
        $analyzer.Count | Should -Be 1
        $analyzer[0].ModuleVersion | Should -Be '1.25.0'
        $analyzer[0].ContainsKey('RequiredVersion') | Should -BeFalse
        $analyzer[0].ContainsKey('MaximumVersion') | Should -BeFalse
    }

    It 'imports by name and generates the default LowBarConfig.psd1 from an unrelated directory' {
        $run = Invoke-InstalledConfig -Parameters @{ ModuleRoot = $moduleRoot }

        $run.Error | Should -BeNullOrEmpty
        $run.Commands | Should -Be @('New-LowBarConfig')
        $run.Objects.Count | Should -Be 1
        $run.Objects[0].Name | Should -Be 'LowBarConfig.psd1'

        $configPath = Join-Path $moduleRoot 'LowBarConfig.psd1'
        $config = Import-PowerShellDataFile -LiteralPath $configPath
        $config.ReportFormat.Count | Should -Be 0
        $config.MinimumPowerShellVersion | Should -Be '5.1'
        $config.MaximumPowerShellVersion | Should -BeNullOrEmpty
        $config.EnableOutputTypeCheck | Should -BeTrue
        $config.EnableOTBSCheck | Should -BeTrue
        $config.EnableErrorHandlingCheck | Should -BeTrue
        $config.EnablePreferenceVarCheck | Should -BeTrue
        $config.EnableTestCoverageCheck | Should -BeTrue
        $config.ExcludeOutputTypeCheck.Count | Should -Be 0
        $config.ExcludeOTBSFiles.Count | Should -Be 0
        $config.ExcludeErrorHandlingCheck.Count | Should -Be 0
        $config.ExcludePreferenceVarCheck.Count | Should -Be 0
        $config.ExcludeTestCoverageCheck.Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path $moduleRoot 'StandardModuleTestConfig.psd1') | Should -BeFalse
    }

    It 'preserves the <Preset> preset' -ForEach @(
        @{ Preset = 'Lenient'; OutputType = $true; OTBS = $false; ErrorHandling = $false; PreferenceVar = $true; TestCoverage = $true }
        @{ Preset = 'Strict'; OutputType = $true; OTBS = $true; ErrorHandling = $true; PreferenceVar = $true; TestCoverage = $true }
    ) {
        $run = Invoke-InstalledConfig -Parameters @{ ModuleRoot = $moduleRoot; Preset = $Preset }

        $run.Error | Should -BeNullOrEmpty
        $config = Import-PowerShellDataFile -LiteralPath (Join-Path $moduleRoot 'LowBarConfig.psd1')
        $config.EnableOutputTypeCheck | Should -Be $OutputType
        $config.EnableOTBSCheck | Should -Be $OTBS
        $config.EnableErrorHandlingCheck | Should -Be $ErrorHandling
        $config.EnablePreferenceVarCheck | Should -Be $PreferenceVar
        $config.EnableTestCoverageCheck | Should -Be $TestCoverage
    }

    It 'writes custom report selections, compatibility ranges, and per-check overrides' {
        $run = Invoke-InstalledConfig -Parameters @{
            ModuleRoot = $moduleRoot
            MinimumPowerShellVersion = '7.4'
            MaximumPowerShellVersion = '7.4'
            DisableOutputTypeCheck = $true
            DisableOTBSCheck = $true
            DisableErrorHandlingCheck = $true
            DisablePreferenceVarCheck = $true
            DisableTestCoverageCheck = $true
            ReportFormat = @('Html', 'Markdown')
        }

        $run.Error | Should -BeNullOrEmpty
        $config = Import-PowerShellDataFile -LiteralPath (Join-Path $moduleRoot 'LowBarConfig.psd1')
        $config.ReportFormat | Should -Be @('Html', 'Markdown')
        $config.MinimumPowerShellVersion | Should -Be '7.4'
        $config.MaximumPowerShellVersion | Should -Be '7.4'
        $config.EnableOutputTypeCheck | Should -BeFalse
        $config.EnableOTBSCheck | Should -BeFalse
        $config.EnableErrorHandlingCheck | Should -BeFalse
        $config.EnablePreferenceVarCheck | Should -BeFalse
        $config.EnableTestCoverageCheck | Should -BeFalse
    }

    It 'rejects an invalid compatibility range without writing a configuration' {
        $run = Invoke-InstalledConfig -Parameters @{
            ModuleRoot = $moduleRoot
            MinimumPowerShellVersion = '7.4'
            MaximumPowerShellVersion = '5.1'
        }

        $run.Error | Should -Match "MaximumPowerShellVersion '5\.1' cannot be less than MinimumPowerShellVersion '7\.4'"
        Test-Path -LiteralPath (Join-Path $moduleRoot 'LowBarConfig.psd1') | Should -BeFalse
    }

    It 'rejects invalid report combinations without writing a configuration' {
        $run = Invoke-InstalledConfig -Parameters @{ ModuleRoot = $moduleRoot; ReportFormat = @('All', 'Html') }

        $run.Error | Should -Match 'All and None must each be used alone'
        Test-Path -LiteralPath (Join-Path $moduleRoot 'LowBarConfig.psd1') | Should -BeFalse
    }

    It 'protects an existing configuration unless Force is specified' {
        $first = Invoke-InstalledConfig -Parameters @{ ModuleRoot = $moduleRoot }
        $first.Error | Should -BeNullOrEmpty
        $configPath = Join-Path $moduleRoot 'LowBarConfig.psd1'
        Set-Content -LiteralPath $configPath -Value 'preserve this file'
        $preservedContent = Get-Content -LiteralPath $configPath -Raw

        $protected = Invoke-InstalledConfig -Parameters @{ ModuleRoot = $moduleRoot }

        $protected.Error | Should -Match 'already exists\. Use -Force to overwrite'
        Get-Content -LiteralPath $configPath -Raw | Should -BeExactly $preservedContent

        $overwritten = Invoke-InstalledConfig -Parameters @{ ModuleRoot = $moduleRoot; Force = $true }

        $overwritten.Error | Should -BeNullOrEmpty
        $overwritten.Objects.Count | Should -Be 1
        Get-Content -LiteralPath $configPath -Raw | Should -Not -BeExactly $preservedContent
        Import-PowerShellDataFile -LiteralPath $configPath | Should -Not -BeNullOrEmpty
    }

    It 'honors WhatIf without writing a file or returning output' {
        $run = Invoke-InstalledConfig -Parameters @{ ModuleRoot = $moduleRoot; WhatIf = $true }

        $run.Error | Should -BeNullOrEmpty
        $run.Objects.Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path $moduleRoot 'LowBarConfig.psd1') | Should -BeFalse
    }

    It 'removes the old generator script and command without a wrapper or alias' {
        $run = Invoke-InstalledConfig -Parameters @{ ModuleRoot = $moduleRoot }

        $run.Error | Should -BeNullOrEmpty
        Test-Path -LiteralPath (Join-Path $repositoryRoot 'New-StandardModuleTestConfig.ps1') | Should -BeFalse
        $run.Commands | Should -Not -Contain 'New-StandardModuleTestConfig'
        $run.Commands | Should -Be @('New-LowBarConfig')
    }

    It 'rejects the old default configuration with an actionable error even when Force is specified' {
        $oldConfigPath = Join-Path $moduleRoot 'StandardModuleTestConfig.psd1'
        Set-Content -LiteralPath $oldConfigPath -Value '@{ EnableOTBSCheck = $false }'
        $oldContent = Get-Content -LiteralPath $oldConfigPath -Raw

        $run = Invoke-InstalledConfig -Parameters @{ ModuleRoot = $moduleRoot; Force = $true }

        $run.Error | Should -Match 'StandardModuleTestConfig\.psd1'
        $run.Error | Should -Match 'Remove'
        $run.Error | Should -Match 'New-LowBarConfig'
        $run.Error | Should -Match 'LowBarConfig\.psd1'
        Test-Path -LiteralPath (Join-Path $moduleRoot 'LowBarConfig.psd1') | Should -BeFalse
        Get-Content -LiteralPath $oldConfigPath -Raw | Should -BeExactly $oldContent
    }
}

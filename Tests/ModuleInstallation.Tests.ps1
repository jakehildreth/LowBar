#requires -Version 5.1
BeforeAll {
    . (Join-Path $PSScriptRoot 'InstalledModule.TestHelpers.ps1')
    $artifactPath = Get-LowBarTestArtifact

    function Invoke-InstalledCommand {
        <#
        .SYNOPSIS
            Invokes a command through an installed module in a fresh process.
        .DESCRIPTION
            Imports LowBar by name with an isolated PSModulePath from an unrelated directory.
        .PARAMETER CommandName
            Exported LowBar command to invoke.
        .PARAMETER Parameters
            Parameters passed to the command.
        .EXAMPLE
            Invoke-InstalledCommand -CommandName New-LowBarConfig -Parameters @{ ModuleRoot = $moduleRoot }
        .OUTPUTS
            System.Management.Automation.PSCustomObject
        .NOTES
            The child process receives only the artifact and testing dependency roots.
        #>
        param(
            [string]$CommandName = 'New-LowBarConfig',
            [hashtable]$Parameters,
            [switch]$CaptureHostOutput
        )

        $installRoot = Join-Path $caseRoot 'Modules'
        if (-not (Test-Path -LiteralPath (Join-Path $installRoot 'LowBar/LowBar.psd1'))) {
            $null = Install-LowBar -InstallRoot $installRoot -ArtifactPath $artifactPath
        }
        $runRoot = Join-Path $caseRoot ([guid]::NewGuid().ToString())
        $null = New-Item -ItemType Directory -Path $runRoot -Force
        $parameterPath = Join-Path $runRoot 'parameters.clixml'
        $resultPath = Join-Path $runRoot 'result.clixml'
        $statePath = Join-Path $runRoot 'state.clixml'
        $hostOutputPath = Join-Path $runRoot 'host-output.txt'
        $Parameters | Export-Clixml -LiteralPath $parameterPath
        @{
            ParameterPath = $parameterPath
            ResultPath = $resultPath
            CommandName = $CommandName
            ModulePath = @($installRoot, $pesterRoot, $analyzerRoot, (Join-Path $PSHOME 'Modules')) -join [IO.Path]::PathSeparator
            UnrelatedPath = $unrelatedPath
            HostOutputPath = if ($CaptureHostOutput) { $hostOutputPath } else { $null }
        } | Export-Clixml -LiteralPath $statePath

        $command = (@'
$ErrorActionPreference = 'Stop'
$state = Import-Clixml -Path '__STATE_PATH__'
$commands = @()
try {
    $env:PSModulePath = [string]$state.ModulePath
    Set-Location -LiteralPath $state.UnrelatedPath
    if ($state.HostOutputPath) {
        function global:Write-Host {
            param(
                [Parameter(Position = 0, ValueFromPipeline = $true)]
                $Object,
                [switch]$NoNewline,
                [ConsoleColor]$ForegroundColor,
                [ConsoleColor]$BackgroundColor
            )
            if ([string]$Object -match [char]0x2584) {
                Add-Content -LiteralPath $state.HostOutputPath -Value 'lowbar-logo'
            }
        }
    }
    Import-Module -Name LowBar -Force
    $commands = @(Get-Command -Module LowBar | ForEach-Object Name | Sort-Object)
    $parameters = Import-Clixml -Path $state.ParameterPath
    $objects = @(& $state.CommandName @parameters)
    @{ Objects = $objects; Commands = $commands; Error = $null; ErrorId = $null } |
        Export-Clixml -LiteralPath $state.ResultPath
} catch {
    @{ Objects = @(); Commands = $commands; Error = $_.ToString(); ErrorId = $_.FullyQualifiedErrorId } |
        Export-Clixml -LiteralPath $state.ResultPath
}
'@).Replace('__STATE_PATH__', $statePath.Replace("'", "''"))
        $encodedCommand = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command))
        $console = & $engine -NoProfile -NonInteractive -OutputFormat Text -EncodedCommand $encodedCommand 2>&1 | Out-String
        if ($CaptureHostOutput) {
            $console = Get-Content -LiteralPath $hostOutputPath -Raw
        }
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
        $null = New-Item -ItemType Directory -Path (Join-Path $moduleRoot 'Public') -Force
        $null = New-Item -ItemType Directory -Path (Join-Path $moduleRoot 'Tests') -Force
        $null = New-Item -ItemType Directory -Path $unrelatedPath -Force
        Set-Content -LiteralPath (Join-Path $moduleRoot 'Public/Get-Target.ps1') -Value @'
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
        Set-Content -LiteralPath (Join-Path $moduleRoot 'Target.psm1') -Value @'
. (Join-Path $PSScriptRoot 'Public/Get-Target.ps1')
Export-ModuleMember -Function Get-Target
'@
        Set-Content -LiteralPath (Join-Path $moduleRoot 'Tests/Get-Target.Tests.ps1') -Value @'
Describe 'Get-Target' {
    It 'returns the supplied value' {
        Get-Target -Value 1 | Should -Be 1
    }
}
'@
        New-ModuleManifest -Path (Join-Path $moduleRoot 'Target.psd1') `
            -RootModule 'Target.psm1' `
            -ModuleVersion '1.0.0' `
            -Author 'Fixture' `
            -Description 'Installed module fixture' `
            -PowerShellVersion '5.1' `
            -CompatiblePSEditions Desktop,Core `
            -FunctionsToExport Get-Target
    }

    It 'declares the supported runtime, editions, exports, and open dependency minimums' {
        $installRoot = Join-Path $caseRoot 'Modules'
        $null = Install-LowBar -InstallRoot $installRoot -ArtifactPath $artifactPath
        $manifest = Import-PowerShellDataFile -LiteralPath (Join-Path $installRoot 'LowBar/LowBar.psd1')

        Test-Path -LiteralPath (Join-Path $installRoot 'LowBar/LICENSE') -PathType Leaf | Should -BeTrue
        $manifest.ModuleVersion | Should -Match '^\d{4}\.\d{1,2}\.\d{1,2}\d{4}$'
        $manifest.RootModule | Should -Be 'LowBar.psm1'
        $manifest.PowerShellVersion | Should -Be '5.1'
        @($manifest.CompatiblePSEditions) | Should -Be @('Desktop', 'Core')
        @($manifest.FunctionsToExport) | Should -Be @('Invoke-LowBar', 'New-LowBarConfig')
        @($manifest.CmdletsToExport).Count | Should -Be 0
        @($manifest.AliasesToExport).Count | Should -Be 0
        if ($manifest.ContainsKey('VariablesToExport')) {
            @($manifest.VariablesToExport).Count | Should -Be 0
        }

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
        $run = Invoke-InstalledCommand -Parameters @{ ModuleRoot = $moduleRoot }

        $run.Error | Should -BeNullOrEmpty
        $run.Commands | Should -Be @('Invoke-LowBar', 'New-LowBarConfig')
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

    It 'renders the logo on import and every Invoke-LowBar invocation' {
        $configRun = Invoke-InstalledCommand -Parameters @{ ModuleRoot = $moduleRoot } -CaptureHostOutput
        $invokeRun = Invoke-InstalledCommand -CommandName Invoke-LowBar -CaptureHostOutput -Parameters @{
            ModuleRoot = $moduleRoot
            Tag = @('Structure')
        }

        $configRun.Error | Should -BeNullOrEmpty
        $invokeRun.Error | Should -BeNullOrEmpty
        $configLogoBlocks = [regex]::Matches($configRun.Console, 'lowbar-logo').Count
        $invokeLogoBlocks = [regex]::Matches($invokeRun.Console, 'lowbar-logo').Count
        $configLogoBlocks | Should -BeGreaterThan 0
        $invokeLogoBlocks | Should -Be ($configLogoBlocks * 2)
    }

    It 'runs exactly seven installed hygiene containers against a separate target from an unrelated directory' {
        Set-Content -LiteralPath (Join-Path $unrelatedPath 'Unrelated.Tests.ps1') -Value "throw 'Caller test must not run'"
        Set-Content -LiteralPath (Join-Path $moduleRoot 'Tests/Unrelated.Tests.ps1') -Value "throw 'Target test must not run'"

        $run = Invoke-InstalledCommand -CommandName Invoke-LowBar -Parameters @{
            ModuleRoot = $moduleRoot
            Passthru = $true
        }

        $run.Error | Should -BeNullOrEmpty
        $run.Commands | Should -Be @('Invoke-LowBar', 'New-LowBarConfig')
        $run.Objects.Count | Should -Be 1
        $result = $run.Objects[0]
        $result.FailedContainersCount | Should -Be 0 -Because $run.Console
        $result.FailedCount | Should -Be 0 -Because $run.Console
        $result.Containers.Count | Should -Be 7
        $suiteFiles = @($result.Containers | ForEach-Object { [string]$_.Item } | Sort-Object -Unique)
        $suiteFiles.Count | Should -Be 7
        @($suiteFiles | ForEach-Object { Split-Path $_ -Leaf } | Sort-Object) | Should -Be @(
            'Module.AdvancedFunction.Tests.ps1',
            'Module.CBH.Tests.ps1',
            'Module.Formatting.Tests.ps1',
            'Module.FunctionConventions.Tests.ps1',
            'Module.Manifest.Tests.ps1',
            'Module.ScriptAnalyzer.Tests.ps1',
            'Module.Structure.Tests.ps1'
        )
        foreach ($suiteFile in $suiteFiles) {
            $suiteFile | Should -BeLike (Join-Path $caseRoot 'Modules/LowBar/Private/Tests/*')
        }
        @(Get-ChildItem -LiteralPath (Join-Path $moduleRoot 'Tests') -Filter '*.xml' -File).Count | Should -Be 1
        @(Get-ChildItem -LiteralPath (Join-Path $caseRoot 'Modules/LowBar') -Filter '*.xml' -File -Recurse).Count | Should -Be 0
    }

    It 'discovers LowBarConfig.psd1 at the target root and applies its checks and reports' {
        Remove-Item -LiteralPath (Join-Path $moduleRoot 'Tests/Get-Target.Tests.ps1')
        Set-Content -LiteralPath (Join-Path $moduleRoot 'LowBarConfig.psd1') -Value @'
@{
    EnableTestCoverageCheck = $false
    ReportFormat = @('Html')
}
'@

        $run = Invoke-InstalledCommand -CommandName Invoke-LowBar -Parameters @{
            ModuleRoot = $moduleRoot
            Passthru = $true
        }

        $run.Error | Should -BeNullOrEmpty
        $run.Objects[0].FailedContainersCount | Should -Be 0 -Because $run.Console
        $run.Objects[0].FailedCount | Should -Be 0 -Because $run.Console
        @(Get-ChildItem -LiteralPath (Join-Path $moduleRoot 'Tests') -Filter '*.xml' -File).Count | Should -Be 1
        @(Get-ChildItem -LiteralPath (Join-Path $moduleRoot 'Tests') -Filter '*.html' -File).Count | Should -Be 1
    }

    It 'honors an explicit ConfigPath outside the target root' {
        Remove-Item -LiteralPath (Join-Path $moduleRoot 'Tests/Get-Target.Tests.ps1')
        $configPath = Join-Path $caseRoot 'SharedConfig.psd1'
        Set-Content -LiteralPath $configPath -Value '@{ EnableTestCoverageCheck = $false }'

        $run = Invoke-InstalledCommand -CommandName Invoke-LowBar -Parameters @{
            ModuleRoot = $moduleRoot
            ConfigPath = $configPath
            Tag = @('Structure')
            Passthru = $true
        }

        $run.Error | Should -BeNullOrEmpty
        $run.Objects[0].FailedContainersCount | Should -Be 0 -Because $run.Console
        $run.Objects[0].FailedCount | Should -Be 0 -Because $run.Console
    }

    It 'prefers explicit compatibility parameters including a null maximum over target configuration' {
        $manifestPath = Join-Path $moduleRoot 'Target.psd1'
        $targetVersion = if ($PSVersionTable.PSVersion.Major -le 5) { '5.1' } else { '7.4' }
        $targetEditions = if ($targetVersion -eq '5.1') { 'Desktop, Core' } else { 'Core' }
        $manifest = Get-Content -LiteralPath $manifestPath -Raw
        $manifest = $manifest -replace "PowerShellVersion = '5\.1'", "PowerShellVersion = '$targetVersion'"
        $manifest = $manifest -replace "CompatiblePSEditions = @\('Desktop', 'Core'\)", "CompatiblePSEditions = @($targetEditions)"
        Set-Content -LiteralPath $manifestPath -Value $manifest
        Set-Content -LiteralPath (Join-Path $moduleRoot 'LowBarConfig.psd1') -Value @'
@{
    MinimumPowerShellVersion = '4.0'
    MaximumPowerShellVersion = '4.0'
}
'@

        $run = Invoke-InstalledCommand -CommandName Invoke-LowBar -Parameters @{
            ModuleRoot = $moduleRoot
            Tag = @('Manifest')
            MinimumPowerShellVersion = $targetVersion
            MaximumPowerShellVersion = $null
            Passthru = $true
        }

        $run.Error | Should -BeNullOrEmpty
        $run.Objects[0].FailedContainersCount | Should -Be 0 -Because $run.Console
        $run.Objects[0].FailedCount | Should -Be 0 -Because $run.Console
    }

    It 'rejects the old default configuration during invocation with an actionable error' {
        $oldConfigPath = Join-Path $moduleRoot 'StandardModuleTestConfig.psd1'
        Set-Content -LiteralPath $oldConfigPath -Value '@{ EnableTestCoverageCheck = $false }'
        $oldContent = Get-Content -LiteralPath $oldConfigPath -Raw

        $run = Invoke-InstalledCommand -CommandName Invoke-LowBar -Parameters @{
            ModuleRoot = $moduleRoot
            Tag = @('Structure')
        }

        $run.Error | Should -Match 'StandardModuleTestConfig\.psd1'
        $run.Error | Should -Match 'Remove'
        $run.Error | Should -Match 'LowBarConfig\.psd1'
        $run.Error | Should -Match 'New-LowBarConfig'
        Get-Content -LiteralPath $oldConfigPath -Raw | Should -BeExactly $oldContent
        @(Get-ChildItem -LiteralPath (Join-Path $moduleRoot 'Tests') -Filter '*.xml' -File).Count | Should -Be 0
    }

    It 'uses analyzer settings rooted at the target module' {
        Add-Content -LiteralPath (Join-Path $moduleRoot 'Public/Get-Target.ps1') -Value "Write-Host 'Target output'"
        Set-Content -LiteralPath (Join-Path $moduleRoot 'PSScriptAnalyzerSettings.psd1') -Value @'
@{
    ExcludeRules = @('PSAvoidUsingWriteHost')
}
'@

        $run = Invoke-InstalledCommand -CommandName Invoke-LowBar -Parameters @{
            ModuleRoot = $moduleRoot
            Tag = @('ScriptAnalyzer')
            Passthru = $true
        }

        $run.Error | Should -BeNullOrEmpty
        $run.Objects[0].FailedContainersCount | Should -Be 0 -Because $run.Console
        $run.Objects[0].FailedCount | Should -Be 0 -Because $run.Console
    }

    It 'honors an explicit analyzer SettingsPath outside the target root' {
        Add-Content -LiteralPath (Join-Path $moduleRoot 'Public/Get-Target.ps1') -Value "Write-Host 'Target output'"
        $settingsPath = Join-Path $caseRoot 'SharedAnalyzerSettings.psd1'
        Set-Content -LiteralPath $settingsPath -Value @'
@{
    ExcludeRules = @('PSAvoidUsingWriteHost')
}
'@

        $run = Invoke-InstalledCommand -CommandName Invoke-LowBar -Parameters @{
            ModuleRoot = $moduleRoot
            SettingsPath = $settingsPath
            Tag = @('ScriptAnalyzer')
            Passthru = $true
        }

        $run.Error | Should -BeNullOrEmpty
        $run.Objects[0].FailedContainersCount | Should -Be 0 -Because $run.Console
        $run.Objects[0].FailedCount | Should -Be 0 -Because $run.Console
    }

    It 'preserves the <Preset> preset' -ForEach @(
        @{ Preset = 'Lenient'; OutputType = $true; OTBS = $false; ErrorHandling = $false; PreferenceVar = $true; TestCoverage = $true }
        @{ Preset = 'Strict'; OutputType = $true; OTBS = $true; ErrorHandling = $true; PreferenceVar = $true; TestCoverage = $true }
    ) {
        $run = Invoke-InstalledCommand -Parameters @{ ModuleRoot = $moduleRoot; Preset = $Preset }

        $run.Error | Should -BeNullOrEmpty
        $config = Import-PowerShellDataFile -LiteralPath (Join-Path $moduleRoot 'LowBarConfig.psd1')
        $config.EnableOutputTypeCheck | Should -Be $OutputType
        $config.EnableOTBSCheck | Should -Be $OTBS
        $config.EnableErrorHandlingCheck | Should -Be $ErrorHandling
        $config.EnablePreferenceVarCheck | Should -Be $PreferenceVar
        $config.EnableTestCoverageCheck | Should -Be $TestCoverage
    }

    It 'writes custom report selections, compatibility ranges, and per-check overrides' {
        $run = Invoke-InstalledCommand -Parameters @{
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
        $run = Invoke-InstalledCommand -Parameters @{
            ModuleRoot = $moduleRoot
            MinimumPowerShellVersion = '7.4'
            MaximumPowerShellVersion = '5.1'
        }

        $run.Error | Should -Match "MaximumPowerShellVersion '5\.1' cannot be less than MinimumPowerShellVersion '7\.4'"
        Test-Path -LiteralPath (Join-Path $moduleRoot 'LowBarConfig.psd1') | Should -BeFalse
    }

    It 'rejects invalid report combinations without writing a configuration' {
        $run = Invoke-InstalledCommand -Parameters @{ ModuleRoot = $moduleRoot; ReportFormat = @('All', 'Html') }

        $run.Error | Should -Match 'All and None must each be used alone'
        Test-Path -LiteralPath (Join-Path $moduleRoot 'LowBarConfig.psd1') | Should -BeFalse
    }

    It 'protects an existing configuration unless Force is specified' {
        $first = Invoke-InstalledCommand -Parameters @{ ModuleRoot = $moduleRoot }
        $first.Error | Should -BeNullOrEmpty
        $configPath = Join-Path $moduleRoot 'LowBarConfig.psd1'
        Set-Content -LiteralPath $configPath -Value 'preserve this file'
        $preservedContent = Get-Content -LiteralPath $configPath -Raw

        $protected = Invoke-InstalledCommand -Parameters @{ ModuleRoot = $moduleRoot }

        $protected.Error | Should -Match 'already exists\. Use -Force to overwrite'
        Get-Content -LiteralPath $configPath -Raw | Should -BeExactly $preservedContent

        $overwritten = Invoke-InstalledCommand -Parameters @{ ModuleRoot = $moduleRoot; Force = $true }

        $overwritten.Error | Should -BeNullOrEmpty
        $overwritten.Objects.Count | Should -Be 1
        Get-Content -LiteralPath $configPath -Raw | Should -Not -BeExactly $preservedContent
        Import-PowerShellDataFile -LiteralPath $configPath | Should -Not -BeNullOrEmpty
    }

    It 'honors WhatIf without writing a file or returning output' {
        $run = Invoke-InstalledCommand -Parameters @{ ModuleRoot = $moduleRoot; WhatIf = $true }

        $run.Error | Should -BeNullOrEmpty
        $run.Objects.Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path $moduleRoot 'LowBarConfig.psd1') | Should -BeFalse
    }

    It 'removes old runner and generator entry points without wrappers or aliases' {
        $run = Invoke-InstalledCommand -Parameters @{ ModuleRoot = $moduleRoot }

        $run.Error | Should -BeNullOrEmpty
        Test-Path -LiteralPath (Join-Path $repositoryRoot 'Invoke-StandardModuleTests.ps1') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $repositoryRoot 'New-StandardModuleTestConfig.ps1') | Should -BeFalse
        $installedModuleRoot = Join-Path $caseRoot 'Modules/LowBar'
        Test-Path -LiteralPath (Join-Path $installedModuleRoot 'Invoke-StandardModuleTests.ps1') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $installedModuleRoot 'New-StandardModuleTestConfig.ps1') | Should -BeFalse
        $run.Commands | Should -Not -Contain 'Invoke-StandardModuleTests'
        $run.Commands | Should -Not -Contain 'New-StandardModuleTestConfig'
        $run.Commands | Should -Be @('Invoke-LowBar', 'New-LowBarConfig')
    }

    It 'rejects the old default configuration with an actionable error even when Force is specified' {
        $oldConfigPath = Join-Path $moduleRoot 'StandardModuleTestConfig.psd1'
        Set-Content -LiteralPath $oldConfigPath -Value '@{ EnableOTBSCheck = $false }'
        $oldContent = Get-Content -LiteralPath $oldConfigPath -Raw

        $run = Invoke-InstalledCommand -Parameters @{ ModuleRoot = $moduleRoot; Force = $true }

        $run.Error | Should -Match 'StandardModuleTestConfig\.psd1'
        $run.Error | Should -Match 'Remove'
        $run.Error | Should -Match 'New-LowBarConfig'
        $run.Error | Should -Match 'LowBarConfig\.psd1'
        Test-Path -LiteralPath (Join-Path $moduleRoot 'LowBarConfig.psd1') | Should -BeFalse
        Get-Content -LiteralPath $oldConfigPath -Raw | Should -BeExactly $oldContent
    }
}

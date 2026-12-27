@{
    RootModule = 'LowBar.psm1'
    ModuleVersion = '0.1.0'
    GUID = 'd7c2e2e1-9f6c-4d0b-a6a1-2a6c1a4f30b8'
    Author = 'Jake Hildreth'
    Copyright = '(c) Jake Hildreth. All rights reserved.'
    Description = 'Community-standard hygiene tests for PowerShell modules.'
    PowerShellVersion = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    RequiredModules = @(
        @{ ModuleName = 'Pester'; ModuleVersion = '5.2.0' }
        @{ ModuleName = 'PSScriptAnalyzer'; ModuleVersion = '1.25.0' }
    )
    FunctionsToExport = @('Invoke-LowBar', 'New-LowBarConfig')
    CmdletsToExport = @()
    VariablesToExport = @()
    AliasesToExport = @()
    PrivateData = @{
        PSData = @{}
    }
}

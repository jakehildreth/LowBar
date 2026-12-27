$script:LowBarModuleRoot = $PSScriptRoot

. (Join-Path $script:LowBarModuleRoot 'Private/Reporting.ps1')
. (Join-Path $script:LowBarModuleRoot 'Public/Invoke-LowBar.ps1')
. (Join-Path $script:LowBarModuleRoot 'Public/New-LowBarConfig.ps1')

Export-ModuleMember -Function Invoke-LowBar, New-LowBarConfig

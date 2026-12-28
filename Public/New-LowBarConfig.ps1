#requires -Version 5.1
function New-LowBarConfig {
    <#
    .SYNOPSIS
        Generates a LowBarConfig.psd1 in the target module root.
    .DESCRIPTION
        Creates a LowBarConfig.psd1 configuration file that controls which
        community standard checks Invoke-LowBar enforces.

        Start with a preset and override individual checks as needed:

          Preset Default  -- all checks enabled
          Preset Lenient  -- disables OTBS brace style and error handling preference
          Preset Strict   -- identical to Default today; reserved for future rules

        Individual -Disable* switches override the preset for that specific check.
    .PARAMETER ModuleRoot
        Absolute path to the module root directory where the manifest and
        generated configuration live.
    .PARAMETER Preset
        Starting point for the configuration. Defaults to 'Default'.
    .PARAMETER MinimumPowerShellVersion
        Lowest PowerShellVersion allowed in the module manifest. Defaults to 5.1.
    .PARAMETER MaximumPowerShellVersion
        Highest PowerShellVersion allowed in the module manifest. Omit for no maximum.
    .PARAMETER DisableOutputTypeCheck
        Disable the [OutputType()] requirement for this module.
    .PARAMETER DisableOTBSCheck
        Disable the OTBS brace-style check for this module.
    .PARAMETER DisableErrorHandlingCheck
        Disable the Write-Error / throw preference check for this module.
    .PARAMETER DisablePreferenceVarCheck
        Disable the preference variable assignment check for this module.
    .PARAMETER DisableTestCoverageCheck
        Disable the per-function test file coverage check for this module.
    .PARAMETER ReportFormat
        Default human-readable reports: Html, Markdown, Terminal, All, or None.
        Combine concrete formats. All and None must each be used alone.
        No human-readable reports are selected by default. XML remains enabled.
    .PARAMETER Force
        Overwrite an existing LowBarConfig.psd1 without prompting.
    .EXAMPLE
        New-LowBarConfig -ModuleRoot 'C:\Code\MyModule'

        Generates a Default config with all checks enabled.
    .EXAMPLE
        New-LowBarConfig -ModuleRoot 'C:\Code\MyModule' -Preset Lenient

        Generates a Lenient config with OTBS and error handling checks disabled.
    .EXAMPLE
        New-LowBarConfig -ModuleRoot 'C:\Code\MyModule' -DisableOTBSCheck

        Generates a Default config with only the OTBS check disabled.
    .EXAMPLE
        New-LowBarConfig -ModuleRoot 'C:\Code\Deck' -MinimumPowerShellVersion '7.4'

        Generates a Core-compatible range with PowerShell 7.4 as the minimum
        and no maximum.
    .OUTPUTS
        System.IO.FileInfo for the generated config file.
    .NOTES
        The generated file can be edited by hand at any time. Invoke-LowBar reads
        it automatically from the module root. Explicit invocation parameters
        always override the configuration file.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([System.IO.FileInfo])]
    param(
        [Parameter(Mandatory)]
        [string]$ModuleRoot,

        [Parameter()]
        [ValidateSet('Default', 'Lenient', 'Strict')]
        [string]$Preset = 'Default',

        [Parameter()]
        [version]$MinimumPowerShellVersion = '5.1',

        [Parameter()]
        [AllowNull()]
        [version]$MaximumPowerShellVersion = $null,

        [Parameter()]
        [switch]$DisableOutputTypeCheck,

        [Parameter()]
        [switch]$DisableOTBSCheck,

        [Parameter()]
        [switch]$DisableErrorHandlingCheck,

        [Parameter()]
        [switch]$DisablePreferenceVarCheck,

        [Parameter()]
        [switch]$DisableTestCoverageCheck,

        [Parameter()]
        [ValidateSet('Html', 'Markdown', 'Terminal', 'All', 'None')]
        [string[]]$ReportFormat = @(),

        [Parameter()]
        [switch]$Force
    )

    Set-StrictMode -Version Latest
    $ErrorActionPreference = 'Stop'
    $null = Resolve-StandardReportFormat -Selection $ReportFormat
    $reportFormatLiteral = ($ReportFormat | ForEach-Object { "'$_'" }) -join ', '
    $maximumPowerShellVersionLiteral = if ($null -eq $MaximumPowerShellVersion) {
        '$null'
    } else {
        "'$MaximumPowerShellVersion'"
    }

    if ($null -ne $MaximumPowerShellVersion -and $MaximumPowerShellVersion -lt $MinimumPowerShellVersion) {
        $PSCmdlet.ThrowTerminatingError(
            [System.Management.Automation.ErrorRecord]::new(
                [System.InvalidOperationException]::new("MaximumPowerShellVersion '$MaximumPowerShellVersion' cannot be less than MinimumPowerShellVersion '$MinimumPowerShellVersion'."),
                'InvalidPowerShellVersionRange',
                [System.Management.Automation.ErrorCategory]::InvalidArgument,
                $MaximumPowerShellVersion
            )
        )
    }

    if (-not (Test-Path -LiteralPath $ModuleRoot)) {
        $PSCmdlet.ThrowTerminatingError(
            [System.Management.Automation.ErrorRecord]::new(
                [System.IO.DirectoryNotFoundException]::new("ModuleRoot '$ModuleRoot' does not exist."),
                'ModuleRootNotFound',
                [System.Management.Automation.ErrorCategory]::ObjectNotFound,
                $ModuleRoot
            )
        )
    }

    $oldConfigPath = Join-Path $ModuleRoot 'StandardModuleTestConfig.psd1'
    if (Test-Path -LiteralPath $oldConfigPath) {
        $PSCmdlet.ThrowTerminatingError(
            [System.Management.Automation.ErrorRecord]::new(
                [System.InvalidOperationException]::new("The old default configuration '$oldConfigPath' is not supported. Remove it, then rerun New-LowBarConfig to generate 'LowBarConfig.psd1'."),
                'ObsoleteConfigFound',
                [System.Management.Automation.ErrorCategory]::InvalidOperation,
                $oldConfigPath
            )
        )
    }

    if (-not (Get-ChildItem -LiteralPath $ModuleRoot -Filter '*.psd1' -File -ErrorAction Stop)) {
        $PSCmdlet.ThrowTerminatingError(
            [System.Management.Automation.ErrorRecord]::new(
                [System.InvalidOperationException]::new("No .psd1 manifest found in '$ModuleRoot'. Is this a module root?"),
                'NoManifestFound',
                [System.Management.Automation.ErrorCategory]::ObjectNotFound,
                $ModuleRoot
            )
        )
    }

    $outputPath = Join-Path $ModuleRoot 'LowBarConfig.psd1'

    if ((Test-Path -LiteralPath $outputPath) -and -not $Force) {
        $PSCmdlet.ThrowTerminatingError(
            [System.Management.Automation.ErrorRecord]::new(
                [System.InvalidOperationException]::new("'$outputPath' already exists. Use -Force to overwrite."),
                'ConfigAlreadyExists',
                [System.Management.Automation.ErrorCategory]::ResourceExists,
                $outputPath
            )
        )
    }

    $settings = switch ($Preset) {
        'Lenient' {
            @{
                EnableOutputTypeCheck    = $true
                EnableOTBSCheck          = $false
                EnableErrorHandlingCheck = $false
                EnablePreferenceVarCheck = $true
                EnableTestCoverageCheck  = $true
            }
        }
        default {
            @{
                EnableOutputTypeCheck    = $true
                EnableOTBSCheck          = $true
                EnableErrorHandlingCheck = $true
                EnablePreferenceVarCheck = $true
                EnableTestCoverageCheck  = $true
            }
        }
    }

    if ($DisableOutputTypeCheck)    { $settings.EnableOutputTypeCheck    = $false }
    if ($DisableOTBSCheck)          { $settings.EnableOTBSCheck          = $false }
    if ($DisableErrorHandlingCheck) { $settings.EnableErrorHandlingCheck = $false }
    if ($DisablePreferenceVarCheck) { $settings.EnablePreferenceVarCheck = $false }
    if ($DisableTestCoverageCheck)  { $settings.EnableTestCoverageCheck  = $false }

    $boolStr = { if ($args[0]) { '$true' } else { '$false' } }

    $content = @"
# LowBarConfig.psd1
# Generated by New-LowBarConfig on $(Get-Date -Format 'yyyy-MM-dd') using preset '$Preset'.
# Edit this file to adjust which community standard checks are enforced.
# Invoke-LowBar reads it automatically from the module root.
# Explicit parameters passed to that command always override these values.

@{
    # Optional Html, Markdown, Terminal, All, or None. XML is always enabled.
    ReportFormat = @($reportFormatLiteral)

    # Manifest PowerShellVersion must be in this range. A null maximum has no upper limit.
    # The manifest version determines editions: Desktop below 6.0; Core at 6.0 or later.
    MinimumPowerShellVersion = '$MinimumPowerShellVersion'
    MaximumPowerShellVersion = $maximumPowerShellVersionLiteral

    # -------------------------------------------------------------------------
    # Module.FunctionConventions.Tests.ps1
    # -------------------------------------------------------------------------
    EnableOutputTypeCheck  = $(&$boolStr $settings.EnableOutputTypeCheck)
    ExcludeOutputTypeCheck = @()   # function names to exempt, e.g. @('Get-Foo')

    # -------------------------------------------------------------------------
    # Module.Formatting.Tests.ps1
    # -------------------------------------------------------------------------
    EnableOTBSCheck  = $(&$boolStr $settings.EnableOTBSCheck)
    ExcludeOTBSFiles = @()   # file basenames to exempt, e.g. @('Get-Foo.ps1')

    # -------------------------------------------------------------------------
    # Module.AdvancedFunction.Tests.ps1
    # -------------------------------------------------------------------------
    EnableErrorHandlingCheck  = $(&$boolStr $settings.EnableErrorHandlingCheck)
    ExcludeErrorHandlingCheck = @()   # function names to exempt

    EnablePreferenceVarCheck  = $(&$boolStr $settings.EnablePreferenceVarCheck)
    ExcludePreferenceVarCheck = @()   # function names to exempt

    # -------------------------------------------------------------------------
    # Module.Structure.Tests.ps1
    # -------------------------------------------------------------------------
    EnableTestCoverageCheck  = $(&$boolStr $settings.EnableTestCoverageCheck)
    ExcludeTestCoverageCheck = @()   # function names to exempt
}
"@

    if ($PSCmdlet.ShouldProcess($outputPath, 'Write LowBarConfig.psd1')) {
        Set-Content -LiteralPath $outputPath -Value $content -Encoding UTF8 -ErrorAction Stop
        Get-Item -LiteralPath $outputPath -ErrorAction Stop
    }
}

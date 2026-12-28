# LowBarConfig.psd1
# Drop this file into your module root so Invoke-LowBar picks it up
# automatically. Explicit parameters always override the values here.
#
# Generate this file with:
#   New-LowBarConfig -ModuleRoot 'C:\path\to\MyModule'
#
# Available presets:
#   Default  -- all checks enabled (same as leaving every key at $true)
#   Lenient  -- disables the most contentious checks (OTBS, error handling)
#   Strict   -- identical to Default today; reserved for future stricter rules

@{
    # Optional Html, Markdown, Terminal, All, or None. All/None must be used alone.
    # An empty selection adds no human-readable reports. XML is always enabled.
    ReportFormat = @()

    # -------------------------------------------------------------------------
    # Module.Manifest.Tests.ps1
    # -------------------------------------------------------------------------

    # Manifest PowerShellVersion must be within this inclusive range.
    # A null maximum means no upper limit. The manifest version determines
    # edition requirements: Desktop below 6.0; Core at 6.0 or later.
    MinimumPowerShellVersion = '5.1'
    MaximumPowerShellVersion = $null

    # -------------------------------------------------------------------------
    # Module.FunctionConventions.Tests.ps1
    # -------------------------------------------------------------------------

    # Require [OutputType()] on every public function.
    # Disable if your module returns loosely-typed [PSCustomObject] results
    # and the shape cannot be predicted at author time.
    EnableOutputTypeCheck  = $true
    ExcludeOutputTypeCheck = @()   # function names to exempt, e.g. @('Get-Foo')

    # -------------------------------------------------------------------------
    # Module.Formatting.Tests.ps1
    # -------------------------------------------------------------------------

    # Require opening braces on the same line as the preceding statement (OTBS).
    # Disable if your team uses Allman-style bracing.
    EnableOTBSCheck  = $true
    ExcludeOTBSFiles = @()   # file basenames to exempt, e.g. @('Get-Foo.ps1')

    # -------------------------------------------------------------------------
    # Module.AdvancedFunction.Tests.ps1
    # -------------------------------------------------------------------------

    # Prefer $PSCmdlet.WriteError() / ThrowTerminatingError() over
    # Write-Error and throw inside advanced functions.
    # Disable if the module uses catch/re-throw extensively.
    EnableErrorHandlingCheck  = $true
    ExcludeErrorHandlingCheck = @()   # function names to exempt

    # Disallow assigning to preference variables ($ErrorActionPreference, etc.)
    # inside function scope.
    EnablePreferenceVarCheck  = $true
    ExcludePreferenceVarCheck = @()   # function names to exempt

    # -------------------------------------------------------------------------
    # Module.Structure.Tests.ps1
    # -------------------------------------------------------------------------

    # Require a *.Tests.ps1 file for every public function.
    # Disable for modules still building out initial test coverage.
    EnableTestCoverageCheck  = $true
    ExcludeTestCoverageCheck = @()   # function names to exempt
}

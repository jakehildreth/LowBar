#requires -Version 5.1
function Resolve-LowBarModuleManifest {
    <#
    .SYNOPSIS
        Resolves the module manifest at a target module root.
    .DESCRIPTION
        Prefers a manifest named after the module directory. Uses a single root
        manifest when its name does not match the directory. Rejects multiple
        root manifests when none matches the directory.
    .PARAMETER ModuleRoot
        Root directory of the target PowerShell module.
    .EXAMPLE
        Resolve-LowBarModuleManifest -ModuleRoot 'C:\Code\MyModule'
    .OUTPUTS
        System.IO.FileInfo
    .NOTES
        LowBarConfig.psd1 is configuration, not a module manifest.
    #>
    [CmdletBinding()]
    [OutputType([System.IO.FileInfo])]
    param(
        [Parameter(Mandatory)]
        [string]$ModuleRoot
    )

    $manifestFiles = @(Get-ChildItem -LiteralPath $ModuleRoot -Filter '*.psd1' -File -ErrorAction Stop |
        Where-Object { $_.Name -ne 'LowBarConfig.psd1' })
    if ($manifestFiles.Count -eq 0) {
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
            [System.IO.FileNotFoundException]::new("No .psd1 manifest found in '$ModuleRoot'."),
            'ModuleManifestNotFound',
            [System.Management.Automation.ErrorCategory]::ObjectNotFound,
            $ModuleRoot
        ))
    }

    $moduleName = (Get-Item -LiteralPath $ModuleRoot -ErrorAction Stop).Name
    $matchingManifests = @($manifestFiles | Where-Object { $_.BaseName -eq $moduleName })
    if ($matchingManifests.Count -eq 1) {
        return $matchingManifests[0]
    }
    if ($manifestFiles.Count -eq 1) {
        return $manifestFiles[0]
    }

    $manifestNames = $manifestFiles.Name -join ', '
    $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
        [System.InvalidOperationException]::new("Multiple .psd1 manifests found in '$ModuleRoot': $manifestNames. Use a manifest named '$moduleName.psd1' or keep exactly one root manifest."),
        'AmbiguousModuleManifest',
        [System.Management.Automation.ErrorCategory]::InvalidOperation,
        $ModuleRoot
    ))
}

#requires -Version 5.1
BeforeAll {
    $repositoryRoot = Split-Path $PSScriptRoot -Parent
}

Describe 'Published-channel UAT procedure' {
    It 'rejects Gallery outside Windows PowerShell 5.1 and records failed evidence before installation' {
        if ($PSVersionTable.PSEdition -eq 'Desktop' -and $PSVersionTable.PSVersion -eq [version]'5.1') {
            Set-ItResult -Skipped -Because 'This host is the supported Gallery UAT runtime.'
        }

        $evidencePath = Join-Path $TestDrive 'Gallery'
        { & (Join-Path $repositoryRoot 'Build/Test-LowBarPublishedChannel.ps1') -Channel Gallery -Version '2026.12.271530' -EvidencePath $evidencePath } |
            Should -Throw '*Windows PowerShell 5.1*'

        $evidence = Get-Content -LiteralPath (Join-Path $evidencePath 'evidence.json') -Raw | ConvertFrom-Json
        $evidence.Overall | Should -Be 'Failed'
        $evidence.Channel | Should -Be 'Gallery'
        $evidence.Checks.Runtime | Should -Be 'Failed'
        @($evidence.Checks.PSObject.Properties.Name) | Should -Be @('Runtime')
    }

    It 'installs the ZIP channel into scratch state and records isolation evidence' {
        if ($PSVersionTable.PSEdition -ne 'Core' -or $PSVersionTable.PSVersion.Major -lt 7) {
            Set-ItResult -Skipped -Because 'ZIP UAT requires PowerShell 7 or later.'
        }

        $release = & (Join-Path $repositoryRoot 'Build/New-LowBarRelease.ps1') `
            -Version '2026.12.271530' -OutputPath (Join-Path $TestDrive 'Release')
        $evidencePath = Join-Path $TestDrive 'ZipEvidence'
        $bootstrapPath = Join-Path $TestDrive 'Invoke-UAT.ps1'
        Set-Content -LiteralPath $bootstrapPath -Value @'
$ErrorActionPreference = 'Stop'
function Set-PSRepository { throw 'UAT changed the real repository state.' }
function Install-Module { throw 'UAT touched the real current-user installation.' }
function Save-Module {
    param(
        [string]$Name,
        [string]$MinimumVersion,
        [string]$RequiredVersion,
        [string]$Repository,
        [string]$Path,
        [switch]$Force
    )
    $module = Get-Module -ListAvailable $Name | Sort-Object Version -Descending | Select-Object -First 1
    $destination = Join-Path $Path "$Name/$($module.Version)"
    $null = New-Item -ItemType Directory -Path (Split-Path $destination -Parent) -Force
    Copy-Item -LiteralPath $module.ModuleBase -Destination $destination -Recurse
}
function Invoke-WebRequest {
    param([string]$Uri, [string]$OutFile)
    Copy-Item -LiteralPath $env:LOWBAR_TEST_ZIP -Destination $OutFile
}
function Read-Host {
    param([string]$Prompt)
    if ($Prompt -like 'Confirm*') { return 'PASS' }
    return ''
}
function Start-Process { param([string]$FilePath) }
try {
    & $env:LOWBAR_TEST_UAT_SCRIPT -Channel Zip -Version '2026.12.271530' -EvidencePath $env:LOWBAR_TEST_EVIDENCE
} catch {
    [Console]::Error.WriteLine($_.ToString())
    exit 1
}
'@

        $originalZip = $env:LOWBAR_TEST_ZIP
        $originalScript = $env:LOWBAR_TEST_UAT_SCRIPT
        $originalEvidence = $env:LOWBAR_TEST_EVIDENCE
        try {
            $env:LOWBAR_TEST_ZIP = $release.ZipPath
            $env:LOWBAR_TEST_UAT_SCRIPT = Join-Path $repositoryRoot 'Build/Test-LowBarPublishedChannel.ps1'
            $env:LOWBAR_TEST_EVIDENCE = $evidencePath
            $engine = (Get-Process -Id $PID).Path
            $console = & $engine -NoProfile -NonInteractive -File $bootstrapPath 2>&1 | Out-String
            $exitCode = $LASTEXITCODE
        } finally {
            $env:LOWBAR_TEST_ZIP = $originalZip
            $env:LOWBAR_TEST_UAT_SCRIPT = $originalScript
            $env:LOWBAR_TEST_EVIDENCE = $originalEvidence
        }

        $exitCode | Should -Be 0 -Because $console
        $evidence = Get-Content -LiteralPath (Join-Path $evidencePath 'evidence.json') -Raw | ConvertFrom-Json
        $evidence.Overall | Should -Be 'Passed'
        $evidence.Checks.Installation | Should -Be 'Passed'
        $evidence.InstallationRoot | Should -Be (Join-Path $evidence.ScratchRoot 'Modules')
        $evidence.ModuleBase | Should -BeLike (Join-Path $evidence.InstallationRoot '*')
        $expectedModulePath = @($evidence.InstallationRoot, (Join-Path $PSHOME 'Modules')) -join [IO.Path]::PathSeparator
        $evidence.IsolatedModulePath | Should -Be $expectedModulePath
        @($evidence.Checks.PSObject.Properties.Name) | Should -Not -Contain 'Repository baseline'
        Remove-Item -LiteralPath $evidence.ScratchRoot -Recurse -Force
    }

    It 'refuses to place evidence inside the LowBar repository' {
        $evidencePath = Join-Path $repositoryRoot "UAT-$([guid]::NewGuid().ToString('N'))"

        { & (Join-Path $repositoryRoot 'Build/Test-LowBarPublishedChannel.ps1') -Channel Zip -Version '2026.12.271530' -EvidencePath $evidencePath } |
            Should -Throw '*outside the repository*'

        Test-Path -LiteralPath $evidencePath | Should -BeFalse
    }

    It 'is linked from the release process with smoke and full-matrix instructions' {
        $release = Get-Content -LiteralPath (Join-Path $repositoryRoot 'docs/Release.md') -Raw
        $procedurePath = Join-Path $repositoryRoot 'docs/PublishedChannelUAT.md'

        $release | Should -Match 'PublishedChannelUAT\.md'
        Test-Path -LiteralPath $procedurePath | Should -BeTrue
        $procedure = Get-Content -LiteralPath $procedurePath -Raw
        $procedure | Should -Match 'Smoke'
        $procedure | Should -Match 'Windows PowerShell 5\.1'
        $procedure | Should -Match 'PowerShell 7'
        $procedure | Should -Match 'evidence\.json'
    }
}

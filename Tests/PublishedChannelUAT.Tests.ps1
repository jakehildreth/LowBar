#requires -Version 5.1
BeforeAll {
    $repositoryRoot = Split-Path $PSScriptRoot -Parent
}

Describe 'Published-channel UAT procedure' {
    It 'rejects Gallery outside Windows PowerShell 5.1 and records failed evidence before installation' {
        if ($PSVersionTable.PSEdition -eq 'Desktop' -and $PSVersionTable.PSVersion -eq [version]'5.1') {
            Set-ItResult -Skipped -Because 'This host is the supported Gallery UAT runtime.'
            return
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

# LowBar

The bar is on the floor. Trip over it at your own risk.

LowBar is a community-standard hygiene suite for PowerShell modules. It checks structure, conventions, formatting, comment-based help, manifest integrity, and static analysis... everything except behavior. Behavior is your problem. Lint is LowBar's.

## Installation

Requires PowerShell 5.1+, Pester 5.2.0+, and PSScriptAnalyzer 1.25.0+.
LowBar declares both module minimums as import-time dependencies in its manifest.
PSScriptAnalyzer 1.25.0 supports PowerShell 5.1 and is the tested baseline.
Check your chosen Pester version's own PowerShell requirements too.

### Build from source

LowBar is not yet published to PowerShell Gallery or GitHub Releases. Clone the
repository and install its dependencies:

```powershell
git clone https://github.com/jakehildreth/LowBar.git
Set-Location LowBar
Install-Module Pester -MinimumVersion 5.2.0 -Scope CurrentUser
Install-Module PSScriptAnalyzer -MinimumVersion 1.25.0 -Scope CurrentUser
```

Build the staged module, then copy its complete `LowBar` directory into a
directory on `$Env:PSModulePath`:

```powershell
$release = & ./Build/New-LowBarRelease.ps1 -OutputPath ./artifacts
Copy-Item -LiteralPath $release.StagedModulePath -Destination '<module-directory>/LowBar' -Recurse
Import-Module LowBar
```

Common current-user module directories are:

- Windows PowerShell 5.1: `$HOME\Documents\WindowsPowerShell\Modules`
- PowerShell 7 on Windows: `$HOME\Documents\PowerShell\Modules`
- PowerShell 7 on macOS and Linux: `$HOME/.local/share/powershell/Modules`

## Quick start

Run the full suite against your module:

```powershell
Invoke-LowBar -ModuleRoot 'C:\Code\MyModule'
```

## What it checks

| Suite | Scope |
|---|---|
| Manifest | Valid .psd1, required fields, edition compatibility, clean import, no wildcard exports |
| ScriptAnalyzer | Warning+Error on all source, with a non-negotiable security floor |
| CBH | .SYNOPSIS, .DESCRIPTION, .EXAMPLE, .OUTPUTS, .PARAMETER on every function |
| Structure | One function per file, filename matches function, manifest alignment, test-file existence |
| FunctionConventions | Approved verbs, PascalCase, CmdletBinding, OutputType, [switch] not [bool], typed params, ShouldProcess for destructive verbs, process block for pipeline |
| Formatting | UTF-8, no tabs, no trailing whitespace, EOF newline, no backticks, OTBS braces |
| AdvancedFunction | $PSCmdlet error methods, no preference-variable assignment |

Every contentious check supports opt-outs via LowBarConfig.psd1 or explicit parameters.

## What it doesn't check

Behavior. LowBar verifies that each public function has a test file with at least one It block. Whether those tests are meaningful is between you and your code reviewer.

## Customize the checks

Generate a config file to tune which checks apply:

```powershell
New-LowBarConfig -ModuleRoot 'C:\Code\MyModule'
```

Presets: `Default` (all checks), `Lenient` (drops the contentious ones), `Strict` (reserved for future stricter rules).

The manifest accepts PowerShell 5.1 or later by default. Both the runner and
config generator accept these parameters:

| Parameter | Default | Purpose |
|---|---|---|
| `MinimumPowerShellVersion` | `5.1` | Lowest PowerShell version allowed in the module manifest |
| `MaximumPowerShellVersion` | `$null` | Highest PowerShell version allowed; `$null` means no upper limit |

The range is inclusive. A null maximum means no upper limit. The manifest's
PowerShellVersion determines edition requirements: Desktop below 6.0 and Core
at 6.0 or later.

Set the defaults when generating a config:

```powershell
New-LowBarConfig -ModuleRoot 'C:\Code\MyModule' -MinimumPowerShellVersion '5.1' -MaximumPowerShellVersion '7.4'
```

Or override the configured values for one run:

```powershell
Invoke-LowBar -ModuleRoot 'C:\Code\MyModule' -MinimumPowerShellVersion '5.1' -MaximumPowerShellVersion '7.4'
```

## Reporting

XML is always created. Human-readable reports are opt-in:

```powershell
Invoke-LowBar -ModuleRoot 'C:\Code\MyModule' -ReportFormat All
Invoke-LowBar -ModuleRoot 'C:\Code\MyModule' -ReportFormat Html,Markdown
```

Choose any combination of `Html`, `Markdown`, and `Terminal`. Use `All` or
`None` alone. `None` disables only the human-readable reports, not the XML. Detailed Pester output
stays on either way. LowBar never opens a browser.

Save a default selection in your module's config:

```powershell
New-LowBarConfig -ModuleRoot 'C:\Code\MyModule' -ReportFormat Html,Markdown
```

Or edit `ReportFormat = @('Html', 'Markdown')` in
[LowBarConfig.psd1](LowBarConfig.psd1).
Explicit parameters override config. `-ReportFormat None` overrides a configured
opt-in. An empty config selection enables no human-readable reports.

File reports go to the module's `Tests` directory, or `-OutputPath`. LowBar
creates the directory if needed. All files from one run share a UTC timestamp:

```text
MyModule.StandardTests.20261027T003000123Z.xml
MyModule.StandardTests.20261027T003000123Z.html
MyModule.StandardTests.20261027T003000123Z.md
```

The timestamped XML name replaces the former fixed filename. Earlier reports
stay untouched. A filename collision fails explicitly, including one caused by
a concurrent run. LowBar does not clean up old reports.

Reports use the results of the current Pester run. Rerun the suite after changing
your module or LowBar. Earlier reports do not update.

## Releases

Maintainers build and publish both channels through the [CalVer release process](docs/Release.md). Release tooling is maintainer-only and is not exported by the LowBar module.

## License

MIT License w/Commons Clause - see [LICENSE](LICENSE) file for details.

---

Made with 💜 by [Jake Hildreth](https://jakehildreth.com)

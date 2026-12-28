# CalVer releases

LowBar uses one manually dispatched GitHub Actions workflow to build, verify, and publish both distribution channels. The workflow never requires a direct push, tag, or release from a maintainer workstation.

## Prerequisites

1. Integrate changes into the default branch through a merged pull request. Do not push the release commit directly to the default branch.
2. Wait for the **Installed artifact** workflow's `push` run to pass on that exact merge commit. This preserves the four-runtime verification gate.
3. Configure the repository's `PSGALLERY_API_KEY` secret with permission to publish LowBar. The workflow's GitHub token creates the tag and release.

## Publish

Open **Actions → Release → Run workflow** on the default branch. Leave `version` blank to use the current UTC minute, or supply a version in `yyyy.M.dHHmm` format, such as `2026.12.271530`.

The workflow refuses to run for another ref, a commit without an associated merged pull request, or a commit without a successful installed-artifact run. It then performs these steps in order:

1. Copy `LowBar.psd1`, `LowBar.psm1`, `LICENSE`, `Public`, and `Private` into one new `Stage/LowBar` directory. This includes all seven runtime suites, reporting code, both fonts, and both OFL notices. Maintainer tests and release tooling are not staged.
2. Apply the CalVer version to the staged manifest and validate that manifest.
3. Build `LowBar.<version>.nupkg` and `LowBar.<version>.zip` from that same stage. The Gallery package retains the Pester and PSScriptAnalyzer dependency declarations.
4. Extract both packages into scratch directories and compare every module file with the stage by relative path and SHA-256. Only NuGet metadata (`_rels`, `package`, `[Content_Types].xml`, and `LowBar.nuspec`) and the ZIP's top-level `LowBar/` container are excluded. Missing, extra, or different module files fail the build before either publication step.
5. Push the verified NuGet package to PowerShell Gallery. Create a GitHub tag named exactly `<version>` and a release titled `LowBar <version>` at the same commit, with the verified ZIP attached.

A failed comparison cannot publish either channel. As with any two external services, a service failure during the publication steps can leave one channel published and require maintainer recovery; rerunning the same version is not a rollback.

## Local artifact check

Building locally does not tag, release, or publish. Use a new scratch output directory:

```powershell
./Build/New-LowBarRelease.ps1 -Version '2026.12.271530' -OutputPath (Join-Path $env:TEMP 'LowBarReleaseCheck')
```

The returned object identifies the staged module and both artifacts. To check existing artifacts again, run `Build/Test-LowBarReleaseArtifact.ps1` with the stage, Gallery package, and ZIP paths.

## Published-channel UAT

After both publication steps succeed, run the [published-channel UAT procedure](PublishedChannelUAT.md) for the released version. Its reusable runner installs the actual Gallery and GitHub ZIP artifacts, exercises both public commands against a clean scratch target, verifies target-rooted reports, and captures the required offline review and pass/fail evidence outside the repository.

The shortest meaningful smoke is the Gallery channel on Windows PowerShell 5.1. Release completion requires the full matrix: Gallery on Windows PowerShell 5.1 and GitHub ZIP on one PowerShell 7 host. The artifact-build workflow does not claim this live UAT; retain a passing `evidence.json` for both channels.

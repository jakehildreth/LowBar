# Published-channel UAT

Run this procedure **after both publication steps succeed** for a release. It installs the artifacts users actually receive; the local artifact check is not a substitute. Live published-channel evidence does not exist until these steps run against a real release.

The reusable runner is [`Build/Test-LowBarPublishedChannel.ps1`](../Build/Test-LowBarPublishedChannel.ps1). It creates a clean scratch target, works from an unrelated directory, and refuses to put evidence inside the LowBar checkout. Published modules and their dependencies are saved into a scratch module path; real current-user and global installations and repository configuration are never changed.

## Prerequisites

- Run from a LowBar checkout containing this script. The checkout is the read-only procedure source, never the UAT target; Git is not required.
- Use a browser and a reviewer who can disable all network access for the offline report review.
- Choose a new evidence directory for each channel. Existing directories are never overwritten.

## Shortest meaningful smoke

For a smoke check, run only the Gallery row on Windows PowerShell 5.1. This still covers published installation, exact exports, both public commands, explicit HTML override, target-rooted XML/HTML, the offline review, and persistent pass/fail evidence. A smoke pass is **not** release completion: the full matrix below remains required.

```powershell
$version = '<published-version>'
./Build/Test-LowBarPublishedChannel.ps1 -Channel Gallery -Version $version -EvidencePath (Join-Path $HOME "LowBarUAT/$version/Gallery")
```

## Full release matrix

Run each row on its required host, using the same published version. The runner enforces the runtime before attempting installation.

| Channel | Required host | Installation behavior |
|---|---|---|
| Gallery | Windows PowerShell 5.1 | Saves the published Gallery package and its declared Pester and PSScriptAnalyzer dependencies into an isolated scratch module path. |
| GitHub ZIP | One PowerShell 7 host | Saves Pester 5.2.0+ and PSScriptAnalyzer 1.25.0+ separately into scratch, downloads the matching release ZIP, and installs its top-level `LowBar` directory into the same isolated module path. |

Windows PowerShell 5.1:

```powershell
$version = '<published-version>'
./Build/Test-LowBarPublishedChannel.ps1 -Channel Gallery -Version $version -EvidencePath (Join-Path $HOME "LowBarUAT/$version/Gallery")
```

PowerShell 7:

```powershell
$version = '<published-version>'
./Build/Test-LowBarPublishedChannel.ps1 -Channel Zip -Version $version -EvidencePath (Join-Path $HOME "LowBarUAT/$version/Zip")
```

For each row, the runner:

1. Installs and imports the exact published version by name from outside the checkout, then proves LowBar, Pester, and PSScriptAnalyzer all loaded from the scratch installation root.
2. Requires exactly `Invoke-LowBar` and `New-LowBarConfig`, with no exported cmdlets, aliases, or variables.
3. Generates `LowBarConfig.psd1` and confirms its default report selection is empty.
4. Runs `Invoke-LowBar -ReportFormat Html`, proving the explicit parameter overrides that generated default.
5. Requires one timestamp-matched XML/HTML pair in the scratch target's `Tests` directory and fails on hygiene failures.
6. Verifies two WOFF2 payloads, both complete OFL notices, and no external script, stylesheet, or font references.
7. Copies the configuration and reports to the evidence directory.

## Required offline review

The runner pauses after producing a real HTML report:

1. Disable all network access, then press Enter. The runner opens the copied evidence HTML report.
2. Confirm body text is readable in Inter and headings/code are readable in Commit Mono. Toggle light mode and check readability there too.
3. Open the browser's page-source view. Confirm the Inter notice containing `Copyright 2020 The Inter Project Authors` and the Commit Mono notice containing `Copyright (c) 2023 Eigil Nikolajsen`. Both complete notices are embedded in the HTML; no network is needed.
4. Enter `PASS` only if every check succeeds. Enter `FAIL` for any defect. The runner records either outcome and fails the channel on `FAIL` or an invalid response.

The static asset checks cannot judge rendered readability, and the runner cannot infer a human review. Both the automated checks and this explicit offline attestation are required for a pass.

## Evidence and release decision

Each channel directory contains:

- `evidence.json` — host/version metadata, per-check pass/fail status, export lists, the isolated module path, LowBar and dependency module bases, scratch/report paths, offline attestation, and overall `Passed` or `Failed`.
- `transcript.txt` — installation and invocation output when execution reaches installation.
- `LowBarConfig.psd1` — the generated target configuration.
- The copied timestamped XML and HTML reports.

Retain both channel directories with the release evidence. The release matrix passes only when both `evidence.json` files have `"Overall": "Passed"` and include a passed offline review and scratch-installation evidence. Any failure blocks published-channel UAT completion; do not describe a smoke run, local artifact test, or unexecuted procedure as live UAT.

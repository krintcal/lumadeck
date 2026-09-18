param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$smokeTest = Join-Path $root "smoke-test.ps1"
$readme = Join-Path $root "README.md"
$plan = Join-Path $root "docs\SELF_AUDIT_AND_PLAN.md"
$visualRegression = Join-Path $root "verify-visual-regression.ps1"
$program = Join-Path $root "Program.cs"
$releaseGate = Join-Path $root "verify-release.ps1"

$failures = New-Object System.Collections.Generic.List[string]
$smokeText = Get-Content -LiteralPath $smokeTest -Raw
$readmeText = Get-Content -LiteralPath $readme -Raw
$planText = Get-Content -LiteralPath $plan -Raw
$visualText = Get-Content -LiteralPath $visualRegression -Raw
$programText = Get-Content -LiteralPath $program -Raw
$releaseText = Get-Content -LiteralPath $releaseGate -Raw

if ($smokeText -notmatch '\[switch\]\$InteractiveGui') {
    $failures.Add("smoke-test.ps1 must require -InteractiveGui for desktop launch checks.")
}

if ($smokeText -notmatch 'Skipping GUI startup checks') {
    $failures.Add("smoke-test.ps1 must make the default non-GUI path explicit.")
}

if ($smokeText -notmatch 'if \(\$InteractiveGui\)') {
    $failures.Add("smoke-test.ps1 must guard GUI startup behind the InteractiveGui switch.")
}

if ($readmeText -notmatch 'smoke-test\.ps1 -InteractiveGui') {
    $failures.Add("README.md must document the explicit opt-in GUI smoke test.")
}

if ($planText -notmatch 'No-surprise GUI rule') {
    $failures.Add("Self-audit plan must record the no-surprise GUI preview rule.")
}

if ($visualText -notmatch '\[switch\]\$InteractiveGui' -or
    $visualText -notmatch 'if\s*\(\s*-not\s+\$InteractiveGui\s*\)') {
    $failures.Add(
        "Visual regression must require explicit -InteractiveGui opt-in.")
}

if ($visualText -notmatch 'PrintWindow' -or
    $visualText -match
        'CopyFromScreen|SetForegroundWindow|mouse_event|SendInput|SendKeys|keybd_event|PostMessage|SendMessage|WM_CLOSE') {
    $failures.Add(
        "Visual regression must be HWND PrintWindow-only with no input or desktop capture.")
}

if ($visualText -notmatch 'function\s+Stop-VisualProcess' -or
    $visualText -notmatch
        '(?s)Stop-VisualProcess.+Start-Process.+--exit.+WaitForExit.+Stop-Process.+-Force') {
    $failures.Add(
        "Visual regression must request the product --exit path, wait, and use Stop-Process -Force only as timeout fallback.")
}

if ($visualText -notmatch 'LUMADECK_PREVIEW_SETTINGS_PARENT' -or
    $visualText -notmatch
        '(?s)\$previousPreviewSettingsParent.+finally\s*\{.+LUMADECK_PREVIEW_SETTINGS_PARENT.+Remove-Item') {
    $failures.Add(
        "Visual regression must scope, restore, and finally remove its preview settings parent.")
}

if ($programText -notmatch 'LUMADECK_PREVIEW_SETTINGS_PARENT' -or
    $programText -notmatch
        '(?s)PreviewSettingsParentVariable.+GetEnvironmentVariable.+PreviewSettingsParentVariable.+Guid\.NewGuid') {
    $failures.Add(
        "Program preview isolation must support an optional parent while keeping GUID child roots.")
}

$visualSkipIndex = $visualText.IndexOf(
    'if (-not $InteractiveGui)',
    [StringComparison]::Ordinal)
$visualCleanupIndex = $visualText.IndexOf(
    'Remove-Item -LiteralPath $artifact',
    [StringComparison]::Ordinal)
if ($visualSkipIndex -lt 0 -or
    $visualCleanupIndex -lt 0 -or
    $visualCleanupIndex -gt $visualSkipIndex) {
    $failures.Add(
        "Visual regression must clean stale GUI artifacts before the default SKIP.")
}

if ($visualText -notmatch
    '(?s)\$previousSettingsRoot.+try\s*\{.+finally\s*\{.+LUMADECK_SETTINGS_ROOT.+Remove-Item') {
    $failures.Add(
        "Visual regression must restore settings environment and remove its fixture in finally.")
}

foreach ($page in @("displays", "quick", "settings", "about")) {
    if ($visualText -notmatch
        ('--preview-page[\"'',\s]+' + $page)) {
        $failures.Add(
            "Visual regression must capture the $page preview page.")
    }
}

if ($visualText -notmatch '--preview-flyout') {
    $failures.Add(
        "Visual regression must capture the real tray flyout preview.")
}

foreach ($legacyArtifact in @(
        "visual-panel.png",
        "visual-panel-dark.png")) {
    if ($visualText -notmatch [regex]::Escape($legacyArtifact)) {
        $failures.Add(
            "Visual regression must clean legacy artifact $legacyArtifact before SKIP.")
    }
}

$probeCleanupContracts = @(
    @{ File = "verify-monitor-command-scheduler.ps1"; Artifacts = @('$probeSource', '$probeExe') },
    @{ File = "verify-monitor-snapshot-service.ps1"; Artifacts = @('$probeSource', '$probeExe') },
    @{ File = "verify-app-command-registry.ps1"; Artifacts = @('$probeSource', '$probeExe') },
    @{ File = "verify-settings-compatibility.ps1"; Artifacts = @('$probeSource', '$probeExe') },
    @{ File = "verify-settings-resilience.ps1"; Artifacts = @('$probeRoot') },
    @{ File = "verify-tray-toggle-lifecycle.ps1"; Artifacts = @('$probeSource', '$probeExe') },
    @{ File = "verify-tray-behavior.ps1"; Artifacts = @('$identityProbeExe') },
    @{ File = "verify-tray-menu-rendering.ps1"; Artifacts = @('$probeSource', '$probeExe') },
    @{ File = "verify-optical-signal.ps1"; Artifacts = @('$probeSource', '$probeExe') },
    @{ File = "verify-product-settings-pages.ps1"; Artifacts = @('$probeSource', '$probeExe') },
    @{ File = "verify-quick-brightness-page.ps1"; Artifacts = @('$probeExe') },
    @{ File = "verify-product-shell-runtime.ps1"; Artifacts = @('$probeSource', '$probeExe') }
)
foreach ($contract in $probeCleanupContracts) {
    $scriptPath = Join-Path $root $contract.File
    $scriptText = Get-Content -LiteralPath $scriptPath -Raw
    $finallyIndex = $scriptText.LastIndexOf('finally', [StringComparison]::Ordinal)
    if ($scriptText.IndexOf('try', [StringComparison]::Ordinal) -lt 0 -or
        $finallyIndex -lt 0) {
        $failures.Add("$($contract.File) must guard generated probe fixtures with try/finally cleanup.")
        continue
    }

    $cleanupTail = $scriptText.Substring($finallyIndex)
    foreach ($artifact in $contract.Artifacts) {
        if ($cleanupTail.IndexOf($artifact, [StringComparison]::Ordinal) -lt 0 -or
            $cleanupTail -notmatch 'Remove-Item\s+-LiteralPath') {
            $failures.Add("$($contract.File) must remove $artifact from its finally cleanup path.")
        }
    }
}

if ($releaseText -notmatch 'function\s+Get-ProbeFixtureInventory' -or
    $releaseText -notmatch '\$probeFixtureInventoryBefore' -or
    $releaseText -notmatch '\$probeFixtureInventoryAfter' -or
    $releaseText -notmatch 'Probe fixture inventory must start empty' -or
    $releaseText -notmatch 'Probe fixture inventory must end empty') {
    $failures.Add("verify-release.ps1 must reject generated probe fixtures before and after the default release gate.")
}

if ($failures.Count -gt 0) {
    Write-Host "FAIL script safety verification failed:"
    foreach ($failure in $failures) {
        Write-Host " - $failure"
    }
    exit 1
}

Write-Host "PASS GUI preview/debug checks require explicit opt-in."

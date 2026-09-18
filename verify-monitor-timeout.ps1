param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$trayFlyoutPath = Join-Path $root "TrayFlyout.cs"
$servicesPath = Join-Path $root "Services.cs"
$releasePath = Join-Path $root "verify-release.ps1"

$trayFlyout = Get-Content -LiteralPath $trayFlyoutPath -Raw
$services = Get-Content -LiteralPath $servicesPath -Raw
$release = Get-Content -LiteralPath $releasePath -Raw
$failures = New-Object System.Collections.Generic.List[string]

if ($trayFlyout -notmatch 'BeginLoadMonitors') {
    $failures.Add("Tray quick-control monitor loading must start through an asynchronous loader.")
}

if ($trayFlyout -notmatch 'monitorLoadGeneration') {
    $failures.Add("Async monitor load results must be generation-checked so stale results cannot repaint the flyout.")
}

if ($trayFlyout -notmatch 'snapshotService\.RefreshAsync\s*\(\s*\)') {
    $failures.Add("Tray enumeration must use the shared single-flight snapshot service and its timeout budget.")
}

if ($trayFlyout -notmatch 'TimeoutState') {
    $failures.Add("The flyout must render a visible timeout state instead of staying on Loading forever.")
}

if ($trayFlyout -match 'Dispatcher\.BeginInvoke\(new Action\(LoadMonitors\)') {
    $failures.Add("The flyout must not schedule synchronous monitor enumeration on the Dispatcher.")
}

if ($trayFlyout -match 'refreshTimer\.Tick[\s\S]{0,220}LoadMonitors\(\)') {
    $failures.Add("Refresh ticks must not call synchronous monitor enumeration directly.")
}

if ($trayFlyout -match 'BeginLoadMonitors[\s\S]*?listPanel\.Children\.Clear\(\)[\s\S]*?ClearRows\(\)') {
    $failures.Add("Starting or timing out a refresh must not destroy last-good tray rows.")
}

if ($trayFlyout -notmatch 'HasCachedSnapshot' -or
    $trayFlyout -notmatch 'rows\.Count\s*>\s*0' -or
    $trayFlyout -notmatch 'SetHeaderRefreshState') {
    $failures.Add("Timeout and error results must preserve cached rows and show compact header status.")
}

$applyResultMatch = [regex]::Match(
    $trayFlyout,
    '(?s)private\s+void\s+ApplyMonitorLoadResult\s*\(.*?(?=\r?\n\s*private\s+void\s+HandleRefreshFailure)')
if (-not $applyResultMatch.Success) {
    $failures.Add("TrayFlyout must retain an inspectable ApplyMonitorLoadResult implementation.")
}
else {
    $applyResult = $applyResultMatch.Value
    if ($applyResult -match '(?s)ReconcileMonitorRows\s*\(.*?if\s*\(\s*result\.TimedOut\s*\)') {
        $failures.Add("Timeout/error handling must run before any cached snapshot reconciliation.")
    }

    if ($applyResult -notmatch '(?s)if\s*\(\s*result\.TimedOut\s*\).*?SeedCachedSnapshotIfEmpty\s*\(\s*result\s*\).*?return\s*;' -or
        $applyResult -notmatch '(?s)if\s*\(\s*result\.Error\s*!=\s*null\s*\).*?SeedCachedSnapshotIfEmpty\s*\(\s*result\s*\).*?return\s*;') {
        $failures.Add("Timeout and error paths may seed cached rows only through SeedCachedSnapshotIfEmpty.")
    }
}

if ($trayFlyout -notmatch '(?s)SeedCachedSnapshotIfEmpty\s*\(\s*MonitorSnapshotResult\s+result\s*\).*?rows\.Count\s*!=\s*0.*?!result\.HasCachedSnapshot.*?result\.Snapshot\s*==\s*null.*?return\s*;.*?ReconcileMonitorRows') {
    $failures.Add("Cached snapshots must be ignored when tray rows are already mounted.")
}

if ($services -notmatch 'monitor_load_timeout') {
    $failures.Add("Localized copy must include a timeout message for slow monitor enumeration.")
}

if ($release -notmatch 'verify-monitor-timeout\.ps1') {
    $failures.Add("The release gate must include monitor timeout verification.")
}

if ($failures.Count -gt 0) {
    Write-Host "FAIL monitor timeout verification failed:"
    foreach ($failure in $failures) {
        Write-Host " - $failure"
    }
    exit 1
}

Write-Host "PASS monitor enumeration timeout behavior is statically verified."

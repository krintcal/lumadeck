param()
Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$commands = Test-Path (Join-Path $root "AppCommands.cs")
$controller = Get-Content -LiteralPath (Join-Path $root "TrayController.cs") -Raw
$flyout = Get-Content -LiteralPath (Join-Path $root "TrayFlyout.cs") -Raw
$failures = New-Object System.Collections.Generic.List[string]

if (-not $commands) { $failures.Add("AppCommands.cs is missing.") }
if ($controller -match 'ContextMenuStrip') { $failures.Add("Native ContextMenuStrip remains in the normal tray path.") }
if ($controller -notmatch 'MouseButtons\.Right[\s\S]*?ShowStatusFlyoutCore\s*\(\s*true\s*\)') {
    $failures.Add("Right click does not open the shared flyout command state.")
}
if ($controller -notmatch 'MouseButtons\.Left[\s\S]*?ToggleStatusFlyoutCore\s*\(\s*\)') {
    $failures.Add("Left click does not toggle the shared flyout brightness state.")
}
if ($flyout -notmatch 'ShowNearWorkAreaCorner\s*\(\s*bool\s+openCommands\s*\)') {
    $failures.Add("TrayFlyoutWindow lacks the merged openCommands entry point.")
}
if ($failures.Count -gt 0) {
    $failures | ForEach-Object { Write-Host " - $_" }
    exit 1
}
Write-Host "PASS tray clicks share the WPF flyout and command registry."

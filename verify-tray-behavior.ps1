param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$trayPath = Join-Path $root "TrayController.cs"
$trayFlyoutPath = Join-Path $root "TrayFlyout.cs"
$trayRowsPath = Join-Path $root "TrayFlyoutRows.cs"
$readmePath = Join-Path $root "README.md"
$planPath = Join-Path $root "docs\SELF_AUDIT_AND_PLAN.md"

$tray = Get-Content -LiteralPath $trayPath -Raw
$trayFlyout = Get-Content -LiteralPath $trayFlyoutPath -Raw
$trayRows = Get-Content -LiteralPath $trayRowsPath -Raw
$readme = Get-Content -LiteralPath $readmePath -Raw
$plan = Get-Content -LiteralPath $planPath -Raw
$failures = New-Object System.Collections.Generic.List[string]

if ($tray -notmatch 'MouseButtons\.Left[\s\S]*?ToggleStatusFlyoutCore\s*\(\s*\)') {
    $failures.Add("Tray left click must toggle the shared WPF flyout without opening commands.")
}

if ($tray -notmatch 'MouseButtons\.Right[\s\S]*?ShowStatusFlyoutCore\s*\(\s*true\s*\)') {
    $failures.Add("Tray right click must open the shared WPF flyout with commands.")
}

if ($tray -match 'MouseDoubleClick|OnTrayMouseDoubleClick') {
    $failures.Add("The tray icon must not assign a separate double-click command.")
}

if ($tray -match 'ContextMenuStrip|TrayMenuRenderer|TrayMenuPalette|ApplyRoundedMenuRegion') {
    $failures.Add("The native tray menu path must be absent from TrayController.")
}

if ($tray -notmatch 'flyout\.ShowNearWorkAreaCorner\s*\(\s*openCommands\s*\)') {
    $failures.Add("Tray status flyout must anchor to the bottom-right work area.")
}

if ($tray -notmatch 'SystemParameters\.WorkArea') {
    $failures.Add("Bottom-right placement must use WPF WorkArea so the taskbar is avoided in the same coordinate system.")
}

if ($tray -match 'SetWindowPos') {
    $failures.Add("Tray flyout placement must not use SetWindowPos because it can mix physical and WPF coordinates.")
}

if ($tray -notmatch 'WS_EX_TOOLWINDOW') {
    $failures.Add("Tray flyout must use WS_EX_TOOLWINDOW so it does not appear in Alt+Tab.")
}

if ($tray -notmatch 'WS_EX_APPWINDOW') {
    $failures.Add("Tray flyout must remove WS_EX_APPWINDOW so it does not appear in Alt+Tab.")
}

if ($trayFlyout -notmatch 'ApplyToolWindowStyle') {
    $failures.Add("Tray flyout must apply tool-window style after its HWND is initialized.")
}

if ($trayFlyout -notmatch '(?s)OnPreviewKeyDown\s*\(.*?if\s*\(\s*e\.Key\s*==\s*Key\.Escape\s*&&\s*e\.OriginalSource\s+is\s+TextBox\s*\)\s*\{\s*return\s*;\s*\}.*?RequestClose\s*\(\s*\)') {
    $failures.Add('Escape must cancel an active brightness text edit before it closes the tray flyout.')
}

if ($tray -notmatch 'private\s+readonly\s+MonitorCommandScheduler\s+commandScheduler\s*;' -or
    $tray -notmatch 'private\s+readonly\s+MonitorSnapshotService\s+snapshotService\s*;' -or
    $tray -notmatch 'snapshotService\s*\?\?\s*new\s+MonitorSnapshotService\s*\(\s*\)' -or
    $tray -notmatch 'commandScheduler\s*\?\?\s*new\s+MonitorCommandScheduler\s*\(\s*\)') {
    $failures.Add("TrayController must own one process-lifetime monitor command scheduler and snapshot service.")
}

if ($tray -notmatch 'new\s+TrayFlyoutWindow\s*\([^;]*commands[^;]*snapshotService[^;]*commandScheduler[^;]*\)') {
    $failures.Add("TrayController must pass its command registry, shared snapshot service, and scheduler to TrayFlyoutWindow.")
}

if ($tray -notmatch 'private\s+readonly\s+AppCommandRegistry\s+commands' -or
    $tray -notmatch '(?s)commands\.Register\s*\(\s*AppCommandId\.OpenPanel\s*,\s*"open_full_panel"\s*,\s*delegate\s*\{\s*OpenProductPage\s*\(\s*ProductPage\.Displays\s*\)' -or
    $tray -notmatch 'commands\.Register\s*\(\s*AppCommandId\.RefreshDisplays\s*,\s*"refresh"\s*,\s*RefreshDisplays\s*\)' -or
    $tray -notmatch '(?s)commands\.Register\s*\(\s*AppCommandId\.OpenSettings\s*,\s*"settings"\s*,\s*delegate\s*\{\s*OpenProductPage\s*\(\s*ProductPage\.Settings\s*\).*?delegate\s*\{\s*return\s+IsProductPageAvailable\s*\(\s*ProductPage\.Settings\s*\)' -or
    $tray -notmatch 'commands\.Register\s*\(\s*AppCommandId\.OpenLogs\s*,\s*"open_log"\s*,\s*OpenLog\s*\)' -or
    $tray -notmatch 'commands\.Register\s*\(\s*AppCommandId\.Exit\s*,\s*"exit"\s*,\s*Exit\s*\)') {
    $failures.Add("TrayController must register each Task 3 command once with its intended production handler.")
}

if ($trayFlyout -notmatch '(?s)AppCommandId\.OpenPanel.*?AppCommandId\.RefreshDisplays.*?AppCommandId\.OpenSettings.*?AppCommandId\.OpenAbout.*?AppCommandId\.Exit') {
    $failures.Add("The inline command panel must keep Open panel, Refresh, Settings, About, Exit order.")
}

if ($trayFlyout -match '\bContextMenu\b|\bMenuItem\b|commandMenu|\.IsOpen\s*=') {
    $failures.Add("Tray commands must stay inside the flyout visual tree and must not create a second popup HWND.")
}

$commandButtonBuilder = [regex]::Match(
    $trayFlyout,
    '(?s)private\s+static\s+Button\s+BuildCommandButton.*?return\s+button\s*;').Value
if ($commandButtonBuilder -match '\bToolTip\s*=') {
    $failures.Add("Labeled tray commands must not create redundant Tooltip windows.")
}

if ($trayFlyout -notmatch 'BuildCommandPanel\s*\(' -or
    $trayFlyout -notmatch '(?s)ShowNearWorkAreaCorner\s*\(\s*bool\s+openCommands\s*\).*?SetCommandsExpanded\s*\(\s*openCommands\s*\).*?windowAdapter\.Show\s*\(\s*this\s*\)') {
    $failures.Add("Right-click command state must be prepared inline before the flyout HWND is first shown.")
}

if ($trayFlyout -notmatch 'internal\s+bool\s+CommandsExpanded' -or
    $trayFlyout -notmatch 'internal\s+void\s+SetCommandsExpanded\s*\(\s*bool\s+expanded\s*\)') {
    $failures.Add("The flyout must expose deterministic inline command expansion state for runtime verification.")
}

if ($trayFlyout -notmatch 'Theme\.AttachDismissableToolTip\s*\(\s*button\s*,\s*tooltip\s*\)') {
    $failures.Add("Icon-only tray header commands must close their themed Tooltip on activation.")
}

if ($tray -notmatch 'commandScheduler\.Dispose\s*\(\s*\)' -or
    $tray -match 'DisposeOwnedService|snapshotService\.Dispose\s*\(') {
    $failures.Add("TrayController shutdown must dispose only the scheduler's actual IDisposable contract.")
}

if ($trayFlyout -match 'BeginLoadMonitors[\s\S]*?listPanel\.Children\.Clear\(\)[\s\S]*?ClearRows\(\)') {
    $failures.Add('Tray refresh must not clear mounted monitor rows before enumeration completes.')
}

if ($trayFlyout -notmatch 'snapshotService\.RefreshAsync\s*\(\s*\)') {
    $failures.Add("Tray refresh must use the shared MonitorSnapshotService.")
}

if ($trayFlyout -notmatch '(?s)ApplyMonitorLoadResult\s*\([^)]*\)\s*\{\s*if\s*\(\s*windowClosing\s*\|\|\s*closeRequested') {
    $failures.Add("Late snapshot continuations must not rebuild rows after the flyout starts closing.")
}

if ($trayFlyout -notmatch 'Dictionary<string,\s*BrightnessRow>' -or
    $trayFlyout -notmatch 'DeviceKey' -or
    $trayFlyout -notmatch 'UpdateSnapshot\s*\(') {
    $failures.Add("Tray rows must reconcile in place through a dictionary keyed by BrightnessRow.DeviceKey.")
}

$reconcileMatch = [regex]::Match(
    $trayFlyout,
    '(?s)private\s+void\s+ReconcileMonitorRows\s*\(.*?(?=\r?\n\s*private\s+void\s+ShowInitialLoadingState)')
if (-not $reconcileMatch.Success) {
    $failures.Add("TrayFlyout must retain an inspectable ReconcileMonitorRows implementation.")
}
else {
    $reconcile = $reconcileMatch.Value
    if ($reconcile -match 'listPanel\.Children\.Clear\s*\(\s*\)') {
        $failures.Add("ReconcileMonitorRows must not clear or remount retained row elements.")
    }

    if ($reconcile -notmatch 'listPanel\.Children\.Remove\s*\(' -or
        $reconcile -notmatch 'WpfPanelChildOrder\.Place\s*\(') {
        $failures.Add("ReconcileMonitorRows must remove deleted elements and place every retained or new row in snapshot order.")
    }

    if ($reconcile -notmatch '(?s)if\s*\(\s*!nextRows\.ContainsKey\s*\(\s*existing\.Key\s*\)\s*\)\s*\{\s*existing\.Value\.Dispose\s*\(\s*\)\s*;\s*listPanel\.Children\.Remove\s*\(\s*existing\.Value\.Element\s*\)') {
        $failures.Add("Removed tray rows must dispose and unsubscribe before their elements are detached.")
    }

    $orderContract = '(?s)for\s*\(\s*var\s+index\s*=\s*0\s*;\s*index\s*<\s*deviceKeys\.Count.*?WpfPanelChildOrder\.Place\s*\(\s*listPanel\s*,\s*nextRows\s*\[\s*deviceKeys\s*\[\s*index\s*\]\s*\]\.Element\s*,\s*index\s*\)'
    if ($reconcile -match 'listPanel\.Children\.Add\s*\(\s*row\.Element\s*\)' -or
        $reconcile -notmatch $orderContract) {
        $failures.Add("Every tray row must be placed at its calculated snapshot index without recreating retained rows.")
    }

    $mutatedReconcile = $reconcile -replace 'WpfPanelChildOrder\.Place', 'WpfPanelChildOrder.Removed'
    if ($mutatedReconcile -match $orderContract) {
        $failures.Add("Tray row-order mutation probe did not reject a missing retained-row placement call.")
    }
}

if ($trayRows -match 'new\s+LatestValueWriter') {
    $failures.Add('BrightnessRow must use the process-owned MonitorCommandScheduler.')
}

if ($trayRows -notmatch 'suppressValueChanged' -or $trayRows -notmatch 'UpdateSnapshot') {
    $failures.Add('BrightnessRow must update snapshots without writing values back to hardware.')
}

if ($trayRows -notmatch 'internal\s+string\s+DeviceKey' -or
    $trayRows -notmatch 'internal\s+bool\s+HasPendingWrite' -or
    $trayRows -notmatch 'commandScheduler\.Queue') {
    $failures.Add("BrightnessRow must expose stable/pending state and queue writes through MonitorCommandScheduler.")
}

if ($trayRows -notmatch 'new\s+BrightnessControlState\s*\(' -or
    $trayRows -notmatch 'brightnessState\.Request\s*\(' -or
    $trayRows -notmatch 'brightnessState\.Complete\s*\(' -or
    $trayRows -notmatch 'brightnessState\.AcceptSnapshot\s*\(' -or
    $trayRows -notmatch 'brightnessState\.Retry\s*\(' -or
    $trayRows -notmatch 'brightnessState\.Restore\s*\(' -or
    $trayRows -notmatch 'recoveryPanel' -or
    $trayRows -notmatch 'retryButton' -or
    $trayRows -notmatch 'restoreButton') {
    $failures.Add("BrightnessRow must retain shared-state rollback, snapshot gating, and compact Retry/Restore recovery.")
}

if ($trayRows -notmatch '(?s)brightnessState\.AcceptSnapshot\s*\(\s*brightness\s*,\s*minimum\s*,\s*maximum\s*,\s*IsInteracting\s*\).*?slider\.IsEnabled\s*=\s*updatedMonitor\.CanControl' -or
    $trayRows -notmatch 'AppGlyphs\.Refresh' -or
    $trayRows -notmatch 'AppGlyphs\.Undo' -or
    $trayRows -notmatch 'RefreshAutomationMetadata\s*\(') {
    $failures.Add("BrightnessRow must gate availability behind range-aware snapshot acceptance and retain accessible glyph-backed recovery actions.")
}

if ($trayRows -notmatch '(?s)OnPendingTimerTick\s*\(.*?brightnessState\.MarkPending\s*\(\s*writeGeneration\s*\).*?trayWriteState\.SetPending\s*\(\s*DeviceKey\s*,\s*true\s*\)' -or
    $trayRows -notmatch '(?s)ApplyVisibleValue\s*\(.*?suppressValueChanged\s*=\s*true.*?slider\.Value\s*=.*?brightnessInput\.Text\s*=.*?UpdateQuickBrightnessSelection\s*\(') {
    $failures.Add("BrightnessRow must publish only accepted delayed pending state and synchronize visible values through one guarded path.")
}

if ($trayRows -notmatch '(?s)OnBrightnessWriteCompleted\s*\([^)]*\)\s*\{\s*if\s*\(\s*disposed\s*\)\s*\{\s*return\s*;\s*\}') {
    $failures.Add("Scheduler callbacks must be ignored immediately after BrightnessRow disposal.")
}

if ($trayRows -notmatch 'CreateDeviceKey\s*\(' -or
    $trayRows -notmatch 'monitor\.Id' -or
    $trayRows -notmatch 'monitor\.Source' -or
    $trayRows -notmatch 'monitor\.Name' -or
    $trayRows -notmatch '(?s)OnSliderMouseWheel.*?RunTransientInteraction' -or
    $trayRows -notmatch '(?s)BuildStepButton\("-".*?RunTransientInteraction.*?AdjustBrightness\(-1\)' -or
    $trayRows -notmatch '(?s)BuildStepButton\("\+".*?RunTransientInteraction.*?AdjustBrightness\(1\)') {
    $failures.Add("BrightnessRow must use deterministic device-key fallback and interaction guards for step/wheel input.")
}

if ($trayRows -notmatch 'CreateDeviceKeys\s*\(' -or
    $trayRows -notmatch 'monitor\.Controller' -or
    $trayRows -notmatch 'occurrence' -or
    $reconcile -match '(?s)nextRows\.ContainsKey\s*\([^)]*\)\s*\{\s*continue\s*;') {
    $failures.Add("Tray identity reconciliation must preserve duplicate fallback identities with deterministic ordinals.")
}

if ($trayFlyout -notmatch 'new\s+BrightnessRow\s*\(\s*monitor\s*,\s*theme\s*,\s*commandScheduler\s*,\s*deviceKey\s*,\s*settings\.QuickBrightnessPresets\s*,\s*monitorControlWriter\s*,\s*trayWriteState\s*\)' -or
    $trayRows -notmatch '(?s)DeviceKey\s*=\s*string\.IsNullOrWhiteSpace\s*\(\s*deviceKey\s*\).*?commandScheduler\.Queue\s*\(\s*DeviceKey\s*,\s*MonitorControlKind\.Brightness') {
    $failures.Add("The resolved reconciliation DeviceKey must be the exact key queued to MonitorCommandScheduler.")
}

if ($tray -match 'flyout\.ShowNearTray\(\)') {
    $failures.Add("Tray status flyout must not anchor to the cursor.")
}

if ($tray -match 'PlaceNearTaskbar') {
    $failures.Add("Tray flyout must not use the old cursor/taskbar placement path.")
}

if ($readme -notmatch '(?i)single left click.{0,80}opens the bottom-right quick controls') {
    $failures.Add("README must document the updated left-click behavior.")
}

if ($plan -notmatch 'bottom-right status flyout') {
    $failures.Add("Self-audit plan must document the bottom-right status flyout.")
}

$identityProbeExe = Join-Path $root "runtime\diagnostics\tray-identity-probe.exe"
$identityProbePdb = [IO.Path]::ChangeExtension($identityProbeExe, ".pdb")
$identityProbeConfig = $identityProbeExe + ".config"
try {
    Remove-Item -LiteralPath @(
        $identityProbeExe,
        $identityProbePdb,
        $identityProbeConfig
    ) -Force -ErrorAction SilentlyContinue
    & (Join-Path $root "build-exe.cmd") $identityProbeExe
    if ($LASTEXITCODE -ne 0) {
        $failures.Add("Tray identity probe source build failed.")
    }
    else {
        try {
        $assembly = [System.Reflection.Assembly]::Load(
            [System.IO.File]::ReadAllBytes($identityProbeExe))
        $monitorType = $assembly.GetType("LumaDeckApp.MonitorInfo", $true)
        $sourceType = $assembly.GetType("LumaDeckApp.MonitorSource", $true)
        $rowType = $assembly.GetType("LumaDeckApp.BrightnessRow", $true)
        $flags = [System.Reflection.BindingFlags]::Static -bor [System.Reflection.BindingFlags]::NonPublic
        $createKeys = $rowType.GetMethod("CreateDeviceKeys", $flags)
        if ($null -eq $createKeys) {
            $failures.Add("BrightnessRow.CreateDeviceKeys must be available to the duplicate-identity probe.")
        }
        else {
            $listType = [System.Collections.Generic.List``1].MakeGenericType(@($monitorType))
            $duplicates = [System.Activator]::CreateInstance($listType)
            $external = [System.Enum]::Parse($sourceType, "External")

            foreach ($brightness in @(25, 75)) {
                $monitor = [System.Activator]::CreateInstance($monitorType, $true)
                $monitorType.GetProperty("Id").SetValue($monitor, "", $null)
                $monitorType.GetProperty("Name").SetValue($monitor, " Panel ", $null)
                $monitorType.GetProperty("Controller").SetValue($monitor, " DDC/CI ", $null)
                $monitorType.GetProperty("Source").SetValue($monitor, $external, $null)
                $monitorType.GetProperty("Brightness").SetValue($monitor, [Nullable[int]]$brightness, $null)
                [void]$listType.GetMethod("Add").Invoke($duplicates, @($monitor))
            }

            $arguments = New-Object object[] 1
            $arguments[0] = $duplicates
            $duplicateKeys = $createKeys.Invoke($null, $arguments)
            if ($duplicateKeys.Count -ne 2 -or
                $duplicateKeys[0] -ne "EXTERNAL|DDC/CI|PANEL" -or
                $duplicateKeys[1] -ne "EXTERNAL|DDC/CI|PANEL|#2") {
                $failures.Add("Duplicate fallback identities must produce distinct base and #2 scheduler keys.")
            }

            $withId = [System.Activator]::CreateInstance($listType)
            $identified = [System.Activator]::CreateInstance($monitorType, $true)
            $monitorType.GetProperty("Id").SetValue($identified, " display-9 ", $null)
            $monitorType.GetProperty("Name").SetValue($identified, "Ignored name", $null)
            $monitorType.GetProperty("Controller").SetValue($identified, "Ignored controller", $null)
            $monitorType.GetProperty("Source").SetValue($identified, $external, $null)
            [void]$listType.GetMethod("Add").Invoke($withId, @($identified))
            $arguments[0] = $withId
            $identifiedKeys = $createKeys.Invoke($null, $arguments)
            if ($identifiedKeys.Count -ne 1 -or $identifiedKeys[0] -ne "DISPLAY-9") {
                $failures.Add("A nonblank monitor ID must be the normalized stable device key.")
            }
        }
    }
    catch {
        $failures.Add("Tray identity probe failed: $($_.Exception.Message)")
        }
    }
}
finally {
    Remove-Item -LiteralPath @(
        $identityProbeExe,
        $identityProbePdb,
        $identityProbeConfig
    ) -Force -ErrorAction SilentlyContinue
}

if ($failures.Count -gt 0) {
    Write-Host "FAIL tray behavior verification failed:"
    foreach ($failure in $failures) {
        Write-Host " - $failure"
    }
    exit 1
}

Write-Host "PASS tray behavior is documented and statically verified."

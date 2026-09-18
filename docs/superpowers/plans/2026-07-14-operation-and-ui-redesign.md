# LumaDeck Operation and UI Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make brightness adjustment locally immediate and hardware-safe, then rebuild the tray, full panel, settings, and native menu around the confirmed "Quiet Instrument Panel" design system.

**Architecture:** A process-owned `MonitorCommandScheduler` serializes every hardware command per physical display and coalesces pending values per property. A process-owned `MonitorSnapshotService` performs one background enumeration at a time, caches the latest successful snapshot, and lets both windows reconcile stable controls in place. UI surfaces become thin presenters: they update local values immediately, show pending/error state, and never own hardware worker lifetimes.

**Tech Stack:** C# / WPF / WinForms `NotifyIcon`, .NET Framework, DDC/CI through `dxva2.dll`, WMI internal brightness, PowerShell verification scripts, Impeccable `PRODUCT.md` and `DESIGN.md`.

## Global Constraints

- Keep the application Windows-only and compatible with the existing `csc.exe` build path; do not introduce NuGet dependencies.
- Brightness is the primary task; contrast and input-source metadata are progressively disclosed.
- UI response to slider, wheel, numeric entry, and `+/-` must be synchronous and local; hardware writes remain asynchronous.
- Serialize all DDC/CI and WMI writes by stable display key; allow no more than one in-flight command per display.
- Preserve monitor-row identity, focus, pointer capture, and numeric editing during refresh.
- Follow [PRODUCT.md](../../../PRODUCT.md) and [DESIGN.md](../../../DESIGN.md): system theme/accent, 8px controls, tonal layering, no decorative in-window shadows.
- Keep stored profile XML readable for migration compatibility, but expose no named profiles or per-profile overrides in the UI.
- Support exact one-point stepping, keyboard operation, visible focus, high contrast, and reduced animation.
- The current workspace has unusable Git metadata. Run the listed commit only if Git is restored; otherwise record the test checkpoint and continue without fabricating a commit.

---

## File Structure

- Create `MonitorCommandScheduler.cs`: process-lifetime per-display command serialization and latest-value coalescing.
- Create `MonitorSnapshotService.cs`: shared background display enumeration, timeout handling, and last-good snapshot cache.
- Create `verify-monitor-command-scheduler.ps1`: executable concurrency/coalescing probe.
- Create `verify-monitor-snapshot-service.ps1`: executable single-flight/timeout/cache probe.
- Modify `TrayController.cs`: own and dispose the two services; simplify tray interactions and menu hierarchy.
- Modify `TrayFlyout.cs`: reconcile rows in place and retain last-good content while refresh is pending.
- Modify `TrayFlyoutRows.cs`: use shared scheduler, suppress programmatic writes, and expose pending/error state.
- Modify `LumaDeckWindow.cs`: asynchronous loading, vertical monitor list, collapsed unavailable section, and progressive advanced controls.
- Modify `SettingsWindow.cs`: retain only current general behavior settings and secondary diagnostics access.
- Modify `Theme.cs`: codify confirmed tokens, focus states, reduced motion, and flat in-window containers.
- Modify `Services.cs`: add only localization strings required by the new information architecture; retain compatibility persistence.
- Modify `build-exe.cmd`, `verify-release.ps1`, `verify-product-controls.ps1`, and focused GUI probes to compile and verify the new architecture.
- Modify `README.md`: describe the final interaction model and verification commands.

---

### Task 1: Per-Display Hardware Command Scheduler

**Files:**
- Create: `MonitorCommandScheduler.cs`
- Create: `verify-monitor-command-scheduler.ps1`
- Modify: `build-exe.cmd`
- Modify: `verify-release.ps1`

**Interfaces:**
- Produces: `MonitorControlKind { Brightness, Contrast, InputSource }`.
- Produces: `MonitorCommandScheduler.Queue(string deviceKey, MonitorControlKind kind, int value, Action<int> write, Action<int, Exception> completed)`.
- Produces: `MonitorCommandScheduler.IsPending(string deviceKey, MonitorControlKind kind)`.
- Consumed by: tray rows and full-panel controls in Tasks 3 and 4.

- [ ] **Step 1: Write the failing scheduler probe**

Create a PowerShell probe that compiles `MonitorCommandScheduler.cs` with a C# harness. The harness must block the first brightness write, enqueue brightness `20`, brightness `30`, and contrast `50` for the same key, then assert:

```csharp
Assert(maxConcurrentForDevice == 1, "commands for one display must be serialized");
Assert(applied.SequenceEqual(new[] { "Brightness:10", "Brightness:30", "Contrast:50" }),
    "pending brightness must coalesce to the latest value without dropping contrast");
Assert(!scheduler.IsPending("DISPLAY-A", MonitorControlKind.Brightness),
    "brightness must leave pending state after the final callback");
```

Add a second device whose write is released independently and assert `maxConcurrentAcrossDevices >= 2` so unrelated monitors are not globally serialized.

- [ ] **Step 2: Run the probe and verify it fails**

Run:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-monitor-command-scheduler.ps1
```

Expected: FAIL because `MonitorCommandScheduler.cs` and its API do not exist.

- [ ] **Step 3: Implement the scheduler**

Use a process-lifetime dictionary of device queues. Each device queue owns a FIFO of property kinds and a dictionary containing only the latest pending command for each kind:

```csharp
internal enum MonitorControlKind { Brightness, Contrast, InputSource }

internal sealed class MonitorCommandScheduler : IDisposable
{
    internal void Queue(string deviceKey, MonitorControlKind kind, int value,
        Action<int> write, Action<int, Exception> completed);
    internal bool IsPending(string deviceKey, MonitorControlKind kind);
    public void Dispose();
}

private sealed class DeviceQueue
{
    internal readonly object Gate = new object();
    internal readonly Queue<MonitorControlKind> Order = new Queue<MonitorControlKind>();
    internal readonly Dictionary<MonitorControlKind, PendingCommand> Pending =
        new Dictionary<MonitorControlKind, PendingCommand>();
    internal bool WorkerRunning;
}
```

On enqueue, replace `Pending[kind]` without adding a duplicate kind to `Order`. Start one `TaskScheduler.Default` worker per device. The worker removes one property, invokes `write(value)`, invokes `completed(value, error)`, then takes the next property. `Dispose()` rejects new work but allows the currently executing native call to finish; callbacks after disposal are suppressed.

- [ ] **Step 4: Run scheduler and build verification**

Run:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-monitor-command-scheduler.ps1
.\build-exe.cmd build-checks\LumaDeck.scheduler.exe
```

Expected: scheduler probe prints `PASS`; compilation exits `0`.

- [ ] **Step 5: Add the probe to the release gate and checkpoint**

Add an `Invoke-Step "Monitor command scheduler"` entry before product-control static checks. If Git is available:

```powershell
git add MonitorCommandScheduler.cs verify-monitor-command-scheduler.ps1 build-exe.cmd verify-release.ps1
git commit -m "feat: serialize monitor hardware commands"
```

---

### Task 2: Shared Single-Flight Monitor Snapshot Service

**Files:**
- Create: `MonitorSnapshotService.cs`
- Create: `verify-monitor-snapshot-service.ps1`
- Modify: `build-exe.cmd`
- Modify: `verify-release.ps1`

**Interfaces:**
- Produces: `MonitorSnapshot` with `List<MonitorInfo> Monitors`, `List<MonitorInterop.DisplayInventoryItem> Inventory`, and `DateTime CapturedAt`.
- Produces: `MonitorSnapshotResult` with `Snapshot`, `TimedOut`, `Error`, and `HasCachedSnapshot`.
- Produces: `Task<MonitorSnapshotResult> RefreshAsync()` and `MonitorSnapshot LastSuccessfulSnapshot`.
- Consumed by: `TrayFlyout` and `LumaDeckWindow`.

- [ ] **Step 1: Write the failing snapshot-service probe**

Compile the service with injected enumeration and a C# harness. Start two refreshes while enumeration is blocked and assert the enumerator runs once. Release it, assert both callers receive the same successful snapshot, then make the next enumeration exceed the configured timeout and assert the timeout result carries the last successful snapshot.

```csharp
Assert(enumerationCount == 1, "concurrent refreshes must share one enumeration");
Assert(first.Result.Snapshot.CapturedAt == second.Result.Snapshot.CapturedAt,
    "shared refresh callers must receive the same snapshot");
Assert(timeout.Result.TimedOut && timeout.Result.HasCachedSnapshot,
    "timeout must retain the last-good UI snapshot");
```

- [ ] **Step 2: Run the probe and verify it fails**

Run:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-monitor-snapshot-service.ps1
```

Expected: FAIL because the service does not exist.

- [ ] **Step 3: Implement a single-flight service**

Use constructor injection for testability and the production delegate for real enumeration:

```csharp
internal MonitorSnapshotService()
    : this(EnumerateCurrentDisplays, TimeSpan.FromSeconds(4)) { }

internal MonitorSnapshotService(Func<MonitorSnapshot> enumerate, TimeSpan timeout)
{
    this.enumerate = enumerate;
    this.timeout = timeout;
}

internal Task<MonitorSnapshotResult> RefreshAsync();
```

`RefreshAsync()` reuses `activeEnumeration` until it completes. A timeout must complete the caller result without starting another native enumeration. A later call may start a new enumeration only after the previous native call exits. Successful completion updates `LastSuccessfulSnapshot` under the service lock.

- [ ] **Step 4: Run the focused probes and build**

Run:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-monitor-snapshot-service.ps1
powershell -ExecutionPolicy Bypass -File .\verify-monitor-command-scheduler.ps1
.\build-exe.cmd build-checks\LumaDeck.services.exe
```

Expected: both probes print `PASS`; compilation exits `0`.

- [ ] **Step 5: Add the probe to the release gate and checkpoint**

If Git is available:

```powershell
git add MonitorSnapshotService.cs verify-monitor-snapshot-service.ps1 build-exe.cmd verify-release.ps1
git commit -m "feat: share asynchronous monitor snapshots"
```

---

### Task 3: Stable and Immediate Tray Brightness Controls

**Files:**
- Modify: `TrayController.cs`
- Modify: `TrayFlyout.cs`
- Modify: `TrayFlyoutRows.cs`
- Modify: `verify-tray-behavior.ps1`
- Modify: `verify-monitor-timeout.ps1`
- Modify: `verify-product-controls.ps1`

**Interfaces:**
- Consumes: shared `MonitorCommandScheduler` and `MonitorSnapshotService` from Tasks 1-2.
- Produces: `BrightnessRow.DeviceKey`, `BrightnessRow.UpdateSnapshot(MonitorInfo monitor)`, `BrightnessRow.HasPendingWrite`, and stable row reconciliation by device key.

- [ ] **Step 1: Replace static expectations with failing behavioral assertions**

Update the tray checks to reject destructive refresh and per-row writers:

```powershell
if ($flyout -match 'BeginLoadMonitors[\s\S]*?listPanel\.Children\.Clear\(\)[\s\S]*?ClearRows\(\)') {
    $failures.Add('Tray refresh must not clear mounted monitor rows before enumeration completes.')
}
if ($rows -match 'new\s+LatestValueWriter') {
    $failures.Add('BrightnessRow must use the process-owned MonitorCommandScheduler.')
}
if ($rows -notmatch 'suppressValueChanged' -or $rows -notmatch 'UpdateSnapshot') {
    $failures.Add('BrightnessRow must update snapshots without writing values back to hardware.')
}
```

Require timer refresh to call `snapshotService.RefreshAsync()` and require a reconciliation dictionary keyed by `DeviceKey`.

- [ ] **Step 2: Run tray checks and verify they fail**

Run:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-tray-behavior.ps1
powershell -ExecutionPolicy Bypass -File .\verify-monitor-timeout.ps1
powershell -ExecutionPolicy Bypass -File .\verify-product-controls.ps1
```

Expected: FAIL on row clearing, per-row `LatestValueWriter`, and missing shared services.

- [ ] **Step 3: Move service ownership to `TrayController`**

Create the services once and pass them to both windows:

```csharp
private readonly MonitorCommandScheduler commandScheduler = new MonitorCommandScheduler();
private readonly MonitorSnapshotService snapshotService = new MonitorSnapshotService();

statusFlyout = new TrayFlyout(settings, snapshotService, commandScheduler, OpenSettings);
panel = new LumaDeckWindow(snapshotService, commandScheduler, Exit);
```

Dispose both after windows and tray surfaces are closed.

- [ ] **Step 4: Reconcile tray rows in place**

Replace pre-refresh clearing with these states:

```csharp
if (rows.Count == 0) ShowInitialLoadingState();
SetHeaderRefreshState(true);
snapshotService.RefreshAsync().ContinueWith(ApplySnapshotOnDispatcher);
```

On success, reuse rows whose `DeviceKey` remains present, create only new rows, and dispose only removed rows. On timeout/error, retain existing rows and show a compact inline status; show the full retry state only when there is no cached content.

- [ ] **Step 5: Make row updates local-first and scheduler-backed**

In `OnSliderValueChanged`, update text synchronously, mark pending, and enqueue by device key:

```csharp
pendingBrightness = ClampValue((int)Math.Round(slider.Value), minimum, maximum);
brightnessInput.Text = pendingBrightness.ToString();
SetWriteState(ControlWriteState.Pending, null);
commandScheduler.Queue(DeviceKey, MonitorControlKind.Brightness, pendingBrightness,
    value => MonitorService.SetBrightness(monitor, value), OnBrightnessWriteCompleted);
```

`UpdateSnapshot` must use `suppressValueChanged = true` and must not replace the local value while the row is interacting or has a pending brightness write. `+/-`, wheel, Enter, Escape, and slider pointer activity all participate in interaction state.

- [ ] **Step 6: Run focused tray verification**

Run:

```powershell
.\build-exe.cmd build-checks\LumaDeck.tray.exe
powershell -ExecutionPolicy Bypass -File .\verify-monitor-command-scheduler.ps1
powershell -ExecutionPolicy Bypass -File .\verify-monitor-snapshot-service.ps1
powershell -ExecutionPolicy Bypass -File .\verify-tray-behavior.ps1
powershell -ExecutionPolicy Bypass -File .\verify-monitor-timeout.ps1
powershell -ExecutionPolicy Bypass -File .\verify-gui-flyout-close.ps1
```

Expected: all focused checks print `PASS`; no tray process remains.

- [ ] **Step 7: Checkpoint**

If Git is available:

```powershell
git add TrayController.cs TrayFlyout.cs TrayFlyoutRows.cs verify-tray-behavior.ps1 verify-monitor-timeout.ps1 verify-product-controls.ps1
git commit -m "fix: keep tray brightness controls stable during refresh"
```

---

### Task 4: Asynchronous Full Panel and Monitor-List Information Architecture

**Files:**
- Modify: `LumaDeckWindow.cs`
- Modify: `Services.cs`
- Modify: `verify-product-controls.ps1`
- Modify: `verify-visual-regression.ps1`

**Interfaces:**
- Consumes: shared scheduler and snapshot service.
- Produces: vertical controllable monitor list, `Expander` for advanced controls, and collapsed unavailable inventory.

- [ ] **Step 1: Add failing full-panel checks**

Require `LoadMonitorsAsync`, `snapshotService.RefreshAsync()`, a vertical `StackPanel`, an advanced `Expander`, and an unavailable `Expander`. Reject direct `MonitorService.GetMonitors()` calls, `WrapPanel`, per-control `LatestValueWriter`, card entrance animations, and `DropShadowEffect` on monitor content.

```powershell
if ($fullPanel -match 'MonitorService\.GetMonitors\(\)') {
    $failures.Add('The full panel must not enumerate monitors on the UI thread.')
}
if ($fullPanel -match 'new\s+WrapPanel|new\s+LatestValueWriter|card\.BeginAnimation') {
    $failures.Add('The full panel must use stable vertical rows and the shared command scheduler.')
}
```

- [ ] **Step 2: Run product controls and verify failure**

Run:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-product-controls.ps1
```

Expected: FAIL on synchronous enumeration and the legacy card dashboard.

- [ ] **Step 3: Replace synchronous loading**

Rename the entry point to `LoadMonitorsAsync()`. Preserve mounted rows while refreshing, disable only the refresh command, and apply results on the Dispatcher. If the first load has no cache, render a compact skeleton row; otherwise retain current content with a small refreshing status.

- [ ] **Step 4: Build the vertical monitor hierarchy**

Use one full-width row per controllable monitor:

```text
Monitor name                         Controllable
External display · DDC/CI
[ - ] [========== brightness ==========] [ 72 ] % [ + ]
More controls ▾
```

Brightness remains visible. Contrast moves into `Expander Header="More controls"`. Current input source may appear as read-only metadata inside that disclosure until source enumeration and switching are implemented. Do not present it as an actionable field.

Place read-only displays in a collapsed `Expander` labeled with the count. Reduce the default window to approximately 720px wide and content-driven height with a 360px minimum and work-area maximum.

- [ ] **Step 5: Queue all panel writes through the shared scheduler**

Replace control-owned writers with:

```csharp
commandScheduler.Queue(MonitorService.GetDeviceKey(monitor), kind, latestValue,
    applyAction, (value, error) => Dispatcher.BeginInvoke(new Action(
        () => ApplyControlWriteResult(valueInput, value, error))));
```

Programmatic snapshot updates must set a suppression flag so they do not enqueue hardware writes.

- [ ] **Step 6: Update and inspect full-panel screenshots**

Run:

```powershell
.\build-exe.cmd
powershell -ExecutionPolicy Bypass -File .\verify-visual-regression.ps1
```

Expected: light/dark panel captures contain no equal-size read-only card, no large empty lower canvas, no clipped labels, and visible slider/input focus contrast.

- [ ] **Step 7: Checkpoint**

If Git is available:

```powershell
git add LumaDeckWindow.cs Services.cs verify-product-controls.ps1 verify-visual-regression.ps1
git commit -m "refactor: make display controls asynchronous and monitor-first"
```

---

### Task 5: Distill Settings and Native Tray Navigation

**Files:**
- Modify: `SettingsWindow.cs`
- Modify: `TrayController.cs`
- Modify: `Services.cs`
- Modify: `verify-product-controls.ps1`
- Modify: `verify-tray-behavior.ps1`
- Modify: `verify-tray-menu-rendering.ps1`

**Interfaces:**
- Produces: settings surface containing only startup flyout, refresh interval, save/reset, and secondary diagnostics access.
- Produces: one left-click behavior and a four-group native menu hierarchy.

- [ ] **Step 1: Replace legacy-profile assertions with failing absence checks**

Delete requirements for profile editor fields and add:

```powershell
foreach ($legacy in @('BuildDefaultProfileContent', 'BuildProfileContent', 'BuildMonitorOverrideContent')) {
    if ($settingsWindow -match $legacy) {
        $failures.Add("SettingsWindow must not expose legacy profile UI: $legacy")
    }
}
if ($controller -match 'MouseDoubleClick') {
    $failures.Add('The tray icon must have one unambiguous left-click behavior.')
}
```

Require a Diagnostics submenu rather than a top-level log command.

- [ ] **Step 2: Run focused checks and verify failure**

Run:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-product-controls.ps1
powershell -ExecutionPolicy Bypass -File .\verify-tray-behavior.ps1
```

Expected: FAIL on visible profile UI, double-click handling, and top-level log placement.

- [ ] **Step 3: Simplify settings without deleting compatibility data**

Render one `General` section with startup flyout and refresh interval. Keep Save, Restore defaults, and inline status. Remove profile and override controls, dictionaries, save methods, and localization strings used only by those controls. `AppSettings.Profiles` and XML parsing remain untouched so existing settings files still load.

Add a quiet Diagnostics row with an `Open log` secondary button. Do not place diagnostics above general behavior.

- [ ] **Step 4: Simplify tray behavior and menu**

Unsubscribe and remove `MouseDoubleClick`. Keep left click mapped only to the quick flyout. Build this menu:

```text
Display controls
Settings
Diagnostics  >  Open log
--------------------------
Exit
```

Do not repeat `Quick controls` in the menu because left click already owns that action.

- [ ] **Step 5: Run menu and settings verification**

Run:

```powershell
.\build-exe.cmd
powershell -ExecutionPolicy Bypass -File .\verify-product-controls.ps1
powershell -ExecutionPolicy Bypass -File .\verify-tray-behavior.ps1
powershell -ExecutionPolicy Bypass -File .\verify-tray-menu-rendering.ps1
powershell -ExecutionPolicy Bypass -File .\verify-tray-menu-invocation.ps1
powershell -ExecutionPolicy Bypass -File .\verify-visual-regression.ps1
```

Expected: all checks print `PASS`; settings screenshots show only the current settings model.

- [ ] **Step 6: Checkpoint**

If Git is available:

```powershell
git add SettingsWindow.cs TrayController.cs Services.cs verify-product-controls.ps1 verify-tray-behavior.ps1 verify-tray-menu-rendering.ps1
git commit -m "refactor: distill settings and tray navigation"
```

---

### Task 6: Apply the Confirmed Native Visual and Accessibility System

**Files:**
- Modify: `Theme.cs`
- Modify: `TrayFlyout.cs`
- Modify: `TrayFlyoutRows.cs`
- Modify: `LumaDeckWindow.cs`
- Modify: `SettingsWindow.cs`
- Modify: `verify-visual-regression.ps1`
- Modify: `verify-product-controls.ps1`

**Interfaces:**
- Produces: shared focus, container, input, icon-button, inline-state, and reduced-motion helpers.

- [ ] **Step 1: Add failing token and anti-pattern checks**

Require shared 8px container/control radius, 14px window radius, visible keyboard focus, and a reduced-animation query. Reject monitor-card shadows, 18/20px inner container radii, and staggered card entrance animations.

```powershell
if ($theme -notmatch 'SystemParameters\.ClientAreaAnimation') {
    $failures.Add('Theme motion must honor Windows reduced animation settings.')
}
if ($rows -match 'CornerRadius\s*=\s*new\s+CornerRadius\((18|20)\)') {
    $failures.Add('In-window monitor controls must use the confirmed 8px radius.')
}
```

- [ ] **Step 2: Run static and visual checks to verify failure**

Run:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-product-controls.ps1
powershell -ExecutionPolicy Bypass -File .\verify-visual-regression.ps1
```

Expected: static checks fail before token migration.

- [ ] **Step 3: Consolidate semantic theme helpers**

Add helpers whose values match `DESIGN.md`:

```csharp
internal static CornerRadius ControlRadius() { return new CornerRadius(8); }
internal static CornerRadius ContainerRadius() { return new CornerRadius(8); }
internal static CornerRadius WindowRadius() { return new CornerRadius(14); }
internal static bool AnimationsEnabled() { return SystemParameters.ClientAreaAnimation; }
```

Create one button template with default, hover, pressed, disabled, and keyboard-focus states. Create one input template with a two-pixel accent focus state and an error variant that pairs red with an inline message. Use the existing Segoe UI Variable/Microsoft YaHei fallback stack and 4/8/12/16/20/24px spacing vocabulary.

- [ ] **Step 4: Remove decorative elevation and motion**

Keep the outer tray-flyout desktop shadow. Remove row/card `DropShadowEffect`, hover shadow animation, and full-panel staggered entrance animations. If animations are enabled, permit only a 130ms flyout fade and 180ms state/disclosure transitions; otherwise apply states instantly.

- [ ] **Step 5: Verify light, dark, keyboard, and scale behavior**

Run the visual capture, then manually verify at 100%, 125%, and 150% Windows scaling:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-visual-regression.ps1
powershell -ExecutionPolicy Bypass -File .\verify-gui-window-placement.ps1
powershell -ExecutionPolicy Bypass -File .\verify-gui-flyout-close.ps1
```

Expected: no clipping or overlap; keyboard focus is visible; all six screenshots have readable action contrast; reduced-animation mode does not gate content visibility.

- [ ] **Step 6: Checkpoint**

If Git is available:

```powershell
git add Theme.cs TrayFlyout.cs TrayFlyoutRows.cs LumaDeckWindow.cs SettingsWindow.cs verify-visual-regression.ps1 verify-product-controls.ps1
git commit -m "style: apply the quiet Windows instrument system"
```

---

### Task 7: Release Verification, Documentation, and Acceptance

**Files:**
- Modify: `README.md`
- Modify: `verify-release.ps1`
- Modify: `verify-commercial-readiness.ps1` only if it still asserts removed profile UI.

**Interfaces:**
- Consumes: all previous task outputs.
- Produces: one release gate covering concurrency, snapshots, source structure, tray behavior, UI rendering, and process cleanup.

- [ ] **Step 1: Update documentation and stale assertions**

Document the single-click tray model, stable in-place refresh, process-owned per-display command scheduler, simplified settings, vertical full panel, advanced controls disclosure, and the two new behavioral probes. Remove README claims about double-click navigation, top-level logs, and retained visible profiles.

- [ ] **Step 2: Run the non-GUI release gate**

Run:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-release.ps1
```

Expected: every non-GUI step prints `PASS`, final output is `PASS release verification completed.`, and no `LumaDeck` process remains.

- [ ] **Step 3: Run the interactive GUI release gate**

Ensure any manually opened LumaDeck instance is closed, then run:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-release.ps1 -InteractiveGui
```

Expected: tray placement, flyout closing, native menu invocation, six visual captures, smoke test, and final process cleanup all pass.

- [ ] **Step 4: Perform the real-hardware acceptance sequence**

On at least one external DDC/CI monitor and, when available, one internal WMI display:

```text
1. Drag brightness continuously for five seconds: UI stays at pointer speed and final hardware value matches the displayed value.
2. Alternate +/- clicks rapidly: every visible step is exactly one point and the final hardware value matches.
3. Edit the numeric field, press Enter, then press Escape during a second edit: commit and cancel behave predictably.
4. Trigger refresh while editing: focus, text selection, and the mounted row remain stable.
5. Change brightness and contrast rapidly on one external monitor: no overlapping device command or stale completion overwrites the final value.
6. Open the full panel during a slow scan: the window remains responsive and retains the last-good monitor list.
7. Verify left click, right-click menu, settings, diagnostics submenu, and Exit have one unambiguous path each.
```

Record measured observations in `runtime/diagnostics/LumaDeck.log`; any command failure must identify the affected display and property.

- [ ] **Step 5: Final checkpoint**

If Git is available:

```powershell
git add README.md verify-release.ps1 verify-commercial-readiness.ps1
git commit -m "docs: finalize responsive display-control release"
```

The work is complete only when both release gates pass and the real-hardware acceptance sequence confirms final-value delivery.

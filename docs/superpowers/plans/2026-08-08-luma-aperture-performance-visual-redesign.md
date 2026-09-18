# Luma Aperture Performance And Visual Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the LumaDeck tray and product shell present useful brightness controls immediately, eliminate black flyout corners and layout stalls, and ship one coherent Luma Aperture visual system.

**Architecture:** Split monitor work into bounded primary lanes and a cached on-demand advanced service. Keep local brightness input synchronous and the existing scheduler as the only write queue. Add native window-region ownership and render-priority placement around the existing WPF surfaces, then recompose the current controls through shared theme and motion roles rather than introducing another UI framework.

**Tech Stack:** C# 4.0, WPF, .NET Framework 4.0, WMI, DXVA2, DWM/User32/GDI P/Invoke, PowerShell verification scripts.

## Global Constraints

- Do not add a package dependency or change the .NET Framework 4.0 target.
- Do not run `verify-release.ps1 -InteractiveGui`.
- Do not show or activate visible windows, control pointer/keyboard, capture the active desktop, or access real monitor hardware during automated verification.
- Keep `MonitorCommandScheduler` as the only external-monitor write queue.
- Preserve dirty-exit, MCCS semantic mapping, settings compatibility, theme, accessibility, and cleanup contracts.
- Geometry is exactly 12 DIP top-level window, 8 DIP repeated surface, 6 DIP control/menu/preset, and circular slider/status geometry only.
- Flyout entrance is 120ms opacity plus 4 DIP Y correction with no scale. Page transition is 140ms with at most 2 DIP correction. Hover is 80ms and press remains 60ms.
- Git metadata is unavailable. Do not initialize or replace `.git`; record checkpoints in `.superpowers/sdd/2026-08-08-luma-aperture-redesign/`.

---

### Task 1: Bounded Primary Discovery And Immediate Presentation

**Files:**
- Create: `MonitorDiscoveryCoordinator.cs`
- Modify: `MonitorServices.cs:12-205`
- Modify: `MonitorSnapshotService.cs:163-302`
- Modify: `TrayController.cs:157-405`
- Modify: `TrayFlyout.cs:18-305`, `TrayFlyout.cs:784-1019`
- Modify: `DisplaysPage.cs:58-567`
- Modify: `LumaDeck.csproj`
- Modify: `build-exe.cmd`
- Modify: `verify-monitor-snapshot-service.ps1`
- Modify: `verify-product-settings-pages.ps1`
- Modify: `verify-build-project.ps1`
- Modify: `verify-release.ps1`

**Interfaces:**
- Produces: `PrimaryDiscoveryLaneResult` containing lane name, monitors, error, and completion timestamp.
- Produces: `MonitorDiscoveryCoordinator.BeginPrimary(long generation) : PrimaryDiscoverySession`.
- Produces: `PrimaryDiscoverySession.FirstUsefulAsync(TimeSpan timeout) : Task<MonitorSnapshotResult>`.
- Produces: `MonitorSnapshotAvailableEventArgs : EventArgs` with `Generation` and immutable `Snapshot` properties.
- Produces: `MonitorSnapshotService.SnapshotImproved : EventHandler<MonitorSnapshotAvailableEventArgs>` for a late merged generation.
- Consumes: new primary-only `MonitorService.GetExternalPrimaryMonitors()` and `MonitorService.GetInternalPrimaryMonitors()`.

- [ ] **Step 1: Add failing lane and first-useful tests**

Extend `verify-monitor-snapshot-service.ps1` with injected external/internal lane delegates and assert:

```text
external = one controllable display after 20ms
internal = unsupported after 3000ms
FirstUsefulAsync = external snapshot before 250ms
late internal result = no removal or replacement of the external row
```

Also assert an external-empty result waits for a useful internal-only result rather than publishing a false empty state.

- [ ] **Step 2: Add failing WMI negative-cache tests**

Inject a `ManagementException` classified as unsupported. Call two ordinary refreshes and assert the WMI delegate count remains `1`, while external discovery runs for both requested generations.

- [ ] **Step 3: Add failing bounded-generation tests**

Start one never-completing generation, let presentation time out, then start a fast generation. Assert the fast generation mounts. Start additional never-completing generations and assert outstanding lane workers never exceed `2` per lane.

- [ ] **Step 4: Run RED**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-monitor-snapshot-service.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-settings-pages.ps1
```

Expected: failure because discovery is one sequential delegate, WMI has no negative cache, and a timed-out active task is reused.

- [ ] **Step 5: Implement the coordinator**

Create `MonitorDiscoveryCoordinator.cs` with these core contracts:

```csharp
internal sealed class PrimaryDiscoveryLaneResult
{
    internal string Lane { get; set; }
    internal IList<MonitorInfo> Monitors { get; set; }
    internal Exception Error { get; set; }
    internal DateTime CompletedAt { get; set; }
}

internal sealed class PrimaryDiscoverySession
{
    internal long Generation { get; private set; }
    internal Task<PrimaryDiscoveryLaneResult> External { get; private set; }
    internal Task<PrimaryDiscoveryLaneResult> Internal { get; private set; }
    internal IList<MonitorInterop.DisplayInventoryItem> Inventory { get; private set; }
}
```

Use one `BoundedDiscoveryLane` per source with at most two outstanding workers. A lane that has two abandoned workers returns a cached/error result instead of starting an unbounded thread.

- [ ] **Step 6: Split primary monitor reads**

In `MonitorServices.cs`, replace the first-use path with:

```csharp
internal static IList<MonitorInfo> GetExternalPrimaryMonitors();
internal static IList<MonitorInfo> GetInternalPrimaryMonitors();
internal static bool IsUnsupportedWmi(Exception error);
```

External primary discovery reads identity and brightness only. It must not call VCP `0x12`, VCP `0x60`, or capabilities APIs. Internal discovery sets a process-lifetime unsupported flag only for recognized unsupported-provider errors, not transient exceptions.

- [ ] **Step 7: Publish first useful and late merged snapshots**

Refactor `MonitorSnapshotService.RefreshAsync()` to allocate a generation, return the first non-empty successful lane or full completion, and raise `SnapshotImproved` when the same generation later becomes a fuller merged snapshot. Ignore late generations older than the latest mounted generation.

- [ ] **Step 8: Mount cached or skeleton content before discovery**

In `TrayFlyout` and `DisplaysPage`, preserve a last-good snapshot immediately. When none exists, build a geometry-stable skeleton row instead of a centered loading message. Subscribe once to `SnapshotImproved` and reconcile late data in place.

- [ ] **Step 9: Register the source and run GREEN**

Register `MonitorDiscoveryCoordinator.cs` in both build paths and strengthen `verify-build-project.ps1` so removing either registration fails. Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-monitor-snapshot-service.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-settings-pages.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-build-project.ps1
```

Expected: all PASS; injected slow WMI does not delay the external first-useful snapshot and outstanding workers remain bounded.

- [ ] **Step 10: Record checkpoint**

Write RED/GREEN timings, outstanding-worker maxima, changed files, and safety evidence to `.superpowers/sdd/2026-08-08-luma-aperture-redesign/task-1-report.md`.

---

### Task 2: Lazy Advanced Capabilities And Immediate Brightness Writes

**Files:**
- Create: `MonitorAdvancedCapabilitiesService.cs`
- Modify: `MonitorServices.cs:197-760`
- Modify: `Models.cs:177-260`
- Modify: `DisplaysPage.cs:968-2130`
- Modify: `ProductShellWindow.cs:80-180`
- Modify: `TrayController.cs:157-405`, `TrayController.cs:665-710`
- Modify: `TrayFlyoutRows.cs:18-700`
- Modify: `LumaDeck.csproj`
- Modify: `build-exe.cmd`
- Modify: `verify-product-shell-runtime.cs`
- Modify: `verify-product-controls.ps1`
- Modify: `verify-monitor-command-scheduler.ps1`
- Modify: `verify-build-project.ps1`

**Interfaces:**
- Produces: `MonitorAdvancedCapabilitiesService.LoadAsync(MonitorInfo, long) : Task<MonitorAdvancedResult>`.
- Produces: `MonitorAdvancedCapabilitiesService.Invalidate(string deviceKey)` and `InvalidateAll()`.
- Produces: `MonitorService.ReadAdvancedControls(MonitorInfo target) : MonitorAdvancedState`.
- Produces: `MonitorAdvancedState` with nullable contrast/input values, immutable `SupportedInputSources`, and support flags.
- Consumes: existing immutable MCCS values, `MonitorCommandScheduler`, and row generation guards.

- [ ] **Step 1: Add advanced-read isolation RED tests**

Inject a primary brightness reader that completes immediately and an advanced reader blocked by a gate. Assert the tray row and Displays brightness row mount before the advanced gate opens, and no advanced reader call occurs until More controls is expanded.

- [ ] **Step 2: Add cache and invalidation RED tests**

Expand the same monitor twice and assert one advanced read. Invalidate its stable device key, expand again, and assert a second read. Replace the mounted monitor identity while the first read is pending and assert its stale result is ignored.

- [ ] **Step 3: Add delayed pending-indicator RED tests**

Block a brightness writer. Assert slider, numeric value, and selected preset update synchronously; pending UI remains quiet before 250ms, appears after 250ms, and input remains enabled. Complete the writer and assert the state settles without rebuilding the row.

- [ ] **Step 4: Run RED**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-shell-runtime.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-controls.ps1
```

Expected: failure because advanced values are read during primary discovery and pending feedback appears immediately.

- [ ] **Step 5: Implement cached advanced reads**

Create a process-owned service with one in-flight task per stable device key:

```csharp
internal sealed class MonitorAdvancedResult
{
    internal string DeviceKey { get; set; }
    internal long Generation { get; set; }
    internal MonitorAdvancedState State { get; set; }
    internal Exception Error { get; set; }
}
```

Return immutable supported-input copies. Cache successful capabilities until explicit invalidation; do not cache transient failures as success.

- [ ] **Step 6: Move advanced DXVA reads out of primary discovery**

Make the primary external read call only brightness. `ReadAdvancedControls` reopens the target physical monitor, matches stable identity, reads contrast, VCP `0x60`, and capabilities while its handle owner is alive, then destroys physical handles exactly once.

- [ ] **Step 7: Wire More controls to lazy loading**

Mount the advanced area immediately with stable disclosure geometry. On first expansion, show compact inline placeholders, call `LoadAsync`, then apply only if row device key, reconciliation namespace, and advanced generation still match.

- [ ] **Step 8: Delay pending state without delaying input**

Add a per-row 250ms `DispatcherTimer` started after local state update and queue submission. Cancel it on write completion, supersession, disposal, and snapshot reconciliation. The timer only reveals status; it never starts the write.

- [ ] **Step 9: Run GREEN and regressions**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-shell-runtime.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-controls.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-monitor-command-scheduler.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-build-project.ps1
```

Expected: all PASS; primary brightness is independent from advanced reads, local controls update before blocked hardware, and MCCS labels remain correct.

- [ ] **Step 10: Record checkpoint**

Write call counts, local-feedback ordering, cache invalidation, stale-result evidence, and safety notes to `task-2-report.md`.

---

### Task 3: Physical Flyout Corners And Coalesced Placement

**Files:**
- Create: `WindowChromeService.cs`
- Modify: `TrayFlyout.cs:18-385`, `TrayFlyout.cs:769-1110`
- Modify: `BackdropService.cs`
- Modify: `Theme.cs:350-430`
- Modify: `LumaDeck.csproj`
- Modify: `build-exe.cmd`
- Modify: `verify-flyout-surface.ps1`
- Modify: `verify-product-shell-runtime.cs`
- Modify: `verify-static-ui-render.ps1`
- Modify: `verify-build-project.ps1`

**Interfaces:**
- Produces: `RoundedWindowController : IDisposable`.
- Produces: `RoundedWindowController.Apply(IntPtr hwnd, Size dipSize, Matrix toDevice, double radiusDip)`.
- Produces: `IWindowRegionAdapter` and `IDwmCornerAdapter` injectable native boundaries.
- Produces: `RenderPlacementScheduler.Request()` with one queued render-priority placement.

- [ ] **Step 1: Add native ownership RED tests**

Use fake adapters to assert DWM corner preference `2` is requested, fallback `CreateRoundRectRgn` dimensions are DPI-scaled, `SetWindowRgn` success transfers ownership, failure deletes the region, replacement deletes only the prior owned region, and disposal releases the final owned region.

- [ ] **Step 2: Add placement coalescing RED tests**

Trigger open, Loaded, three status changes, and two size changes in one dispatcher turn. Assert exactly one placement execution at render priority. Assert status-only changes with unchanged measured size do not execute another placement.

- [ ] **Step 3: Add corner-pixel and mutation RED tests**

Render light/dark flyout fixtures with backdrop and fallback paths. Assert the four outer corner samples match transparent-outside or the intended desktop fixture, never opaque black. Mutate away the region application and require the fixture to fail.

- [ ] **Step 4: Run RED**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-flyout-surface.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-shell-runtime.ps1
```

Expected: failure because only the inner WPF border is rounded and placement calls `UpdateLayout()` directly.

- [ ] **Step 5: Implement deterministic rounded HWND ownership**

In `WindowChromeService.cs`, P/Invoke DWM attribute `33`, `CreateRoundRectRgn`, `SetWindowRgn`, and `DeleteObject`. Convert the exact 12 DIP window radius through `TransformToDevice`. Keep all ownership decisions in `RoundedWindowController` and expose no raw region handle to `TrayFlyout`.

- [ ] **Step 6: Replace synchronous placement**

Remove production calls to `UpdateLayout()` from `TrayFlyout.PlaceNearWorkAreaCorner`. Queue placement once at `DispatcherPriority.Render`, compare the last arranged pixel size, and place only after the current measure/arrange pass.

- [ ] **Step 7: Reapply on native geometry changes**

Handle actual-size changes and `WM_DPICHANGED` through the same coalesced request. Apply physical corners before placement. Dispose hooks, queued operations, and native regions when the flyout closes.

- [ ] **Step 8: Run GREEN**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-flyout-surface.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-shell-runtime.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-static-ui-render.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-build-project.ps1
```

Expected: all PASS; no black corner samples, no native-object leak, one placement per render turn, and no direct flyout `UpdateLayout()` call.

- [ ] **Step 9: Record checkpoint**

Write adapter call sequences, pixel samples, placement counts, and cleanup evidence to `task-3-report.md`.

---

### Task 4: Recompose Tray And Product Shell In The Luma Aperture System

**Files:**
- Modify: `Theme.cs`
- Modify: `UiMotion.cs`
- Modify: `TrayFlyout.cs`
- Modify: `TrayFlyoutRows.cs`
- Modify: `SegmentedBrightnessRail.cs`
- Modify: `ProductShellWindow.cs`
- Modify: `DisplaysPage.cs`
- Modify: `QuickBrightnessPage.cs`
- Modify: `SettingsPage.cs`
- Modify: `AboutPage.cs`
- Modify: `Services.cs`
- Modify: `DESIGN.md`
- Modify: `verify-optical-ui-foundation.ps1`
- Modify: `verify-product-controls.ps1`
- Modify: `verify-product-shell-accessibility.ps1`
- Modify: `verify-static-ui-render.ps1`
- Modify: `verify-ui-runtime.ps1`

**Interfaces:**
- Produces: shared 12/8/6 geometry roles in `Theme`.
- Produces: `MotionPolicy.FlyoutMilliseconds == 120`, `PageMilliseconds == 140`, `HoverMilliseconds == 80`, and `PressMilliseconds == 60`.
- Preserves: existing UIA names, commands, quick-preset settings, scheduler, and page ownership.

- [ ] **Step 1: Add geometry and composition RED tests**

Assert the actual flyout window, monitor bands, navigation rows, menu, buttons, inputs, and four preset buttons consume the correct semantic radii. Reject arbitrary `0`, `4`, `10`, or pill radii on those roles. Keep circle only for thumbs/status.

- [ ] **Step 2: Add content-hierarchy RED tests**

Mount a monitor with a 120-character hardware description. Assert the friendly name is one-line ellipsized, raw `DDC/CI Display Data Channel Command Interface` is absent from primary surfaces, the value and controls keep fixed tracks, and no text overlaps at 100-200% scale.

- [ ] **Step 3: Add preset and navigation RED tests**

Assert presets are four separate equal-width buttons with individual 6 DIP corners and gaps, not one connected bordered rail. Assert product navigation has no hard black selection stripe and uses the shared selected surface plus accent icon/focus state.

- [ ] **Step 4: Add exact motion RED tests**

Assert flyout uses 120ms opacity/4 DIP/no scale, page uses 140ms/at most 2 DIP, hover is 80ms, press is 60ms, slider input is zero-duration, and reduced motion is immediate.

- [ ] **Step 5: Run RED**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-optical-ui-foundation.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-controls.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-shell-accessibility.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-static-ui-render.ps1
```

Expected: failures for old 8/6/4 geometry, connected preset rail, hard selection stripe, raw metadata, and old 167/83ms motion.

- [ ] **Step 6: Update shared roles before surfaces**

Change `Theme` to expose exact window/surface/control radii and restrained porcelain/graphite layers. Keep one calibrated system accent. Update shared button, input, menu, focus, disabled, selected, loading, and error states before editing page composition.

- [ ] **Step 7: Recompose the tray flyout**

Use a 392 DIP shell, compact header, friendly monitor name, right-aligned 18 DIP value, one stable primary control line, and four separated presets. Remove unnecessary borders and raw hardware copy. Keep every command icon on the shared glyph path with tooltip and UIA name.

- [ ] **Step 8: Recompose the product shell**

Replace the selection stripe with a tonal selected row. Keep one content plane, headings and spacing between settings groups, a vertical monitor list, and lazy More controls. Ensure long strings use ellipsis/wrapping without changing fixed control dimensions.

- [ ] **Step 9: Implement motion and skeleton states**

Update shared adapters to the exact new constants. Remove scale from the flyout entrance. Build a geometry-matched skeleton with an optional low-contrast opacity pulse; no moving gradient. Keep reduced-motion paths immediate.

- [ ] **Step 10: Run GREEN and full static matrix**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-optical-ui-foundation.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-controls.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-shell-accessibility.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-ui-runtime.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-static-ui-render.ps1
```

Expected: all PASS for light/dark, Chinese/English, 100/125/150/200%, ready/loading/timeout/error/pending, and long-name fixtures.

- [ ] **Step 11: Record checkpoint**

Write geometry-role evidence, motion timings, matrix count/bytes/hash, long-text results, and changed files to `task-4-report.md`.

---

### Task 5: Performance Budgets, Documentation, Release Gate, And Final Review

**Files:**
- Modify: `README.md`
- Modify: `PRODUCT.md`
- Modify: `DESIGN.md`
- Modify: `docs/COMPLETION_AUDIT.md`
- Modify: `docs/SELF_AUDIT_AND_PLAN.md`
- Modify: `verify-task-9-documentation.ps1`
- Modify: `verify-release.ps1`
- Create: `verify-luma-aperture-performance.ps1`

**Interfaces:**
- Consumes: completed Tasks 1-4.
- Produces: one noninteractive performance/visual contract and complete release evidence.

- [ ] **Step 1: Add a failing performance budget probe**

Create `verify-luma-aperture-performance.ps1` using only injected lanes, writers, dispatchers, and native adapters. Require:

```text
shell constructed and first frame scheduled <= 100ms
slow WMI does not block external first useful <= 250ms in fixture
advanced gate does not block primary presentation
local brightness state visible before blocked write completes
one placement per render turn
timed-out generation replacement mounts
outstanding discovery workers <= 2 per lane
```

Use condition/deadline waits, never fixed success sleeps.

- [ ] **Step 2: Strengthen documentation and mutation contracts**

Require the new coordinator, advanced service, rounded-window controller, coalesced placement, 12/8/6 geometry, 120/140/80/60 motion, separate presets, and performance probe as real production consumers. Add mutations that restore sequential WMI, call advanced reads in primary discovery, remove HWND region application, reintroduce `UpdateLayout()`, reconnect preset borders, or restore old motion constants; every mutation must fail.

- [ ] **Step 3: Run RED for stale docs**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-luma-aperture-performance.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-task-9-documentation.ps1
```

Expected: documentation gate fails until current product/design/audit text matches the delivered architecture.

- [ ] **Step 4: Update product documentation**

Document immediate cached/skeleton presentation, independent primary lanes, lazy advanced capabilities, bounded refresh generations, delayed pending state, physical HWND corners, coalesced placement, new geometry/motion, and the permission-gated manual acceptance boundary. Do not claim real hardware or visible desktop acceptance.

- [ ] **Step 5: Register all new probes in the release gate**

Add real default `Invoke-Step` calls for the performance, corner, discovery, advanced, visual, accessibility, and documentation probes. Preserve AST reachability checks, fixture cleanup, isolated settings, and zero-process enforcement.

- [ ] **Step 6: Run affected regressions**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-luma-aperture-performance.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-monitor-snapshot-service.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-shell-runtime.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-controls.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-flyout-surface.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-static-ui-render.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-shell-accessibility.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-task-9-documentation.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-script-safety.ps1
```

Expected: all PASS without visible GUI or hardware.

- [ ] **Step 7: Run the full default release gate**

Run:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-release.ps1
```

Expected final line:

```text
PASS release verification completed.
```

- [ ] **Step 8: Audit cleanup and record evidence**

Require:

```text
LumaDeck process count = 0
LumaDeck-* temporary directory count = 0
generated probe fixture count = 0
```

Write commands, outputs, performance measurements, static matrix count/bytes/hash, process/fixture counts, changed files, and residual manual acceptance to `task-5-report.md`.

- [ ] **Step 9: Request independent task and whole-plan review**

Review each task at its checkpoint, then review the complete range against `docs/superpowers/specs/2026-08-08-luma-aperture-performance-visual-redesign.md`. Resolve every Critical/Important finding and rerun the full default release gate before marking the ledger complete.

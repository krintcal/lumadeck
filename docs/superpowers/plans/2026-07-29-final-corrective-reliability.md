# Final Corrective Reliability Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the repeated external Exit, MCCS input-source safety, and incomplete hover-motion findings so the compact optical product shell can pass final review.

**Architecture:** Keep process lifecycle in `Program`/`TrayController`, monitor discovery and immutable capabilities in the monitor service/snapshot boundary, and visual roles in `Theme`/`UiMotion`. Add one dependency-free MCCS parser and extend existing models rather than creating a second monitor pipeline or a new UI framework.

**Tech Stack:** C# 4.0, WPF, .NET Framework 4.0, DXVA2 P/Invoke, PowerShell verification scripts.

## Global Constraints

- Target WPF on .NET Framework 4.0; add no package dependency.
- Keep `TrayController` as the owner of the guarded exit workflow.
- Keep `MonitorCommandScheduler` as the only external-monitor write queue.
- Keep `Theme` and `UiMotion` as the shared styling and motion boundaries.
- HDMI-1 is MCCS `0x11`; HDMI-2 is `0x12`; DisplayPort-1 is `0x0F`; DisplayPort-2 is `0x10`.
- Do not assign a universal USB-C MCCS value.
- Hover fill is exactly 83ms; press feedback remains 60ms.
- Do not run `verify-release.ps1 -InteractiveGui`.
- Do not show or activate visible windows, control pointer/keyboard, capture the active desktop, or access real monitor hardware.
- All monitor writes and capabilities in tests are injected.
- Git metadata is unavailable; do not initialize, replace, or mutate `.git`. Record checkpoints instead of commits.

---

### Task 1: Make External Exit A Process-Lifetime Guarded Signal

**Files:**
- Modify: `Program.cs:655-684`
- Modify: `verify-product-settings-pages.ps1`
- Modify: `verify-release.ps1`

**Interfaces:**
- Consumes: `TrayController.RequestExit()`, WPF `Dispatcher`, named event `LumaDeckApp.ExitSignal`.
- Produces: `ExitSignalListener : IDisposable`, created by `CreateExitSignal(Application, Action)`.

- [ ] **Step 1: Add a repeated-signal failing runtime test**

Extend the existing exit-signal fixture in
`verify-product-settings-pages.ps1` to create one production listener and one
mounted dirty shell, then execute:

```text
signal -> Cancel -> signal -> Discard
signal -> failed Save -> signal -> successful Save
```

Assert two guarded callbacks per sequence, one final shutdown continuation,
and no stacked guard when two signals arrive before the first decision.

- [ ] **Step 2: Run the focused test and verify RED**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-settings-pages.ps1
```

Expected: FAIL because the second signal leaves the callback count at `1`.

- [ ] **Step 3: Add disposal and coalescing failure cases**

In the same fixture, dispose the listener, signal its named event, pump the
dispatcher, and assert no callback. Also assert a burst of signals while
`activeGuard` is mounted does not create multiple guard elements.

- [ ] **Step 4: Implement `ExitSignalListener`**

Replace the one-shot ThreadPool waiter with an internal disposable owner:

```csharp
internal sealed class ExitSignalListener : IDisposable
{
    private readonly EventWaitHandle signal;
    private readonly EventWaitHandle stop;
    private readonly Thread worker;
    private readonly Dispatcher dispatcher;
    private readonly Action requestExit;
    private int disposed;
}
```

The worker uses `WaitHandle.WaitAny(new WaitHandle[] { signal, stop })` in a
loop. Exit dispatch uses `Dispatcher.BeginInvoke`; stop wins after disposal.
Catch `ObjectDisposedException` only at the wait boundary. Disposal sets the
stop event, waits for the worker to finish without blocking the dispatcher,
then disposes both handles exactly once.

- [ ] **Step 5: Preserve guard coalescing**

Do not create a second dirty-guard mechanism. Repeated callbacks continue
through `TrayController.RequestExit()` and the existing
`ProductShellWindow.ShowDirtyPageGuard`, which replaces the pending Exit
continuation while one guard is active.

- [ ] **Step 6: Run focused GREEN**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-settings-pages.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\smoke-test.ps1
```

Expected: both PASS; the repeated sequences invoke the guard twice, disposal
suppresses callbacks, and no `LumaDeck` process remains.

- [ ] **Step 7: Record checkpoint**

Append RED/GREEN commands, output, changed files, and lifecycle decisions to:

```text
.superpowers/sdd/2026-07-29-final-corrective-reliability/task-1-report.md
```

---

### Task 2: Parse MCCS Capabilities And Dispatch Correct Input Values

**Files:**
- Create: `MccsCapabilitiesParser.cs`
- Modify: `LumaDeck.csproj`
- Modify: `build-exe.cmd`
- Modify: `Models.cs:177-234`
- Modify: `MonitorServices.cs:344-392`
- Modify: `MonitorServices.cs:426-480`
- Modify: `MonitorSnapshotService.cs:95-116`
- Modify: `DisplaysPage.cs:1326-1581`
- Modify: `verify-product-shell-runtime.cs`
- Modify: `verify-product-controls.ps1`
- Modify: `verify-build-project.ps1`

**Interfaces:**
- Produces: `MccsCapabilitiesParser.ParseInputSourceValues(string) : IList<int>`.
- Produces: `MonitorInfo.SupportedInputSources : IList<int>`.
- Produces: `MonitorInterop.ExternalMonitor.InputSources : IList<int>`.
- Produces: `InputSourceNames.GetSelectableValues(IList<int>, int?) : IList<int>`.
- Consumes: DXVA2 `GetCapabilitiesStringLength` and `CapabilitiesRequestAndCapabilitiesReply`.

- [ ] **Step 1: Write parser RED tests**

Add a focused parser section to `verify-product-shell-runtime.cs`:

```csharp
ExpectValues("vcp(10 12 60(11 12 0F 10))", 0x11, 0x12, 0x0F, 0x10);
ExpectValues("(vcp(60(11120f10)))", 0x11, 0x12, 0x0F, 0x10);
ExpectValues("VCP(60(1b 11))", 0x1B, 0x11);
ExpectValues("vcp(10 12)", new int[0]);
ExpectMalformedDoesNotThrow("vcp(60(11 12)");
```

Also assert duplicate values are removed while first-reported order is kept.

- [ ] **Step 2: Write semantic selector RED tests**

Replace the old `9/13/15` expectations with:

```text
HDMI-1 -> 0x11
HDMI-2 -> 0x12
DisplayPort-1 -> 0x0F
DisplayPort-2 -> 0x10
```

Assert reported unknown `0x1B` appears as `Input 0x1B`, no USB-C option is
invented, fallback contains only `0x0F/0x10/0x11/0x12`, and an unreported
current raw value is retained.

- [ ] **Step 3: Run parser/selector tests and verify RED**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-shell-runtime.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-controls.ps1
```

Expected: FAIL because the parser and immutable supported-value model are
missing and the existing names map `0x09/0x0D/0x0F` incorrectly.

- [ ] **Step 4: Implement the dependency-free parser**

Create `MccsCapabilitiesParser.cs` with a character scanner, balanced
parentheses, hexadecimal token parsing, and a specific search for feature
`60(...)` inside `vcp(...)`. Whitespace-separated tokens parse as one byte
each; an even-length compact hexadecimal run is split into two-digit bytes in
source order. Return a copied `List<int>.AsReadOnly()`.
Malformed input returns an empty read-only list; it never throws into monitor
discovery.

- [ ] **Step 5: Add DXVA2 capabilities retrieval**

Add exact P/Invoke boundaries in `MonitorServices.cs`:

```csharp
[DllImport("dxva2.dll", SetLastError = true)]
private static extern bool GetCapabilitiesStringLength(
    IntPtr handle,
    out uint length);

[DllImport("dxva2.dll", CharSet = CharSet.Ansi, SetLastError = true)]
private static extern bool CapabilitiesRequestAndCapabilitiesReply(
    IntPtr handle,
    StringBuilder capabilities,
    uint length);
```

Use a bounded length, allocate `StringBuilder`, and catch native failures at
the per-monitor boundary. Parse the returned string while the physical handle
is valid. Capability failure must not fail brightness/contrast discovery.

- [ ] **Step 6: Carry immutable values through snapshots**

Add `SupportedInputSources` to `ExternalMonitor` and `MonitorInfo`. Every
inventory/snapshot copy creates a new list and exposes `AsReadOnly()`; no
mounted row receives the mutable discovery list.

- [ ] **Step 7: Correct labels and fallback**

Replace the incorrect name table with standard MCCS values:

```csharp
{ 0x01, "VGA-1" },
{ 0x02, "VGA-2" },
{ 0x03, "DVI-1" },
{ 0x04, "DVI-2" },
{ 0x0F, "DisplayPort-1" },
{ 0x10, "DisplayPort-2" },
{ 0x11, "HDMI-1" },
{ 0x12, "HDMI-2" }
```

Unknown values use an invariant hexadecimal fallback. Do not add USB-C.
`GetSelectableValues` uses monitor-reported values when present, otherwise
the conservative DP/HDMI list, and always includes the current value.

- [ ] **Step 8: Bind the selector to snapshot capabilities**

Pass `monitor.SupportedInputSources` into `InputSourceControl`. Preserve its
existing scheduler, immutable target, generation, pending/failure, stale
completion, and disposal behavior.

- [ ] **Step 9: Register the new source in both build paths**

Add `MccsCapabilitiesParser.cs` to `LumaDeck.csproj` and `build-exe.cmd`.
Strengthen `verify-build-project.ps1` so removing either registration fails.

- [ ] **Step 10: Run focused GREEN**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-shell-runtime.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-controls.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-monitor-snapshot-service.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-build-project.ps1
```

Expected: all PASS with no real DXVA2 call from tests.

- [ ] **Step 11: Record checkpoint**

Write the parser cases, semantic dispatch values, build results, and safety
evidence to:

```text
.superpowers/sdd/2026-07-29-final-corrective-reliability/task-2-report.md
```

---

### Task 3: Complete 83ms Hover Motion Across Button Roles

**Files:**
- Modify: `Theme.cs:800-888`
- Modify: `UiMotion.cs:130-236`
- Modify: `TrayFlyout.cs:487-511`
- Modify: `verify-product-shell-runtime.cs`
- Modify: `verify-product-settings-pages.ps1`
- Modify: `verify-task-9-documentation.ps1`
- Modify: `DESIGN.md`

**Interfaces:**
- Produces: `Theme.PrimaryHoverBrush() : SolidColorBrush`.
- Consumes: `WpfHoverFillAdapter.Bind(Button)`.
- Preserves: `MotionPolicy.HoverMilliseconds == 83` and `MotionPolicy.PressMilliseconds == 60`.

- [ ] **Step 1: Write role-complete hover RED tests**

Mount real secondary, primary, caption-close, tray-overflow, tray-settings,
and tray-close buttons offscreen. For each role assert:

- `MouseEnter` targets a color distinct from normal;
- animated duration is exactly 83ms;
- `MouseLeave` restores normal;
- reduced motion applies both states immediately;
- press remains 60ms and does not replace hover.

- [ ] **Step 2: Add the identical-primary mutation**

Run the same assertion with primary hover intentionally resolved to the normal
accent and require the mutation to fail with a role-specific message.

- [ ] **Step 3: Run focused tests and verify RED**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-shell-runtime.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-settings-pages.ps1
```

Expected: FAIL for identical primary normal/hover colors and unbound tray
header buttons.

- [ ] **Step 4: Add a distinct primary hover role**

In `Theme`, derive `PrimaryHoverBrush` from the current accent with a small
light/dark tonal shift. Verify its primary-text contrast stays at least 4.5:1;
if the first direction fails, shift toward the opposite black/white endpoint.
Cache it as a mutable shared theme-role brush so live theme changes update
mounted buttons.

- [ ] **Step 5: Resolve roles in the adapter**

Change `WpfHoverFillAdapter.ResolveHoverBrush` so:

```text
Primary -> Theme.PrimaryHoverBrush()
Close   -> Theme.CloseHoverBrush()
other   -> Theme.HoverBrush()
```

Keep the 83ms quintic color animation and immediate reduced-motion path.

- [ ] **Step 6: Bind all tray header buttons**

Call `WpfHoverFillAdapter.Bind(button)` in
`TrayFlyout.BuildHeaderButton` after press motion setup. The same path covers
overflow, settings, and close.

- [ ] **Step 7: Align documentation and mutation gates**

Update `DESIGN.md` to say 83ms hover fill, not release fill. Strengthen
`verify-task-9-documentation.ps1` so an identical primary target or removal of
the tray binding fails.

- [ ] **Step 8: Run focused GREEN**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-shell-runtime.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-settings-pages.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-task-9-documentation.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-optical-ui-foundation.ps1
```

Expected: all PASS for every mounted role, both palettes, and reduced motion.

- [ ] **Step 9: Record checkpoint**

Write role/color/duration RED/GREEN evidence to:

```text
.superpowers/sdd/2026-07-29-final-corrective-reliability/task-3-report.md
```

---

### Task 4: Documentation, Full Release Gate, And Final Review

**Files:**
- Modify: `README.md`
- Modify: `PRODUCT.md`
- Modify: `DESIGN.md`
- Modify: `docs/COMPLETION_AUDIT.md`
- Modify: `docs/SELF_AUDIT_AND_PLAN.md`
- Modify: `verify-release.ps1`

**Interfaces:**
- Consumes: completed Tasks 1-3 and all compact optical product-shell probes.
- Produces: one current product contract and one non-interactive release command.

- [ ] **Step 1: Add final contract checks**

Extend `verify-task-9-documentation.ps1` to require:

- repeated external Exit remains available after Cancel/save failure;
- input source is capabilities-derived with standard MCCS labels and no
  universal USB-C claim;
- every documented hover-capable role uses 83ms fill;
- real parser, listener, and mounted role consumers exist.

- [ ] **Step 2: Run the contract test and verify RED if documentation is stale**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-task-9-documentation.ps1
```

Expected: FAIL until all product documentation matches Tasks 1-3.

- [ ] **Step 3: Update product documentation**

Document the guarded repeated Exit lifecycle, capabilities-derived selector,
standard/fallback input labels, absence of a universal USB-C mapping, and
83ms hover fill. Do not claim that real hardware or visible GUI acceptance
was run.

- [ ] **Step 4: Run affected regression probes**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-settings-pages.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-shell-runtime.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-controls.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-monitor-snapshot-service.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-task-9-documentation.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-script-safety.ps1
```

Expected: all PASS.

- [ ] **Step 5: Run the full non-interactive release gate**

Run:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-release.ps1
```

Expected final line:

```text
PASS release verification completed.
```

- [ ] **Step 6: Audit cleanup**

Confirm:

```powershell
@(Get-Process LumaDeck -ErrorAction SilentlyContinue).Count
```

Expected: `0`. Also confirm no task fixture or preview-settings directory
remains.

- [ ] **Step 7: Record the release checkpoint**

Write all commands, outputs, matrix count/bytes/hash, process count, fixture
count, and residual manual acceptance to:

```text
.superpowers/sdd/2026-07-29-final-corrective-reliability/task-4-report.md
```

- [ ] **Step 8: Request independent final review**

Review the complete corrective range against:

```text
docs/superpowers/specs/2026-07-29-final-corrective-reliability-design.md
```

Resolve every Critical/Important finding, rerun the release gate, and record
the approved verdict in this plan's ledger.

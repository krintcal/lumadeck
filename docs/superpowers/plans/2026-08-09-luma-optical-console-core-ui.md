# Luma Optical Console Core UI Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver the Luma Optical Console core redesign with immediate brightness input, truthful device confirmation, unambiguous quick-value editing, task-specific page composition, coherent optical styling, and complete local interaction states.

**Architecture:** Keep the current WPF shell, monitor discovery, lazy capability service, and per-device command scheduler. Add one pure brightness state model shared by the full page and tray rows, then recompose existing controls through focused WPF components and semantic theme roles. Preserve existing settings files through explicit migration while separating motion from material effects.

**Tech Stack:** C# 4.0, WPF, .NET Framework 4.0, PowerShell verification scripts, system MSBuild, System.Drawing icon assets.

## Global Constraints

- Do not add a package dependency or change the .NET Framework 4.0 target.
- Keep `MonitorCommandScheduler` as the only external-monitor write queue.
- Local brightness UI updates occur in the same input turn and use zero-duration motion.
- Pending feedback remains hidden until a hardware write lasts 250ms.
- Failed writes restore the last confirmed value and expose Retry without a modal.
- Geometry remains 12 DIP for top-level windows, 8 DIP for repeated regions, 6 DIP for controls and menus, and 4 DIP for checkbox indicators.
- Use one calibrated Windows accent for focus, selection, active slider progress, and the primary command.
- Keep success, warning, and error colors semantically separate from the Windows accent.
- Flyout motion is 120ms with opacity and at most 4 DIP vertical correction; page motion is 120-140ms with at most 2 DIP correction; hover is 80ms; press is 60ms.
- Continuous input, high contrast, and reduced-animation paths use immediate state changes.
- Do not show or activate a visible window, control the pointer or keyboard, capture the active desktop, or access real monitor hardware during automated verification.
- Run visual verification through offscreen static render probes only.
- Git metadata is unavailable. Do not initialize or replace `.git`; record each task checkpoint under `.superpowers/sdd/2026-08-09-luma-optical-console/`.
- Product-completeness systems that require independent platform architecture, including global shortcuts, display aliases and ordering, Windows login startup, and network update delivery, receive separate follow-on plans after this core plan passes release verification.

---

### Task 1: Truthful Brightness State Model

**Files:**
- Create: `BrightnessControlState.cs`
- Create: `verify-brightness-control-state.ps1`
- Modify: `LumaDeck.csproj`
- Modify: `build-exe.cmd`
- Modify: `verify-build-project.ps1`
- Modify: `verify-release.ps1`

**Interfaces:**
- Produces: `BrightnessFeedbackState` with `Idle`, `Pending`, `Confirmed`, and `Failed`.
- Produces: `BrightnessWriteResult` describing whether a completion was accepted, the visible value, and whether Retry is available.
- Produces: `BrightnessControlState.Request(int value) : long`.
- Produces: `BrightnessControlState.MarkPending(long generation) : bool`.
- Produces: `BrightnessControlState.Complete(long generation, int value, Exception error) : BrightnessWriteResult`.
- Produces: `BrightnessControlState.AcceptSnapshot(int confirmedValue, bool isInteracting) : bool`.
- Produces: `BrightnessControlState.Retry() : BrightnessRetryRequest` and `Restore() : int`.
- Consumes: no WPF types and no monitor service. This class is deterministic and directly testable.

- [ ] **Step 1: Write the failing state-transition probe**

Create `verify-brightness-control-state.ps1` that compiles `BrightnessControlState.cs` with a small C# executable. Its central assertions must cover this sequence:

```csharp
var state = new BrightnessControlState(68, 0, 100);
var generation = state.Request(72);
Assert(state.TargetValue == 72, "target updates immediately");
Assert(state.ConfirmedValue == 68, "request is not confirmation");
Assert(state.MarkPending(generation), "current generation can become pending");

var failed = state.Complete(
    generation, 72, new InvalidOperationException("device rejected"));
Assert(failed.Accepted, "latest completion is accepted");
Assert(failed.VisibleValue == 68, "failure restores confirmed value");
Assert(failed.CanRetry, "failure exposes retry");
Assert(state.FailedValue == 72, "failed target is retained");
```

Also assert that a superseded generation cannot alter state, successful completion promotes `ConfirmedValue`, Retry creates a new generation for `FailedValue`, Restore clears failure, and snapshots are ignored during interaction or pending writes.

- [ ] **Step 2: Run RED**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-brightness-control-state.ps1
```

Expected: FAIL because `BrightnessControlState.cs` does not exist.

- [ ] **Step 3: Implement the pure state contracts**

Create these C# 4.0-compatible types:

```csharp
internal enum BrightnessFeedbackState
{
    Idle,
    Pending,
    Confirmed,
    Failed
}

internal sealed class BrightnessRetryRequest
{
    internal long Generation { get; set; }
    internal int Value { get; set; }
}

internal sealed class BrightnessWriteResult
{
    internal bool Accepted { get; set; }
    internal int VisibleValue { get; set; }
    internal BrightnessFeedbackState Feedback { get; set; }
    internal bool CanRetry { get; set; }
}

internal sealed class BrightnessControlState
{
    internal BrightnessControlState(int confirmedValue, int minimum, int maximum);
    internal int TargetValue { get; private set; }
    internal int ConfirmedValue { get; private set; }
    internal int? QueuedValue { get; private set; }
    internal int? FailedValue { get; private set; }
    internal long Generation { get; private set; }
    internal BrightnessFeedbackState Feedback { get; private set; }
    internal long Request(int value);
    internal bool MarkPending(long generation);
    internal BrightnessWriteResult Complete(long generation, int value, Exception error);
    internal bool AcceptSnapshot(int confirmedValue, bool isInteracting);
    internal BrightnessRetryRequest Retry();
    internal int Restore();
}
```

Clamp all input to the constructor range. `Complete` accepts only the latest generation. A superseded exception returns an unaccepted neutral result instead of becoming a failure.

- [ ] **Step 4: Register both build paths and the release gate**

Add `BrightnessControlState.cs` before its consumers in `LumaDeck.csproj` and `build-exe.cmd`. Add the new verifier to `verify-release.ps1` before WPF runtime probes. Strengthen `verify-build-project.ps1` so either missing compile registration fails.

- [ ] **Step 5: Run GREEN**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-brightness-control-state.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-build-project.ps1
```

Expected: both PASS.

- [ ] **Step 6: Record checkpoint**

Write state transition coverage, commands, results, and changed files to `.superpowers/sdd/2026-08-09-luma-optical-console/task-1-report.md`.

---

### Task 2: Displays Write Recovery And Retry

**Files:**
- Modify: `DisplaysPage.cs:1989-2495`
- Modify: `OpticalSignal.cs`
- Modify: `Services.cs:170-470`
- Modify: `verify-product-shell-runtime.cs`
- Modify: `verify-optical-signal.ps1`
- Modify: `verify-product-controls.ps1`

**Interfaces:**
- Consumes: `BrightnessControlState` from Task 1.
- Produces: `PanelValueControl.ApplyVisibleValue(int value)` guarded from requeueing.
- Produces: `PanelValueControl.RetryFailedWrite()` and `RestoreConfirmedValue()`.
- Preserves: `MonitorCommandScheduler.Queue(string, MonitorControlKind, int, Action<int>, Action<int, Exception>)` as the only write submission path.

- [ ] **Step 1: Add failing full-page recovery tests**

Extend the controlled writer in `verify-product-shell-runtime.cs` and assert:

```text
initial confirmed value = 68
user target = 72
visible value changes to 72 before writer completion
writer fails
visible slider and numeric field return to 68
error text includes the failed target 72
Retry is visible and keyboard focusable
Retry submits 72 once without requiring another slider movement
successful retry confirms 72 and clears the error
```

Add a rapid `70 -> 71 -> 72` case where failures from the first two generations cannot revert the latest control.

- [ ] **Step 2: Run RED**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-shell-runtime.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-optical-signal.ps1
```

Expected: FAIL because failed values remain visible and there is no retry action.

- [ ] **Step 3: Replace local write flags with the shared state model**

Inside `PanelValueControl`, initialize `BrightnessControlState` from the mounted snapshot. `OnValueChanged` must call `Request`, update local controls immediately, and queue the returned generation. The completion callback must call `Complete` before touching WPF controls.

Use one guarded setter:

```csharp
private void ApplyVisibleValue(int value)
{
    suppressValueChanged = true;
    try
    {
        slider.Value = value;
        valueInput.Text = value.ToString(CultureInfo.InvariantCulture);
        presetRail.SetSelectedValue(value);
    }
    finally
    {
        suppressValueChanged = false;
    }
}
```

- [ ] **Step 4: Build contextual failure actions**

Replace the generic error-only line with an inline status layout containing an error icon, localized message, Retry button, and Restore button. Retry uses `state.Retry()` and the same queue method. Restore calls `state.Restore()` and updates controls without writing hardware.

Add localized strings in both dictionaries:

```text
brightness_write_failed_value = Could not apply {0}%. The display remains at {1}%.
retry_failed_value = Retry {0}%
restore_confirmed_value = Restore {0}%
```

Use equivalent natural Chinese text. Keep the failure visible until retry succeeds, restore is invoked, the device disappears, or a confirmed snapshot supersedes it.

- [ ] **Step 5: Preserve the 250ms pending contract**

The pending timer calls `state.MarkPending(generation)` and reveals `OpticalSignal` only when it returns true. Completion always cancels the timer. A completion under 250ms produces no pending visual.

- [ ] **Step 6: Run GREEN and scheduler regressions**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-shell-runtime.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-optical-signal.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-monitor-command-scheduler.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-controls.ps1
```

Expected: all PASS, including immediate local input and stale-generation suppression.

- [ ] **Step 7: Record checkpoint**

Record failure restoration, retry call count, pending timing, accessibility state, and test results in `task-2-report.md`.

---

### Task 3: Tray Row Write Recovery And Stable Interaction

**Files:**
- Modify: `TrayFlyoutRows.cs:14-700`
- Modify: `TrayFlyout.cs:180-430`, `TrayFlyout.cs:770-1150`
- Modify: `TrayIconStateController.cs`
- Modify: `verify-quick-brightness-page-runtime.cs`
- Modify: `verify-product-settings-pages.ps1`
- Modify: `verify-tray-behavior.ps1`

**Interfaces:**
- Consumes: `BrightnessControlState` from Task 1.
- Produces: one row-local retry command exposed through `BrightnessRow`.
- Preserves: row identity, pointer capture, keyboard focus, and snapshot reconciliation contracts.

- [ ] **Step 1: Add failing tray recovery tests**

In `verify-quick-brightness-page-runtime.cs`, mount a row at 41, request 55, fail the controlled writer, and assert the slider and numeric field return to 41. Assert the row remains the same object, Retry is visible, focus is not moved automatically, and a successful retry promotes 55.

Add a snapshot arriving during active pointer interaction and assert it does not overwrite `TargetValue`. Add a later idle snapshot and assert it updates `ConfirmedValue`.

- [ ] **Step 2: Run RED**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-quick-brightness-page.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-settings-pages.ps1
```

Expected: FAIL on failure restoration and Retry behavior.

- [ ] **Step 3: Integrate the shared state without rebuilding rows**

Replace the tray row's independent generation and optimistic-success assumptions with `BrightnessControlState`. Keep the existing slider `IsMoveToPointEnabled = true`, direct pointer handling, wheel behavior, numeric entry, one-point step buttons, and scheduler use.

Apply state changes through a guarded `ApplyVisibleValue` method. Reconcile snapshots through `AcceptSnapshot(snapshotValue, IsInteracting)`.

- [ ] **Step 4: Add compact error recovery**

The compact tray error displays one line and a Retry icon button. Restore occurs automatically by returning the control to `ConfirmedValue`; the full Restore command remains on the Displays page. The tray icon enters unavailable state only for a durable device failure, not for a superseded write.

- [ ] **Step 5: Run GREEN and lifecycle regressions**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-quick-brightness-page.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-settings-pages.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-tray-behavior.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-tray-toggle-lifecycle.ps1
```

Expected: all PASS with no row replacement during refresh or interaction.

- [ ] **Step 6: Record checkpoint**

Record row identity, click-track, wheel, keyboard, failure, retry, and cleanup evidence in `task-3-report.md`.

---

### Task 4: Unambiguous Quick Value Editor

**Files:**
- Create: `QuickValueEditor.cs`
- Modify: `QuickBrightnessPage.cs`
- Modify: `SegmentedBrightnessRail.cs`
- Modify: `Services.cs:170-470`
- Modify: `LumaDeck.csproj`
- Modify: `build-exe.cmd`
- Modify: `verify-quick-brightness-page-runtime.cs`
- Modify: `verify-quick-brightness-page.ps1`
- Modify: `verify-product-settings-pages.ps1`

**Interfaces:**
- Produces: `QuickValueValidationResult` with normalized values and per-field errors.
- Produces: `QuickValueEditor.ValuesChanged : EventHandler`.
- Produces: `QuickValueEditor.GetValidation() : QuickValueValidationResult`.
- Produces: `QuickValueEditor.SetValues(IEnumerable<int>)`.
- Consumes: `SettingsService.NormalizeQuickBrightnessPresets` only after valid input.

- [ ] **Step 1: Add failing editor-role and validation tests**

Assert the rendered page has exactly four editable text boxes, each with a visible label and percent suffix. Assert the preview contains zero focusable buttons and zero text boxes. Assert duplicate and out-of-range values attach an error to the affected field rather than only a shared page status.

Use the following semantic expectations:

```csharp
Assert(editors.Count == 4, "four editable quick values");
Assert(previewEditors.Count == 0, "preview is not an editor");
Assert(labels.SequenceEqual(new[] {
    "Quick value 1", "Quick value 2", "Quick value 3", "Quick value 4"
}), "inputs have explicit labels");
```

- [ ] **Step 2: Run RED**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-quick-brightness-page.ps1
```

Expected: FAIL because the current input and preview rows have nearly identical visual roles.

- [ ] **Step 3: Implement `QuickValueEditor`**

Build four vertical field groups from a shared method. Each group contains a label, a numeric text box with centered value, a percent suffix inside a stable grid column, and a collapsed inline error below it. Expose automation names containing the localized label and current percent value.

Validation rules:

```csharp
internal sealed class QuickValueValidationResult
{
    internal bool IsValid { get; set; }
    internal IList<int> NormalizedValues { get; set; }
    internal IDictionary<int, string> FieldErrors { get; set; }
    internal bool OrderChanged { get; set; }
}
```

Values must be integers from 0 through 100 and unique. A valid result sorts ascending and marks `OrderChanged` when the visual order differs.

- [ ] **Step 4: Replace the duplicate preview row**

Use one noninteractive tray preview built from the same geometry tokens as `SegmentedBrightnessRail`, but render text in `Border` elements rather than `Button` controls. Label the region with `quick_brightness_preview`. Set `IsHitTestVisible = false` and `Focusable = false` on the preview root.

- [ ] **Step 5: Correct Save, Restore Defaults, and Discard behavior**

Save persists only valid normalized values. Restore Defaults changes the working editor but does not persist. Discard reloads saved values. Enable Save and Discard only while dirty. If sorting changes order, update the editor to the normalized values and show one concise inline confirmation.

- [ ] **Step 6: Add localized copy**

Add English and Chinese keys for the four labels, percent suffix accessible text, per-field range error, duplicate-field error, preview label, and sorted-on-save confirmation. Remove visible use of generic duplicated validation copy where field-local copy replaces it.

- [ ] **Step 7: Run GREEN**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-quick-brightness-page.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-settings-pages.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-shell-accessibility.ps1
```

Expected: all PASS and editor versus preview roles are mechanically distinct.

- [ ] **Step 8: Record checkpoint**

Record field validation, dirty state, preview semantics, localization, and screenshots in `task-4-report.md`.

---

### Task 5: Displays Information Hierarchy And Page Composition

**Files:**
- Modify: `DisplaysPage.cs:297-675`, `DisplaysPage.cs:849-1590`
- Modify: `ProductShellWindow.cs:454-780`
- Modify: `Services.cs:170-470`
- Modify: `verify-product-shell-runtime.cs`
- Modify: `verify-product-shell.ps1`
- Modify: `verify-static-ui-render.ps1`

**Interfaces:**
- Produces: one `DisplayCollectionSummary` text source for the header.
- Produces: one contextual page-status region used only for loading, empty, timeout, or discovery failure.
- Preserves: existing stable `MonitorControlRow` reconciliation and lazy advanced-control behavior.

- [ ] **Step 1: Add failing hierarchy tests**

Assert a ready page contains one count summary and no visible normal-status paragraph. During refresh, assert only one user-visible scanning message. Assert `Right click the tray icon to exit` and its Chinese equivalent do not appear in Displays content.

Add static bounds checks that the display controls use at least 70 percent of available content width at 820x560 and that one-display layout does not create a narrow floating card.

- [ ] **Step 2: Run RED**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-shell-runtime.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-static-ui-render.ps1
```

Expected: FAIL because header summary and status prose duplicate readiness and scanning.

- [ ] **Step 3: Collapse status ownership**

Keep `summaryText` for `N / M controllable`. Restrict `statusText` to exceptional collection states. Delete normal Ready and tray-exit prose from the page flow. Store last refresh as muted metadata associated with the collection header, not as a full sentence.

- [ ] **Step 4: Recompose display regions**

Use a full-width vertical list with restrained separators. Each region uses a two-row grid: identity and current value first, then brightness controls and quick values. Keep More Controls below the primary row with a stable disclosure target. Do not nest the region inside another visual card.

- [ ] **Step 5: Recompose loading and empty states**

Loading skeletons must match the final identity, slider, value, and quick-value geometry. Empty and unsupported states use a clear title, one diagnostic sentence, and one Refresh command. Avoid a generic spinner.

- [ ] **Step 6: Run GREEN**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-shell-runtime.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-shell.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-static-ui-render.ps1
```

Expected: all PASS across ready, loading, empty, timeout, error, compact, English, and Chinese fixtures.

- [ ] **Step 7: Record checkpoint**

Record visible string counts, control bounds, state screenshots, and regression results in `task-5-report.md`.

---

### Task 6: Optical Surface, Semantic Color, And Numeric Identity

**Files:**
- Modify: `Theme.cs`
- Modify: `DESIGN.md`
- Modify: `.impeccable/design.json`
- Modify: `UiMotion.cs`
- Modify: `verify-optical-ui-foundation.ps1`
- Modify: `verify-luma-precision.ps1`
- Modify: `verify-ui-consistency.ps1`
- Modify: `verify-static-ui-render.ps1`

**Interfaces:**
- Produces: `Theme.CanvasBrush()`, `InstrumentSurfaceBrush()`, and `ControlFaceBrush()`.
- Produces: `Theme.SuccessBrush()`, `WarningBrush()`, `ErrorBrush()`, and matching subtle background roles.
- Produces: `Theme.ApplyTabularNumerals(TextBlock)` and `ApplyTabularNumerals(TextBox)` using supported WPF typography properties.
- Preserves: `ControlRadius`, `ContainerRadius`, `WindowRadius`, high contrast, mutable theme brushes, and system accent calibration.

- [ ] **Step 1: Add failing semantic-token tests**

Extend `verify-optical-ui-foundation.ps1` to assert the three surface roles are distinct in light and dark themes, semantic success is not equal to accent, body text meets 4.5:1 contrast, active slider and focus meet 3:1 non-text contrast, and dark canvas is not pure black.

Extend runtime rendering to sample representative canvas, instrument, control, accent, success, and error pixels rather than only source constants.

- [ ] **Step 2: Run RED**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-optical-ui-foundation.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-luma-precision.ps1
```

Expected: FAIL because the current theme lacks complete semantic success and warning roles and does not expose the three-plane naming contract.

- [ ] **Step 3: Implement the three surface roles**

Map existing palette values into named mutable brush roles. Keep one cool neutral family in light mode and one charcoal family in dark mode. Replace direct page use of generic `BgBrush` and `CardBrush` only where the semantic role is clear; do not perform unrelated global renaming.

- [ ] **Step 4: Implement semantic feedback roles**

Use accent only for focus, selection, active track, and primary command. Use success for confirmed device state, warning for degraded or delayed hardware, and error for failed writes. Every colored state must include icon or text.

- [ ] **Step 5: Apply tabular brightness numerals**

Apply tabular numeral behavior to tray and full-page brightness values, numeric fields, and confirmation values. Keep page title at 22px, monitor names at 14-16px, and body or label text at 12-13px with normal letter spacing.

- [ ] **Step 6: Audit shape ownership**

Mechanically verify 12/8/6/4 usage. Remove ad hoc radii except circular slider and true status geometry. Do not convert command buttons to pills.

- [ ] **Step 7: Run GREEN and full visual matrix**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-optical-ui-foundation.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-luma-precision.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-ui-consistency.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-static-ui-render.ps1
```

Expected: all PASS with no black-corner or mixed-radius regression.

- [ ] **Step 8: Record checkpoint**

Record sampled contrast, palette roles, radius scan, render matrix hash, and changed screenshots in `task-6-report.md`.

---

### Task 7: Tray Menu, Settings, And About Completion

**Files:**
- Modify: `TrayFlyout.cs:579-749`
- Modify: `AppCommands.cs`
- Modify: `TrayController.cs`
- Modify: `Icons.cs`
- Modify: `Models.cs:40-102`
- Modify: `Services.cs:544-1115`
- Modify: `SettingsPage.cs`
- Modify: `AboutPage.cs`
- Modify: `ProductShellWindow.cs:780-870`
- Modify: `verify-app-command-registry.ps1`
- Modify: `verify-appearance-settings.ps1`
- Modify: `verify-settings-compatibility.ps1`
- Modify: `verify-product-settings-pages.ps1`
- Modify: `verify-tray-menu-rendering.ps1`
- Modify: `verify-commercial-readiness.ps1`

**Interfaces:**
- Adds: `AppCommandId.OpenAbout`.
- Adds: `AppSettings.EnableMotion` and `AppSettings.EnableTransparency`.
- Preserves: legacy `enableVisualEffects` loading as the fallback value for both new settings.
- Produces: icon-and-label menu headers built from `AppGlyphs`.
- Keeps: About commands local-only in this plan: product version, local privacy, license entry, logs, diagnostics, data location, and reset settings.

- [ ] **Step 1: Add failing menu structure tests**

Assert the root order is Display Controls, Refresh, separator, Settings, About, separator, Exit. Assert every command row contains one shared glyph element plus a label, disabled text remains readable, and Exit is separated without a red background.

- [ ] **Step 2: Add failing settings migration tests**

Add fixtures for:

```xml
<settings schemaVersion="2">
  <enableVisualEffects>false</enableVisualEffects>
</settings>
```

Assert it loads as `EnableMotion == false` and `EnableTransparency == false`. Add a new-format fixture with motion true and transparency false and assert independent round-trip persistence. Unknown future fields must remain safely ignored under existing compatibility rules.

- [ ] **Step 3: Add failing Settings and About layout tests**

Assert Motion and Window Material are separate checkboxes with distinct accessible names. Assert Save and Discard are collapsed when clean and visible when dirty. Assert About contains app identity, version, privacy, license, logs, diagnostics, data location, and reset commands without a large unexplained blank middle region.

- [ ] **Step 4: Run RED**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-tray-menu-rendering.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-settings-compatibility.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-settings-pages.ps1
```

Expected: FAIL on menu grouping, separate effects settings, and About content.

- [ ] **Step 5: Build icon-and-label menu items**

Change `BuildCommandMenuItem` to assign a stable horizontal header containing `AppGlyphs.BuildIcon(glyph, 14)` and localized text. Add glyph mapping for Display Controls, Refresh, Settings, About, and Exit. Insert real `Separator` instances and provide a themed separator style.

- [ ] **Step 6: Split effects settings with backward-compatible persistence**

Add these properties and clone or merge handling:

```csharp
public bool EnableMotion { get; set; }
public bool EnableTransparency { get; set; }
```

Write `enableMotion` and `enableTransparency`. On load, use their values when present; otherwise read legacy `enableVisualEffects` once as the fallback for both. `MotionPolicy` consumes only `EnableMotion`. `TransparencyPolicy` consumes only `EnableTransparency` plus the existing Windows system policy.

- [ ] **Step 7: Recompose Settings**

Use unframed groups for Launch, Refresh, and Appearance. Appearance contains Theme, Interface Motion, and Window Material as separate controls. Move actions into a stable footer that collapses while clean. Keep guarded navigation and save-failure recovery unchanged.

- [ ] **Step 8: Recompose About with local commercial information**

Add product identity using `AppIcons.LoadWindowIcon`, version, local-data statement, license entry, data-location command, Reset Settings command, Open Logs, and Copy Diagnostics. Reset requires the existing confirmation service and writes a valid default settings file only after confirmation.

Do not add a fake update status or nonfunctional support link. Network update delivery and external support endpoints remain in their explicit follow-on plan.

- [ ] **Step 9: Run GREEN**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-app-command-registry.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-appearance-settings.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-settings-compatibility.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-settings-pages.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-tray-menu-rendering.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-commercial-readiness.ps1
```

Expected: all PASS, including legacy settings migration.

- [ ] **Step 10: Record checkpoint**

Record menu semantics, settings round trips, clean or dirty visibility, About actions, and screenshots in `task-7-report.md`.

---

### Task 8: Motivated State Motion And Accessibility

**Files:**
- Modify: `UiMotion.cs`
- Modify: `OpticalSignal.cs`
- Modify: `Theme.cs`
- Modify: `DisplaysPage.cs`
- Modify: `TrayFlyoutRows.cs`
- Modify: `QuickBrightnessPage.cs`
- Modify: `SettingsPage.cs`
- Modify: `AboutPage.cs`
- Modify: `verify-optical-signal.ps1`
- Modify: `verify-product-shell-accessibility.ps1`
- Modify: `verify-product-shell-runtime.cs`
- Modify: `verify-ui-runtime.ps1`

**Interfaces:**
- Consumes: `BrightnessFeedbackState` from Task 1 and `AppSettings.EnableMotion` from Task 7.
- Produces: a state transition helper that maps pending, confirmed, failed, and idle to semantic visuals without delaying input.
- Preserves: `SystemParameters.ClientAreaAnimation`, high contrast, and existing flyout or page entrance adapters.

- [ ] **Step 1: Add failing timing and reduced-motion tests**

Assert continuous slider changes create no storyboard. Assert pending appears only after 250ms, success is visible for 800ms, and failure persists. Assert `EnableMotion == false`, Windows reduced animation, and high contrast produce no animated clocks while preserving all final icons and text.

- [ ] **Step 2: Add failing focus and announcement tests**

Assert Retry, Restore, Save, Discard, menu items, and icon-only commands have visible focus and localized automation names. Assert pending and success use polite live regions, failure uses assertive only once per accepted generation, and no status is communicated by color alone.

- [ ] **Step 3: Run RED**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-optical-signal.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-shell-accessibility.ps1
```

Expected: FAIL on the new 800ms confirmation contract and new recovery controls.

- [ ] **Step 4: Implement state-motivated feedback**

Map state to output:

```text
Idle      no status output
Pending   compact communication glyph plus Writing text after 250ms
Confirmed success glyph plus Confirmed text for 800ms
Failed    error glyph, confirmed-value message, Retry, and optional Restore
```

Use opacity or fill transitions only. Do not animate slider position, numeric value, layout size, or error-region height during continuous input.

- [ ] **Step 5: Separate motion from transparency policy**

Update `MotionPolicy.ApplySettings` to read `EnableMotion`. Update `TransparencyPolicy` to read `EnableTransparency`. Both continue to honor system and high-contrast restrictions. Theme changes update existing controls without rebuilding active rows.

- [ ] **Step 6: Run GREEN and runtime matrix**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-optical-signal.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-shell-accessibility.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-shell-runtime.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-ui-runtime.ps1
```

Expected: all PASS with no pointer, focus, or continuous-input regression.

- [ ] **Step 7: Record checkpoint**

Record timing measurements, reduced-motion behavior, live-region events, focus traversal, and cleanup evidence in `task-8-report.md`.

---

### Task 9: Full Static Matrix, Release Gate, And Documentation

**Files:**
- Modify: `verify-static-ui-render.ps1`
- Modify: `verify-visual-regression.ps1`
- Modify: `verify-release.ps1`
- Modify: `README.md`
- Modify: `PRODUCT.md`
- Modify: `DESIGN.md`
- Create: `.superpowers/sdd/2026-08-09-luma-optical-console/final-report.md`

**Interfaces:**
- Consumes: all completed components and settings migrations from Tasks 1-8.
- Produces: deterministic static matrices, interaction evidence, cleanup evidence, and one release artifact.

- [ ] **Step 1: Expand the static render matrix**

Render at minimum:

```text
flyout: loading, one display, two displays, pending, confirmed, failed, unavailable
Displays: loading, partial, ready, write failure, empty, timeout, advanced collapsed, advanced expanded
Quick Values: clean, dirty, invalid range, duplicate, sorted confirmation
Settings: clean, dirty, light, dark, reduced motion, high contrast
About: default, command success, command failure
menu: normal, disabled command, light, dark
locales: English and Chinese
scales: 100, 150, and 200 percent
widths: normal and compact where supported
```

Use offscreen rendering only. Keep stable fixture names and deterministic timestamps.

- [ ] **Step 2: Add mechanical visual acceptance checks**

Assert:

- no black corner pixels outside rounded top-level geometry;
- no text or control overlap;
- no clipped button labels;
- exactly four editable quick-value fields;
- preview is visually distinct from fields;
- ready Displays page has no duplicate status paragraph;
- failed writes show confirmed and failed values plus Retry;
- menu separators and icons render;
- controls remain inside their parent bounds at all scales.

- [ ] **Step 3: Run targeted verification from a clean process state**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-brightness-control-state.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-quick-brightness-page.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-settings-pages.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-shell-runtime.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-product-shell-accessibility.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-static-ui-render.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-visual-regression.ps1
```

Expected: every command reports PASS.

- [ ] **Step 4: Run the noninteractive release gate**

Run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-release.ps1
```

Expected: `PASS release verification completed.` The command must not use `-InteractiveGui`.

- [ ] **Step 5: Verify cleanup**

Assert no LumaDeck process, probe process, temporary fixture directory, generated settings override, or foreground window remains after verification. Record counts as zero.

- [ ] **Step 6: Update product documentation**

Document the truthful value model, quick-value editor, independent effect settings, menu structure, state motion, accessibility behavior, settings migration, and remaining follow-on product systems. Do not claim global shortcuts, aliases, login startup, or network updates are complete in this plan.

- [ ] **Step 7: Write the final report**

Record changed files, all command results, matrix image count and hash, release artifact path and hash, performance timings, cleanup counts, and residual hardware-only acceptance in `.superpowers/sdd/2026-08-09-luma-optical-console/final-report.md`.

---

## Follow-On Plan Boundaries

After this core plan passes, create separate design and implementation plans in this order:

1. **Windows Integration:** actual login startup, global shortcuts, conflict detection, and lifecycle recovery.
2. **Display Personalization:** aliases, ordering, hidden-device preferences, and multi-display relative group control.
3. **Commercial Delivery:** signed installer, update manifest and delivery, support endpoints, license packaging, release signing, and rollback.

These systems are intentionally isolated because they introduce Registry or Task Scheduler ownership, global input hooks, persistent device identity migration, network trust, signing, and deployment policy. None should be simulated by frontend-only controls.

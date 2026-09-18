# Quick Controls 2.0 and Basic Settings Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build Quick Controls 2.0 with built-in brightness presets, stronger flyout visual hierarchy, tray menu preset linkage, and a basic settings window that persists startup and refresh behavior.

**Architecture:** Keep the native WinForms tray menu for reliability and WPF for product surfaces. Add small model/service types for profiles and XML settings, then wire them into `TrayController`, `TrayFlyoutWindow`, and `BrightnessRow` without changing monitor service contracts.

**Tech Stack:** C# on .NET Framework/WPF, WinForms `NotifyIcon` and `ContextMenuStrip`, XML settings under `runtime/settings`, existing PowerShell verification scripts.

---

### Task 1: Product Control Verification

**Files:**
- Create: `verify-product-controls.ps1`
- Modify: `verify-release.ps1`
- Modify: `README.md`

- [ ] **Step 1: Add static verification script**

Create `verify-product-controls.ps1` that reads source files and fails unless product controls are present:

```powershell
$models = Get-Content .\Models.cs -Raw
$services = Get-Content .\Services.cs -Raw
$controller = Get-Content .\TrayController.cs -Raw
$flyout = Get-Content .\TrayFlyout.cs -Raw
$rows = Get-Content .\TrayFlyoutRows.cs -Raw
$build = Get-Content .\build-exe.cmd -Raw
```

It must check for `AppSettings`, `BrightnessProfile`, `SettingsService`, `BrightnessProfiles`, `runtime/settings`, `SettingsWindow`, `ApplyProfile`, profile keys `work`, `cinema`, `night`, `max`, and `SettingsWindow.cs` in `build-exe.cmd`.

- [ ] **Step 2: Run script before implementation**

Run: `powershell -ExecutionPolicy Bypass -File .\verify-product-controls.ps1`

Expected: FAIL because the new product controls do not exist yet.

- [ ] **Step 3: Add script to release gate**

In `verify-release.ps1`, add a `Product controls` step after `Flyout surface`.

- [ ] **Step 4: Document the script**

In `README.md`, add `verify-product-controls.ps1` to the script list and notes.

### Task 2: Models and Services

**Files:**
- Modify: `Models.cs`
- Modify: `Services.cs`

- [ ] **Step 1: Add model types**

Add `AppSettings` with `ShowStartupFlyout`, `RefreshIntervalSeconds`, and `DefaultProfileKey`.

Add `BrightnessProfile` with `Key`, `Name`, `Description`, and `TargetBrightness`.

- [ ] **Step 2: Add settings service**

Add `SettingsService.Load()` and `SettingsService.Save(AppSettings settings)` using XML under `runtime/settings/lumadeck-settings.xml`.

Defaults: startup flyout enabled, refresh interval `4`, default profile `work`.

- [ ] **Step 3: Add profile service**

Add `BrightnessProfiles.All`, `BrightnessProfiles.DefaultKey`, `BrightnessProfiles.Get(key)`, and `BrightnessProfiles.GetDefault(AppSettings settings)`.

Profiles: Work `72`, Cinema `45`, Night `25`, Max `100`.

### Task 3: Settings Window

**Files:**
- Create: `SettingsWindow.cs`
- Modify: `build-exe.cmd`
- Modify: `Services.cs`

- [ ] **Step 1: Build WPF settings window**

Create a compact WPF window with startup checkbox, refresh interval combo, default profile combo, save button, close button, and system-themed styling.

- [ ] **Step 2: Persist on save**

Save values through `SettingsService.Save`, then close the window.

- [ ] **Step 3: Add localized strings**

Add Chinese and English strings for settings title, startup flyout, refresh interval, default profile, save, and settings menu item.

- [ ] **Step 4: Compile SettingsWindow**

Add `SettingsWindow.cs` to `build-exe.cmd`.

### Task 4: Tray Menu and Startup Behavior

**Files:**
- Modify: `TrayController.cs`

- [ ] **Step 1: Load settings**

Add `AppSettings settings` to `TrayController` and load it in the constructor.

- [ ] **Step 2: Respect startup setting**

In `ShowStartupFlyout`, return early when `settings.ShowStartupFlyout` is false.

- [ ] **Step 3: Add preset menu items**

Add profile menu items between Quick Controls and Open Full Panel.

- [ ] **Step 4: Add settings menu item**

Add Settings before Open Log.

- [ ] **Step 5: Apply profile from tray menu**

Run monitor enumeration and brightness writes on a background task, logging failures per display.

### Task 5: Quick Flyout Product Surface

**Files:**
- Modify: `TrayFlyout.cs`
- Modify: `TrayFlyoutRows.cs`

- [ ] **Step 1: Pass settings and settings callback**

Update `TrayFlyoutWindow` constructor to accept settings and an open-settings action.

- [ ] **Step 2: Add header and settings button**

Render a compact header with app name/status and a settings button.

- [ ] **Step 3: Add profile strip**

Render four profile buttons with target percentages and click handlers.

- [ ] **Step 4: Apply profile to rows**

Add `BrightnessRow.ApplyBrightness(int value)` and `TrayFlyoutWindow.ApplyProfile(BrightnessProfile profile)`.

- [ ] **Step 5: Use configured refresh interval**

Set the flyout refresh timer from `settings.RefreshIntervalSeconds`.

### Task 6: Verification and Documentation

**Files:**
- Modify: `README.md`
- Modify: `docs/COMPLETION_AUDIT.md`
- Modify: `docs/SELF_AUDIT_AND_PLAN.md`

- [ ] **Step 1: Run build**

Run: `cmd /c build-exe.cmd`

Expected: exit code `0`.

- [ ] **Step 2: Run product verification**

Run: `powershell -ExecutionPolicy Bypass -File .\verify-product-controls.ps1`

Expected: PASS.

- [ ] **Step 3: Run full release verification**

Run: `powershell -ExecutionPolicy Bypass -File .\verify-release.ps1`

Expected: PASS.

- [ ] **Step 4: Run interactive release verification**

Run: `powershell -ExecutionPolicy Bypass -File .\verify-release.ps1 -InteractiveGui`

Expected: PASS and no remaining `LumaDeck` process.

## Self-Review

- The plan covers all design requirements.
- There are no placeholder task names or unbounded "do later" steps.
- The file list includes every source, script, and documentation file needed for this iteration.
- The plan preserves existing tray stability behavior and release gates.

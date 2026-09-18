# Quick Controls 2.0 and Basic Settings Design

Date: 2026-06-06

## Goal

Turn LumaDeck from a tray brightness utility into a small commercial-grade control product by shipping the A+B direction: a stronger quick-control flyout with scene presets, better visual hierarchy, right-click menu linkage, and a basic settings entry that changes real runtime behavior.

## Current Product Baseline

- `TrayController.cs` owns the Windows tray icon, native right-click menu, quick flyout launch, full panel launch, log launch, and exit.
- `TrayFlyout.cs` owns the bottom-right tool-window flyout, async monitor loading, taskbar-safe placement, Alt+Tab suppression, direct close button, Escape close, native Escape fallback, and focus-loss close.
- `TrayFlyoutRows.cs` owns per-monitor brightness rows, including slider writes, mouse-wheel changes, and failure text.
- `LumaDeckWindow.cs` is the full panel for richer monitor controls.
- Runtime logs and diagnostics already live under `runtime/`; there is no persistent user settings store yet.
- The right-click menu is a native `ContextMenuStrip`, which is correct for tray reliability and should remain.

## Product Requirements

1. Quick controls must gain scene presets that a daily user can apply without opening the full panel.
2. Scene presets must be exposed in both the flyout and the tray right-click menu.
3. Scene presets must apply to all currently controllable displays and keep the UI in sync after writes.
4. The flyout must look like a deliberate product surface, not only a list of sliders: it needs a compact header, status line, profile strip, and clear settings entry.
5. Basic settings must persist to disk and change behavior:
   - whether the startup flyout appears,
   - quick-control refresh interval,
   - default scene shown as the preferred profile.
6. Settings must be reachable from the right-click tray menu and quick-control flyout.
7. Existing stability requirements must remain true: no Alt+Tab entry, no taskbar overlap, direct close works, right-click menu remains native, release verification passes.

## Scene Presets

Ship four built-in profiles:

- Work: 72 percent. Balanced day-to-day brightness.
- Cinema: 45 percent. Lower distraction for media.
- Night: 25 percent. Reduced brightness for late use.
- Max: 100 percent. Fast recovery for bright rooms.

The profile model is intentionally simple: key, localized name, localized description, target brightness, and visual accent. Custom per-monitor profiles are out of scope for this iteration; the product needs dependable one-click actions before a full profile editor.

## Quick Flyout Design

The flyout keeps its bottom-right tool-window behavior and taskbar-safe placement. Its content becomes:

- Top command row: product name/status, close button, settings button.
- Status band: current controllable display count, active/default scene hint, last load status.
- Profile strip: four compact profile buttons with hover/pressed visual states and target percent labels.
- Monitor list: existing brightness rows, with write result feedback preserved.

Applying a profile from the flyout updates all row sliders and writes brightness through the same `MonitorService.SetBrightness` path used by manual slider changes. If a row fails, that row shows failure text and the log records the error. The flyout stays open after profile application so the user can see the result.

## Tray Menu Design

The native tray menu remains a `ContextMenuStrip`. It gains:

- Quick controls
- Presets submenu or grouped preset items: Work, Cinema, Night, Max
- Settings
- Open full panel
- Open log
- Exit

Menu rendering remains rounded and system-themed. Preset clicks run asynchronously so the menu click does not freeze the tray thread while DDC/CI calls run.

## Settings Design

Add a small WPF settings window, opened from both tray menu and flyout. It contains:

- Startup quick controls checkbox.
- Refresh interval selector: 2s, 4s, 8s, 15s.
- Default profile selector: Work, Cinema, Night, Max.
- Save and close button.

Settings persist under `runtime/settings/lumadeck-settings.xml` using XML APIs already available in the .NET Framework build. Missing or invalid settings fall back to commercial-safe defaults: startup flyout enabled, 4 second refresh, Work default profile.

## Architecture

Add focused model/service units:

- `AppSettings`: in `Models.cs`, stores settings values.
- `BrightnessProfile`: in `Models.cs`, stores built-in profile metadata.
- `SettingsService`: in `Services.cs`, loads/saves XML settings and clamps invalid values.
- `BrightnessProfiles`: in `Services.cs`, exposes built-in profiles and lookup helpers.
- `SettingsWindow.cs`: WPF settings surface.

Update existing units:

- `TrayController.cs`: loads settings, opens settings, adds preset menu items, respects startup flyout setting, applies presets from the tray menu.
- `TrayFlyout.cs`: accepts settings/open-settings action, renders header/profile strip, applies profiles to rows, uses configured refresh interval.
- `TrayFlyoutRows.cs`: exposes a method to apply brightness programmatically while preserving debounced writes and failure feedback.
- `build-exe.cmd`: includes new source file.

## Error Handling

- Invalid settings XML is logged and replaced with defaults.
- Profile application logs per-monitor failures and keeps applying to remaining controllable monitors.
- Menu profile application uses background work and does not block menu dismissal.
- Flyout profile application updates only controllable rows.

## Verification

Add `verify-product-controls.ps1` to statically verify:

- settings model/service exist,
- XML settings path lives under `runtime/settings`,
- tray menu exposes presets and settings,
- flyout exposes profile buttons and settings entry,
- row code supports programmatic profile application,
- build script includes `SettingsWindow.cs`.

Run the existing release gate after implementation:

- `build-exe.cmd`
- `verify-product-controls.ps1`
- `verify-release.ps1`
- `verify-release.ps1 -InteractiveGui`

## Scope Boundaries

This iteration does not add installer support, profile editing, custom icons for every scene, telemetry, auto-update, or per-monitor saved profiles. Those are valid future commercial features, but the current product needs a dependable A+B control surface first.

## Self-Review

- No placeholders remain.
- The requirements map to concrete files and verification commands.
- The design keeps the native tray menu for reliability and WPF for richer surfaces.
- The settings feature changes runtime behavior, so it is not a decorative settings page.
- The scope is one coherent implementation slice: quick controls plus basic settings.

## Repository Note

The workspace currently has no `.git` directory, so the Superpowers instruction to commit the design document cannot be completed in this workspace.

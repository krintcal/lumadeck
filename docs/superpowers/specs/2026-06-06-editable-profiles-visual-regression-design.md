# Editable Profiles, Per-Display Overrides, and Visual Regression Design

Date: 2026-06-06

## Goal

Upgrade Quick Controls 2.0 into a more commercial product surface by allowing users to edit built-in scene brightness, override scene brightness per display, and verify the visible UI through generated screenshot artifacts.

## Requirements

1. Work, Cinema, Night, and Max profiles remain the built-in profile set, but their target brightness values become editable through Settings.
2. Each display can override the target brightness for any profile. Blank or missing override falls back to the editable profile default.
3. Profile application from both the quick flyout and the tray menu must use the effective brightness for each display: per-display override first, profile default second.
4. Settings must persist editable profile values and per-display overrides under `runtime/settings/lumadeck-settings.xml`.
5. Settings UI must expose profile defaults and per-display overrides without requiring the full monitor panel.
6. Visual regression must create screenshot artifacts for the quick flyout and settings window and assert key UI pixels/regions are nonblank enough to catch missing surfaces.
7. Existing release gates must continue to pass.

## Product Design

Settings grows from basic startup behavior into a compact product configuration surface:

- Profile defaults section: four rows, one per built-in profile, each with an editable brightness value from 0 to 100.
- Per-display overrides section: detected controllable displays, with four optional override boxes per display. An empty override means use the profile default.
- Save persists all values after clamping to 0..100.

The quick flyout and tray menu continue showing the four profile actions. The button labels use the editable profile default, while actual application resolves each row with its display-specific override when present.

## Visual Regression Design

Add `verify-visual-regression.ps1`:

- Builds or reuses `LumaDeck.exe`.
- Starts the app and captures the visible quick flyout rectangle to `runtime/diagnostics/visual-flyout.png`.
- Starts a settings preview path and captures the settings window rectangle to `runtime/diagnostics/visual-settings.png`.
- Verifies each PNG exists, is larger than a minimum size, and contains enough non-background color variation to catch blank or missing windows.
- Cleans up all started LumaDeck processes.

The script is not a full pixel-perfect design test. It is a practical product safety net for this WPF desktop app, where transparent window screenshots can be fragile.

## Architecture

- `AppSettings` gains `ProfileSettings` entries.
- `ProfileSetting` stores `Key`, editable `TargetBrightness`, and per-display `MonitorOverrides`.
- `MonitorProfileOverride` stores `MonitorId` and nullable `TargetBrightness`.
- `SettingsService` loads/saves profile XML and resolves effective brightness.
- `BrightnessProfiles.ForSettings(settings)` returns localized profile objects using editable defaults.
- `SettingsWindow` renders profile default and per-display override editors.
- `BrightnessRow` applies profiles using `SettingsService.ResolveBrightnessForMonitor`.
- `Program.cs` adds `--preview-settings` to open Settings for visual verification and exit on request.

## Verification

Run:

- `verify-product-controls.ps1`
- `verify-visual-regression.ps1`
- `verify-release.ps1`
- `verify-release.ps1 -InteractiveGui`

## Repository Note

The workspace has no `.git` directory, so commit steps cannot run here.

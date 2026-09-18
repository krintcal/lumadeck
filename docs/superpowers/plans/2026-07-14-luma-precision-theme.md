# Luma Precision Theme Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship the Luma Precision theme, motion system, unified UI glyphs, and a crisp multi-resolution tray icon.

**Architecture:** Extend the existing `Theme` and `AppIcons` ownership boundaries rather than introducing a second styling framework. Theme supplies semantic colors and motion helpers; `AppGlyphs` supplies all UI icon content; an asset script generates deterministic icon frames and the final ICO.

**Tech Stack:** WPF, .NET Framework, System.Drawing, PowerShell verification, native Windows system theme APIs.

## Global Constraints

- Preserve immediate local brightness feedback and the process-owned command scheduler.
- Keep the 8px shared radius system and restrained product density.
- Honor high contrast and `SystemParameters.ClientAreaAnimation`.
- Do not open visible windows or control pointer/keyboard during default verification.

---

### Task 1: Theme And Motion Contract

**Files:**
- Modify: `verify-ui-consistency.ps1`
- Modify: `verify-ui-runtime.ps1`
- Modify: `Theme.cs`

**Interfaces:**
- Produces: `Theme.EnablePressMotion(Button)`, `Theme.BeginEntrance(FrameworkElement)`, and semantic tinted surface brushes.

- [ ] Write failing static/runtime assertions for tonal tokens, 150ms entrance, 90ms press response, and reduced-animation guards.
- [ ] Run the focused tests and confirm they fail because the helpers do not exist.
- [ ] Implement accent-tinted light/dark semantic colors and transform/opacity helpers.
- [ ] Run the focused tests and confirm they pass.

### Task 2: Unified Glyph System

**Files:**
- Modify: `verify-product-controls.ps1`
- Modify: `Icons.cs`
- Modify: `Theme.cs`
- Modify: `TrayFlyout.cs`
- Modify: `LumaDeckWindow.cs`

**Interfaces:**
- Produces: `AppGlyphs.FontFamily`, named glyph constants, and `AppGlyphs.BuildIcon`.

- [ ] Write failing assertions that reject hard-coded MDL2 content outside `Icons.cs`.
- [ ] Run the assertions and confirm the current scattered glyphs fail.
- [ ] Centralize glyph definitions and replace title-bar, flyout, and refresh icon construction.
- [ ] Run the assertions and compile the application.

### Task 3: Stateful Quick Controls

**Files:**
- Modify: `verify-flyout-surface.ps1`
- Modify: `TrayFlyoutRows.cs`

**Interfaces:**
- Consumes: `Theme.EnablePressMotion(Button)`.
- Produces: quick-preset buttons whose selected state tracks slider value.

- [ ] Write a failing assertion for selected preset synchronization.
- [ ] Run it and confirm failure.
- [ ] Store preset buttons and update their selected visual state from the local slider value.
- [ ] Run flyout and product-control verification.

### Task 4: Multi-Resolution Tray Icon

**Files:**
- Create: `build-icon-assets.ps1`
- Modify: `verify-commercial-readiness.ps1`
- Modify: `assets/lumen-tray.ico`
- Create: generated PNG frames under `assets/generated`.

**Interfaces:**
- Produces: a deterministic ICO containing 16, 20, 24, 32, 48, 64, 128, and 256px frames.

- [ ] Write a failing verification for required ICO dimensions and transparent corners.
- [ ] Run it and confirm the current icon lacks the required frame set.
- [ ] Implement deterministic vector-like System.Drawing rendering and ICO packing.
- [ ] Generate assets and run icon verification.

### Task 5: Visual And Release Verification

**Files:**
- Modify: `DESIGN.md`
- Modify: `README.md`
- Modify: `verify-static-ui-render.ps1` only if a render harness contract changes.

**Interfaces:**
- Consumes: the completed theme, icons, motion helpers, and icon asset.

- [ ] Update the design tokens and product behavior documentation.
- [ ] Build `LumaDeck.exe`.
- [ ] Run WPF runtime template checks and offscreen light/dark rendering.
- [ ] Inspect flyout, settings, full-panel, and tray-icon artifacts.
- [ ] Run `verify-release.ps1` and confirm no `LumaDeck` process remains.

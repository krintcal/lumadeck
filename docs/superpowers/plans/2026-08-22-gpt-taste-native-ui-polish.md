# LumaDeck Native UI Polish Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn the current LumaDeck shell into a coherent, responsive, commercial-grade native Windows brightness controller without changing its quiet optical-instrument identity.

**Architecture:** Keep the existing WPF page and service boundaries. Consolidate geometry, disclosure, destructive actions, and press feedback in `Theme`, then apply those shared primitives to the tray and product pages. Preserve the zero-delay brightness path and verify every visual state offscreen.

**Tech Stack:** C# 5, WPF, .NET Framework, PowerShell verification harnesses, offscreen RenderTargetBitmap visual matrix.

**Spec:** `docs/superpowers/specs/2026-08-09-luma-optical-console-design.md`

## Global Constraints

- Never control the user's pointer, keyboard, active window, or foreground application.
- Continuous brightness feedback remains immediate; no animation may enter the write path.
- Minus and plus change brightness by exactly one point.
- Use native WPF controls and the existing icon system; add no web runtime or GSAP dependency.
- Keep one cyan accent, neutral surfaces, 12/8/6 geometry, and 80-140 ms state transitions.
- Do not introduce nested cards, pills, gradients, glows, or noninteractive controls that look clickable.
- Keep light, dark, Chinese, English, 100%, 125%, 150%, and 200% scenarios verifiable offscreen.

---

### Task 1: Lock The Visual Direction

**Files:**
- Create: `docs/design-references/2026-08-22/tray-flyout.png`
- Create: `docs/design-references/2026-08-22/displays-page.png`
- Create: `docs/design-references/2026-08-22/quick-brightness-page.png`

- [x] Generate a standalone tray reference.
- [x] Generate a standalone Displays reference.
- [x] Generate a standalone Quick Brightness reference.
- [x] Extract implementation rules instead of copying generated-image artifacts literally.

### Task 2: Add Failing UI Contracts

**Files:**
- Modify: `verify-flyout-surface.ps1`
- Modify: `verify-quick-brightness-page.ps1`
- Modify: `verify-product-settings-pages.ps1`

- [x] Reject rounded containers that expose only one border edge.
- [x] Require the shared native disclosure style on every Expander.
- [x] Require exactly four editable quick values with no visible ordinal labels or duplicate preview.
- [x] Require a stable 560-DIP content track on Settings, Quick Brightness, and About.
- [x] Require Reset Settings to live in a separate destructive section.
- [x] Require press feedback to avoid fractional-pixel scale transforms.
- [x] Run the focused checks and confirm they fail for the current defects.

### Task 3: Build Shared Native Primitives

**Files:**
- Modify: `Theme.cs`
- Modify: `Icons.cs` only if the current glyph set lacks disclosure icons.

- [x] Add a flat Fluent-style Expander template with a chevron, hover, focus, and disabled states.
- [x] Add a restrained destructive secondary button treatment.
- [x] Replace universal scale-down press motion with opacity/fill feedback.
- [x] Keep reduced-motion and disabled-motion behavior deterministic.

### Task 4: Repair Geometry And Disclosure

**Files:**
- Modify: `TrayFlyoutRows.cs`
- Modify: `DisplaysPage.cs`

- [x] Remove partial rounded divider geometry from tray monitor rows.
- [x] Remove partial rounded divider geometry from Displays monitor rows.
- [x] Apply the shared disclosure style to unavailable displays and More Controls.
- [x] Preserve lazy advanced-monitor reads and row identity.

### Task 5: Simplify Quick Brightness

**Files:**
- Modify: `QuickValueEditor.cs`
- Modify: `QuickBrightnessPage.cs`

- [x] Remove visible “Quick value 1-4” labels while retaining accessible names.
- [x] Keep exactly four editable percentage controls.
- [x] Remove the duplicate noninteractive preset preview.
- [x] Preserve validation, restore, discard, save, keyboard order, and dirty-state behavior.

### Task 6: Stabilize Page Composition

**Files:**
- Modify: `SettingsPage.cs`
- Modify: `QuickBrightnessPage.cs`
- Modify: `AboutPage.cs`
- Modify: localization data in `Models.cs` if new reset-section copy is required.

- [x] Use a consistent responsive content track capped at 560 DIPs.
- [x] Align page headers, separators, controls, statuses, and footers to that track.
- [x] Separate diagnostics actions from Reset Settings.
- [x] Render Reset Settings with the destructive secondary treatment and retain confirmation.

### Task 7: Verify And Record

**Files:**
- Modify: `docs/SELF_AUDIT_AND_PLAN.md`

- [x] Build the root executable.
- [x] Run focused behavior, accessibility, consistency, and performance checks.
- [x] Run the complete 344-case static render matrix offscreen.
- [x] Inspect representative light/dark and 100-200% screenshots.
- [x] Record changes, evidence, remaining hardware-only risks, and the next safe continuation point.

## Completion checkpoint: 2026-08-24

The paused verification work resumed and is complete. `verify-ui-runtime.ps1` now covers null-safe command-menu traversal, current command registration, the three-argument write-state contract, localized quick-value validity, and hidden recovery-button metadata. The tray lifecycle fixture now compiles `QuickValueEditor.cs` and registers `OpenAbout`.

The final `verify-release.ps1` run exited successfully after rebuilding both release layouts and completing every default gate, including the 344-case offscreen matrix, product-shell runtime, bilingual menu rendering, tray lifecycle, settings resilience, accessibility, and non-GUI smoke tests. It did not enter the visible desktop, inject input, or read monitor hardware.

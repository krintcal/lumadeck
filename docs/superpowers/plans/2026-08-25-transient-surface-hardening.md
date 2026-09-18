# Transient Surface Hardening Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Remove white first-frame flashes and make every LumaDeck command, popup, confirmation, and settings layout behave as one coherent native Windows interface.

**Architecture:** Keep the tray workflow inside one `TrayFlyoutWindow` HWND by replacing `ContextMenu` with an inline command panel whose state is prepared before `Show()`. Add shared themed templates for unavoidable WPF popup controls, reuse the product shell overlay for product confirmations, and replace fixed page widths with bounded responsive layouts. Verification must test lifecycle structure and first-frame behavior rather than only settled offscreen content.

**Tech Stack:** C# 5, WPF, .NET Framework 4.x, PowerShell verification harnesses, Win32/DWM adapters already present in the project.

**Spec:** `PRODUCT.md`, `DESIGN.md`, and the approved 2026-08-25 full-surface audit in this task.

## Global Constraints

- Do not add third-party runtime dependencies.
- Do not open visible windows, inject pointer input, or move the user's mouse during implementation or default verification.
- Brightness input remains local-first and zero-duration.
- Keep 12/8/6 geometry: top-level windows 12px, repeated surfaces 8px, controls 6px.
- Honor high contrast and `SystemParameters.ClientAreaAnimation`.
- Preserve command routing through `AppCommandRegistry`.
- Work in the existing workspace because this directory is not a Git repository and cannot provide an isolated worktree.

---

### Task 1: Single-window tray command panel

**Files:**
- Modify: `TrayFlyout.cs`
- Modify: `TrayController.cs` only if routing semantics require it
- Modify: `verify-tray-behavior.ps1`
- Replace: `verify-tray-menu-rendering.ps1`
- Modify: `verify-product-shell-runtime.cs`

**Interfaces:**
- Consumes: `AppCommandRegistry`, `AppCommandId`, `MotionPolicy`, existing tray placement and close lifecycle.
- Produces: `SetCommandsExpanded(bool)`, `CommandsExpanded`, and an inline command panel mounted in `TrayFlyoutWindow.Content`.

- [x] Add failing source/runtime tests requiring zero `ContextMenu` instances, command-panel preparation before first `Show`, inline command order, keyboard focus, disabled-state refresh, and one-window right-click routing.
- [x] Run focused tray tests and confirm they fail against the current `ContextMenu` implementation.
- [x] Replace `ContextMenu` and `MenuItem` templates with in-window command buttons and separators.
- [x] Make right click set expanded state before the first show; make the overflow button toggle the same panel without creating a popup.
- [x] Simplify deactivation handling so command expansion no longer requires cancellation of a second HWND's focus loss.
- [x] Run focused tray, command routing, menu rendering, lifecycle, and product-shell runtime tests until green.

### Task 2: Unified dropdown and tooltip appearance

**Files:**
- Modify: `Theme.cs`
- Modify: `Program.cs` if application-level resources are required
- Modify: `verify-ui-consistency.ps1`
- Modify: `verify-ui-runtime.ps1`
- Modify: `verify-static-ui-render.ps1`

**Interfaces:**
- Consumes: semantic `Theme` resources and current light/dark/high-contrast policy.
- Produces: themed tooltip style and deterministic ComboBox popup template with disabled system popup animation and an opaque first render surface.

- [x] Add failing tests for a global themed tooltip template, explicit popup animation policy, semantic popup colors, and high-contrast behavior.
- [x] Run focused UI tests and confirm the new assertions fail.
- [x] Add the shared tooltip resources and harden the ComboBox popup root without changing selection behavior.
- [x] Run UI consistency, runtime, static render, accessibility, and optical foundation tests.

### Task 3: Product-owned confirmations and first-show policy

**Files:**
- Modify: `ProductShellWindow.cs`
- Modify: `AboutPage.cs`
- Modify: `Services.cs`
- Modify: `verify-product-shell-runtime.cs`
- Modify: `verify-tray-command-routing.ps1`

**Interfaces:**
- Consumes: existing `overlayHost`, focus controller, guard button builders, and `AppCommandRegistry`.
- Produces: an in-window confirmation request for restore-defaults; `DialogService` remains startup-failure fallback only.

- [x] Add failing tests proving restore-defaults does not call ownerless `MessageBox`, traps focus inside the shell overlay, and restores focus after cancel/confirm.
- [x] Run focused product-shell tests and confirm failure.
- [x] Route restore-default confirmation through a reusable product-shell overlay while preserving the existing command registry.
- [x] Keep startup and unhandled-failure dialogs as the only pre-shell native fallback.
- [x] Run product shell, exit lifecycle, settings, command routing, and accessibility tests.

### Task 4: Responsive page layout and first-frame regression coverage

**Files:**
- Modify: `SettingsPage.cs`
- Modify: `QuickBrightnessPage.cs`
- Modify: `AboutPage.cs`
- Modify: `verify-product-shell-runtime.cs`
- Modify: `verify-visual-regression.ps1`
- Modify: `verify-release.ps1`

**Interfaces:**
- Consumes: existing product shell responsive navigation and theme spacing.
- Produces: stretch-with-maximum-width page roots and a non-interactive early-frame probe for owned application windows.

- [x] Add failing layout tests at minimum width, default width, expanded width, and 125/150/200% scale; require bounded responsive width and no fixed `560` page roots.
- [x] Add a first-frame verification path that samples immediately after HWND visibility and rejects predominantly white/transparent frames before the 200ms deadline.
- [x] Run tests and confirm both layout and first-frame assertions fail before implementation.
- [x] Replace fixed widths with stretch plus maximum readable width and preserve footer/action alignment.
- [x] Integrate early-frame verification without pointer input or visible default release checks.
- [x] Run the scoped non-interactive suite and inspect the generated light/dark matrix artifacts. The all-in-one release wrapper remains deferred while the user's production instance is running.

### Task 5: Final audit and polish

**Files:**
- Modify only files implicated by verification or the final source audit.
- Update: `docs/COMPLETION_AUDIT.md`

**Interfaces:**
- Consumes: deliverables from Tasks 1-4.
- Produces: a release-verifiable transient-surface contract and updated audit record.

- [x] Re-scan every `Window`, `Popup`, `ContextMenu`, `ToolTip`, and `MessageBox` construction path.
- [ ] Run the full non-interactive release verification from a clean process state without launching interactive GUI checks. Deferred because the user's production instance is intentionally left running.
- [x] Confirm default verification does not inject pointer input and GUI/debug checks require explicit opt-in.
- [x] Update the completion audit with remaining risks and exact verification evidence.
- [x] Perform a final source review for focus, theme switching, high contrast, reduced motion, and cleanup/disposal.

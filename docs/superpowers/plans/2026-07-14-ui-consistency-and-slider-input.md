# UI Consistency and Slider Input Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make both brightness sliders clickable and replace the mixed UI geometry with one compact Fluent component system.

**Architecture:** Preserve the existing WPF code-built surfaces and scheduler. Put geometry and reusable settings-control templates in `Theme.cs`, then make the flyout, panel, and settings consume those shared behaviors. Extend the existing PowerShell release gates before production edits.

**Tech Stack:** C#, WPF, .NET Framework compiler, PowerShell verification scripts.

## Global Constraints

- No automated mouse, keyboard, or foreground-window control.
- Track click, drag, wheel, step buttons, and numeric input must converge on one-percent values.
- Hardware writes remain asynchronous and coalesced.
- Controls, containers, windows, and menus use an `8px` soft radius; compact indicators use `4px`; circles and pills remain semantic exceptions only.

---

### Task 1: Failing Interaction and Consistency Gates

**Files:**
- Modify: `verify-product-controls.ps1`
- Modify: `verify-flyout-surface.ps1`
- Create: `verify-ui-consistency.ps1`
- Modify: `verify-release.ps1`

**Interfaces:**
- Consumes: C# source text and the existing `Assert-Contains` verification pattern.
- Produces: release failures until both sliders and shared visual styles satisfy the specification.

- [ ] Add assertions that both slider initializers contain `IsMoveToPointEnabled = true`, `LargeChange = 1`, and existing one-point tick settings.
- [ ] Add assertions for `ControlRadius = 4`, `ContainerRadius = 8`, `WindowRadius = 8`, `BuildCheckBoxStyle`, `BuildComboBoxStyle`, and their use in `SettingsWindow`.
- [ ] Register `verify-ui-consistency.ps1` in `verify-release.ps1`.
- [ ] Run the focused scripts and confirm they fail because the new behavior and styles are absent.

### Task 2: Clickable One-Point Sliders

**Files:**
- Modify: `TrayFlyoutRows.cs`
- Modify: `LumaDeckWindow.cs`

**Interfaces:**
- Consumes: WPF `Slider.IsMoveToPointEnabled`, `TickFrequency`, `SmallChange`, `LargeChange`, and the existing `ValueChanged` scheduler path.
- Produces: identical click, drag, wheel, button, keyboard, and numeric-value semantics in quick and full controls.

- [ ] Set `IsMoveToPointEnabled = true` and `LargeChange = 1` in the quick flyout slider.
- [ ] Set the same properties in `PanelValueControl`.
- [ ] Run focused interaction gates and confirm they pass.

### Task 3: Shared Fluent Geometry and Settings Controls

**Files:**
- Modify: `Theme.cs`
- Modify: `SettingsWindow.cs`
- Modify: `DESIGN.md`

**Interfaces:**
- Produces: `Theme.BuildCheckBoxStyle()` and `Theme.BuildComboBoxStyle()` returning reusable WPF styles with shared color, radius, hover, focus, pressed, disabled, and high-contrast behavior.

- [ ] Change the shared radius tokens to the `8px` soft-control system and reserve `4px` for compact indicators.
- [ ] Implement a compact checkbox template with a `4px` indicator, check glyph, accent checked state, hover, keyboard focus, and disabled state.
- [ ] Implement a soft combo-box template with an `8px` border, standard down-chevron, popup list, hover, focus, and disabled state.
- [ ] Apply the shared styles in settings and update `DESIGN.md` so documentation matches production.
- [ ] Run the UI consistency gate and build.

### Task 4: Non-Intrusive Visual and Release Verification

**Files:**
- Modify only if a verified defect remains.

**Interfaces:**
- Consumes: existing static preview and release scripts that do not control the pointer or keyboard.
- Produces: production executable, light/dark screenshots, and a clean release result.

- [ ] Run focused tests, then `verify-release.ps1`.
- [ ] Generate light and dark screenshots through the existing static preview path only.
- [ ] Inspect flyout, panel, and settings screenshots for radius consistency, track hit-area visibility, alignment, clipping, and contrast.
- [ ] Re-run release verification after any visual correction.

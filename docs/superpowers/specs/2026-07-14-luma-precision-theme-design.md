# Luma Precision Theme Design

## Goal

Give LumaDeck a distinctive, premium Windows-native visual identity without reducing brightness-control speed, clarity, accessibility, or hardware reliability.

## TasteSkill Direction

- Design system: native WPF with Fluent interaction conventions.
- Creative north star: a precise optical instrument, quiet at rest and luminous only when active.
- `DESIGN_VARIANCE`: 5. Distinctive icon and tonal identity while preserving familiar Windows controls.
- `MOTION_INTENSITY`: 4. Short state-driven transitions only.
- `VISUAL_DENSITY`: 7. Compact tray utility density with clear rhythm.
- Color strategy: restrained. Tinted neutral surfaces plus the calibrated Windows accent.

## Theme

The light theme uses cool porcelain surfaces subtly tinted toward the active Windows accent. The dark theme uses graphite layers with increasing lightness for elevation. Accent color remains functional: current brightness, focus, selected presets, primary actions, and progress. Internal rows stay flat; only the desktop flyout receives a shadow.

All controls, containers, windows, and menu surfaces use the existing 8px radius system. Checkbox indicators retain the semantic 4px exception. Typography remains Segoe UI Variable with Chinese system fallbacks and normal letter spacing.

## Icon System

Create one `AppGlyphs` API in `Icons.cs` that owns glyph names, font family, sizing, and accessible icon construction. Replace hard-coded Segoe MDL2 strings in title bars, flyout commands, and refresh controls. Prefer Segoe Fluent Icons with Segoe MDL2 fallback so the UI remains dependency-free.

The tray and executable icon become a crisp monitor silhouette with a central light arc. The icon uses transparent corners, one dark outer form, one bright face, and a calibrated cyan-blue light signal. Generate explicit 16, 20, 24, 32, 48, 64, 128, and 256px frames so the tray size does not inherit downscaled detail.

## Motion

- Flyout entrance: 150ms opacity, 6px vertical translation, and 0.985 to 1 scale using ease-out quint.
- Button press: 90ms scale to 0.97 and 110ms return, never delaying click handling.
- Current quick preset: selected fill follows the local slider value immediately.
- Status changes: 120ms opacity transition.
- Continuous slider dragging: no added animation.

All motion is guarded by `SystemParameters.ClientAreaAnimation`. Reduced-animation and high-contrast modes use instant state changes.

## Verification

Tests must cover semantic theme tokens, icon centralization, motion timing and reduced-motion guards, selected quick presets, multi-resolution ICO frames, WPF template loading, and light/dark offscreen rendering. No visible GUI, pointer automation, or real monitor writes are part of the default verification path.

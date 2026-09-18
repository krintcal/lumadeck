# Product

## Register

product

## Platform

windows

LumaDeck is a native Windows desktop utility built with WPF and .NET Framework. The `windows` value intentionally extends Impeccable's current platform vocabulary so the project is not misclassified as web, iOS, or Android.

## Users

LumaDeck is for Windows users who regularly work with a laptop display, one or more external monitors, or both. They want to adjust display brightness quickly from the system tray without understanding DDC/CI, WMI, or monitor-specific hardware behavior.

## Product Purpose

LumaDeck provides one dependable place to control the brightness of internal and external displays. Success means a user can open the tray surface, identify the target display within one second, and adjust it through dragging, the mouse wheel, direct numeric input, or one-point step controls without freezes, jumps, interrupted input, or uncertainty about whether the value reached the device.

## Positioning

Faster than opening Windows Settings or using physical monitor controls, LumaDeck unifies internal and external display brightness in one tray-first surface.

## Brand Personality

Quiet, precise, and reliable. LumaDeck should stay out of the user's way, avoid decorative noise, and make every interaction feel immediate, clear, and predictable.

## Anti-references

LumaDeck must not resemble a feature-stuffed monitor manager, a card-heavy SaaS dashboard, or an RGB gaming control center. Avoid mixed configuration concepts, duplicate entry points, excessive rounding, decorative glow, gratuitous animation, and controls whose purpose is unclear.

The positive interaction references are Windows 11 Quick Settings for native restraint and compact hierarchy, and Twinkle Tray for the efficiency of one direct brightness control per display. These are behavioral references, not templates to copy.

## Design Principles

1. Put brightness adjustment first and make secondary capabilities progressively available.
2. Keep the tray workflow immediate: preserve user interaction state and never rebuild the surface during active adjustment.
3. Make hardware uncertainty visible through calm pending, success, unavailable, and error states.
4. Prefer familiar Windows controls and interaction conventions over custom novelty.
5. Remove concepts, labels, and entry points that do not help the current task.

## Product Shell

- Left click opens quick brightness.
- Right click opens the same flyout with two compact command rows above the bottom-anchored brightness controls.
- `ProductShellWindow` owns Displays, brightness presets, Settings, and About. It is the only full product window.
- The primary rail exposes Displays, Settings, and About. Brightness preset editing is a secondary destination within Settings.
- Settings no longer open a separate window; commands navigate to the Settings page in the product shell.
- Appearance preferences are System, Light, and Dark.
- Diagnostics are local-only. No pointer-control default is permitted in normal use or non-interactive verification.

## Reliability Contracts

- A guarded exit request remains available after Cancel or save failure. External `--exit` signals use the same process-lifetime listener and the same dirty-page guard as visible exit commands.
- External source choices come from MCCS capabilities rather than a universal list. DisplayPort-1 and DisplayPort-2, plus HDMI-1 and HDMI-2, use the standard values; an unrecognized reported source remains visible as `Input 0xNN`, and USB-C is never assumed to have a universal MCCS value.

## Performance Contracts

- Application startup performs one idempotent WPF text-layout warmup before the tray controller is constructed. After that production lifecycle step, the product shell completes construction, initial Displays layout, a render-priority checkpoint, and an offscreen frame within 100ms in the injected release probe; inactive pages are created on first navigation and then cached.
- Display discovery publishes the first useful local or external result within 250ms under a deliberately slow peer lane. Internal and external discovery run independently, late results merge monotonically, and replacement generations never exceed two external workers.
- Brightness changes update local UI immediately. Hardware writes are serialized per physical display, and pending feedback remains hidden until a write has lasted 250ms.
- Contrast, input-source, and MCCS capability reads begin only after the user opens advanced controls; results are cached until explicit refresh invalidates their generation.
- Tray placement is coalesced at render priority, uses the live composition transform, and avoids duplicate native placement for pixel-equivalent inputs.

## Optical Geometry And Motion

The compact geometry rule is 12/8/6 with semantic exceptions: 12px top-level windows, 8px repeated surfaces, 6px controls and menus, 4px checkbox indicators, and circular slider thumbs or true status indicators only. Motion uses a 120ms flyout opacity/4px vertical entrance without scale, a 140ms page opacity/2px vertical transition, a 60ms press, an 80ms hover fill, and 120ms status feedback; continuous brightness input remains immediate.

## Accessibility & Inclusion

Support Windows display scaling, complete keyboard operation, visible focus, and high-contrast themes. Never communicate status through color alone. Keep motion minimal and honor the Windows reduced-animation preference. Text, controls, and status feedback must remain readable in both light and dark system themes.

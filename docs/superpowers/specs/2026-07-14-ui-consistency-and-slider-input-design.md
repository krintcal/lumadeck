# LumaDeck UI Consistency and Slider Input Design

## Goal

Repair the two release-blocking experience defects in the current native Windows UI: brightness tracks must respond to a direct click, and every surface must use one deliberate Fluent geometry system instead of mixing unrelated square and rounded controls.

## Requirements Carried Forward

- Brightness changes render locally without waiting for hardware I/O.
- A track click jumps to the nearest one-percent value immediately.
- Dragging remains continuous; the mouse wheel and `+` / `-` controls change exactly one percent.
- The numeric field accepts a custom brightness value and stays synchronized with the slider.
- Quick controls, the full display panel, and settings use the same component vocabulary in light, dark, high-contrast, keyboard, hover, pressed, and disabled states.
- No automated mouse, keyboard, or foreground-window control is permitted during implementation or verification.

## Chosen Direction

Use a compact Windows 11 Fluent hierarchy rather than making every object equally round:

- `8px` for buttons, text fields, combo boxes, monitor groups, flyouts, menus, and application windows.
- `4px` only for compact checkbox indicators and scrollbar thumbs where the smaller geometry preserves recognizability.
- Full circles only for the slider thumb and compact status dots; pills only for short read-only status labels.
- One-pixel tonal boundaries and no in-window decorative shadows.

This is intentional soft geometry. It removes the previous `4/8/8px` drift, nested monitor cards, and unstyled square system controls without turning the interface into a field of pills.

## Interaction Design

Both quick-control and full-panel sliders set `IsMoveToPointEnabled = true`. The existing custom WPF `Track` remains the hit target, so clicking any point on the track moves the thumb to that value. `IsSnapToTickEnabled`, `TickFrequency`, and `SmallChange` remain `1`; `LargeChange` becomes `1` so keyboard page movement and any track fallback cannot produce a ten-percent surprise.

The local `ValueChanged` path continues updating the numeric field before queuing the coalesced hardware write. No new synchronous hardware call is introduced.

## Component Corrections

- Centralize geometry in `Theme`: control/container/window/menu radius `8`, compact indicator radius `4`.
- Replace legacy WPF scrollbars with a thin rounded thumb and invisible page regions, with no arrow-button blocks.
- Render quick-control monitor entries as unframed list sections instead of cards nested inside the flyout.
- Make all shared buttons and numeric inputs consume the control-radius token.
- Add themed checkbox and combo-box styles instead of leaving settings on legacy WPF defaults.
- Keep caption buttons rectangular inside the title bar, matching Windows caption-button conventions; this is an intentional platform exception, not a competing card shape.
- Keep slider track ends and thumb circular because their geometry communicates range and drag affordance.

## Acceptance

1. Static behavior tests fail before implementation and pass afterward for both slider instances.
2. A source-level consistency test proves the radius tokens and settings styles are applied from shared `Theme` helpers.
3. Release verification builds the production executable and passes all non-interactive checks.
4. New light/dark screenshots are generated without pointer or keyboard automation and inspected for consistent geometry, alignment, clipping, and state contrast.

## Alternatives Rejected

- **Make everything square:** coherent but visually harsh and inconsistent with Windows 11.
- **Make everything 8-14px rounded:** coherent in code but visually swollen at 26-34px control sizes.
- **Patch only the slider:** leaves the user-visible design failure untouched and repeats the previous narrow acceptance mistake.

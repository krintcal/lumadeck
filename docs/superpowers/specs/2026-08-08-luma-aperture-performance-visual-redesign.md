# Luma Aperture Performance And Visual Redesign

Date: 2026-08-08

## Purpose

Rebuild the tray flyout and product shell so LumaDeck feels immediate, visually
coherent, and commercially credible. The redesign must remove long blank
loading, input-adjacent layout stalls, square/rounded shape conflicts, and
black window corners without weakening monitor-write safety.

## Evidence And Root Causes

- The 2026-08-08 production log records startup at `20:35:04` and an
  unsupported internal WMI enumeration failure at `20:35:07`. The current
  sequential discovery path can therefore spend about three seconds on an
  unavailable internal-monitor provider before presenting useful data.
- External discovery synchronously reads brightness, contrast, input source,
  and the full MCCS capabilities string for every physical monitor. Advanced
  data delays the primary brightness task.
- `MonitorSnapshotService` has a four-second presentation timeout, but the
  uncancellable native enumeration remains the shared active task. A hung
  operation can make later refreshes reuse the same unfinished work.
- `TrayFlyoutWindow` calls `UpdateLayout()` through placement during open,
  load, loading-state changes, refresh completion, and failure handling while
  using `SizeToContent`. This creates avoidable layout and placement churn.
- The flyout is a rectangular borderless HWND. Only its inner WPF `Border` has
  `CornerRadius`; when the DWM backdrop makes the outer surface transparent,
  the HWND corners are not physically clipped and can reveal black pixels.
- Current screenshots show raw hardware descriptions dominating the monitor
  name, dense hairlines, a table-like preset rail, and a hard navigation
  selection stripe. These details conflict with the intended quiet optical
  instrument hierarchy.

## Product Direction

Creative north star: **Luma Aperture, a native optical instrument**.

The interface uses familiar Windows interaction patterns and a restrained
porcelain/graphite palette. Its visual identity comes from proportion, precise
optical-value presentation, tactile control states, and one calibrated system
accent. It does not use decorative glass cards, gradients, glow, oversized
rounding, or theatrical motion.

The tray flyout and product shell are one design system, not separate themes.

## Performance Architecture

### Immediate Presentation

- Show the flyout shell within 100ms of the tray command under injected test
  conditions.
- Render a last-good snapshot immediately when one exists.
- Otherwise render a stable skeleton row that uses the final row geometry.
  Loading must not resize the header or move the brightness controls.
- Do not wait for WMI, DXVA2, MCCS capabilities, or a full monitor snapshot
  before showing the window.

### Tiered Discovery

Split discovery into two tiers:

1. **Primary tier:** display inventory, identity, controllability, and current
   brightness. This is the only tier required for the first useful flyout.
2. **Advanced tier:** contrast, input source, and MCCS capabilities. Load this
   when the full Displays page is visible or when the user expands More
   controls. Cache capabilities by stable monitor identity until reconnect or
   an explicit refresh invalidates them.

Internal WMI and external DDC/CI discovery run as independent lanes. An
unsupported WMI provider is negatively cached for the process lifetime after
the first recognized unsupported result. The external lane must still deliver
its snapshot when the internal lane is unavailable.

### Bounded Refresh Generations

- Every refresh receives a generation identity.
- A presentation timeout may settle the UI with cached or partial data without
  treating the old native operation as the current refresh forever.
- A later user refresh can start a new bounded generation when the previous
  generation has already timed out.
- Late results may update caches only when their device identity remains
  current; they must not overwrite a newer mounted generation.
- Bound abandoned native workers so repeated timeouts cannot create unbounded
  threads.

### Brightness Interaction

- Slider, wheel, numeric, step, and preset input update local value, text, and
  selected state synchronously on the UI thread.
- Continuous slider movement remains unanimated.
- `MonitorCommandScheduler` remains the only hardware-write queue and keeps one
  in-flight write per display with latest-value coalescing.
- Delay the visible pending indicator for 250ms. Fast writes should not flash a
  loading state; slow writes show a calm inline state without disabling input.
- Refresh reconciliation preserves the mounted row, pointer capture, focused
  editor, local requested value, and queued latest command.

### Layout And Placement

- Remove direct `UpdateLayout()` calls from ordinary open/load/refresh paths.
- Coalesce window placement to one render-priority request after a meaningful
  size change.
- Do not reposition for status-text-only changes when the measured window size
  is unchanged.
- Reconcile row content in place; never clear and rebuild mounted controls
  during active interaction.

## Window Composition And Corners

The outer HWND and inner WPF surface must share one corner geometry.

- Use `DWMWA_WINDOW_CORNER_PREFERENCE` with a round preference on supported
  Windows 11 builds.
- Apply a DPI-scaled `SetWindowRgn` rounded region as the deterministic fallback
  for borderless flyouts when DWM rounding is unavailable or unreliable.
- Reapply the region after DPI or actual-size changes and release native GDI
  objects correctly.
- Keep the outer window background opaque and matched to the shell surface when
  no system backdrop is active.
- When a system backdrop is active, clip the physical HWND rather than relying
  on a transparent WPF margin.
- Offscreen corner tests must find no black or mismatched corner pixels in
  light, dark, backdrop-disabled, and fallback-region fixtures.

## Visual System

### Geometry

- Flyout and top-level shell corners: 12 DIP.
- Repeated monitor/group surfaces: 8 DIP.
- Buttons, inputs, menus, preset controls: 6 DIP.
- Circular geometry is reserved for slider thumbs and semantic status dots.
- Icon buttons are square in footprint but use the same 6 DIP corner radius as
  other controls.

### Color

- Light: neutral porcelain canvas, clean white control surfaces, graphite ink.
- Dark: neutral graphite canvas, slightly lifted control surfaces, near-white
  ink.
- System accent is used only for the active value, focus, current selection,
  and the primary action.
- Error, warning, and success colors are semantic and always paired with text
  or an icon.
- Borders are used only where adjacent tonal layers do not separate naturally.

### Typography And Content

- Use the existing Segoe UI Variable Text and Chinese system fallbacks.
- Flyout product label: 13 DIP semibold.
- Monitor name: 14 DIP semibold, one line with ellipsis.
- Brightness value: 18 DIP semibold, tabular-feeling alignment without a
  display-font treatment.
- Supporting metadata: 11-12 DIP and never a raw capability sentence.
- Replace raw DDC/CI implementation text with a short localized source label.
  Full hardware detail remains available only in diagnostics or advanced help.

## Tray Flyout Composition

- Width target: 392 DIP; height remains content-bounded.
- Header contains LumaDeck, a compact controllable-monitor status, overflow,
  settings, and close commands with one icon vocabulary.
- Each monitor is one unframed control band separated by spacing or one subtle
  divider. Do not nest a card inside the flyout shell.
- Monitor header contains friendly name and the current percentage.
- The primary control line contains decrement, full-width slider, increment,
  and compact numeric edit with stable dimensions.
- Four user-defined presets are individual equal-width buttons, not a table or
  connected spreadsheet rail. The selected exact value receives the system
  accent state.
- Loading uses a geometry-matched skeleton. Timeout retains cached controls and
  moves retry/status information into the header instead of replacing the
  whole surface.

## Product Shell Composition

- Keep the existing four destinations: Displays, Quick brightness, Settings,
  and About.
- Replace the hard black navigation stripe with a tonal selected row, stronger
  label weight, and system-accent icon/focus state.
- Use one continuous content plane. Settings groups are separated by headings,
  spacing, and occasional dividers rather than equal card containers.
- Displays keeps one vertical monitor list. Brightness leads; More controls is
  a quiet disclosure that lazily starts advanced discovery.
- Long monitor names and metadata must not resize controls or push values off
  the viewport.

## Motion

- Flyout entrance: 120ms opacity plus 4 DIP upward correction, ease-out quint;
  no scale animation.
- Product page transition: 140ms crossfade plus at most 2 DIP directional
  correction.
- Hover fill: 80ms. Press feedback: 60ms.
- Loading skeleton may use a low-contrast 900ms opacity pulse only when system
  animation is enabled; no moving gradient.
- Reduced-motion and high-contrast modes apply all states immediately.
- No motion may delay the first useful brightness control or continuous input.

## Accessibility

- Preserve complete keyboard operation and UI Automation names for every
  slider, numeric field, step, preset, disclosure, and header command.
- Focus indicators use a two-DIP system-accent outline and are not clipped by
  rounded regions.
- Normal text contrast is at least 4.5:1 in light and dark themes.
- State is never communicated by color alone.
- Layout remains stable at 100%, 125%, 150%, and 200% scaling.

## Verification

All automated verification remains offscreen and noninteractive.

### Performance

- Inject a three-second unsupported WMI lane and prove the external primary
  snapshot presents before it finishes.
- Prove a process-cached unsupported WMI result is not retried on ordinary
  refresh.
- Inject slow advanced capabilities and prove first brightness presentation is
  unaffected.
- Inject a timed-out enumeration followed by a fast generation and prove the
  second generation mounts without waiting for the first.
- Assert placement requests are coalesced and no production open/refresh path
  calls `UpdateLayout()` directly.
- Assert local slider/text/preset state updates before a blocked hardware write
  completes.

### Visual

- Render tray and all four pages in light/dark at 100%, 125%, 150%, and 200%.
- Pixel-check physical flyout corners for black or mismatched pixels.
- Assert 12/8/6/circle geometry by semantic role and reject mutations that mix
  arbitrary radii.
- Assert monitor names ellipsize and controls retain stable dimensions with
  long localized strings.
- Assert presets are four separate buttons with selected, hover, focus,
  disabled, and write-pending states.

### Regression

- Preserve exact one-point step behavior, direct track click, numeric commit
  and cancel, custom presets, scheduler coalescing, dirty exit guard, MCCS
  semantic mapping, theme updates, reduced motion, high contrast, and cleanup.
- Run the complete default `verify-release.ps1` without `-InteractiveGui`.
- Final `LumaDeck` process, temporary settings fixture, and generated probe
  fixture counts must be zero.

## Manual Acceptance

Automated completion does not claim real Explorer tray positioning/focus,
physical DWM corner composition, real WMI/DDC timing, monitor writes, input
switching, DPI migration, or screen-reader behavior. Those checks remain
explicitly permission-gated. No automated step may control the pointer,
keyboard, foreground window, or real monitor hardware.

## Delivery Order

1. Instrument and split primary versus advanced monitor discovery.
2. Make loading, refresh generations, and placement non-blocking.
3. Implement physical flyout corners and the shared 12/8/6 geometry.
4. Recompose tray controls and product-shell navigation/content hierarchy.
5. Add motion, accessibility states, visual matrix, and full release evidence.

Git metadata is unavailable in this workspace. Record test checkpoints in the
execution ledger and do not initialize or replace `.git`.

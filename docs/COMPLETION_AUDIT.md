# LumaDeck completion audit

Date: 2026-09-15

## Compact optical product shell

- Left click opens quick brightness; right click opens the same flyout with commands.
- Tray commands are mounted inside the existing flyout HWND. Production code no longer creates a `ContextMenu` or `MenuItem`, so right click cannot expose a separate unthemed first frame.
- The five labeled tray commands intentionally have no redundant `ToolTip`; their visible icon-and-label content plus UI Automation name/help text remain available without creating a hover HWND that can survive a click and flash during navigation.
- `AppCommands` supplies the shared command routing for the flyout and product navigation.
- `ProductShellWindow` owns Displays, brightness presets, Settings, and About. Its primary rail contains only Displays, Settings, and About.
- Settings use a two-column layout for startup, refresh, appearance, and a current-value summary linking to the brightness preset editor.
- The five tray commands use two compact rows above the bottom-anchored brightness controls, reducing command height without moving the primary adjustment target on screen.
- Settings, Quick brightness, and About use stretchable content tracks capped at 640 DIP instead of a fixed 560-DIP left-aligned column. Runtime coverage includes 520/666/960-DIP viewports and 125/150/200% scaling.
- Restore defaults uses the product shell's owned overlay with an inert background, cyclic focus, Cancel as the safe initial focus, and exactly-once command execution. Native `MessageBox` remains only for startup and unhandled-failure fallback before the product shell is usable.
- ComboBox popups explicitly disable system popup animation and use themed opaque surfaces. Application tooltips use the shared semantic palette, 6-DIP radius, and no system drop shadow.
- Legacy profile and monitor-override XML remains preserved as settings-data compatibility; it is not a current UI capability.
- Diagnostics are local-only and default verification has no pointer-control default, no desktop interaction, and no real-display hardware access.
- The compact optical geometry is 12/8/6. Motion uses a 120ms flyout opacity/4px entrance with no scale, a 140ms page opacity/2px transition, an 80ms hover fill, a 60ms press, and 120ms status feedback.
- `MonitorDiscoveryCoordinator` runs independent DDC/CI and WMI lanes, publishes the first useful primary result, retains last-good data, replaces timed-out generations, rejects stale late publication, and bounds each lane to two active workers.
- `MonitorAdvancedCapabilitiesService` is disclosure-only and generation-aware. Brightness updates are local-first; calm pending feedback appears after 250ms without disabling input.
- `RoundedWindowController` owns physical DPI-scaled HWND regions. Flyout requests use coalesced placement at render priority, one placement per turn, unchanged-pixel dedupe, and close cleanup.
- Corrective reliability is implemented by the process-lifetime `ExitSignalListener`, `MccsCapabilitiesParser`, immutable input-capability copies across monitor snapshots, and mounted `WpfHoverFillAdapter` consumers for product and tray controls.
- External Exit remains guarded after Cancel or failed Save. Input sources are MCCS capabilities-derived, retain the standard DP/HDMI labels and `Input 0xNN` fallback, and do not claim a universal USB-C value.
- The current offline visual matrix checkpoint is 344 cases / 14,889,335 bytes / `04CCCCEA51E1B97DB0FB26E00A89EC0FBA2A05A0D787CD0ACA6FF0213A4F748D`.
- The latest product-shell first-frame probe completed construction, layout, render-priority dispatch, and pixel rendering in 56ms with 0.00% pure-white/transparent pixels. Interactive visual regression now also samples the first visible frame within a 200ms contract when explicitly authorized.

## Release evidence

- `verify-release.ps1` runs the documentation gate plus `verify-luma-aperture-performance.ps1`, Task 4 visual-system, product settings, product-shell runtime, product controls, monitor-snapshot, script-safety, appearance, optical foundation, tray command routing, quick brightness, optical signal, and accessibility probes without `-InteractiveGui`.
- Full release verification uses an isolated settings fixture, leaves no `LumaDeck` process running, and does not open a window, control input, capture the desktop, or access real display hardware.
- Interactive GUI verification and real-hardware acceptance remain explicit manual follow-ups that require current permission.
- This audit session used a shadow Release build and non-visible probes because the user's existing LumaDeck process remained open. The all-in-one release command and interactive first-visible capture were intentionally not run; no global exit signal, visible window, pointer input, or production executable replacement was attempted.
- The current staged Review executable is SHA-256 `00E8B8916D4DB09D30BF555BFC0D1302AE8A468FA4077BB8EDC9405C6CC31581`. The running root executable observed during the tooltip-flash report was the older SHA-256 `758C688ABE7872D28EEBC9A4CC5A4E9FB23A3516B9D5D1909F584617960B781A` and was deliberately left untouched.

## Checkpoint

Task 9 is recorded as a workspace checkpoint because Git metadata is unavailable. The command evidence and any remaining concerns are maintained in `.superpowers/sdd/2026-07-25-compact-optical-product-shell/task-9-report.md`.

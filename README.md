# LumaDeck

Windows tray-first display brightness controller for internal WMI panels and external DDC/CI monitors.

This is a Windows-only WPF/.NET Framework application. Linux sandboxes can edit and review the source, but they cannot build or run the current desktop target because it depends on WPF, WinForms tray APIs, WMI, `user32.dll`, and `dxva2.dll`.

## Current build

- `Program.cs`, `AppCommands.cs`, `TrayController.cs`, `TrayFlyout.cs`, `TrayFlyoutRows.cs`, `ProductShellWindow.cs`, `DisplaysPage.cs`, `QuickBrightnessPage.cs`, `SettingsPage.cs`, `AboutPage.cs`, `MonitorServices.cs`, `Models.cs`, `Services.cs`, `Theme.cs`: WPF source.
- `LumaDeck.sln` and `LumaDeck.csproj`: formal Visual Studio/MSBuild build metadata with explicit production sources, references, icon resources, and release layout.
- `build-exe.cmd`: direct compiler compatibility build. `build-icon-assets.ps1` deterministically regenerates the multi-resolution tray and executable icon.
- `diagnose-lumadeck.ps1`, `smoke-test.ps1`, `verify-release.ps1`, `verify-build-project.ps1`, `verify-settings-resilience.ps1`, and the other `verify-*.ps1` scripts: diagnosis, release verification, behavioral probes, visual regression, GUI/hardware verification, and PowerShell support helpers.

## Installation

Use the per-user [installation and uninstall guide](docs/INSTALL.md) for `install.ps1`, startup registration, upgrades, and settings-preserving removal. No administrator access is required.

## Behavior

- Starts in the system tray and opens a compact brightness flyout automatically.
- Uses per-display sliders that jump to a clicked track position, direct numeric input, mouse-wheel adjustment, and exact 1% +/- controls.
- Brightness and contrast writes run off the UI thread through one process-owned per-display command scheduler. Pointer updates stay local-first, superseded values are coalesced, and the final requested value is delivered after slow DDC/CI calls settle.
- Shows monitor count, controllable/read-only status, and inline troubleshooting feedback without interrupting popups.
- The tray flyout shows every controllable display, prioritizing the primary display, then external displays, then internal displays.
- A single left click opens the bottom-right quick controls flyout for quick brightness; right click opens the same flyout with commands. Commands are supplied by `AppCommands` and include full-panel, refresh, settings, and exit actions.
- `ProductShellWindow` owns Displays, Quick brightness, Settings, and About. Settings no longer open a separate window.
- The quick controls flyout keeps only the shortened inner control card, avoids the taskbar, has a direct close button, supports Esc and focus-loss close, and does not show monitor-id tooltips over the tray.
- The quick controls flyout keeps one focused control row per display, accepts custom brightness values from 0 to 100, and provides four custom quick brightness buttons for exact one-click adjustment.
- Refresh runs through a shared asynchronous snapshot service and reconciles mounted rows in place, preserving focused editors and avoiding slider jumps while hardware scans complete.
- `MonitorDiscoveryCoordinator` runs independent internal WMI and external DDC/CI primary lanes, publishes the first useful result, and bounds replaceable timeout generations to two workers per lane. A late old generation cannot replace a newer mounted snapshot.
- Advanced capabilities are lazy and disclosure-gated: `MonitorAdvancedCapabilitiesService` reads contrast, input source, and MCCS data only after the user opens More controls. Hardware writes update local UI immediately and show pending feedback only after 250ms.
- Startup performs one idempotent WPF text-layout warmup before the tray controller is constructed, keeping the later product-shell path within its measured 100ms rendered-frame budget; inactive pages are created once on first navigation and reused.
- The full panel renders controllable displays as one full-width vertical list, with collapsed advanced controls for contrast and input-source switching plus a separate unavailable-display disclosure.
- External input-source choices are capabilities-derived from the monitor's MCCS report. DisplayPort-1 and DisplayPort-2 use `0x0F` and `0x10`; HDMI-1 and HDMI-2 use `0x11` and `0x12`. An unrecognized reported value is presented as `Input 0xNN`; there is no universal USB-C input-source mapping.
- Settings exposes startup behavior, refresh interval, four editable quick brightness values, and System, Light, and Dark appearance preferences. It preserves legacy profile and monitor-override XML invisibly for data compatibility instead of exposing those values as current UI.
- Settings persist under `runtime\settings\lumadeck-settings.xml` with schema version `2`. Saves use a flushed same-directory temporary file and atomic replacement; the previous valid file is retained as `.bak`. Unreadable primary files are preserved as timestamped `.corrupt-*.xml` diagnostics before automatic backup recovery.
- Interactive visual regression writes light/dark captures of the real tray flyout and all four product pages under `runtime\diagnostics`.
- The quick controls flyout is a tool window, so it does not appear as a normal Alt+Tab application.
- The tray, windows, and executable use one multi-resolution monitor-light icon family.
- The flyout command menu remains reachable even if WPF focus changes; it uses rounded corners, hover/click feedback, and refreshes from the current Windows light/dark mode and accent color when opened.
- Quick controls open immediately with a loading state before monitor enumeration completes, and slow DDC/CI or WMI enumeration is moved off the UI thread with a bounded timeout and last-good snapshot fallback.
- The full panel includes a dedicated exit button in the header as another fallback path.
- The shared WPF flyout command menu follows normal Windows focus and dismissal behavior; right click opens that command state without creating a separate tray menu.
- The full panel hides back to the tray when minimized, closed with X, or when Esc is pressed.
- The full panel supports F5 / Ctrl+R refresh shortcuts and visible write-failure feedback on controls.
- Duplicate launches are ignored so only one tray controller writes to displays.
- If the tray UI is unreachable, run `LumaDeck.exe --exit` to ask the running instance to quit.
- The process-lifetime listener behind `LumaDeck.exe --exit` remains available after a Cancel decision or failed Save and always enters the same guarded exit workflow. The existing dirty-page guard continues to own the final decision.
- Run `LumaDeck.exe --version` or `LumaDeck.exe --help` for support information in `runtime\diagnostics` without opening the tray UI.
- Run `LumaDeck.exe --self-check` for a non-GUI JSON report of runtime folders, tray icon asset availability, theme state, and log path.
- Open surfaces refresh theme, accent color, transparency, and backdrops in place when Windows preferences change.
- **Follows Windows 11 system theme**: light/dark mode, accent color, and transparency are read at startup and refreshed from process-owned Windows preference notifications.
- **Windows-native instrument UI**: the 12/8/6 geometry rule uses 12px top-level windows, 8px repeated surfaces, and 6px controls and menus, with 4px reserved for checkbox indicators; it also includes visible keyboard focus, high-contrast system colors, and reduced-animation support.
- **Luma Precision theme**: porcelain light surfaces, graphite dark surfaces, calibrated system-accent tinting, unified Fluent glyphs, selected quick-brightness feedback, and short state-driven motion.
- **Motion timings**: the 120ms flyout entrance uses opacity and a 4px vertical correction with no scale; the 140ms page transition uses opacity and a 2px vertical correction; controls use a 60ms press, 80ms hover fill, and 120ms status feedback. Continuous brightness input is immediate.
- `RoundedWindowController` applies physical HWND regions at the current DPI, while flyout placement is coalesced to one render-priority placement per turn and deduplicated for unchanged pixel bounds.
- The tray and executable icon contain explicit transparent 16, 20, 24, 32, 48, 64, 128, and 256px monitor-light frames.
- Writes runtime details to `runtime\logs\LumaDeck.log` and rotates oversized logs to `runtime\logs\LumaDeck.previous.log`.

## Notes

External monitor brightness still depends on DDC/CI support in the monitor and connection path. If control fails, confirm:

- `C:\Windows\System32\dxva2.dll` exists.
- `C:\Windows\System32\user32.dll` exists.
- The display driver is healthy in Device Manager.
- DDC/CI is enabled in the monitor OSD.

Run `diagnose-lumadeck.ps1` to generate the local-only `runtime\diagnostics\lumadeck-diagnostics.json`; it includes monitor snapshots, Windows/runtime details, required DLL checks, and the last log lines.

Run `LumaDeck.exe --self-check` to generate `runtime\diagnostics\lumadeck-self-check.json` without opening the tray UI.

Run `LumaDeck.exe --version` to write `runtime\diagnostics\lumadeck-version.txt`, or `LumaDeck.exe --help` to write `runtime\diagnostics\lumadeck-help.txt`, without opening the tray UI.

Run `verify-runtime-layout.ps1` after diagnosis to confirm logs and diagnostics stay out of the source root.

Run `verify-source-layout.ps1` to confirm `AppCommands.cs` owns command routing, `TrayFlyout.cs` owns the shared WPF flyout and command menu, and `TrayFlyoutRows.cs` owns brightness rows.

Run `verify-product-controls.ps1` to confirm non-blocking latest-value writes, exact 1% stepping, custom numeric input, settings persistence, and the shared WPF command menu.

Run `verify-ui-consistency.ps1` and `verify-ui-runtime.ps1` to confirm direct track-click behavior, shared Fluent geometry, themed settings controls, and loadable WPF templates without showing a window.

Run `verify-monitor-command-scheduler.ps1` to exercise coalescing, final-value delivery, disposal, and per-display serialization.

Run `verify-monitor-snapshot-service.ps1` to exercise shared asynchronous refresh, last-good snapshot retention, and timeout/fault handling.

Run `verify-monitor-row-identity.ps1` to confirm distinguishable display rows retain stable identities when enumeration order changes.

Run `verify-settings-compatibility.ps1` to confirm saving the simplified settings surface preserves legacy profile XML and per-display overrides.

Run `verify-settings-resilience.ps1` to confirm schema migration, atomic replacement, backup creation, corrupt-primary recovery, and temporary-file cleanup in an isolated probe directory.

Run `verify-real-hardware-acceptance.ps1 -AllowPointerControl` only after the person at the computer explicitly authorizes temporary mouse control and display changes. No pointer-control default is permitted: without that switch the script exits before doing any work. It requires exactly one controllable display, performs a five-second pointer drag, rapid exact-step input, numeric commit/cancel, refresh-during-edit, and interleaved brightness/contrast delivery, records observations in `runtime\logs\LumaDeck.log`, and restores the original hardware values in `finally`. It is intentionally excluded from `verify-release.ps1`.

## Design references

- [Twinkle Tray](https://github.com/xanderfrangos/twinkle-tray): tray-first access, one direct slider per display, and Windows theme integration.
- [Monitorian](https://github.com/emoacht/Monitorian): compact WPF multi-monitor controls, direct value adjustment, and deferred device updates.
- [Taste Skill](https://github.com/Leonxlnx/taste-skill): redesign audit, restrained motion, consistent color/radius systems, and reduced interface clutter.

## Visual regression

Run `verify-visual-regression.ps1 -InteractiveGui` only when visible GUI verification is acceptable. It captures ten artifacts under `runtime\diagnostics`: `visual-flyout.png`, `visual-flyout-dark.png`, `visual-displays.png`, `visual-displays-dark.png`, `visual-quick.png`, `visual-quick-dark.png`, `visual-settings.png`, `visual-settings-dark.png`, `visual-about.png`, and `visual-about-dark.png`.

The script opens the quick flyout, settings, and full panel once in forced light mode and once in forced dark mode, then checks each capture for nonblank output, visual variation, and action contrast. Theme forcing happens in-process through `LumaDeck.exe --visual-theme-light` and `LumaDeck.exe --visual-theme-dark`, so the verification path runs without editing system preferences.

Run `verify-self-check.ps1` to confirm `--self-check` is handled before GUI startup and reports the required runtime state.

Run `verify-monitor-timeout.ps1` to confirm quick-control monitor enumeration is asynchronous, timeout-bounded, and covered by the release gate.

Run `verify-tray-menu-rendering.ps1` to compile and run a tray-menu render probe; it writes `runtime\diagnostics\tray-menu-render-probe.png` and checks rounded corners, hover fill, pressed fill, and accent-bar pixels.

Run `verify-tray-menu-invocation.ps1` for the hidden AppCommands command-registry compatibility probe. It runs the `--verify-tray-menu` compatibility alias without opening visible UI, invokes the registry command path, and confirms the process closes.

Run `smoke-test.ps1` after building for a non-GUI safety check of `--exit` and process cleanup.

Run `smoke-test.ps1 -InteractiveGui` only when you explicitly want to preview the real tray startup path; it will open the desktop tray UI briefly, then close it with `--exit`.

Run `verify-gui-window-placement.ps1` when GUI verification is acceptable; it briefly opens the tray flyout, verifies the visible window is fixed near the bottom-right work area, and exits.

Run `verify-gui-flyout-close.ps1` when GUI verification is acceptable; it opens the tray flyout, sends Esc, confirms the flyout closes directly while the tray process remains available, and exits.

Run `verify-release.ps1` before shipping. Add `-InteractiveGui` to include visible tray UI placement and GUI smoke checks.

## Build

Run the formal project verification on Windows:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-build-project.ps1
```

It builds `LumaDeck.sln` with the installed system MSBuild and verifies the release layout under `artifacts\Release`.

The direct compatibility build remains supported:

```cmd
build-exe.cmd
```

It produces `LumaDeck.exe` in the source root.

To compile without replacing a running `LumaDeck.exe`, pass an alternate output path:

```cmd
build-exe.cmd build-checks\LumaDeck.check.exe
```

Any files under `build-checks\` are disposable build-check outputs.

Disposable verification executables and migrated legacy root logs can be removed safely; source files, assets, helper scripts, `runtime\logs\LumaDeck.log`, and `runtime\diagnostics\lumadeck-diagnostics.json` should be kept for build and support workflows.

# LumaDeck completeness audit

Date: 2026-08-09

## Product baseline

LumaDeck is a Windows tray-first brightness controller for internal WMI panels and external DDC/CI displays. The current product workflow is intentionally narrow:

- left click opens the bottom-right status flyout for quick brightness;
- right click opens the same flyout with commands;
- `ProductShellWindow` owns Displays, Quick brightness, Settings, and About;
- settings no longer open a separate window;
- each controllable display supports track click, drag, wheel, direct numeric input, exact 1% steps, and four editable one-click brightness values;
- slow hardware reads and writes run outside the UI thread with timeout and latest-value scheduling;
- first useful discovery is budgeted below 250ms under a blocked WMI fixture, and replaceable discovery is bounded to two workers per lane.

`PRODUCT.md` is the current product and interaction baseline. Legacy profile and monitor-override XML are retained only for settings-data compatibility; they are not current UI capabilities.

## Completeness delivered

- A formal `LumaDeck.sln` and `LumaDeck.csproj` build the production source with system MSBuild.
- The existing `build-exe.cmd` direct build remains verified as a compatibility path.
- Product/version metadata and the multi-resolution icon are embedded in both build outputs.
- Appearance preferences are System, Light, and Dark, with local-only diagnostics and no pointer-control default.
- The compact geometry rule is 12/8/6, with a 120ms flyout opacity/4px entrance and no scale, a 140ms page opacity/2px transition, an 80ms hover fill, a 60ms press, and 120ms status feedback.
- Source switching is capabilities-derived: unknown reported values remain `Input 0xNN`, there is no universal USB-C value, and snapshot capability lists are copied before mounting a selector.
- All hover roles use the shared 80ms hover fill while press feedback remains a separate 60ms press motion; the external Exit listener remains guarded after Cancel and save failure.
- `MonitorDiscoveryCoordinator` keeps DDC/CI independent from WMI; `MonitorAdvancedCapabilitiesService` reads only after disclosure; pending write feedback waits 250ms while local values remain immediate.
- Physical corners are applied by `RoundedWindowController`, and tray placement is coalesced once per render turn with pixel-bound dedupe.
- Settings use schema version `2`, migrate legacy schema-less XML, and preserve profile and monitor-override values.
- Settings writes use a flushed same-directory temporary file and atomic replacement.
- The previous valid settings file is retained as `lumadeck-settings.xml.bak`.
- An unreadable primary settings file is preserved as `lumadeck-settings.corrupt-*.xml` before backup recovery or default creation.
- Build, persistence, non-GUI runtime, source ownership, scheduler, timeout, UI-template, icon, tray, and smoke checks are collected under `verify-release.ps1`.
- Default release verification does not open visible windows, move the pointer, send keyboard input, or change real display brightness.
- Interactive GUI and real-hardware acceptance remain explicit manual, permission-gated checks. The default release gate never controls the pointer or changes monitor hardware.

**No-surprise GUI rule:** every default build, smoke, and release check stays non-interactive. A check that opens tray UI or controls input must require an explicit switch and current user permission.

## Release procedure

1. Run `powershell -ExecutionPolicy Bypass -File .\verify-release.ps1`.
2. Only after current permission, run `powershell -ExecutionPolicy Bypass -File .\verify-release.ps1 -InteractiveGui` with the desktop available.
3. Run `verify-real-hardware-acceptance.ps1 -AllowPointerControl` only with separate explicit permission and a supported test display.
4. Package only a verified build output, assets, license notices, and support documentation.
5. Record the tested Windows versions, display paths, application version, artifact checksum, and signing status.

## Remaining commercial gaps

The application is substantially testable, but it is not yet a complete commercial distribution:

- no installer, uninstall entry, Start menu integration, or startup-task lifecycle;
- no code-signing certificate, signed artifact verification, or release checksum manifest;
- no updater, release channel, rollback policy, or migration test across installed versions;
- no crash reporter, support bundle exporter, privacy statement, license/EULA, or third-party notice package;
- no automated clean-machine matrix for supported Windows versions, DPI levels, high contrast, multi-monitor topology, sleep/resume, hot-plug, and restricted-user installation;
- no localization framework or translated support content;
- no documented telemetry policy; the current product should be treated as local-only until such a policy is deliberately designed;
- no sustained soak, repeated hot-plug, or broad real-monitor compatibility results.

## Next phase

Commercial completeness phase 2 should focus on distribution and support rather than adding more brightness controls:

1. choose an installer technology and define per-user versus per-machine installation;
2. add startup registration, clean uninstall, upgrade, downgrade, and rollback tests;
3. add release artifact hashing and Authenticode signing verification;
4. add a redacted support-bundle export and documented data-handling policy;
5. establish a Windows, DPI, accessibility, sleep/resume, hot-plug, and real-monitor acceptance matrix.

## 2026-08-22 gpt-taste native UI polish

This pass closed the front-end defects identified in the gpt-taste and impeccable audit without introducing a web runtime or changing the brightness write architecture.

- Archived three standalone implementation references under `docs/design-references/2026-08-22` for the tray, Displays page, and Quick Brightness page.
- Removed rounded containers that drew only a top or bottom border, eliminating the stray curved corner fragments in tray and Displays rows.
- Replaced the default WPF Expander chrome with a shared 32-DIP chevron disclosure, including hover, keyboard focus, disabled, expanded, and collapsed states.
- Kept the loading skeleton exactly height-matched to the ready monitor row at 100%, 125%, 150%, and 200% scaling.
- Reduced Quick Brightness to exactly four editable percentage controls. Ordinal labels remain available to automation but are not visible, and the duplicate noninteractive preview was removed.
- Standardized Settings, Quick Brightness, and About on a 560-DIP content track.
- Separated Reset Settings from diagnostics, retained confirmation, and added a compact destructive-secondary treatment.
- Replaced fractional-pixel button scaling with 60ms opacity press feedback. Hover fill and the zero-duration continuous brightness path are unchanged.

Verification evidence:

- root executable build: PASS;
- focused flyout, Quick Brightness, Settings/About, product controls, product shell, accessibility, and UI consistency checks: PASS;
- product shell runtime: PASS, shell first frame 48ms, loading and ready monitor rows height-matched at all four tested scales;
- Luma Aperture performance: PASS, shell first frame 46ms and first useful discovery 4ms in the blocked fixture;
- offscreen static matrix: PASS, 344 cases, manifest `8F300AE91AB20D9DB4063AB2AD3F9522CDEEFF88FF553197218F18654023D2E3`;
- all 16 sampled flyout corners remained transparent, and no test entered the visible desktop, injected input, or read monitor hardware.

Remaining risk is hardware-only: DDC/CI latency and compatibility still require explicit permission-gated acceptance on representative monitors. The next product-completeness work remains installer, signing, updater/rollback, and support-bundle delivery rather than another visual rewrite.

### 2026-08-24 release-gate completion

- Hidden retry and restore controls now expose complete UI Automation names, help text, and tooltips before their first visible failure state.
- Quick-value fields expose localized `Valid` or `Invalid` item status while retaining detailed field-local live error announcements.
- Runtime fixtures now register every command consumed by the tray menu, skip separators during command-peer checks, invoke the current write-state signature, and compile all Quick Brightness dependencies.
- The complete default `verify-release.ps1` gate passed with exit code `0`.
- Final metrics included shell first frame `46ms`, first useful discovery `4ms`, exact loading/ready row parity at 100-200%, and 344 offscreen render cases with manifest `8F300AE91AB20D9DB4063AB2AD3F9522CDEEFF88FF553197218F18654023D2E3`.

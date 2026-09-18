# Luma Optical Console Design

Date: 2026-08-09
Status: Approved design direction
Mode: Targeted evolution of the existing native WPF product

## 1. Design Read

LumaDeck is a tray-first Windows display utility for people who adjust brightness frequently and expect immediate, trustworthy device control. The interface should feel like a quiet optical instrument: native enough to be familiar, precise enough to inspire confidence, and distinctive through the brightness interaction rather than decorative effects.

TasteSkill dials:

- `DESIGN_VARIANCE: 6`
- `MOTION_INTENSITY: 4`
- `VISUAL_DENSITY: 5`

The redesign preserves the WPF stack, monitor services, command scheduling, tray-first entry model, system theme support, localization, accessibility behavior, and current performance architecture. It replaces the information hierarchy, command feedback, page composition, and visible product identity.

## 2. Goals

1. Make every brightness adjustment feel immediate.
2. Never present an attempted value as a device-confirmed value.
3. Let a user identify a display and adjust it within one second of opening the tray surface.
4. Make input fields, previews, commands, and statuses visually unambiguous.
5. Give each page a composition appropriate to its task instead of repeating one empty settings template.
6. Establish a recognizable optical-instrument identity without gradients, glow, visual noise, or excessive glass effects.
7. Complete the visible states expected from a commercial desktop product.

## 3. Non-Goals

- No rewrite of monitor discovery, DDC/CI, WMI, or command scheduling unless a verified frontend contract requires a narrow adapter change.
- No web framework, embedded browser, or cross-platform migration.
- No card-heavy dashboard, RGB gaming aesthetic, neon treatment, decorative blur, or perpetual animation.
- No advanced display controls on the primary tray path.
- No duplicate brightness panel inside the tray context menu.
- No blocking modal for normal hardware write failures.

## 4. Product Structure

The full product shell keeps four destinations with sharper ownership:

1. **Displays** owns current devices, brightness adjustment, advanced device controls, and contextual device errors.
2. **Quick Values** owns the four user-defined direct brightness values and their tray preview.
3. **Settings** owns persistent launch, refresh, appearance, effects, shortcut, and display-management preferences.
4. **About** owns product identity, version, updates, support, privacy, licenses, and diagnostics.

Tray behavior:

- Left click opens or closes the quick brightness flyout.
- Right click opens a compact command menu.
- The context menu routes to product destinations and lifecycle commands; it does not reproduce the flyout.
- An aggregate display control appears only when two or more controllable displays exist.
- Aggregate adjustment uses relative delta by default so displays preserve their calibrated differences.

## 5. Brightness Truth Model

Every adjustable property maintains four distinct values:

- `TargetValue`: the latest value requested by the user.
- `QueuedValue`: the value currently waiting for or undergoing a hardware write.
- `ConfirmedValue`: the last value positively confirmed by the device path.
- `FailedValue`: the most recent requested value that failed.

Visible rules:

1. Pointer, wheel, keyboard, preset, and numeric input update `TargetValue` locally with zero-duration UI latency.
2. A command is coalesced and serialized through the existing per-device scheduler.
3. Work completing within 250ms produces no pending indicator.
4. Work exceeding 250ms shows a local pending signal attached to the affected control.
5. Success promotes the completed value to `ConfirmedValue` and shows a restrained confirmation for approximately 800ms.
6. Failure restores the visible control to `ConfirmedValue`, retains `FailedValue` for a retry command, and shows a persistent contextual error.
7. Superseded writes do not show success or failure. Only the latest generation may change visible state.
8. A failed control exposes Retry and Restore actions without opening a modal.

The UI must never imply that `TargetValue` is confirmed merely because the slider moved.

## 6. Tray Flyout

The flyout is the fastest workflow and remains compact. Each display row contains:

1. Display identity and type.
2. A stable, prominent brightness value.
3. A full-width click, drag, wheel, and keyboard-enabled slider.
4. Minus and plus actions with a one-point step.
5. Four equal-width custom quick-value buttons.
6. A local status region that is collapsed during normal operation.

Display names remain one line with ellipsis and a full-name tooltip. The brightness value uses tabular numerals so width does not shift between one, two, and three digits.

The row remains mounted while snapshots refresh. Refresh may update metadata and confirmed values when the control is not actively interacting, but it may not replace the visual tree or steal pointer or keyboard focus.

When multiple displays are present, the aggregate row is visually subordinate to physical displays. It uses relative adjustment and clearly states that behavior through its accessible name and tooltip.

## 7. Displays Page

The page has three visual levels:

- Header: page title, controllable-device count, refresh command.
- Content: stable display control regions.
- Contextual feedback: loading, unavailable, timeout, write failure, and recovery actions.

Normal status prose is removed. The page does not show both a summary and a sentence that repeat the same fact. Last synchronization time is secondary metadata near the device collection, not part of a permanent paragraph.

Each display region contains:

- Name, type, source metadata, and availability.
- Brightness slider, numeric field, and one-point step controls.
- Four quick-value buttons.
- A disclosure for contrast, input source, and other supported MCCS controls.
- Local pending, success, unavailable, or error feedback.

Advanced controls remain lazy. Opening the disclosure triggers capability reads; the primary brightness path does not wait for them.

For one display, the control region uses the available width without becoming a floating card. For multiple displays, regions form a vertically scannable list separated by spacing and restrained hairlines.

## 8. Quick Values Page

The current pair of visually identical input and preview rows is replaced.

The editor contains four labeled numeric fields:

- Quick value 1
- Quick value 2
- Quick value 3
- Quick value 4

Each field has a visible percent suffix, accepts integers from 0 through 100, and exposes its error directly below the field. Placeholder text is never used as a label.

A separate tray preview renders one authentic quick-value rail with button styling. It is explicitly labeled as a preview and is not keyboard focusable or clickable.

Save behavior:

1. Values validate as the user types without blocking text entry.
2. Duplicate or out-of-range values identify the affected fields.
3. Values are normalized and sorted when saved.
4. If sorting changes the entered order, the normalized result is visible before or immediately after save.
5. Save success uses inline confirmation. No modal is shown.
6. Restore Defaults updates the editor but does not persist until Save.
7. Discard is enabled only when values differ from persisted settings.

## 9. Settings Page

Settings use headings, spacing, and hairline separation rather than equal card containers.

Groups:

### Launch

- Start LumaDeck with Windows.
- Show quick controls when the application starts.

These are separate settings. Starting with Windows must map to actual login-startup behavior rather than only opening the flyout when the process happens to start.

### Refresh

- Automatic refresh interval.
- Manual refresh behavior where applicable.

### Appearance

- System, Light, or Dark theme.
- Interface motion.
- Window material or transparency.
- Follow the Windows reduced-animation preference.

Motion and transparency are independent options.

### Shortcuts

- Open or close quick controls.
- Increase or decrease all displays.
- Invoke each of the four quick values.
- Detect and report shortcut conflicts inline.

### Display Management

- Friendly alias.
- Display order.
- Hide unavailable or unwanted devices.

Save and Discard appear only when the page is dirty. Leaving a dirty page uses the existing guarded-navigation contract.

## 10. About Page

About becomes a complete product-information surface rather than a sparse diagnostics page. It contains:

- Application icon, LumaDeck name, version, and update state.
- Check for Updates command.
- Product homepage and issue-reporting links.
- Local-data and privacy statement.
- Open-source and third-party license access.
- Open Logs and Copy Diagnostics commands.
- User-data location and Reset Settings command.

Destructive reset requires explicit confirmation. Diagnostics and paths remain secondary to product identity and support.

## 11. Tray Context Menu

The command structure is:

1. Display Controls
2. Refresh
3. Separator
4. Settings
5. About
6. Separator
7. Exit

Each command uses the shared icon vocabulary. Exit is separated but does not use a large red fill. Disabled commands preserve readable contrast and expose the reason through accessible help text where useful.

Optional per-display submenus are permitted only when multiple devices make them useful. The root menu must remain short.

## 12. Visual System

Theme family: **Optical Porcelain** for light mode and **Optical Graphite** for dark mode.

Three surface planes are mandatory:

- `Canvas`: the window background and unused workspace.
- `InstrumentSurface`: display regions, setting groups, and flyout structure.
- `ControlFace`: buttons, fields, menus, and sliders.

The system accent is the only brand accent. It is reserved for focus, selection, current slider progress, and the single primary command. Success, warning, and error use separate semantic roles and never masquerade as selection.

The palette must use one neutral temperature per theme. Dark mode uses charcoal rather than featureless black. Light mode uses a cool porcelain base rather than beige or warm paper.

No decorative gradients, glow, floating color shapes, or broad black shadows are permitted. The only substantial shadow belongs to the desktop flyout because it floats above unrelated desktop content.

## 13. Shape And Spacing

The geometry contract remains:

- Top-level windows and flyout: 12px.
- Repeated bounded regions: 8px.
- Buttons, fields, menus, and preview items: 6px.
- Checkbox indicators: 4px.
- Slider thumbs and true status indicators: circular.

Pills are reserved for real read-only states. Selection buttons and ordinary commands do not become pills.

Spacing uses the existing 4, 8, 12, 16, 20, and 24px scale. Compact controls use stable dimensions so labels, hover states, localization, and values cannot shift surrounding layout.

## 14. Typography And Iconography

The type stack remains Segoe UI Variable Text, Microsoft YaHei UI, and the existing Windows fallbacks. Normal letter spacing is mandatory.

- Page title: 22px, semibold.
- Display name or major local heading: 14-16px, semibold.
- Control value: 13-16px, semibold with tabular numeral behavior.
- Body, label, and helper text: 12-13px.

Large marketing typography, all-caps micro-labels, and decorative mixed typefaces are prohibited.

All interface commands use the shared glyph API. Text symbols do not substitute for available familiar icons. The application and tray mark use a monitor outline with an aperture or calibrated-light detail, authored at native 16, 20, 24, 32, 48, 64, 128, and 256px sizes.

## 15. Motion And Feedback

Every animation must communicate feedback, hierarchy, or state transition.

- Continuous slider and numeric synchronization: 0ms.
- Press feedback: 60ms.
- Hover fill: 80ms.
- Status reveal: 120ms.
- Flyout entrance: 120ms, opacity plus at most 4 DIP vertical correction, no scale.
- Page transition: 120-140ms, opacity plus at most 2 DIP vertical correction.
- Pending threshold: 250ms.
- Success confirmation hold: approximately 800ms.

No breathing, floating, shimmer, perpetual pulse, or decorative looping motion is permitted. Loading geometry may use restrained progress motion only when the system animation preference allows it.

High contrast and reduced animation replace motion with immediate state changes. Motion may never delay pointer input, device command submission, or navigation completion.

## 16. Full State Coverage

The visible product must define and verify:

- Cold startup.
- Initial scan.
- Partial discovery.
- Ready.
- No Windows displays.
- No controllable displays.
- Unsupported brightness.
- Device disconnected.
- Discovery timeout.
- Capability-read timeout.
- Brightness write pending.
- Brightness write success.
- Brightness write failure with retry.
- Settings validation failure.
- Shortcut conflict.
- Update checking, available, current, and failed.
- High contrast.
- Reduced animation.
- Light and dark themes.

Loading placeholders match final control geometry and appear only where useful content is not yet available. A full product shell must not be held blank while hardware work continues.

## 17. Accessibility And Localization

- All features remain keyboard operable with predictable tab order.
- Slider keys, wheel input, track click, direct numeric input, and one-point buttons remain supported.
- Every icon-only command has an accessible name and tooltip.
- Focus is visible in light, dark, and high-contrast modes.
- Status never relies on color alone.
- Error messages attach to the affected control and use assertive announcements only for actionable failures.
- English and Chinese strings must fit at 100%, 150%, and 200% Windows scaling without overlap or clipped button labels.
- Long display names truncate visually while remaining fully available to accessibility APIs and tooltips.

## 18. Performance Contracts

- Local brightness response must occur in the same input turn.
- No animation or page rebuild may run on the continuous brightness path.
- Device rows remain mounted during refresh and active interaction.
- Writes remain serialized and coalesced per physical display.
- The primary flyout does not wait for advanced capability reads.
- Opening the flyout must not synchronously perform device discovery.
- Theme changes mutate shared roles or update existing controls without reconstructing active display rows.

## 19. Component Boundaries

The implementation should isolate these responsibilities:

- `BrightnessControlState`: target, queued, confirmed, failed, generation, and retry semantics.
- `BrightnessControlView`: slider, numeric field, step commands, and local optical feedback.
- `QuickValueRail`: the four actionable presets used by display controls.
- `QuickValueEditor`: labeled validation and persistence editing.
- `DeviceStatusView`: contextual pending, success, unavailable, and failure output.
- `ThemeTokens`: semantic surfaces, text, accent, success, warning, error, and focus roles.
- `MotionPolicy`: durations, reduced-motion decisions, and state-transition helpers.

Existing command scheduling and monitor services remain behind their current interfaces. The frontend consumes explicit completion outcomes rather than inferring success from local input.

## 20. Verification And Acceptance

The redesign is accepted only when all of the following hold:

1. A user can distinguish quick-value editing from preview without experimentation.
2. Clicking any usable point on the slider track changes the target value.
3. Minus and plus change brightness by exactly one point.
4. Dragging remains visually immediate under a slow-device test double.
5. A failed hardware write restores the last confirmed value and offers Retry.
6. Normal Displays state contains no duplicate readiness prose.
7. Motion and transparency are independently configurable.
8. All pages have task-appropriate composition and no unexplained large blank region.
9. Tray menu commands have consistent icons and logical separators.
10. Shape, palette, typography, and icon rules pass across all static render matrices.
11. Light, dark, high contrast, reduced motion, English, Chinese, compact width, and 100%, 150%, and 200% scaling pass visual and interaction verification.
12. Existing startup, discovery, write scheduling, tray placement, keyboard, and exit-guard contracts do not regress.

## 21. Delivery Order

### Phase 1: Interaction Truth

- Introduce the explicit brightness truth model.
- Restore confirmed values on failure.
- Add contextual Retry and Restore actions.
- Remove duplicated global status messaging.
- Replace the ambiguous quick-value editor.

### Phase 2: Page Composition

- Recompose the tray flyout and Displays page.
- Recompose Quick Values, Settings, and About.
- Simplify and iconize the tray context menu.

### Phase 3: Visual Identity

- Implement the three-plane surface model and semantic state colors.
- Calibrate typography and tabular brightness values.
- Complete the shared icon vocabulary and tray icon assets.
- Verify the 12/8/6 shape system across all controls.

### Phase 4: State Motion

- Implement pending, confirmation, failure, disclosure, flyout, and page transitions.
- Separate motion and material preferences.
- Verify reduced-animation and high-contrast paths.

### Phase 5: Product Completeness

- Add shortcuts and conflict handling.
- Add display aliases, ordering, and visibility preferences.
- Complete update, support, license, privacy, reset, and diagnostics surfaces.

### Phase 6: Release Verification

- Expand static render and interaction matrices.
- Run performance, accessibility, localization, hardware-failure, and multi-display acceptance.
- Produce signed release artifacts only after the full matrix passes.

## 22. Design Decision Summary

LumaDeck will remain native and restrained, but it will no longer look like an unfinished Windows Settings clone. Its identity comes from a precise brightness control, calibrated value typography, truthful hardware feedback, stable display regions, and a coherent optical icon language. Decoration never competes with the task. Immediate response and confirmed device state take precedence over every visual effect.

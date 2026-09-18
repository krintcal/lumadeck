# LumaDeck Compact Optical Product Shell Design

## Status

Approved visual direction: **Compact Optical Signal**.

The approved browser prototypes are:

- `compact-optical-controls-v2.html`: compact tray geometry and control density;
- `compact-optical-signal-v3.html`: functional optical feedback and tray icon states;
- `product-shell-theme-layout-v4.html`: full-window information architecture and system theme behavior.

These prototypes define intent and interaction hierarchy. Production WPF controls must follow this specification rather than copying browser-only CSS effects literally.

## Goal

Replace the remaining mixed, flat, and duplicated user-interface structure with one coherent Windows product shell that:

- keeps brightness adjustment immediate and dominant;
- separates display control, quick-value editing, application behavior, and diagnostics;
- uses one tray flyout for both fast adjustment and tray command access;
- supports system, light, and dark appearance without breaking high contrast;
- adds restrained optical feedback only while brightness state is changing;
- preserves the existing asynchronous hardware pipeline and stable monitor-row identity.

Success means a user can identify a monitor and begin changing brightness within one second, while configuration and support tasks remain easy to find without appearing in the fast-adjustment path.

## Scope

This phase changes the application shell, navigation, theme tokens, tray behavior, control composition, motion, icon states, and UI verification.

It does not:

- migrate away from .NET Framework 4.0;
- add a third-party UI framework;
- rewrite WMI, DDC/CI, snapshot, timeout, or latest-value scheduling logic;
- add new monitor protocols or display capabilities;
- build the commercial installer, updater, signing pipeline, or telemetry;
- automate pointer or keyboard input during default verification.

The existing `MonitorSnapshotService`, `MonitorCommandScheduler`, `MonitorService`, settings recovery, and release verification remain authoritative unless an interface adapter is explicitly described below.

## Product Surfaces

### Tray Flyout

The tray flyout is the primary brightness surface. It is approximately 366 device-independent pixels wide and remains as short as the current monitor count allows.

It contains:

1. a 42-pixel product header with the LumaDeck brightness glyph, product name, controllable-monitor count, overflow command, settings command, and close command;
2. one stable brightness row per controllable monitor;
3. a compact inline loading, empty, timeout, unavailable, or retry state when no adjustable row can be shown.

Each brightness row contains:

- monitor name and concise capability metadata;
- a directly editable numeric brightness value;
- a track-clickable and draggable slider;
- decrement and increment buttons that change exactly one percentage point;
- four editable quick brightness values rendered as one segmented rail;
- a short, non-blocking write state next to the controls.

The flyout does not contain persistent application settings, diagnostics, named profiles, large explanatory copy, or decorative background content.

### Tray Input Behavior

Tray entry points share one WPF flyout and one command registry:

- left click toggles the tray flyout in its normal brightness state;
- right click opens the same flyout and immediately opens its overflow command menu;
- the overflow menu contains `Open full panel`, `Refresh displays`, `Settings`, and `Exit`;
- the settings header command opens the full panel directly on the Settings page;
- the native `ContextMenuStrip` is removed from the normal path after the WPF command menu is verified;
- a command invocation must have one handler regardless of whether it originated from the flyout header, overflow menu, full panel, or a verification probe.

This merges the previous native right-click surface with quick controls without placing brightness sliders inside a conventional context menu.

### Full Product Window

The full product window is a single-instance shell. It replaces the separate full panel and settings-window experience.

The shell contains:

- a 40-pixel custom title bar;
- a 154-pixel navigation rail at normal desktop width;
- one active page in the content region;
- no status bar unless a page has active state that requires it.

The navigation rail has four destinations:

1. **Displays**: connected devices, brightness, quick values, and progressive disclosure for supported advanced controls;
2. **Quick brightness**: edit and preview the four direct brightness values;
3. **Settings**: application launch behavior, refresh interval, appearance preference, and effects preference;
4. **About**: version, local-data statement, logs, and diagnostic-copy command.

`TrayController.OpenPanel` and `TrayController.OpenSettings` both open or activate this window. They differ only in the requested destination. Repeated calls must reuse the existing window and preserve its state.

At widths below 720 device-independent pixels, the navigation rail collapses to icons with tooltips. It does not become a hamburger drawer because the desktop window already has a stable 680-pixel minimum width.

## Page Responsibilities

### Displays

The Displays page is the only full-window page that writes monitor values.

It shows:

- page title, adjustable count, and refresh command;
- one unframed device section per monitor separated by hairlines;
- monitor identity and readiness state;
- brightness slider, one-point steps, current value, and quick-value rail;
- advanced contrast and input controls behind `More display controls`;
- inline loading, timeout, unavailable, and write-error states.

Monitor rows remain mounted while snapshots refresh. A refresh updates the existing row when its stable device key still exists. Active pointer capture, keyboard focus, numeric editing, pending values, and queued writes must not be replaced by refreshed snapshot values.

### Quick Brightness

This page edits exactly four integer values.

Rules:

- valid range is 0 through 100 inclusive;
- values are normalized into ascending order on save;
- duplicates are rejected inline because duplicate buttons do not add a direct action;
- each field supports select-all on focus, numeric typing, Up/Down one-point adjustment, and visible error state;
- a live segmented preview updates from valid field values;
- `Restore defaults` returns to `25, 50, 75, 100`;
- `Save` persists through the existing resilient `SettingsService`.

Quick-value labels are numeric only. The removed Work, Cinema, Night, and Max profile concepts do not return.

### Settings

The Settings page owns persistent application behavior:

- show the tray flyout after application startup;
- monitor refresh interval;
- appearance preference: `System`, `Light`, or `Dark`;
- visual effects preference.

The visual effects preference is an additional opt-out. Effective transparency and motion are enabled only when the user preference is enabled and Windows has not disabled the corresponding effect. LumaDeck never overrides an operating-system reduced-motion, reduced-transparency, or high-contrast requirement.

Changes remain local to the page until Save is invoked. Navigation away from a dirty page prompts with Save, Discard, or Cancel inside the application shell. It does not use a system modal message box.

### About

The About page contains:

- product name and semantic version;
- local-only data statement;
- open-log command;
- copy-diagnostics command;
- links or commands for license and privacy documents once those files exist.

Diagnostics remain secondary. The page does not present logs or hardware identifiers in the navigation rail or tray flyout.

## Visual System

### Geometry

Use one documented geometry hierarchy:

- application windows, flyouts, menus, and bounded sections: 8-pixel radius;
- buttons, numeric fields, combo boxes, segmented rails, and navigation selections: 6-pixel radius;
- compact checkbox indicators and tray-hover targets: 4-pixel radius;
- slider thumbs, toggle thumbs, and true status dots: circles;
- caption-button hit areas: rectangular Windows platform exception.

This replaces the current all-8-pixel control rule in `DESIGN.md`. The difference between 8-pixel containers and 6-pixel controls is intentional and must be updated in the design tokens during implementation.

No card uses a pill radius. No page section floats as a decorative card. Device and settings groups use spacing and one-pixel dividers.

### Color and Theme

The system accent is the only accent color.

It appears on:

- slider progress;
- active navigation marker;
- active quick-value underline;
- keyboard focus;
- primary Save action;
- active brightness-write signal.

Inactive controls, headings, page backgrounds, and empty space remain neutral.

Three user preferences are supported:

- `System`: follows the current Windows application theme;
- `Light`: uses the explicit porcelain light palette;
- `Dark`: uses the explicit graphite dark palette.

High contrast bypasses custom light/dark palettes and uses system brushes. Theme changes update all open surfaces without recreating active monitor controls.

### Backdrops and Backgrounds

The full product window requests the Windows 11 main-window system backdrop when available. The tray flyout requests the transient-window backdrop when available.

Requirements:

- use a small DWM adapter isolated from UI composition;
- keep `AllowsTransparency` disabled so native composition remains eligible;
- use the existing neutral light or dark surface as the fallback on unsupported Windows versions, Remote Desktop, high contrast, or disabled transparency;
- never emulate unsupported blur by capturing the desktop or rendering a large software blur;
- do not add gradient mesh, bokeh, glow orbs, grid decoration, wallpaper simulation, or animated background layers.

The backdrop supplies environment integration, not a decorative glass card system.

### Typography

Use `Segoe UI Variable Text`, `Microsoft YaHei UI`, and the existing system fallbacks.

Exact hierarchy:

- full-window page title: 19 pixels, semibold;
- flyout product name: 14 pixels, semibold;
- monitor and section title: 13 pixels, semibold;
- body, controls, and settings labels: 12 pixels;
- compact metadata and tertiary state: 11 pixels.

Letter spacing remains normal. Numeric brightness values use tabular figures where supported. No all-caps labels, display typefaces, or oversized dashboard metrics are permitted.

### Optical Signal

Optical feedback is functional and transient.

When a brightness value changes locally:

1. value text and slider progress update in the same UI event;
2. the slider thumb receives a soft accent focus ring;
3. the numeric value and write-state text use the accent;
4. a two-pixel signal line at the top of the flyout expands from the product mark;
5. the matched quick value receives an accent underline.

The strong signal lasts no longer than 167 milliseconds. If hardware work is still pending, the interface changes to a low-emphasis `Writing` state until the completion callback arrives. Success displays `Synced` for 1.2 seconds and then returns to neutral. Failure replaces it with persistent icon-plus-text error feedback until the next successful write or retry.

No success timer may pretend that hardware completed. Device completion comes only from `MonitorCommandScheduler`.

## Motion

Motion timings are fixed:

- brightness value, slider progress, and quick-value selection: 0 milliseconds;
- press scale: 60 milliseconds;
- hover fill: 83 milliseconds;
- page transition and flyout entrance: 167 milliseconds;
- inline status reveal: 120 milliseconds;
- success-state hold: 1.2 seconds.

The flyout entrance uses opacity, a 7-pixel upward correction, and scale from 0.99 to 1 with an ease-out curve. Page navigation uses opacity and a 4-pixel horizontal correction.

Motion must not animate width, height, margin, monitor-row layout, slider value, or hardware progress. Windows reduced-animation mode turns movement off and may retain a short crossfade only.

## Icons and Tray States

`AppGlyphs` remains the single source for Fluent interface glyphs.

The multi-resolution tray icon gains three static states:

- idle: neutral monitor-light mark;
- writing: same mark with one accent point;
- unavailable: muted mark with a visible unavailable indicator.

The tray icon does not pulse, rotate, or animate continuously. State swaps are rate-limited to avoid notification-area flicker. When more than one monitor exists, `writing` means at least one write is pending; `unavailable` means no controllable monitor is currently available.

Icon-only controls require tooltips and automation names. Hand-drawn glyph literals outside `AppGlyphs` are prohibited.

## Architecture

### Existing Services Kept

- `MonitorSnapshotService`: asynchronous, timeout-bounded device snapshots;
- `MonitorCommandScheduler`: latest-value write scheduling and completion;
- `MonitorService`: WMI and DDC/CI access;
- `SettingsService`: schema migration, atomic save, backup, and recovery;
- `SystemTheme`: Windows theme and accent detection;
- `Logger`: local diagnostics.

### New UI Boundaries

Production code is split by responsibility:

- `ProductShellWindow`: title bar, navigation, active page, dirty-page navigation guard, and single-window lifecycle;
- `DisplaysPage`: snapshot presentation and stable monitor-row reconciliation;
- `QuickBrightnessPage`: four-value editor, validation, preview, and save;
- `SettingsPage`: persistent behavior and appearance preferences;
- `AboutPage`: version and support commands;
- `TrayFlyoutWindow`: quick controls and overflow command menu;
- `AppCommandRegistry`: one command definition and handler per application command;
- `BackdropService`: Windows version checks and DWM backdrop application;
- `MotionPolicy`: effective animation state and shared durations;
- `TrayIconStateController`: aggregate pending and availability state with rate-limited icon updates.

`LumaDeckWindow` may become `ProductShellWindow` or delegate to it, but its current monitor-control implementation must be extracted incrementally instead of duplicated. `SettingsWindow` is retired after all settings behavior exists in `SettingsPage`.

### Shared Interfaces

The shell and tray surfaces consume shared callbacks rather than referencing each other:

```csharp
internal enum ProductPage
{
    Displays,
    QuickBrightness,
    Settings,
    About
}

internal enum AppCommandId
{
    OpenPanel,
    RefreshDisplays,
    OpenSettings,
    OpenLogs,
    CopyDiagnostics,
    Exit
}

internal interface IProductNavigator
{
    void Show(ProductPage page);
}

internal interface IDisplayRefreshTarget
{
    void RefreshDisplays();
}
```

These interfaces keep `TrayController` responsible for application lifetime while page classes own presentation.

## State and Data Flow

### Brightness

1. Pointer, keyboard, direct input, or quick value produces an integer.
2. The active row clamps it to the monitor range.
3. The row updates its slider, numeric field, quick selection, and optical signal immediately.
4. The row queues the value through `MonitorCommandScheduler`.
5. The scheduler coalesces superseded values per device and control kind.
6. The completion callback changes pending state to success or error.
7. Snapshot reconciliation does not overwrite a row that is interacting or has a pending write.

No hardware call is performed synchronously on the UI thread.

### Settings

1. `TrayController` loads one `AppSettings` instance.
2. Pages edit a clone.
3. Validation runs before save.
4. `SettingsService.Save` persists the clone atomically.
5. The controller replaces the current settings instance and publishes one settings-changed event.
6. tray flyout quick values, refresh scheduling, theme, and effects update from that event.

Appearance preferences are added to schema version 2 using backward-compatible default values. A schema increment is unnecessary because missing fields can safely default to `System` and enabled effects.

## Error and Empty States

Required states:

- initial loading;
- no displays found;
- displays found but none controllable;
- snapshot timeout;
- refresh failure;
- one monitor unavailable while others remain usable;
- brightness write pending;
- brightness write failure;
- settings validation failure;
- settings save failure;
- unsupported backdrop fallback.

Errors appear next to the affected surface with an icon, concise text, and Retry when retry is meaningful. Hardware errors do not open modal dialogs. Fatal startup errors may continue using `DialogService`.

Long monitor names truncate with an ellipsis and reveal the full value in a tooltip. Localized strings must fit at 200-percent scaling without overlapping controls.

## Accessibility

The implementation must provide:

- complete keyboard navigation in logical visual order;
- visible two-pixel focus indication using system focus colors;
- automation names for icon-only controls and monitor sliders;
- minimum 30-pixel desktop pointer targets for compact commands;
- Windows high-contrast palette;
- Windows reduced-motion and reduced-transparency behavior;
- status icon plus text, never color alone;
- correct reading order for monitor identity, value, slider, one-point controls, quick values, and state;
- light and dark text contrast of at least 4.5:1 for normal text.

Escape closes the tray flyout. Escape does not close the full product window while a dirty-page prompt is active.

## Performance Requirements

- brightness local feedback completes within one dispatcher turn;
- slider interaction never waits for snapshot refresh or a hardware write;
- monitor enumeration remains timeout-bounded and non-overlapping;
- visual effects do not use WPF software blur or full-window bitmap effects;
- tray flyout and page navigation animate only opacity and transform;
- theme changes update brushes in place and do not rebuild monitor rows;
- no polling loop may be added solely for animation;
- memory and event subscriptions are released when pages or monitor rows are disposed.

## Verification

Default verification remains non-interactive and must not open foreground windows, move the pointer, send keyboard input, or write real monitor brightness.

Add or extend probes for:

1. product-shell source ownership and project-file inclusion;
2. navigation destinations and single-window routing;
3. tray left-click and right-click routing into the same flyout command registry;
4. removal of the normal native context-menu path;
5. exact slider, press, hover, and page-transition timing tokens;
6. 8/6/4/circle geometry rules;
7. quick-value validation, ascending normalization, duplicate rejection, and preview;
8. System/Light/Dark persistence and effective accessibility override;
9. backdrop version gating and solid fallback;
10. monitor-row preservation during interaction and pending writes;
11. tray icon idle, writing, and unavailable state selection;
12. keyboard focus, automation names, high contrast, and reduced motion;
13. offscreen light and dark rendering at 100, 150, and 200 percent scaling;
14. release build and all existing monitor scheduler, timeout, settings, tray, and smoke checks.

Interactive visual acceptance is opt-in and may open preview windows only after explicit permission. It must not control the pointer or keyboard. Real hardware acceptance remains a separate explicit opt-in.

## Acceptance Criteria

The phase is complete when:

1. left click opens the compact brightness flyout and right click opens the same flyout with its command menu expanded;
2. no named profile strip or duplicate native tray menu remains in the normal product path;
3. the full product window exposes Displays, Quick brightness, Settings, and About without opening a second settings window;
4. brightness track click, drag, wheel, direct input, quick values, and one-point steps remain immediate;
5. four quick values can be edited, validated, previewed, saved, and restored;
6. System, Light, and Dark preferences persist and high contrast overrides them correctly;
7. Windows 11 backdrops have a solid, readable fallback with no software blur;
8. optical feedback reflects real pending, success, and failure callbacks;
9. window, control, compact-indicator, and circular geometry follow the 8/6/4/circle rule;
10. all default verification passes without visible GUI automation or real brightness writes;
11. approved light and dark screenshots show no overlap, clipping, mixed geometry, nested cards, or unreadable status text at supported scaling.

## Implementation Order

The later implementation plan must sequence work so every checkpoint leaves a usable product:

1. introduce shared tokens, motion policy, theme preference, and backdrop fallback;
2. introduce command registry and merged tray input routing;
3. extract the full product shell and navigation without changing monitor behavior;
4. move display controls into the Displays page;
5. move quick-value editing into Quick brightness;
6. move application behavior into Settings and retire `SettingsWindow`;
7. add About and diagnostic-copy behavior;
8. add optical signal and tray icon state;
9. expand offscreen visual and release verification;
10. update `PRODUCT.md`, `DESIGN.md`, README, and release documentation.

This order keeps hardware interaction stable while visual ownership changes around it.

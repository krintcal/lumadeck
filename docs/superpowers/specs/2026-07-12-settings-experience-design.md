# LumaDeck Settings Experience Design

## Objective

Improve LumaDeck's product experience by making the settings window and tray
flyout feel like one deliberate Windows utility. The work prioritizes scanning,
clear actions, and visual consistency while retaining the existing brightness,
profile, and per-monitor behavior.

## Scope

This iteration includes:

- A clearer settings information hierarchy.
- Consistent visual primitives for controls and feedback.
- Stronger profile and status cues in the tray flyout.
- A reset-to-defaults action with explicit confirmation.
- Focused visual and static regression coverage.

This iteration excludes startup registration, import/export, installer or update
work, new brightness algorithms, and a separate preset-management window.

## Experience Principles

- Put everyday choices before advanced per-monitor configuration.
- Use compact section headings and short supporting text rather than decorative
  cards or large marketing-style surfaces.
- Keep the flyout fast and glanceable; settings remain the place for detailed
  configuration.
- Preserve keyboard navigation, current localization behavior, and native
  Windows interaction expectations.

## Settings Window

The scrollable settings content will be arranged into four labeled sections in
this order:

1. **General behavior**: show flyout at startup and refresh interval.
2. **Default profile**: choose the profile used for new or unclassified displays.
3. **Brightness profiles**: edit named targets for Work, Cinema, Night, and Max.
4. **Display overrides**: optionally assign a profile to each detected monitor.

Each section uses a shared heading, supporting description where needed, and a
consistent two-column field layout on normal window widths. Long monitor names
wrap in the value region instead of expanding the layout beyond the window.

The footer remains visible below the scrolling content and contains:

- A secondary `Restore defaults` command.
- The primary `Save settings` command.
- Inline status text for save, reset, validation, or persistence errors.

Resetting opens a confirmation dialog. Confirming it replaces only the editable
application preferences with `AppSettings.CreateDefault()` values, refreshes the
window fields, and does not touch monitor hardware brightness.

## Tray Flyout

The flyout retains its compact, monitor-first layout. The redesign will:

- Make the active profile distinguishable with a shared selected-state token.
- Align profile actions with the same button hierarchy used in settings.
- Give loading, timeout, unavailable-monitor, and empty states a consistent icon,
  title, explanation, and retry action where retry is possible.
- Preserve the existing settings and close commands in the header while making
  their hover and focus states consistent with other icon actions.

Background monitor discovery and its timeout behavior remain unchanged. UI state
changes are marshalled back to the existing flyout window thread.

## Theme Architecture

`Theme.cs` will remain the single owner of shared visual styling. It will gain a
small set of semantic tokens and reusable builders for:

- Section heading and helper text.
- Field labels and value controls.
- Primary, secondary, destructive, icon, and selected profile buttons.
- Inline status messaging for information, success, warning, and error states.
- Empty and transient-state presentation.

`SettingsWindow.cs` and `TrayFlyout.cs` consume these helpers rather than each
creating slightly different brushes, padding, borders, and hover states. The
existing light/dark theme support and current palette remain the baseline; this
is refinement rather than a brand redesign.

## Data Flow and Error Handling

1. `SettingsWindow` loads `AppSettings` through the existing `SettingsService`.
2. User edits remain local to the open window until Save is selected.
3. Save validates existing field constraints, persists through `SettingsService`,
   updates the status message, and keeps the window open so the success feedback
   is visible. The caption close command and `Esc` continue to close the window.
4. Reset replaces the in-memory editing model after confirmation. It is persisted
   only when the user subsequently saves, so cancelling the window keeps disk
   settings intact.
5. Read and write failures keep the window open and show a localized error status
   without discarding the user's unsaved values.

No stored XML schema changes are required. New localized strings are added to the
existing `Localizer` dictionaries for every user-visible label and state.

## Boundaries

- `Theme.cs` owns visual tokens and reusable WPF element styling only.
- `SettingsWindow.cs` owns settings layout, editing state, confirmation flow, and
  calls into services; it does not own persistence format logic.
- `TrayFlyout.cs` owns fast, transient presentation of monitor data and profile
  selection; it does not duplicate the detailed settings editor.
- `Services.cs` continues to own persistence and localization.

## Verification

- Build the executable with the existing build script.
- Run existing static product-control checks and extend them for the reset action,
  localized text, and shared theme helpers.
- Extend the visual regression script to capture both the flyout and settings
  window in light and dark modes, and verify that primary actions and profile
  selection are visible.
- Manually verify keyboard tab order, save failure feedback, reset cancellation,
  reset confirmation, loading, timeout, and no-monitor flyout states.

## Acceptance Criteria

- Settings are visually divided into the four specified sections without changing
  the meaning of current preferences.
- Save, restore defaults, and failure states are understandable without relying
  on a modal error for normal validation feedback.
- Saving successfully keeps the settings window open and shows localized success
  feedback; closing the window remains an explicit user action.
- The selected profile has the same visual meaning in settings and the flyout.
- Every added UI string has Chinese and English localization entries.
- The application builds, existing behavior remains available, and the expanded
  static and visual checks pass.

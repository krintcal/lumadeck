# Luma Optical Console Next Update Plan

Date: 2026-08-18
Basis: TasteSkill audit of current production code and offscreen render matrix
Current overall score: 6.9/10

## Current State

The visual foundation is coherent and no longer the primary blocker. Light and dark themes, 12/8/6 geometry, shared glyphs, loading skeletons, compact navigation, localization, scaling, and restrained motion are materially improved.

Tasks 1 and 2 of the core UI plan are complete. The full Displays page now distinguishes target, queued, confirmed, and failed brightness values; stale completions are rejected; failed writes restore the confirmed value; Retry and Restore survive refresh; pending and confirmed feedback are effectively visible.

The remaining work is primarily product behavior and information architecture, not decorative styling.

## Priority Findings

### P1: Tray Write Truth

The tray remains the primary workflow, but its failure path can leave an unconfirmed value visible. It must use the same `BrightnessControlState` contract as the Displays page, restore the confirmed value on failure, preserve row identity, and expose compact Retry and Restore actions.

### P1: Quick Value Editor Ambiguity

The current Quick brightness page renders four inputs and four visually similar preview boxes. Replace it with four visibly labeled percent fields, field-local errors, explicit dirty state, and one authentic noninteractive tray preview.

### P1: Settings And About Completeness

Settings currently exposes only startup-flyout, refresh, theme, and one combined effects switch. About remains mostly a diagnostics surface. These pages need task-specific composition and honest, functional controls. Platform capabilities that are not implemented must not appear as fake UI.

### P2: Information Hierarchy

Displays still duplicates ready/count/status prose. The tray menu lacks icons, About, and separators, while Settings is duplicated between the flyout header and menu. Compact Settings underuses available width.

### P2: Multi-Display Efficiency

Two or more controllable displays need an aggregate relative-brightness control. It must preserve calibrated differences and never force identical absolute values by default.

### P2: Verification Blind Spots

Offscreen coverage must include tray write states, recovery actions, compact errors, high contrast, reduced animation, compact localization at 150-200%, and new settings states.

## Update Sequence

### Stage 1: Primary Workflow Trust

Goal: make tray and full-panel brightness behavior identical in correctness.

1. Integrate `BrightnessControlState` into `BrightnessRow`.
2. Keep local pointer, wheel, keyboard, numeric, step, and preset response immediate.
3. Restore confirmed slider, number, and preset selection on failure.
4. Add compact Retry and Restore actions without rebuilding the row.
5. Preserve pending and failure states across snapshot refresh.
6. Verify two stale failures cannot revert the latest target.
7. Add tray pending, confirmed, failed, retry, restore, and compact-error fixtures.

Exit criteria:

- A tray failure never looks applied.
- Retry queues the failed target exactly once.
- Restore performs no hardware write.
- Active interaction and focus survive refresh.
- Tray and Displays use the same state semantics.

### Stage 2: Quick Value Clarity

Goal: make edit, validation, preview, and persistence roles obvious at a glance.

1. Add four visible labels above the numeric fields.
2. Add stable percent suffixes and integer range validation from 0 through 100.
3. Attach range and duplicate errors to affected fields.
4. Replace the second number row with one noninteractive tray preview.
5. Keep Restore Defaults local until Save.
6. Show Save and Discard only while dirty.
7. Show normalized sorted values after save when order changes.

Exit criteria:

- A user distinguishes editing from preview without experimentation.
- The preview has no focusable or clickable controls.
- Invalid fields identify their own errors.
- English and Chinese fit at 100-200% scaling.

### Stage 3: Navigation And Page Hierarchy

Goal: remove duplicate commands and repeated status prose.

1. Remove permanent normal-ready prose from Displays.
2. Keep one count summary and one exceptional-status region.
3. Move last-refresh time to secondary collection metadata.
4. Remove tray-exit instructions from the Displays page.
5. Rebuild the tray menu as Display Controls, Refresh, separator, Settings, About, separator, Exit.
6. Add shared glyphs to menu commands.
7. Keep only one visible Settings entry point in the flyout.
8. Stretch compact Settings content to available width and eliminate unnecessary scrolling.

Exit criteria:

- Ready state contains no duplicate status sentence.
- Every tray menu command has one icon and one label.
- Settings is not duplicated in the same surface.
- Compact Settings uses available width without clipping.

### Stage 4: Honest Settings And About

Goal: make existing capabilities feel complete without presenting unimplemented platform features.

Core UI scope:

1. Separate Interface Motion and Window Material preferences.
2. Preserve legacy `enableVisualEffects` as migration fallback for both new values.
3. Make Save and Discard conditional on dirty state.
4. Add application icon, name, version, local-data statement, licenses, data location, guarded reset, logs, and diagnostics to About.
5. Keep diagnostics secondary to product identity and support information.
6. Do not show a fake update status or dead support link.

Separate follow-on systems:

- Actual Windows login startup.
- Global shortcuts and conflict handling.
- Display aliases, ordering, and hidden-device persistence.
- Signed installer, update manifest, network update delivery, support endpoints, signing, and rollback.

Exit criteria:

- Motion and material can be configured independently.
- Legacy settings load without loss.
- About has no large unexplained blank region.
- Every visible command performs a real action.

### Stage 5: Multi-Display Aggregate Control

Goal: reduce repeated work for users with two or more controllable displays.

1. Render the aggregate control only when at least two displays are controllable.
2. Use relative delta as the default adjustment model.
3. Preserve each display's confirmed baseline.
4. Report partial failure per display without rolling successful displays back.
5. Keep individual controls available below the aggregate control.

Exit criteria:

- One aggregate action updates all eligible displays.
- Existing brightness differences are preserved.
- Partial failure identifies the affected device and remains recoverable.

### Stage 6: Verification Expansion

Goal: make the visual and interaction matrix match the real product contract.

Add offscreen fixtures for:

- Tray pending, confirmed, failed, Retry, and Restore.
- Compact tray and Displays errors.
- Quick editor clean, dirty, range error, duplicate error, and sorted confirmation.
- Settings clean, dirty, independent effect combinations, high contrast, and reduced animation.
- About default, local command success, local command failure, and reset confirmation boundary.
- English and Chinese compact layouts at 100%, 150%, and 200%.
- Two-display aggregate ready, pending, partial failure, and unavailable states.

Release gates:

- No visible GUI launch during automation.
- No pointer or keyboard control.
- No text overlap, clipped labels, or black-corner regression.
- No unconfirmed failed value appears as applied.
- Full noninteractive release verification passes.

## Recommended Immediate Execution

Execute Stage 1 and Stage 2 before any additional visual-theme work. They address the two remaining P1 problems in the primary user journey and correspond to Tasks 3 and 4 of the approved core implementation plan.

After both pass independent review, execute Stage 3 and the core-UI portion of Stage 4. Treat Windows integration, personalization persistence, and commercial delivery as separate plans with their own architecture and verification.

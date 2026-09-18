# Final Corrective Reliability Design

Date: 2026-07-29

## Purpose

Close the three load-bearing findings left by the compact optical product
shell final review without reopening unrelated architecture:

1. keep external Exit usable after dirty-guard Cancel or save failure;
2. prevent mislabeled MCCS input-source writes;
3. apply the approved 83ms hover-fill behavior to every supported button role.

## Constraints

- Keep `TrayController` as the owner of the guarded exit workflow.
- Keep `MonitorCommandScheduler` as the only external-monitor write queue.
- Keep `Theme` and `UiMotion` as the shared styling and motion boundaries.
- Target WPF on .NET Framework 4.0; add no new package dependency.
- Do not show or activate windows during automated verification.
- Do not control the pointer or keyboard.
- Do not capture the active desktop.
- Do not access or write real monitor hardware in automated verification.
- Do not run `verify-release.ps1 -InteractiveGui`.
- Git metadata is unavailable; do not initialize or replace `.git`.

## External Exit Lifecycle

`Program.CreateExitSignal` will own a process-lifetime listener rather than a
one-shot waiter. The listener waits on both the named Exit event and a private
dispose event. Each Exit signal dispatches the existing controller-owned
guarded exit callback to the WPF dispatcher.

Cancel and save failure leave both the application and listener alive. A later
signal must open the same guard again. Save or Discard may complete shutdown.
Disposal wakes the listener, prevents new callbacks, and joins or safely
releases the worker without leaving a process or wait handle behind.

Signals received while one guard is active are coalesced. They must not create
stacked guard prompts or bypass the current decision.

## Input-Source Capabilities

The selector must never label one MCCS value as another connector.

During external-monitor discovery, LumaDeck will retrieve the MCCS
capabilities string through the existing DXVA2 monitor handle. A small
dependency-free parser will extract values nested under VCP feature `0x60`.
The parser must tolerate:

- optional outer parentheses;
- upper- or lower-case hexadecimal;
- compact or whitespace-separated values;
- nested feature value lists;
- malformed or unknown sections without crashing discovery.

The monitor snapshot will carry an immutable ordered collection of supported
input-source values. The selector exposes only those values when capabilities
are usable.

Known standard labels are:

| MCCS value | Label |
| --- | --- |
| `0x01` | VGA-1 |
| `0x02` | VGA-2 |
| `0x03` | DVI-1 |
| `0x04` | DVI-2 |
| `0x0F` | DisplayPort-1 |
| `0x10` | DisplayPort-2 |
| `0x11` | HDMI-1 |
| `0x12` | HDMI-2 |

Unknown values reported by the monitor remain selectable and use a neutral
hexadecimal label such as `Input 0x1B`. LumaDeck will not assign a universal
USB-C label because MCCS does not define one universal USB-C value.

If the capabilities string is missing or unusable, the conservative fallback
contains only DisplayPort-1/2 and HDMI-1/2 plus the monitor's current raw value
when it is different. The current value remains visible and selectable even
when a monitor omits it from its capabilities.

Selection continues to use the existing local-first UI, immutable monitor
target, generation guard, pending/failure feedback, stale-completion
suppression, disposal handling, and `MonitorCommandScheduler`.

## Hover Motion

All button roles that advertise hover feedback must use
`WpfHoverFillAdapter`:

- secondary action buttons;
- primary action buttons;
- close buttons;
- tray flyout overflow, settings, and close header buttons.

Each role receives distinct normal and hover colors. Primary hover is a
contrast-safe tonal shift derived from the accent rather than the unchanged
normal accent. Normal and hover fills must be measurably different in both
light and dark palettes.

Hover fill runs for exactly 83ms. Reduced-motion mode applies the final hover
or normal fill immediately. Press feedback remains the existing 60ms behavior
and must not replace hover fill.

## Verification

Tests must be written and observed failing before production changes.

### Repeated Exit

Using one production signal source and one mounted offscreen shell:

- Exit -> Cancel -> Exit -> Discard invokes the guard twice and exits once.
- Exit -> failed Save -> Exit -> successful Save invokes the guard twice and
  exits once.
- concurrent signals do not stack guards;
- disposal stops future callbacks and releases the listener.

### MCCS Parser And Selector

- parse `vcp(10 12 60(11 12 0F 10))`;
- parse compact/lower-case and optional-parentheses variants;
- reject malformed nesting without failing monitor discovery;
- verify HDMI-1 dispatches `0x11`, HDMI-2 `0x12`, DisplayPort-1 `0x0F`, and
  DisplayPort-2 `0x10`;
- verify unknown reported values retain a hexadecimal fallback label;
- verify no universal USB-C option is invented;
- verify fallback behavior and current-value preservation;
- retain scheduler, stale callback, failure, UIA, and disposal coverage.

All monitor tests use injected capabilities and writers. They must not call
real DXVA2 monitor I/O.

### Hover Roles

Mounted offscreen tests cover secondary, primary, close, and all tray header
buttons in light/dark and normal/reduced-motion modes. A mutation with an
identical primary hover target must fail.

### Release

Run all new focused probes, affected Tasks 1-9 probes, and:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-release.ps1
```

The final line must be:

```text
PASS release verification completed.
```

Afterward, `LumaDeck` process count and temporary fixture residue must both be
zero.

## Manual Acceptance

Automated completion does not claim real Explorer tray behavior, visible dirty
prompts, physical monitor capabilities accuracy, actual input switching,
screen-reader behavior, DWM composition, or per-monitor DPI transitions.
Those remain separately permission-gated.

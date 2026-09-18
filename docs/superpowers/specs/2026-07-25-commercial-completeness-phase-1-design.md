# Commercial Completeness Phase 1 Design

## Scope

This phase establishes a reproducible Windows build and a resilient settings store. It does not add user-facing brightness features, migrate to modern .NET without an installed SDK, create a fake signing certificate, or claim a production installer exists.

## Build Baseline

LumaDeck will gain a formal Visual Studio solution and a classic .NET Framework project that can be built by the installed system MSBuild. The current direct `csc.exe` build remains available as a compatibility path until a separately verified modern .NET migration is possible.

The project build must:

- target .NET Framework 4.0 compatibility used by the current source;
- compile the exact production source list;
- embed the application icon as both Win32 icon and managed resource;
- copy runtime icon assets into the release layout;
- emit deterministic Debug and Release folders;
- avoid adding external runtime dependencies.

## Settings Resilience

The settings XML gains schema version `2`. Legacy files without a schema version migrate on load and retain existing startup, refresh, quick-brightness, profile, and monitor-override values.

Saving uses a same-directory temporary file, flushes it to disk, and atomically replaces the primary file. The previous valid primary becomes `lumadeck-settings.xml.bak`. Temporary files are removed after both success and failure.

When the primary XML is unreadable:

1. preserve it as a timestamped `.corrupt-*.xml` file;
2. load the `.bak` file when valid;
3. rewrite a healthy schema-2 primary without destroying the backup;
4. fall back to defaults only when neither primary nor backup is valid.

Recovery is local and silent except for diagnostic logging. User settings are never tested in place; probes run from an isolated executable directory.

## Verification

- A build-project probe must compile the solution with system MSBuild and verify the release layout.
- A settings-resilience probe must prove schema migration, atomic backup creation, corrupt-primary recovery, retained user values, and temporary-file cleanup.
- Existing settings compatibility, UI, hardware-scheduler, and release tests must remain green.
- Default verification must not open visible windows, control input devices, or write real display values.


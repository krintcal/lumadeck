# Commercial Completeness Phase 1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a reproducible MSBuild project and a versioned, atomic, recoverable settings store.

**Architecture:** Keep the current .NET Framework runtime and source layout while introducing formal build metadata. Contain persistence safety inside `SettingsService`, with file-system behavior verified by an isolated compiled probe.

**Tech Stack:** C#, WPF, .NET Framework 4.0, MSBuild 4.0, XML, PowerShell.

## Global Constraints

- Do not add or change brightness features.
- Do not require an unavailable .NET SDK or third-party package.
- Do not open visible windows or operate pointer/keyboard in default tests.
- Do not modify real user settings during verification.
- Keep `build-exe.cmd` working until modern build migration is separately verified.

---

### Task 1: Reproducible MSBuild Project

**Files:**
- Create: `LumaDeck.csproj`
- Create: `LumaDeck.sln`
- Create: `verify-build-project.ps1`
- Modify: `verify-release.ps1`

**Interfaces:**
- Produces: `LumaDeck.sln`, Release output under `artifacts\Release`, embedded `LumaDeckApp.assets.lumen-tray.ico`.

- [x] Write `verify-build-project.ps1` so it fails when the solution/project is absent and verifies MSBuild output, executable version command, icon asset, and managed icon resource.
- [x] Run the probe and confirm failure is caused by missing project metadata.
- [x] Add a classic ToolsVersion 4.0 project with explicit source, reference, resource, and content items plus a matching solution.
- [x] Run the probe and existing direct build to confirm both build paths work.
- [x] Add the probe to `verify-release.ps1`.

### Task 2: Atomic Versioned Settings

**Files:**
- Create: `verify-settings-resilience.ps1`
- Modify: `Services.cs`
- Modify: `verify-release.ps1`

**Interfaces:**
- Produces: `SettingsService.CurrentSchemaVersion`, `SettingsBackupPath`, temporary-file atomic replacement, backup recovery, and corrupt-file preservation.

- [x] Write an isolated compiled probe that saves twice, asserts `.bak`, corrupts the primary, recovers previous values, checks schema `2`, migrates schema-less XML, and rejects leftover `.tmp`.
- [x] Run the probe and confirm the current direct XML save fails backup and recovery assertions.
- [x] Extract XML parsing into `TryLoadSettings`, add schema migration, and replace direct save with flushed temporary-file replacement.
- [x] Preserve corrupt primary files before loading backup or defaults.
- [x] Run resilience and compatibility probes until both pass.
- [x] Add the resilience probe to `verify-release.ps1`.

### Task 3: Documentation And Release Gate

**Files:**
- Modify: `README.md`
- Modify: `docs/SELF_AUDIT_AND_PLAN.md`

**Interfaces:**
- Consumes: formal project build and resilient settings implementation.

- [x] Document both verified build paths and the schema-2 recovery behavior.
- [x] Remove stale claims about double-click navigation and deleted profile controls.
- [x] Run `verify-release.ps1`.
- [x] Confirm the final build exits with no `LumaDeck` process and no visible GUI verification.

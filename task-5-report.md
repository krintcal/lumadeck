# Task 5 Report

Date: 2026-07-13

Scope owned:
- `Models.cs`
- `SettingsWindow.cs`
- `verify-product-controls.ps1`
- `task-5-report.md`

Verified but unchanged:
- `TrayController.cs`
- `Services.cs`

Requested constraints:
- Fix final-review Important issue 2 only
- No GUI run
- No Git operations
- No GUI visual changes
- No app behavior changes outside settings save semantics

Current-flow verification before edit:
1. `TrayController.OpenSettings()` passes its shared `settings` object straight into `new SettingsWindow(settings, ...)`.
2. Pre-fix `SettingsWindow` stored that same reference in `this.settings`.
3. `OnSave()` mutated `settings.ShowStartupFlyout`, `settings.RefreshIntervalSeconds`, and `settings.DefaultProfileKey` before persistence.
4. `OnRestoreDefaults()` also rewrote `settings` in place before persistence.
5. Because `Esc` and cancel close the window without cloning or rollback, tray-visible behavior could drift before Save.

Changes made:
1. Added minimal deep-copy helpers in `Models.cs`:
   - `AppSettings.Clone()`
   - `ProfileSetting.Clone()`
   - `MonitorProfileOverride.Clone()`

   The copy is intentionally narrow and covers:
   - scalar `AppSettings` fields,
   - each `ProfileSetting`,
   - each `MonitorProfileOverride`.

2. Changed `SettingsWindow` to edit an isolated draft:

   ```csharp
   this.settings = (settings ?? AppSettings.CreateDefault()).Clone();
   ```

   This keeps the window's working copy detached from `TrayController`'s shared `AppSettings`.

3. Kept successful Save semantics, but changed publication to clone on callback:

   ```csharp
   saved(settings.Clone());
   ```

   This matters because the window stays open after Save. Without cloning here, later unsaved edits in the still-open window would start mutating the tray-shared object again.

4. Simplified restore-defaults draft reset to replace only the window draft:

   ```csharp
   settings = AppSettings.CreateDefault();
   ```

   Shared tray settings remain unchanged until a later successful Save.

5. Strengthened `verify-product-controls.ps1` with static checks for:
   - presence of the minimal clone helpers,
   - constructor draft cloning in `SettingsWindow`,
   - rejection of the old live-reference assignment pattern,
   - cloned callback publication after successful save,
   - `TrayController` replacing shared settings only from the saved callback.

Red/green verification:
1. Red precheck against the original live-reference pattern before edit:

   ```powershell
   powershell -Command "$settingsWindow = Get-Content -LiteralPath .\SettingsWindow.cs -Raw; $controller = Get-Content -LiteralPath .\TrayController.cs -Raw; if ($settingsWindow -match 'this\.settings\s*=\s*settings\s*\?\?\s*AppSettings\.CreateDefault\(\)' -and $controller -match 'new\s+SettingsWindow\s*\(\s*settings\s*,\s*delegate\(AppSettings\s+saved\)') { Write-Host \"FAIL precheck: SettingsWindow still captures TrayController's live AppSettings reference.\"; exit 1 } Write-Host 'PASS precheck: SettingsWindow does not keep the live AppSettings reference.'"
   ```

   Result before edit: `FAIL precheck: SettingsWindow still captures TrayController's live AppSettings reference.`

2. Red static verifier against an emulated old-flow temp copy after adding the new checks:

   ```powershell
   powershell -ExecutionPolicy Bypass -File <temp>\verify-product-controls.ps1
   ```

   Result:
   - `SettingsWindow must clone the incoming AppSettings into an isolated draft.`
   - `SettingsWindow must not retain the live AppSettings reference from TrayController.`
   - `SettingsWindow must publish a cloned saved settings object after successful save.`

3. Green verifier on the real workspace:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\verify-product-controls.ps1
   ```

   Result: `PASS product controls and settings behavior are statically verified.`

4. Green post-fix precheck:

   ```powershell
   powershell -Command "$settingsWindow = Get-Content -LiteralPath .\SettingsWindow.cs -Raw; if ($settingsWindow -match 'this\.settings\s*=\s*settings\s*\?\?\s*AppSettings\.CreateDefault\(\)') { Write-Host \"FAIL precheck: SettingsWindow still captures TrayController's live AppSettings reference.\"; exit 1 } Write-Host 'PASS precheck: SettingsWindow drafts from a clone, not the shared settings instance.'"
   ```

   Result: `PASS precheck: SettingsWindow drafts from a clone, not the shared settings instance.`

5. Green build:

   ```powershell
   cmd /c .\build-exe.cmd
   ```

   Result: succeeded.

Files changed:
- `Models.cs`
- `SettingsWindow.cs`
- `verify-product-controls.ps1`
- `task-5-report.md`

Status:
- Completed.

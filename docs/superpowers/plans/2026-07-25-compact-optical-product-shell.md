# LumaDeck Compact Optical Product Shell Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the approved compact optical tray flyout and single-window product shell while preserving immediate brightness input and the existing asynchronous monitor pipeline.

**Architecture:** Keep `MonitorSnapshotService`, `MonitorCommandScheduler`, `MonitorService`, and resilient settings persistence intact. Replace duplicated UI entry points with a shared command registry, a single tray flyout, and a `ProductShellWindow` containing focused page controls. Add system-backdrop and motion adapters with solid and immediate fallbacks.

**Tech Stack:** C# 5, .NET Framework 4.0, programmatic WPF, Windows Forms `NotifyIcon`, Win32/DWM P/Invoke, PowerShell verification scripts, classic MSBuild.

## Global Constraints

- Target remains `.NET Framework 4.0`, x64, and C# 5; do not add NuGet or third-party runtime dependencies.
- Brightness track click, drag, wheel, direct input, quick values, and `+` / `-` one-point steps stay local-first and asynchronous.
- Preserve `MonitorSnapshotService`, `MonitorCommandScheduler`, stable device keys, timeout protection, and in-place row reconciliation.
- Geometry is exact: windows and bounded sections `8px`; controls and navigation selections `6px`; compact indicators `4px`; only slider/toggle/status geometry is circular.
- Motion is exact: brightness `0ms`, press `60ms`, hover `83ms`, status reveal `120ms`, page/flyout transition `167ms`, success hold `1200ms`.
- The Windows accent is the only accent color; no decorative gradients, glow backgrounds, software blur, nested cards, named brightness profiles, or duplicate tray menus.
- Default verification must not open visible windows, move the pointer, send keyboard input, or write real monitor brightness.
- High contrast, reduced animation, and reduced transparency override application appearance preferences.
- The current `.git` directory is empty. Before Task 1 run `git rev-parse --show-toplevel`. Do not initialize, replace, or repair Git metadata without user authorization. Run all test and implementation steps regardless; execute commit steps after repository metadata is restored.

---

## File Structure

### New Production Files

- `AppCommands.cs`: `ProductPage`, `AppCommandId`, command registry, and navigation interfaces.
- `UiMotion.cs`: shared motion durations and effective reduced-motion policy.
- `BackdropService.cs`: guarded Windows 11 DWM backdrop application with solid fallback.
- `ProductShellWindow.cs`: title bar, navigation rail, page host, dirty-page guard, and single-window lifecycle.
- `DisplaysPage.cs`: full-window monitor snapshot presentation and stable display-row ownership.
- `QuickBrightnessPage.cs`: four-value editing, validation, preview, restore, and save.
- `SettingsPage.cs`: persistent application launch, refresh, appearance, and effects preferences.
- `AboutPage.cs`: version, local-data statement, logs, and diagnostic copy.
- `OpticalSignal.cs`: shared pending, success, and error visual-state controller.
- `TrayIconStateController.cs`: aggregate tray availability/write state and rate-limited icon swaps.

### Retired Production Files

- `TrayMenu.cs`: remove after merged WPF tray commands pass verification.
- `SettingsWindow.cs`: remove after Settings and Quick brightness pages pass persistence checks.
- `LumaDeckWindow.cs`: remove after `DisplaysPage` and `ProductShellWindow` pass row-identity and runtime rendering checks.

### New Verification Files

- `verify-appearance-settings.ps1`
- `verify-optical-ui-foundation.ps1`
- `verify-tray-command-routing.ps1`
- `verify-product-shell.ps1`
- `verify-quick-brightness-page.ps1`
- `verify-product-settings-pages.ps1`
- `verify-optical-signal.ps1`
- `verify-product-shell-accessibility.ps1`

---

### Task 1: Persist Appearance and Effects Preferences

**Files:**
- Modify: `Models.cs`
- Modify: `Services.cs`
- Create: `verify-appearance-settings.ps1`
- Modify: `verify-release.ps1`
- Test: `verify-settings-compatibility.ps1`
- Test: `verify-settings-resilience.ps1`

**Interfaces:**
- Produces: `AppThemePreference { System, Light, Dark }`
- Produces: `AppSettings.ThemePreference : AppThemePreference`
- Produces: `AppSettings.EnableVisualEffects : bool`
- Produces: `SettingsService.ParseThemePreference(string) : AppThemePreference`
- Consumes: existing schema-2 XML persistence and recovery.

- [ ] **Step 1: Write the failing appearance-settings probe**

Create `verify-appearance-settings.ps1` with these exact checks:

```powershell
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$models = Get-Content -LiteralPath (Join-Path $root "Models.cs") -Raw
$services = Get-Content -LiteralPath (Join-Path $root "Services.cs") -Raw
$failures = New-Object System.Collections.Generic.List[string]

foreach ($pattern in @(
    'enum\s+AppThemePreference\s*\{\s*System\s*,\s*Light\s*,\s*Dark\s*\}',
    'public\s+AppThemePreference\s+ThemePreference\s*\{\s*get;\s*set;\s*\}',
    'public\s+bool\s+EnableVisualEffects\s*\{\s*get;\s*set;\s*\}',
    'ThemePreference\s*=\s*AppThemePreference\.System',
    'EnableVisualEffects\s*=\s*true'
)) {
    if ($models -notmatch $pattern) { $failures.Add("Models.cs is missing $pattern") }
}

foreach ($pattern in @(
    'Append\(document,\s*root,\s*"themePreference"',
    'Append\(document,\s*root,\s*"enableVisualEffects"',
    'ReadString\(root,\s*"themePreference"',
    'ReadBool\(root,\s*"enableVisualEffects",\s*true\)',
    'ParseThemePreference'
)) {
    if ($services -notmatch $pattern) { $failures.Add("Services.cs is missing $pattern") }
}

if ($failures.Count -gt 0) {
    $failures | ForEach-Object { Write-Host " - $_" }
    exit 1
}
Write-Host "PASS appearance settings are defaulted, cloned, loaded, and saved."
```

- [ ] **Step 2: Run the probe and verify it fails**

Run:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-appearance-settings.ps1
```

Expected: exit `1` with missing `AppThemePreference`, `ThemePreference`, and `EnableVisualEffects`.

- [ ] **Step 3: Add the model defaults and clone behavior**

Add to `Models.cs`:

```csharp
internal enum AppThemePreference
{
    System,
    Light,
    Dark
}
```

Add to `AppSettings`:

```csharp
public AppThemePreference ThemePreference { get; set; }
public bool EnableVisualEffects { get; set; }
```

Set defaults in the constructor:

```csharp
ThemePreference = AppThemePreference.System;
EnableVisualEffects = true;
```

Copy both values in `Clone()`:

```csharp
ThemePreference = ThemePreference,
EnableVisualEffects = EnableVisualEffects,
```

- [ ] **Step 4: Persist both values without a schema increment**

In `SettingsService.Save`, add:

```csharp
Append(document, root, "themePreference", settings.ThemePreference.ToString());
Append(document, root, "enableVisualEffects", settings.EnableVisualEffects ? "true" : "false");
```

In the load path, add:

```csharp
settings.ThemePreference = ParseThemePreference(
    ReadString(root, "themePreference", AppThemePreference.System.ToString()));
settings.EnableVisualEffects = ReadBool(root, "enableVisualEffects", true);
```

Add:

```csharp
internal static AppThemePreference ParseThemePreference(string value)
{
    AppThemePreference parsed;
    return Enum.TryParse(value, true, out parsed)
        ? parsed
        : AppThemePreference.System;
}
```

Keep `CurrentSchemaVersion = 2`; missing values are backward-compatible defaults.

- [ ] **Step 5: Add the probe to the release gate**

Add after settings resilience in `verify-release.ps1`:

```powershell
Invoke-Step "Appearance settings" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-appearance-settings.ps1")
}
```

- [ ] **Step 6: Run settings verification**

Run:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-appearance-settings.ps1
powershell -ExecutionPolicy Bypass -File .\verify-settings-compatibility.ps1
powershell -ExecutionPolicy Bypass -File .\verify-settings-resilience.ps1
```

Expected: all three print `PASS`.

- [ ] **Step 7: Commit**

```bash
git add Models.cs Services.cs verify-appearance-settings.ps1 verify-release.ps1
git commit -m "feat: persist appearance preferences"
```

---

### Task 2: Add Geometry, Motion, and Backdrop Foundations

**Files:**
- Create: `UiMotion.cs`
- Create: `BackdropService.cs`
- Modify: `Theme.cs`
- Modify: `Services.cs`
- Modify: `DESIGN.md`
- Modify: `LumaDeck.csproj`
- Modify: `build-exe.cmd`
- Create: `verify-optical-ui-foundation.ps1`
- Modify: `verify-ui-consistency.ps1`
- Modify: `verify-release.ps1`

**Interfaces:**
- Consumes: `AppSettings.EnableVisualEffects`
- Produces: `MotionPolicy.For(AppSettings) : MotionPolicy`
- Produces: `MotionPolicy.AnimationsEnabled : bool`
- Produces: `TransparencyPolicy.IsEnabled(AppSettings) : bool`
- Produces: `BackdropService.Apply(Window, BackdropKind, bool) : bool`
- Produces: `Theme.ControlRadius() == new CornerRadius(6)`

- [ ] **Step 1: Write the failing foundation probe**

Create `verify-optical-ui-foundation.ps1`:

```powershell
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$theme = Get-Content -LiteralPath (Join-Path $root "Theme.cs") -Raw
$motion = Test-Path (Join-Path $root "UiMotion.cs")
$backdrop = Test-Path (Join-Path $root "BackdropService.cs")
$design = Get-Content -LiteralPath (Join-Path $root "DESIGN.md") -Raw
$failures = New-Object System.Collections.Generic.List[string]

if (-not $motion) { $failures.Add("UiMotion.cs is missing.") }
if (-not $backdrop) { $failures.Add("BackdropService.cs is missing.") }
if ($theme -notmatch 'ControlRadius\s*\(\s*\).*?new\s+CornerRadius\s*\(\s*6\s*\)') {
    $failures.Add("Control radius is not 6px.")
}
foreach ($token in @("PressMilliseconds = 60", "HoverMilliseconds = 83",
    "StatusMilliseconds = 120", "TransitionMilliseconds = 167",
    "SuccessHoldMilliseconds = 1200")) {
    if (-not (Test-Path (Join-Path $root "UiMotion.cs")) -or
        (Get-Content (Join-Path $root "UiMotion.cs") -Raw) -notmatch [regex]::Escape($token)) {
        $failures.Add("Missing motion token: $token")
    }
}
if ($design -notmatch 'control:\s*"6px"') { $failures.Add("DESIGN.md does not document 6px controls.") }
if ($failures.Count -gt 0) {
    $failures | ForEach-Object { Write-Host " - $_" }
    exit 1
}
Write-Host "PASS compact optical foundations are present."
```

- [ ] **Step 2: Run the foundation probe and verify it fails**

Run:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-optical-ui-foundation.ps1
```

Expected: exit `1` because both new files and the 6-pixel token are missing.

- [ ] **Step 3: Create the motion policy**

Create `UiMotion.cs`:

```csharp
using System.Windows;

namespace LumaDeckApp
{
    internal sealed class MotionPolicy
    {
        internal const int PressMilliseconds = 60;
        internal const int HoverMilliseconds = 83;
        internal const int StatusMilliseconds = 120;
        internal const int TransitionMilliseconds = 167;
        internal const int SuccessHoldMilliseconds = 1200;

        private MotionPolicy(bool animationsEnabled)
        {
            AnimationsEnabled = animationsEnabled;
        }

        internal bool AnimationsEnabled { get; private set; }

        internal static MotionPolicy For(AppSettings settings)
        {
            var userEnabled = settings == null || settings.EnableVisualEffects;
            return new MotionPolicy(
                userEnabled &&
                SystemParameters.ClientAreaAnimation &&
                !SystemParameters.HighContrast);
        }
    }

    internal static class TransparencyPolicy
    {
        internal static bool IsEnabled(AppSettings settings)
        {
            var userEnabled = settings == null || settings.EnableVisualEffects;
            return userEnabled &&
                SystemTheme.TransparencyEffectsEnabled &&
                !SystemParameters.HighContrast;
        }
    }
}
```

- [ ] **Step 4: Create the guarded DWM adapter**

Create `BackdropService.cs` with:

```csharp
using System;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;

namespace LumaDeckApp
{
    internal enum BackdropKind
    {
        MainWindow = 2,
        TransientWindow = 3
    }

    internal static class BackdropService
    {
        private const int DwmSystemBackdropType = 38;

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct OsVersionInfo
        {
            internal int Size;
            internal int Major;
            internal int Minor;
            internal int Build;
            internal int Platform;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)]
            internal string ServicePack;
        }

        [DllImport("dwmapi.dll")]
        private static extern int DwmSetWindowAttribute(
            IntPtr hwnd, int attribute, ref int value, int valueSize);

        [DllImport("ntdll.dll", CharSet = CharSet.Unicode)]
        private static extern int RtlGetVersion(ref OsVersionInfo version);

        internal static bool Apply(Window window, BackdropKind kind, bool effectsEnabled)
        {
            if (window == null || !effectsEnabled || SystemParameters.HighContrast ||
                !SupportsSystemBackdrops())
            {
                return false;
            }

            var handle = new WindowInteropHelper(window).Handle;
            if (handle == IntPtr.Zero)
            {
                return false;
            }

            try
            {
                var value = (int)kind;
                return DwmSetWindowAttribute(
                    handle,
                    DwmSystemBackdropType,
                    ref value,
                    Marshal.SizeOf(typeof(int))) == 0;
            }
            catch (DllNotFoundException)
            {
                return false;
            }
            catch (EntryPointNotFoundException)
            {
                return false;
            }
        }

        private static bool SupportsSystemBackdrops()
        {
            var version = new OsVersionInfo();
            version.Size = Marshal.SizeOf(typeof(OsVersionInfo));
            return RtlGetVersion(ref version) == 0 &&
                version.Major >= 10 &&
                version.Build >= 22000;
        }
    }
}
```

Call `Apply` only after `SourceInitialized`; a `false` result keeps the solid theme background.

In `SystemTheme`, add:

```csharp
internal static bool TransparencyEffectsEnabled { get; private set; }
```

Set it to `true` before registry reads, then read `EnableTransparency` from
`HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize`; value `0`
sets it to `false`. Do not write that registry value.

- [ ] **Step 5: Change geometry tokens and motion-aware button feedback**

Change `Theme.ControlRadius()` from `8` to `6`. Keep:

```csharp
internal static CornerRadius ContainerRadius() { return new CornerRadius(8); }
internal static CornerRadius WindowRadius() { return new CornerRadius(8); }
internal static CornerRadius IndicatorRadius() { return new CornerRadius(4); }
```

Update button/input/combo templates to consume `ControlRadius()`. Use template triggers for hover and pressed fill; do not animate layout dimensions.

Update `DESIGN.md` frontmatter:

```yaml
rounded:
  control: "6px"
  container: "8px"
  window: "8px"
  compact-indicator: "4px"
  pill: "999px"
```

Update the written shape rule to state that pills remain reserved for true read-only status chips.

- [ ] **Step 6: Include new production files in both build paths**

Add `UiMotion.cs` and `BackdropService.cs` to `LumaDeck.csproj` and `build-exe.cmd`.

- [ ] **Step 7: Update and run geometry/runtime tests**

Change `verify-ui-consistency.ps1` to require 6-pixel controls and 8-pixel containers/windows. Run:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-optical-ui-foundation.ps1
powershell -ExecutionPolicy Bypass -File .\verify-ui-consistency.ps1
powershell -STA -ExecutionPolicy Bypass -File .\verify-ui-runtime.ps1
```

Expected: all print `PASS`.

- [ ] **Step 8: Add the foundation probe to `verify-release.ps1` and commit**

```bash
git add UiMotion.cs BackdropService.cs Theme.cs Services.cs DESIGN.md LumaDeck.csproj build-exe.cmd verify-optical-ui-foundation.ps1 verify-ui-consistency.ps1 verify-release.ps1
git commit -m "feat: add compact optical UI foundations"
```

---

### Task 3: Merge Tray Commands Into the WPF Flyout

**Files:**
- Create: `AppCommands.cs`
- Modify: `TrayController.cs`
- Modify: `TrayFlyout.cs`
- Modify: `Program.cs`
- Delete: `TrayMenu.cs`
- Modify: `LumaDeck.csproj`
- Modify: `build-exe.cmd`
- Create: `verify-tray-command-routing.ps1`
- Modify: `verify-tray-behavior.ps1`
- Modify: `verify-source-layout.ps1`
- Replace: `verify-tray-menu-rendering.ps1`
- Replace: `verify-tray-menu-invocation.ps1`
- Modify: `verify-release.ps1`

**Interfaces:**
- Produces: `AppCommandRegistry.Register(AppCommandId, string, Action)`
- Produces: `AppCommandRegistry.Execute(AppCommandId)`
- Produces: `TrayFlyoutWindow.ShowNearWorkAreaCorner(bool openCommands)`
- Consumes: `IProductNavigator.Show(ProductPage)`
- Consumes: existing `NotifyIcon.MouseClick`.

- [ ] **Step 1: Write the failing tray-routing probe**

Create `verify-tray-command-routing.ps1`:

```powershell
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$commands = Test-Path (Join-Path $root "AppCommands.cs")
$controller = Get-Content -LiteralPath (Join-Path $root "TrayController.cs") -Raw
$flyout = Get-Content -LiteralPath (Join-Path $root "TrayFlyout.cs") -Raw
$failures = New-Object System.Collections.Generic.List[string]

if (-not $commands) { $failures.Add("AppCommands.cs is missing.") }
if ($controller -match 'ContextMenuStrip') { $failures.Add("Native ContextMenuStrip remains in the normal tray path.") }
if ($controller -notmatch 'MouseButtons\.Right.*?ShowStatusFlyoutCore\s*\(\s*true\s*\)') {
    $failures.Add("Right click does not open the shared flyout command state.")
}
if ($controller -notmatch 'MouseButtons\.Left.*?ShowStatusFlyoutCore\s*\(\s*false\s*\)') {
    $failures.Add("Left click does not open the shared flyout brightness state.")
}
if ($flyout -notmatch 'ShowNearWorkAreaCorner\s*\(\s*bool\s+openCommands\s*\)') {
    $failures.Add("TrayFlyoutWindow lacks the merged openCommands entry point.")
}
if ($failures.Count -gt 0) {
    $failures | ForEach-Object { Write-Host " - $_" }
    exit 1
}
Write-Host "PASS tray clicks share the WPF flyout and command registry."
```

- [ ] **Step 2: Run the tray-routing probe and verify it fails**

Run:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-tray-command-routing.ps1
```

Expected: exit `1` because the native context menu still exists.

- [ ] **Step 3: Create the command and navigation contracts**

Create `AppCommands.cs`:

```csharp
using System;
using System.Collections.Generic;

namespace LumaDeckApp
{
    internal enum ProductPage { Displays, QuickBrightness, Settings, About }
    internal enum AppCommandId { OpenPanel, RefreshDisplays, OpenSettings, OpenLogs, CopyDiagnostics, Exit }

    internal interface IProductNavigator
    {
        void Show(ProductPage page);
    }

    internal interface IDisplayRefreshTarget
    {
        void RefreshDisplays();
    }

    internal sealed class AppCommand
    {
        internal AppCommand(AppCommandId id, string labelKey, Action execute)
        {
            Id = id;
            LabelKey = labelKey;
            Execute = execute;
        }

        internal AppCommandId Id { get; private set; }
        internal string LabelKey { get; private set; }
        internal Action Execute { get; private set; }
    }

    internal sealed class AppCommandRegistry
    {
        private readonly Dictionary<AppCommandId, AppCommand> commands =
            new Dictionary<AppCommandId, AppCommand>();

        internal void Register(AppCommandId id, string labelKey, Action execute)
        {
            commands[id] = new AppCommand(id, labelKey, execute);
        }

        internal AppCommand Get(AppCommandId id) { return commands[id]; }
        internal void Execute(AppCommandId id) { commands[id].Execute(); }
    }
}
```

- [ ] **Step 4: Register commands once in `TrayController`**

Add one `AppCommandRegistry` field. Register:

```csharp
commands.Register(AppCommandId.OpenPanel, "open_full_panel", delegate { OpenProductPage(ProductPage.Displays); });
commands.Register(AppCommandId.RefreshDisplays, "refresh", RefreshDisplays);
commands.Register(AppCommandId.OpenSettings, "settings", delegate { OpenProductPage(ProductPage.Settings); });
commands.Register(AppCommandId.OpenLogs, "open_log", OpenLog);
commands.Register(AppCommandId.Exit, "exit", Exit);
```

Keep `OpenProductPage` temporarily routing to existing windows until Task 4.

- [ ] **Step 5: Replace the native context menu with the merged flyout path**

Remove `notifyIcon.ContextMenuStrip`, `BuildNativeTrayMenu`, palette application, and rounded-region methods.

Replace tray click routing with:

```csharp
private void OnTrayMouseClick(object sender, Forms.MouseEventArgs e)
{
    if (e.Button == Forms.MouseButtons.Left)
    {
        Dispatch(delegate { ShowStatusFlyoutCore(false); });
    }
    else if (e.Button == Forms.MouseButtons.Right)
    {
        Dispatch(delegate { ShowStatusFlyoutCore(true); });
    }
}
```

Change the flyout entry point:

```csharp
private void ShowStatusFlyoutCore(bool openCommands)
{
    if (flyout == null)
    {
        flyout = new TrayFlyoutWindow(
            commands, settings, snapshotService, commandScheduler);
    }
    flyout.ShowNearWorkAreaCorner(openCommands);
}
```

- [ ] **Step 6: Build the WPF overflow menu**

In `TrayFlyoutWindow`, add one header overflow button and one `ContextMenu` using `AppCommandRegistry`. Add commands in this order:

```csharp
AppCommandId.OpenPanel,
AppCommandId.RefreshDisplays,
AppCommandId.OpenSettings,
AppCommandId.Exit
```

`ShowNearWorkAreaCorner(true)` shows the window first and opens this menu after `DispatcherPriority.Loaded`. `false` leaves it closed.

- [ ] **Step 7: Retire native menu source and verification**

Delete `TrayMenu.cs` and remove it from both build source lists.

Repurpose:

- `--verify-tray-menu` as a backward-compatible alias for `--verify-tray-commands`;
- `verify-tray-menu-rendering.ps1` to render the WPF command menu offscreen;
- `verify-tray-menu-invocation.ps1` to invoke registry commands through the existing verification entry point without pointer control.

Update `verify-source-layout.ps1` to require `AppCommands.cs` and prohibit production references to `TrayMenuRenderer` and `ContextMenuStrip`.

- [ ] **Step 8: Run tray and source verification**

Run:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-tray-command-routing.ps1
powershell -ExecutionPolicy Bypass -File .\verify-source-layout.ps1
powershell -ExecutionPolicy Bypass -File .\verify-tray-behavior.ps1
powershell -ExecutionPolicy Bypass -File .\verify-tray-menu-rendering.ps1
```

Expected: all print `PASS`; no visible tray surface opens.

- [ ] **Step 9: Commit**

```bash
git add AppCommands.cs TrayController.cs TrayFlyout.cs Program.cs LumaDeck.csproj build-exe.cmd verify-tray-command-routing.ps1 verify-tray-behavior.ps1 verify-source-layout.ps1 verify-tray-menu-rendering.ps1 verify-tray-menu-invocation.ps1 verify-release.ps1
git rm TrayMenu.cs
git commit -m "feat: merge tray commands into quick controls"
```

---

### Task 4: Build the Single Product Shell and Extract Displays

**Files:**
- Create: `ProductShellWindow.cs`
- Create: `DisplaysPage.cs`
- Modify: `TrayController.cs`
- Modify: `Program.cs`
- Delete: `LumaDeckWindow.cs`
- Modify: `LumaDeck.csproj`
- Modify: `build-exe.cmd`
- Create: `verify-product-shell.ps1`
- Modify: `verify-monitor-row-identity.ps1`
- Modify: `verify-static-ui-render.ps1`
- Modify: `verify-release.ps1`

**Interfaces:**
- Produces: `ProductShellWindow.ShowPage(ProductPage)`
- Produces: `DisplaysPage.RefreshDisplays()`
- Produces: `DisplaysPage.UpdateSettings(AppSettings)`
- Consumes: shared snapshot service and command scheduler.

- [ ] **Step 1: Write the failing product-shell probe**

Create `verify-product-shell.ps1`:

```powershell
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$required = @("ProductShellWindow.cs", "DisplaysPage.cs")
$failures = New-Object System.Collections.Generic.List[string]
foreach ($file in $required) {
    if (-not (Test-Path (Join-Path $root $file))) { $failures.Add("$file is missing.") }
}
if (Test-Path (Join-Path $root "ProductShellWindow.cs")) {
    $shell = Get-Content (Join-Path $root "ProductShellWindow.cs") -Raw
    foreach ($pattern in @(
        'class\s+ProductShellWindow\s*:\s*Window',
        'ShowPage\s*\(\s*ProductPage\s+page\s*\)',
        'Dictionary<ProductPage,\s*IProductPage>',
        'Width\s*=\s*154',
        'BackdropService\.Apply'
    )) {
        if ($shell -notmatch $pattern) { $failures.Add("ProductShellWindow.cs is missing $pattern") }
    }
}
if (Test-Path (Join-Path $root "DisplaysPage.cs")) {
    $page = Get-Content (Join-Path $root "DisplaysPage.cs") -Raw
    foreach ($pattern in @(
        'class\s+DisplaysPage',
        'MonitorSnapshotService',
        'MonitorCommandScheduler',
        'RefreshDisplays\s*\(',
        'UpdateSnapshot\s*\(',
        'HasPendingWrite'
    )) {
        if ($page -notmatch $pattern) { $failures.Add("DisplaysPage.cs is missing $pattern") }
    }
}
if ($failures.Count -gt 0) {
    $failures | ForEach-Object { Write-Host " - $_" }
    exit 1
}
Write-Host "PASS the single product shell owns the extracted Displays page."
```

- [ ] **Step 2: Run the product-shell probe and verify it fails**

Run:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-product-shell.ps1
```

Expected: exit `1` because both production files are missing.

- [ ] **Step 3: Define the shared page contract**

Add `using System.Windows;` beside the existing top-level `using` directives,
then add this interface inside the existing `LumaDeckApp` namespace:

```csharp
internal interface IProductPage : IDisposable
{
    ProductPage Id { get; }
    UIElement Element { get; }
    bool IsDirty { get; }
    void OnActivated();
    void Save();
    void Discard();
}
```

`DisplaysPage.IsDirty` returns `false`; `Save` and `Discard` are no-ops.

- [ ] **Step 4: Extract monitor presentation into `DisplaysPage`**

Create `DisplaysPage : UserControl, IProductPage, IDisplayRefreshTarget`.

Move these responsibilities from `LumaDeckWindow` without changing their algorithms:

- monitor snapshot generation and timeout handling;
- loading, empty, refresh-failure, and unavailable rows;
- dictionary-based monitor-row reconciliation;
- nested monitor control row and advanced disclosure;
- slider input, one-point steps, direct input, and scheduler callback handling;
- suppression of snapshot values while interacting or pending.

Use this constructor:

```csharp
internal DisplaysPage(
    AppSettings settings,
    MonitorSnapshotService snapshotService,
    MonitorCommandScheduler commandScheduler)
```

Expose:

```csharp
internal void RefreshDisplays();
internal void UpdateSettings(AppSettings updatedSettings);
```

The page root uses hairline-separated monitor sections rather than nested cards.

- [ ] **Step 5: Create `ProductShellWindow`**

Create:

```csharp
internal sealed class ProductShellWindow : Window, IProductNavigator
{
    private readonly Dictionary<ProductPage, IProductPage> pages;
    private readonly ContentControl pageHost;
    private readonly Grid overlayHost;
    private readonly ColumnDefinition navigationColumn;
    private readonly Dictionary<ProductPage, Button> navigationButtons;
    private readonly Dictionary<ProductPage, TextBlock> navigationLabels;
    private ProductPage activePage;

    internal ProductShellWindow(
        AppSettings settings,
        MonitorSnapshotService snapshotService,
        MonitorCommandScheduler commandScheduler,
        AppCommandRegistry commands)
    {
        MinWidth = 680;
        MinHeight = 460;
        Width = 820;
        Height = 560;
        WindowStyle = WindowStyle.None;
        AllowsTransparency = false;
        pages = new Dictionary<ProductPage, IProductPage>();
        pageHost = new ContentControl();
        overlayHost = new Grid();
        navigationColumn = new ColumnDefinition { Width = new GridLength(154) };
        navigationButtons = new Dictionary<ProductPage, Button>();
        navigationLabels = new Dictionary<ProductPage, TextBlock>();
        pages[ProductPage.Displays] =
            new DisplaysPage(settings, snapshotService, commandScheduler);
        Content = BuildShell();
        SourceInitialized += delegate
        {
            BackdropService.Apply(
                this,
                BackdropKind.MainWindow,
                TransparencyPolicy.IsEnabled(settings));
        };
    }

    public void Show(ProductPage page) { ShowPage(page); }
    internal void ShowPage(ProductPage page)
    {
        IProductPage target;
        if (!pages.TryGetValue(page, out target))
        {
            return;
        }

        activePage = page;
        pageHost.Content = target.Element;
        target.OnActivated();
        UpdateNavigationSelection(page);
    }
}
```

Build a 40-pixel title bar and 154-pixel navigation rail with `Displays`, `Quick brightness`, `Settings`, and `About`. Until Task 5 registers the remaining pages, render those three navigation buttons disabled.

Add:

```csharp
private void UpdateNavigationSelection(ProductPage page)
{
    foreach (var pair in navigationButtons)
    {
        pair.Value.Tag = pair.Key == page ? "Selected" : "Normal";
    }
}
```

On `SizeChanged`, set the navigation column to `56` pixels when
`ActualWidth < 720`; hide text labels and retain localized tooltips. Restore
`154` pixels at wider sizes.

- [ ] **Step 6: Route full-panel ownership through `TrayController`**

Replace separate `LumaDeckWindow` and `SettingsWindow` fields with:

```csharp
private ProductShellWindow productWindow;
```

Add:

```csharp
private void OpenProductPage(ProductPage page)
{
    if (productWindow == null)
    {
        productWindow = new ProductShellWindow(
            settings, snapshotService, commandScheduler, commands);
        productWindow.Closed += delegate { productWindow = null; };
    }
    productWindow.ShowPage(page);
    if (!productWindow.IsVisible) { productWindow.Show(); }
    productWindow.Activate();
}
```

Do not recreate the window on repeated commands.

- [ ] **Step 7: Remove the legacy full window after equivalence tests pass**

Update `verify-monitor-row-identity.ps1` to inspect `DisplaysPage.cs`. Update `verify-static-ui-render.ps1` and `--preview-panel` to render/open `ProductShellWindow` on the Displays page.

Remove `LumaDeckWindow.cs` from both build lists, then delete it.

- [ ] **Step 8: Run shell, monitor, and build verification**

Run:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-product-shell.ps1
powershell -ExecutionPolicy Bypass -File .\verify-monitor-row-identity.ps1
powershell -ExecutionPolicy Bypass -File .\verify-monitor-snapshot-service.ps1
powershell -ExecutionPolicy Bypass -File .\verify-monitor-command-scheduler.ps1
powershell -STA -ExecutionPolicy Bypass -File .\verify-static-ui-render.ps1
powershell -ExecutionPolicy Bypass -File .\verify-build-project.ps1
```

Expected: all print `PASS`.

- [ ] **Step 9: Commit**

```bash
git add ProductShellWindow.cs DisplaysPage.cs AppCommands.cs TrayController.cs Program.cs LumaDeck.csproj build-exe.cmd verify-product-shell.ps1 verify-monitor-row-identity.ps1 verify-static-ui-render.ps1 verify-release.ps1
git rm LumaDeckWindow.cs
git commit -m "feat: add the single product shell"
```

---

### Task 5: Add the Quick Brightness Page

**Files:**
- Create: `QuickBrightnessPage.cs`
- Modify: `ProductShellWindow.cs`
- Modify: `Services.cs`
- Modify: `LumaDeck.csproj`
- Modify: `build-exe.cmd`
- Create: `verify-quick-brightness-page.ps1`
- Modify: `verify-product-controls.ps1`
- Modify: `verify-release.ps1`

**Interfaces:**
- Produces: `QuickBrightnessPage.SettingsSaved : Action<AppSettings>`
- Produces: `QuickBrightnessPage.TryReadValues(out List<int>) : bool`
- Consumes: `SettingsService.NormalizeQuickBrightnessPresets`.

- [ ] **Step 1: Write the failing quick-page probe**

Create `verify-quick-brightness-page.ps1` that requires:

```powershell
$patterns = @(
    'class\s+QuickBrightnessPage',
    'TextBox\[\]\s+inputs\s*=\s*new\s+TextBox\[4\]',
    'TryReadValues\s*\(\s*out\s+List<int>\s+values\s*\)',
    'values\.Distinct\(\)\.Count\(\)\s*!=\s*4',
    'values\.Sort\(\)',
    'DefaultQuickBrightnessPresets',
    'SettingsService\.Save',
    'BuildPreview'
)
```

The script exits `1` if `QuickBrightnessPage.cs` is absent or any pattern is missing.

- [ ] **Step 2: Run the probe and verify it fails**

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-quick-brightness-page.ps1
```

Expected: exit `1` because the page is missing.

- [ ] **Step 3: Create the four-value editor**

Create `QuickBrightnessPage : UserControl, IProductPage`.

Declare:

```csharp
internal event Action<AppSettings> SettingsSaved;
```

Use four `Theme.BuildInputTextBox` instances with:

```csharp
MaxLength = 3;
Width = 48;
Height = 30;
```

Implement:

```csharp
private bool TryReadValues(out List<int> values)
{
    values = new List<int>();
    var valid = true;
    foreach (var input in inputs)
    {
        int value;
        var fieldValid = int.TryParse(input.Text, out value) &&
            value >= 0 && value <= 100;
        Theme.SetInputErrorState(input, !fieldValid);
        valid &= fieldValid;
        if (fieldValid) { values.Add(value); }
    }

    if (!valid || values.Distinct().Count() != 4)
    {
        SetStatus(Localizer.Get("quick_brightness_unique"), ThemeStatusKind.Error);
        return false;
    }

    values.Sort();
    return true;
}
```

Update the segmented preview after each valid text change. Keep numeric labels only.

- [ ] **Step 4: Implement dirty, save, discard, and restore behavior**

`IsDirty` compares current input text to the cloned settings values.

`Save()`:

```csharp
List<int> values;
if (!TryReadValues(out values)) { return; }
workingSettings.QuickBrightnessPresets = values;
SettingsService.Save(workingSettings);
originalSettings = workingSettings.Clone();
if (SettingsSaved != null) { SettingsSaved(originalSettings.Clone()); }
```

`Discard()` restores `originalSettings`. `Restore defaults` writes `25, 50, 75, 100` into the fields but remains dirty until Save.

- [ ] **Step 5: Register the page and propagate saved values**

Register `ProductPage.QuickBrightness` in `ProductShellWindow`. Route `SettingsSaved` to:

- replace `TrayController.settings`;
- call `DisplaysPage.UpdateSettings`;
- update mounted `BrightnessRow` quick rails;
- update the tray flyout on its next open without recreating active rows.

- [ ] **Step 6: Add localization**

Add exact keys in Chinese and English:

- `quick_brightness_page_title`
- `quick_brightness_page_detail`
- `quick_brightness_unique`
- `quick_brightness_preview`
- `save`
- `discard`
- `cancel`

- [ ] **Step 7: Include, verify, and commit**

Run:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-quick-brightness-page.ps1
powershell -ExecutionPolicy Bypass -File .\verify-product-controls.ps1
powershell -ExecutionPolicy Bypass -File .\verify-settings-resilience.ps1
```

Expected: all print `PASS`.

```bash
git add QuickBrightnessPage.cs ProductShellWindow.cs Services.cs LumaDeck.csproj build-exe.cmd verify-quick-brightness-page.ps1 verify-product-controls.ps1 verify-release.ps1
git commit -m "feat: add quick brightness editor"
```

---

### Task 6: Add Settings, About, and the Dirty-Page Guard

**Files:**
- Create: `SettingsPage.cs`
- Create: `AboutPage.cs`
- Modify: `ProductShellWindow.cs`
- Modify: `TrayController.cs`
- Modify: `Services.cs`
- Delete: `SettingsWindow.cs`
- Modify: `LumaDeck.csproj`
- Modify: `build-exe.cmd`
- Create: `verify-product-settings-pages.ps1`
- Modify: `verify-product-controls.ps1`
- Modify: `verify-settings-compatibility.ps1`
- Modify: `verify-release.ps1`

**Interfaces:**
- Produces: `SettingsPage.SettingsSaved : Action<AppSettings>`
- Produces: `ProductShellWindow.RequestPage(ProductPage)`
- Consumes: `AppThemePreference`, `MotionPolicy`, `AppCommandRegistry`.

- [ ] **Step 1: Write the failing settings-pages probe**

Create `verify-product-settings-pages.ps1` requiring:

```powershell
$requiredFiles = @("SettingsPage.cs", "AboutPage.cs")
$shellPatterns = @(
    'RequestPage\s*\(\s*ProductPage\s+page\s*\)',
    'ShowDirtyPageGuard',
    'Save.*Discard.*Cancel',
    'ProductPage\.Settings',
    'ProductPage\.About'
)
$settingsPatterns = @(
    'AppThemePreference\.System',
    'AppThemePreference\.Light',
    'AppThemePreference\.Dark',
    'EnableVisualEffects',
    'ShowStartupFlyout',
    'RefreshIntervalSeconds'
)
```

Exit `1` when any file or pattern is missing.

- [ ] **Step 2: Run the probe and verify it fails**

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-product-settings-pages.ps1
```

Expected: exit `1`.

- [ ] **Step 3: Create `SettingsPage`**

Build three divider-based groups:

- launch: `ShowStartupFlyout`;
- refresh: `RefreshIntervalSeconds`;
- appearance: `ThemePreference` and `EnableVisualEffects`.

Use the existing themed checkbox and combo box styles. Keep a clone of settings and expose Save/Discard through `IProductPage`.

Declare:

```csharp
internal event Action<AppSettings> SettingsSaved;
```

When saved, call:

```csharp
SettingsService.Save(workingSettings);
SystemTheme.ApplyPreference(workingSettings.ThemePreference);
if (SettingsSaved != null) { SettingsSaved(workingSettings.Clone()); }
```

Add `SystemTheme.ApplyPreference`:

```csharp
internal static void ApplyPreference(AppThemePreference preference)
{
    if (preference == AppThemePreference.Light)
    {
        SetVisualModeOverride(false);
    }
    else if (preference == AppThemePreference.Dark)
    {
        SetVisualModeOverride(true);
    }
    else
    {
        visualModeOverride = null;
        Initialize();
    }
    Theme.NotifyThemeChanged();
}
```

- [ ] **Step 4: Create `AboutPage`**

Use `Assembly.GetExecutingAssembly().GetName().Version` for the version.

Register the diagnostic command now that its implementation exists:

```csharp
commands.Register(
    AppCommandId.CopyDiagnostics,
    "copy_diagnostics",
    CopyDiagnostics);
```

Add to `TrayController`:

```csharp
private void CopyDiagnostics()
{
    var count = 0;
    var snapshot = snapshotService.LastSuccessfulSnapshot;
    if (snapshot != null)
    {
        foreach (var monitor in snapshot.Monitors)
        {
            if (monitor != null && monitor.CanControl)
            {
                count += 1;
            }
        }
    }

    var version = System.Reflection.Assembly
        .GetExecutingAssembly().GetName().Version;
    var summary = string.Join(Environment.NewLine, new[]
    {
        "LumaDeck " + version,
        "Windows " + Environment.OSVersion.Version,
        "Theme " + settings.ThemePreference,
        "ControllableMonitors " + count,
        "LogPath " + Logger.LogPath
    });
    System.Windows.Clipboard.SetText(summary);
}
```

Wire:

```csharp
commands.Execute(AppCommandId.OpenLogs);
commands.Execute(AppCommandId.CopyDiagnostics);
```

Copy diagnostics must put a redacted text summary on the clipboard containing product version, Windows version, current theme mode, monitor count, and log path. It must exclude monitor IDs and raw hardware error text.

- [ ] **Step 5: Add the in-shell dirty-page guard**

In `ProductShellWindow.RequestPage`:

```csharp
private void RequestPage(ProductPage page)
{
    var current = pages[activePage];
    if (!current.IsDirty)
    {
        ShowPage(page);
        return;
    }
    ShowDirtyPageGuard(current, page);
}
```

`ShowDirtyPageGuard` overlays one in-window band with Save, Discard, and Cancel:

- Save calls `current.Save()` and navigates only if `IsDirty` becomes false;
- Discard calls `current.Discard()` and navigates;
- Cancel removes the overlay and keeps the current page.

Do not use `MessageBox`.

Use this control flow:

```csharp
private Border activeGuard;

private void ShowDirtyPageGuard(IProductPage current, ProductPage requested)
{
    if (activeGuard != null)
    {
        return;
    }

    var actions = new StackPanel
    {
        Orientation = Orientation.Horizontal,
        HorizontalAlignment = HorizontalAlignment.Right
    };
    var save = Theme.BuildPrimaryButton(Localizer.Get("save"));
    var discard = Theme.BuildSecondaryButton(Localizer.Get("discard"));
    var cancel = Theme.BuildSecondaryButton(Localizer.Get("cancel"));
    actions.Children.Add(cancel);
    actions.Children.Add(discard);
    actions.Children.Add(save);

    activeGuard = new Border
    {
        Background = Theme.SurfaceBrush(),
        BorderBrush = Theme.BorderBrush(),
        BorderThickness = new Thickness(1),
        CornerRadius = Theme.ContainerRadius(),
        Padding = new Thickness(16),
        Child = actions,
        HorizontalAlignment = HorizontalAlignment.Center,
        VerticalAlignment = VerticalAlignment.Center
    };
    overlayHost.Children.Add(activeGuard);

    cancel.Click += delegate { RemoveDirtyPageGuard(); };
    discard.Click += delegate
    {
        current.Discard();
        RemoveDirtyPageGuard();
        ShowPage(requested);
    };
    save.Click += delegate
    {
        current.Save();
        if (!current.IsDirty)
        {
            RemoveDirtyPageGuard();
            ShowPage(requested);
        }
    };
}

private void RemoveDirtyPageGuard()
{
    if (activeGuard == null)
    {
        return;
    }
    overlayHost.Children.Remove(activeGuard);
    activeGuard = null;
}
```

- [ ] **Step 6: Register pages and retire `SettingsWindow`**

Register Settings and About. Change `OpenSettings` to:

```csharp
OpenProductPage(ProductPage.Settings);
```

Remove `SettingsWindow.cs` from both build paths and delete it only after compatibility tests pass.

- [ ] **Step 7: Reapply theme without rebuilding monitor rows**

Add to `Theme`:

```csharp
internal static event EventHandler ThemeChanged;

internal static void NotifyThemeChanged()
{
    var handler = ThemeChanged;
    if (handler != null)
    {
        handler(null, EventArgs.Empty);
    }
}
```

Product shell, page roots, and tray flyout subscribe on construction and
unsubscribe on disposal. Their handlers update existing brush properties on
the dispatcher. Assert that `DisplaysPage` does not clear its row dictionary
on theme changes.

- [ ] **Step 8: Run settings/page verification**

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-product-settings-pages.ps1
powershell -ExecutionPolicy Bypass -File .\verify-appearance-settings.ps1
powershell -ExecutionPolicy Bypass -File .\verify-settings-compatibility.ps1
powershell -ExecutionPolicy Bypass -File .\verify-settings-resilience.ps1
powershell -ExecutionPolicy Bypass -File .\verify-product-controls.ps1
```

Expected: all print `PASS`.

- [ ] **Step 9: Commit**

```bash
git add SettingsPage.cs AboutPage.cs ProductShellWindow.cs TrayController.cs Services.cs LumaDeck.csproj build-exe.cmd verify-product-settings-pages.ps1 verify-product-controls.ps1 verify-settings-compatibility.ps1 verify-release.ps1
git rm SettingsWindow.cs
git commit -m "feat: consolidate settings into product shell"
```

---

### Task 7: Add Real Optical Write Feedback and Tray Icon States

**Files:**
- Create: `OpticalSignal.cs`
- Create: `TrayIconStateController.cs`
- Modify: `TrayFlyoutRows.cs`
- Modify: `DisplaysPage.cs`
- Modify: `TrayFlyout.cs`
- Modify: `TrayController.cs`
- Modify: `Theme.cs`
- Modify: `Icons.cs`
- Create: `assets/lumen-tray-writing.ico`
- Create: `assets/lumen-tray-unavailable.ico`
- Modify: `LumaDeck.csproj`
- Modify: `build-exe.cmd`
- Create: `verify-optical-signal.ps1`
- Modify: `verify-icon-assets.ps1`
- Modify: `verify-release.ps1`

**Interfaces:**
- Produces: `OpticalSignal.Set(ControlWriteState, Exception)`
- Produces: `TrayIconStateController.SetPending(string, bool)`
- Produces: `TrayIconStateController.SetControllableCount(int)`
- Consumes: real `MonitorCommandScheduler` completion callbacks.

- [ ] **Step 1: Write the failing optical-signal probe**

Create `verify-optical-signal.ps1` requiring:

```powershell
$opticalPatterns = @(
    'class\s+OpticalSignal',
    'MotionPolicy\.TransitionMilliseconds',
    'MotionPolicy\.SuccessHoldMilliseconds',
    'ControlWriteState\.Pending',
    'ControlWriteState\.Succeeded',
    'ControlWriteState\.Failed',
    'DispatcherTimer'
)
$rowPatterns = @(
    'opticalSignal\.Set\(ControlWriteState\.Pending',
    'opticalSignal\.Set\(ControlWriteState\.Succeeded',
    'opticalSignal\.Set\(ControlWriteState\.Failed'
)
$trayPatterns = @(
    'class\s+TrayIconStateController',
    'SetPending\s*\(\s*string\s+deviceKey\s*,\s*bool\s+pending',
    'SetControllableCount\s*\(\s*int\s+count'
)
```

Also fail if a success transition is triggered by a standalone delay instead of the scheduler completion path.

- [ ] **Step 2: Run the probe and verify it fails**

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-optical-signal.ps1
```

Expected: exit `1`.

- [ ] **Step 3: Create the shared optical state controller**

Create `OpticalSignal` with constructor dependencies:

```csharp
internal OpticalSignal(
    Border signalLine,
    TextBlock valueText,
    TextBlock stateText,
    MotionPolicy motion)
```

Implement:

```csharp
internal void Set(ControlWriteState state, Exception error)
{
    successTimer.Stop();
    if (state == ControlWriteState.Idle)
    {
        stateText.Text = string.Empty;
        ApplyNeutral();
        return;
    }
    if (state == ControlWriteState.Pending)
    {
        stateText.Text = Localizer.Get("writing_device");
        ApplyAccent(true);
        return;
    }
    if (state == ControlWriteState.Failed)
    {
        stateText.Text = Localizer.Get("control_update_failed");
        stateText.ToolTip = error == null ? null : error.Message;
        ApplyError();
        return;
    }
    if (state != ControlWriteState.Succeeded)
    {
        return;
    }
    stateText.Text = Localizer.Get("device_synced");
    ApplyAccent(false);
    successTimer.Interval = TimeSpan.FromMilliseconds(
        MotionPolicy.SuccessHoldMilliseconds);
    successTimer.Start();
}
```

The timer only removes success feedback. It never creates success; only the scheduler callback calls the idle/success path.

Extend the existing enum to:

```csharp
internal enum ControlWriteState
{
    Idle,
    Pending,
    Succeeded,
    Failed
}
```

- [ ] **Step 4: Connect real write callbacks**

In tray and display rows:

- call `opticalSignal.Set(Pending, null)` immediately after local value update;
- call `trayIconState.SetPending(DeviceKey, true)` when queuing;
- call `SetPending(DeviceKey, false)` in the matching completion callback;
- call `opticalSignal.Set(Succeeded, null)` only when `error == null`;
- call `opticalSignal.Set(Failed, error)` for non-superseded failures.

Superseded writes leave the visual pending if a newer generation exists.

- [ ] **Step 5: Build the compact segmented rail**

Replace four separated quick-value buttons with one `UniformGrid` inside one 6-pixel border. Use one-pixel separators and a two-pixel accent underline on the selected value. Do not fill all selected controls with saturated accent.

- [ ] **Step 6: Add three static tray icon states**

Generate explicit 16, 20, 24, 32, 48, 64, 128, and 256-pixel frames for:

- `lumen-tray.ico`;
- `lumen-tray-writing.ico`;
- `lumen-tray-unavailable.ico`.

Embed both state icons in `LumaDeck.csproj`:

```xml
<EmbeddedResource Include="assets\lumen-tray-writing.ico">
  <LogicalName>LumaDeckApp.assets.lumen-tray-writing.ico</LogicalName>
</EmbeddedResource>
<EmbeddedResource Include="assets\lumen-tray-unavailable.ico">
  <LogicalName>LumaDeckApp.assets.lumen-tray-unavailable.ico</LogicalName>
</EmbeddedResource>
```

Add matching `/resource:` arguments to `build-exe.cmd`. Load all three icons
through named manifest resources in `Icons.cs`; do not depend on the current
working directory.

`TrayIconStateController` maintains a `HashSet<string>` of pending device keys and a controllable count. Select:

```csharp
pendingDeviceKeys.Count > 0 ? TrayIconState.Writing :
controllableCount == 0 ? TrayIconState.Unavailable :
TrayIconState.Idle
```

Rate-limit actual `NotifyIcon.Icon` swaps to one per 83 milliseconds and dispose replaced `Icon` instances owned by the controller.

- [ ] **Step 7: Apply backdrop and entrance motion to the tray flyout**

After source initialization:

```csharp
BackdropService.Apply(
    this,
    BackdropKind.TransientWindow,
    TransparencyPolicy.IsEnabled(settings));
```

When motion is enabled, animate opacity and a 7-pixel transform for 167 milliseconds. When disabled, set final values before showing.

- [ ] **Step 8: Verify optical and icon behavior**

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-optical-signal.ps1
powershell -ExecutionPolicy Bypass -File .\verify-icon-assets.ps1
powershell -ExecutionPolicy Bypass -File .\verify-monitor-command-scheduler.ps1
powershell -ExecutionPolicy Bypass -File .\verify-monitor-row-identity.ps1
```

Expected: all print `PASS`.

- [ ] **Step 9: Commit**

```bash
git add OpticalSignal.cs TrayIconStateController.cs TrayFlyoutRows.cs DisplaysPage.cs TrayFlyout.cs TrayController.cs Theme.cs Icons.cs assets/lumen-tray-writing.ico assets/lumen-tray-unavailable.ico LumaDeck.csproj build-exe.cmd verify-optical-signal.ps1 verify-icon-assets.ps1 verify-release.ps1
git commit -m "feat: add optical brightness feedback"
```

---

### Task 8: Verify Accessibility, Scaling, and Static Rendering

**Files:**
- Create: `verify-product-shell-accessibility.ps1`
- Modify: `verify-ui-runtime.ps1`
- Modify: `verify-static-ui-render.ps1`
- Modify: `verify-visual-regression.ps1`
- Modify: `Program.cs`
- Modify: `ProductShellWindow.cs`
- Modify: `TrayFlyout.cs`
- Modify: `DisplaysPage.cs`
- Modify: `QuickBrightnessPage.cs`
- Modify: `SettingsPage.cs`
- Modify: `AboutPage.cs`
- Modify: `verify-release.ps1`

**Interfaces:**
- Produces: offscreen render commands for every product page and theme.
- Consumes: WPF `AutomationProperties`, high contrast, reduced motion, and DPI transforms.

- [ ] **Step 1: Write the failing accessibility probe**

Create `verify-product-shell-accessibility.ps1` that checks:

```powershell
$requiredAutomationNames = @(
    "open_full_panel", "refresh", "settings", "exit",
    "brightness", "brightness_down", "brightness_up"
)
$requiredPatterns = @(
    'AutomationProperties\.SetName',
    'SystemParameters\.HighContrast',
    'SystemParameters\.ClientAreaAnimation',
    'KeyboardNavigation\.TabNavigation',
    'FocusVisualStyle',
    'TextTrimming\.CharacterEllipsis'
)
```

Inspect all page and flyout source files. Fail when an icon-only command lacks a localized automation name or tooltip.

- [ ] **Step 2: Run the accessibility probe and verify it fails**

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-product-shell-accessibility.ps1
```

Expected: exit `1` until all new controls expose names and focus.

- [ ] **Step 3: Add keyboard and automation metadata**

For every icon-only button:

```csharp
ToolTip = Localizer.Get(labelKey);
AutomationProperties.SetName(button, Localizer.Get(labelKey));
```

For every monitor slider:

```csharp
AutomationProperties.SetName(
    slider,
    Localizer.Format("brightness_for_monitor", monitor.Name));
```

Set logical tab order: monitor identity, numeric input, slider, decrement, increment, quick values, disclosure.

- [ ] **Step 4: Add deterministic offscreen preview arguments**

Extend `Program.cs` with:

```text
--preview-page displays|quick|settings|about
--visual-theme-light
--visual-theme-dark
--visual-scale 100|150|200
```

These arguments open only when an interactive preview command is explicitly used. Static render scripts instantiate controls offscreen without moving focus or input.

- [ ] **Step 5: Expand static rendering**

Update `verify-static-ui-render.ps1` to render:

- tray flyout, normal and command-open states;
- Displays, Quick brightness, Settings, and About;
- light and dark palettes;
- 100, 150, and 200 percent layout scales;
- loading, no-display, unavailable, timeout, pending, and failure states.

Assert:

- rendered bitmap contains non-background pixels;
- content bounds stay inside the target bitmap;
- no text element reports negative or zero desired size;
- no control overlaps the title bar or navigation rail;
- no page introduces a second broad shadow.

- [ ] **Step 6: Preserve explicit GUI permission**

Keep `verify-visual-regression.ps1` behind `-InteractiveGui`. Remove any pointer or keyboard automation from it. It may open the requested preview window and capture it by window handle only.

- [ ] **Step 7: Run accessibility and rendering verification**

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-product-shell-accessibility.ps1
powershell -STA -ExecutionPolicy Bypass -File .\verify-ui-runtime.ps1
powershell -STA -ExecutionPolicy Bypass -File .\verify-static-ui-render.ps1
powershell -ExecutionPolicy Bypass -File .\verify-script-safety.ps1
```

Expected: all print `PASS`; no visible windows or input control occurs.

- [ ] **Step 8: Commit**

```bash
git add verify-product-shell-accessibility.ps1 verify-ui-runtime.ps1 verify-static-ui-render.ps1 verify-visual-regression.ps1 Program.cs ProductShellWindow.cs TrayFlyout.cs DisplaysPage.cs QuickBrightnessPage.cs SettingsPage.cs AboutPage.cs verify-release.ps1
git commit -m "test: cover product shell accessibility"
```

---

### Task 9: Update Product Documentation and Run the Full Release Gate

**Files:**
- Modify: `PRODUCT.md`
- Modify: `DESIGN.md`
- Modify: `README.md`
- Modify: `docs/COMPLETION_AUDIT.md`
- Modify: `docs/SELF_AUDIT_AND_PLAN.md`
- Modify: `verify-release.ps1`

**Interfaces:**
- Consumes: every production and verification deliverable from Tasks 1 through 8.
- Produces: one documented product behavior and one non-interactive release command.

- [ ] **Step 1: Update product behavior documentation**

Document:

- left click opens quick brightness;
- right click opens the same flyout with commands;
- the full product window owns Displays, Quick brightness, Settings, and About;
- settings no longer open a separate window;
- System, Light, and Dark preferences;
- local-only diagnostics and no pointer-control default;
- the 8/6/4/circle geometry rule and exact motion timings.

Remove historical statements that require `TrayMenuRenderer`, named profiles, or `SettingsWindow`.

- [ ] **Step 2: Confirm all new probes are in `verify-release.ps1`**

The non-interactive gate must invoke:

```text
verify-appearance-settings.ps1
verify-optical-ui-foundation.ps1
verify-tray-command-routing.ps1
verify-product-shell.ps1
verify-quick-brightness-page.ps1
verify-product-settings-pages.ps1
verify-optical-signal.ps1
verify-product-shell-accessibility.ps1
```

- [ ] **Step 3: Run focused regression checks**

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-monitor-command-scheduler.ps1
powershell -ExecutionPolicy Bypass -File .\verify-monitor-snapshot-service.ps1
powershell -ExecutionPolicy Bypass -File .\verify-monitor-row-identity.ps1
powershell -ExecutionPolicy Bypass -File .\verify-monitor-timeout.ps1
powershell -ExecutionPolicy Bypass -File .\verify-settings-resilience.ps1
powershell -ExecutionPolicy Bypass -File .\verify-tray-behavior.ps1
```

Expected: all print `PASS`.

- [ ] **Step 4: Run the full non-interactive release gate**

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-release.ps1
```

Expected final line:

```text
PASS release verification completed.
```

Confirm afterward:

```powershell
@(Get-Process LumaDeck -ErrorAction SilentlyContinue).Count
```

Expected: `0`.

- [ ] **Step 5: Perform visual acceptance only with explicit permission**

After the user grants current permission:

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-release.ps1 -InteractiveGui
```

Do not run `verify-real-hardware-acceptance.ps1` unless the user separately authorizes real brightness changes.

- [ ] **Step 6: Commit**

```bash
git add PRODUCT.md DESIGN.md README.md docs/COMPLETION_AUDIT.md docs/SELF_AUDIT_AND_PLAN.md verify-release.ps1
git commit -m "docs: document compact optical product shell"
```

- [ ] **Step 7: Request final code review**

Invoke `superpowers:requesting-code-review` against the complete task range. Resolve release-blocking findings, rerun `verify-release.ps1`, and record the final evidence in `docs/COMPLETION_AUDIT.md`.

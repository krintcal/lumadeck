param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$controller = Get-Content -LiteralPath (Join-Path $root "TrayController.cs") -Raw
$flyout = Get-Content -LiteralPath (Join-Path $root "TrayFlyout.cs") -Raw
$failures = New-Object System.Collections.Generic.List[string]

if ($controller -notmatch 'MouseButtons\.Left[\s\S]*?ToggleStatusFlyoutCore\s*\(\s*\)') {
    $failures.Add("Left click must dispatch the deterministic toggle path.")
}
if ($controller -notmatch 'notifyIcon\.MouseDown\s*\+=\s*OnTrayMouseDown' -or
    $controller -notmatch '(?s)OnTrayMouseDown\s*\(.*?Dispatch\s*\(.*?CancelPendingDeactivatedClose\s*\(\s*\)') {
    $failures.Add("Tray mouse-down must cancel an existing pending deactivation before click routing.")
}
if ($controller -notmatch '(?s)ToggleStatusFlyoutCore\s*\(\s*\).*?HasPendingDeactivatedClose.*?CancelPendingDeactivatedClose\s*\(\s*\).*?flyout\.Close\s*\(\s*\).*?ShowStatusFlyoutCore\s*\(\s*false\s*\)') {
    $failures.Add("Toggle must close a visible or pending-deactivation flyout before considering a new show.")
}
if ($controller -notmatch '(?s)ShowStatusFlyoutCore\s*\(\s*bool\s+openCommands\s*\).*?CancelPendingDeactivatedClose\s*\(\s*\).*?ShowNearWorkAreaCorner\s*\(\s*openCommands\s*\)') {
    $failures.Add("Right-click/show routing must cancel a pending deactivation close before opening commands.")
}
if ($flyout -notmatch 'internal\s+bool\s+HasPendingDeactivatedClose') {
    $failures.Add("TrayFlyoutWindow must expose pending deactivation state to the controller.")
}
if ($flyout -notmatch 'internal\s+void\s+CancelPendingDeactivatedClose\s*\(\s*\)') {
    $failures.Add("TrayFlyoutWindow must expose cancellation of a pending deactivation close.")
}
if ($flyout -notmatch 'internal\s+void\s+ScheduleDeactivatedClose\s*\(\s*\)') {
    $failures.Add("TrayFlyoutWindow must schedule, rather than synchronously perform, deactivation close.")
}
if ($flyout -notmatch 'deactivationCloseGeneration' -or
    $flyout -notmatch 'DispatcherTimer') {
    $failures.Add("Delayed deactivation close must be generation-guarded and dispatcher-owned.")
}

if ($failures.Count -gt 0) {
    Write-Host "FAIL tray toggle lifecycle verification failed:"
    foreach ($failure in $failures) {
        Write-Host " - $failure"
    }
    exit 1
}

$diagnostics = Join-Path $root "runtime\diagnostics"
New-Item -ItemType Directory -Path $diagnostics -Force | Out-Null
$csc = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (-not (Test-Path -LiteralPath $csc)) {
    $csc = "C:\Windows\Microsoft.NET\Framework\v4.0.30319\csc.exe"
}
$wpf = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\WPF"
if (-not (Test-Path -LiteralPath (Join-Path $wpf "PresentationCore.dll"))) {
    $wpf = "C:\Windows\Microsoft.NET\Framework\v4.0.30319\WPF"
}

$probeSource = Join-Path $diagnostics "tray-toggle-lifecycle-probe.cs"
$probeExe = Join-Path $diagnostics "tray-toggle-lifecycle-probe.exe"
$probePdb = [IO.Path]::ChangeExtension($probeExe, ".pdb")
$probeConfig = $probeExe + ".config"

try {
@'
using System;
using System.Reflection;
using System.Windows.Threading;

namespace LumaDeckApp
{
    internal static class TrayToggleLifecycleProbe
    {
        private static void PumpFor(int milliseconds)
        {
            var frame = new DispatcherFrame();
            var timer = new DispatcherTimer
            {
                Interval = TimeSpan.FromMilliseconds(milliseconds)
            };
            timer.Tick += delegate
            {
                timer.Stop();
                frame.Continue = false;
            };
            timer.Start();
            Dispatcher.PushFrame(frame);
        }

        [STAThread]
        private static int Main()
        {
            Localizer.CurrentLanguage = AppLanguage.English;
            var commands = new AppCommandRegistry();
            commands.Register(AppCommandId.OpenPanel, "open_full_panel", delegate { });
            commands.Register(AppCommandId.RefreshDisplays, "refresh", delegate { });
            commands.Register(AppCommandId.OpenSettings, "settings", delegate { });
            commands.Register(AppCommandId.OpenAbout, "about", delegate { });
            commands.Register(AppCommandId.Exit, "exit", delegate { });

            var scheduler = new MonitorCommandScheduler();
            var flyout = new TrayFlyoutWindow(
                commands,
                AppSettings.CreateDefault(),
                new MonitorSnapshotService(),
                scheduler);
            var closeRequested = typeof(TrayFlyoutWindow).GetField(
                "closeRequested",
                BindingFlags.Instance | BindingFlags.NonPublic);

            flyout.ScheduleDeactivatedClose();
            if (!flyout.HasPendingDeactivatedClose)
            {
                Console.WriteLine("FAIL deactivation did not enter pending-close state.");
                scheduler.Dispose();
                return 1;
            }

            flyout.CancelPendingDeactivatedClose();
            PumpFor(300);
            if (flyout.HasPendingDeactivatedClose || (bool)closeRequested.GetValue(flyout))
            {
                Console.WriteLine("FAIL a canceled deactivation close still closed the flyout.");
                scheduler.Dispose();
                return 2;
            }

            flyout.ScheduleDeactivatedClose();
            PumpFor(300);
            if (!(bool)closeRequested.GetValue(flyout))
            {
                Console.WriteLine("FAIL an uncanceled deactivation did not close after its grace period.");
                scheduler.Dispose();
                return 3;
            }

            scheduler.Dispose();
            Console.WriteLine("PASS delayed deactivation close is cancelable and generation-guarded.");
            return 0;
        }
    }
}
'@ | Set-Content -LiteralPath $probeSource -Encoding UTF8

Remove-Item -LiteralPath $probeExe -Force -ErrorAction SilentlyContinue
& $csc /nologo /codepage:65001 /target:exe /platform:x64 /main:LumaDeckApp.TrayToggleLifecycleProbe /out:$probeExe `
    /reference:"$wpf\PresentationCore.dll" `
    /reference:"$wpf\PresentationFramework.dll" `
    /reference:"$wpf\WindowsBase.dll" `
    /reference:"C:\Windows\Microsoft.NET\Framework64\v4.0.30319\System.Xaml.dll" `
    /reference:"System.dll" `
    /reference:"System.Core.dll" `
    /reference:"System.Xml.dll" `
    /reference:"System.Management.dll" `
    /reference:"System.Windows.Forms.dll" `
    /reference:"System.Drawing.dll" `
    (Join-Path $root "Program.cs") `
    (Join-Path $root "AppCommands.cs") `
    (Join-Path $root "TrayController.cs") `
    (Join-Path $root "TrayFlyout.cs") `
    (Join-Path $root "WindowChromeService.cs") `
    (Join-Path $root "TrayFlyoutRows.cs") `
    (Join-Path $root "BrightnessControlState.cs") `
    (Join-Path $root "OpticalSignal.cs") `
    (Join-Path $root "SegmentedBrightnessRail.cs") `
    (Join-Path $root "TrayIconStateController.cs") `
    (Join-Path $root "SettingsPage.cs") `
    (Join-Path $root "AboutPage.cs") `
    (Join-Path $root "ProductShellWindow.cs") `
    (Join-Path $root "DisplaysPage.cs") `
    (Join-Path $root "QuickBrightnessPage.cs") `
    (Join-Path $root "QuickValueEditor.cs") `
    (Join-Path $root "MccsCapabilitiesParser.cs") `
    (Join-Path $root "Models.cs") `
    (Join-Path $root "MonitorServices.cs") `
    (Join-Path $root "MonitorCommandScheduler.cs") `
    (Join-Path $root "MonitorDiscoveryCoordinator.cs") `
    (Join-Path $root "MonitorSnapshotService.cs") `
    (Join-Path $root "MonitorAdvancedCapabilitiesService.cs") `
    (Join-Path $root "Theme.cs") `
    (Join-Path $root "UiMotion.cs") `
    (Join-Path $root "BackdropService.cs") `
    (Join-Path $root "Services.cs") `
    (Join-Path $root "Icons.cs") `
    $probeSource

if ($LASTEXITCODE -ne 0) {
    Write-Host "FAIL tray toggle lifecycle probe did not compile."
    exit $LASTEXITCODE
}

& $probeExe
exit $LASTEXITCODE
}
finally {
    Remove-Item -LiteralPath @(
        $probeSource,
        $probeExe,
        $probePdb,
        $probeConfig
    ) -Force -ErrorAction SilentlyContinue
}

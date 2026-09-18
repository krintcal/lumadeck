param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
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

$probeSource = Join-Path $diagnostics "settings-compatibility-probe.cs"
$probeExe = Join-Path $diagnostics "settings-compatibility-probe.exe"
$probePdb = [IO.Path]::ChangeExtension($probeExe, ".pdb")
$probeConfig = $probeExe + ".config"
$settingsPath = Join-Path $root "runtime\settings\lumadeck-settings.xml"
$hadSettings = Test-Path -LiteralPath $settingsPath -PathType Leaf
$settingsBackup = if ($hadSettings) { [System.IO.File]::ReadAllBytes($settingsPath) } else { $null }

try {
@'
using System;
using System.IO;
using System.Linq;

namespace LumaDeckApp
{
    internal static class SettingsCompatibilityProbe
    {
        private static int Main()
        {
            try
            {
                Directory.CreateDirectory(SettingsService.SettingsDirectory);
                File.WriteAllText(SettingsService.SettingsPath,
                    "<settings schemaVersion=\"2\">" +
                    "<showStartupFlyout>true</showStartupFlyout>" +
                    "<refreshIntervalSeconds>4</refreshIntervalSeconds>" +
                    "<defaultProfileKey>cinema</defaultProfileKey>" +
                    "<profiles>" +
                    "<profile key=\"work\" target=\"67\"><override monitorId=\"DISPLAY-A\" target=\"61\" /></profile>" +
                    "<profile key=\"cinema\" target=\"43\"><override monitorId=\"DISPLAY-B\" target=\"39\" /></profile>" +
                    "</profiles>" +
                    "</settings>");

                var draft = SettingsService.Load().Clone();
                Assert(draft.EnableMotion && draft.EnableTransparency,
                    "legacy files without an effects node must default both independent preferences on");
                Assert(draft.QuickBrightnessPresets.SequenceEqual(new[] { 25, 50, 75, 100 }),
                    "legacy settings must receive the default quick brightness presets");
                var clone = draft.Clone();
                clone.QuickBrightnessPresets[0] = 10;
                Assert(draft.QuickBrightnessPresets[0] == 25,
                    "settings clones must own an independent quick brightness preset list");
                draft.ShowStartupFlyout = false;
                draft.RefreshIntervalSeconds = 8;
                draft.EnableMotion = true;
                draft.EnableTransparency = false;
                draft.QuickBrightnessPresets = new System.Collections.Generic.List<int> { -5, 35, 65, 105 };
                SettingsService.Save(draft);

                var reloaded = SettingsService.Load();
                Assert(!reloaded.ShowStartupFlyout, "ordinary save must update startup behavior");
                Assert(reloaded.RefreshIntervalSeconds == 8, "ordinary save must update refresh interval");
                Assert(reloaded.EnableMotion && !reloaded.EnableTransparency,
                    "new motion and material preferences must round-trip independently");
                Assert(reloaded.QuickBrightnessPresets.SequenceEqual(new[] { 0, 35, 65, 100 }),
                    "quick brightness presets must round-trip and clamp to 0-100");
                Assert(reloaded.DefaultProfileKey == "cinema", "ordinary save must preserve the legacy default profile");
                AssertProfile(reloaded, "work", 67, "DISPLAY-A", 61);
                AssertProfile(reloaded, "cinema", 43, "DISPLAY-B", 39);

                File.WriteAllText(SettingsService.SettingsPath,
                    "<settings schemaVersion=\"2\">" +
                    "<enableVisualEffects>false</enableVisualEffects>" +
                    "</settings>");
                var migrated = SettingsService.Load();
                Assert(!migrated.EnableMotion && !migrated.EnableTransparency,
                    "legacy enableVisualEffects=false must migrate both preferences to false");

                Console.WriteLine("PASS ordinary settings save preserves legacy profile XML and monitor overrides.");
                return 0;
            }
            catch (Exception error)
            {
                Console.Error.WriteLine("FAIL settings compatibility probe: " + error.Message);
                return 1;
            }
        }

        private static void AssertProfile(AppSettings settings, string key, int target, string monitorId, int overrideTarget)
        {
            var profile = settings.Profiles.FirstOrDefault(item =>
                string.Equals(item.Key, key, StringComparison.OrdinalIgnoreCase));
            Assert(profile != null, "missing profile " + key);
            Assert(profile.TargetBrightness == target, "profile target changed for " + key);
            var overrideItem = profile.MonitorOverrides.FirstOrDefault(candidate =>
                string.Equals(candidate.MonitorId, monitorId, StringComparison.OrdinalIgnoreCase));
            Assert(overrideItem != null && overrideItem.TargetBrightness == overrideTarget,
                "monitor override changed for " + key + "/" + monitorId);
        }

        private static void Assert(bool condition, string message)
        {
            if (!condition)
            {
                throw new InvalidOperationException(message);
            }
        }
    }
}
'@ | Set-Content -LiteralPath $probeSource -Encoding UTF8

Remove-Item -LiteralPath $probeExe -Force -ErrorAction SilentlyContinue
& $csc /nologo /codepage:65001 /target:exe /platform:x64 /main:LumaDeckApp.SettingsCompatibilityProbe /out:$probeExe `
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
    Write-Host "FAIL settings compatibility probe did not compile."
    exit $LASTEXITCODE
}

& $probeExe
$probeExitCode = $LASTEXITCODE
exit $probeExitCode
}
finally {
    if ($hadSettings) {
        [System.IO.File]::WriteAllBytes($settingsPath, $settingsBackup)
    }
    else {
        Remove-Item -LiteralPath $settingsPath -Force -ErrorAction SilentlyContinue
    }
    Remove-Item -LiteralPath @(
        $probeSource,
        $probeExe,
        $probePdb,
        $probeConfig
    ) -Force -ErrorAction SilentlyContinue
}

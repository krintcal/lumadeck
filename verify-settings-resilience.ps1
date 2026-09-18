param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$diagnostics = Join-Path $root "runtime\diagnostics"
$probeRoot = Join-Path $diagnostics "settings-resilience-probe"
$diagnosticsFull = [System.IO.Path]::GetFullPath($diagnostics).TrimEnd('\') + '\'
$probeRootFull = [System.IO.Path]::GetFullPath($probeRoot)
if (-not $probeRootFull.StartsWith($diagnosticsFull, [StringComparison]::OrdinalIgnoreCase)) {
    throw "Refusing to clean a settings probe outside runtime diagnostics."
}

if (Test-Path -LiteralPath $probeRoot) {
    Remove-Item -LiteralPath $probeRoot -Recurse -Force
}
New-Item -ItemType Directory -Path $probeRoot -Force | Out-Null

$csc = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (-not (Test-Path -LiteralPath $csc)) {
    $csc = "C:\Windows\Microsoft.NET\Framework\v4.0.30319\csc.exe"
}

$wpf = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\WPF"
if (-not (Test-Path -LiteralPath (Join-Path $wpf "PresentationCore.dll"))) {
    $wpf = "C:\Windows\Microsoft.NET\Framework\v4.0.30319\WPF"
}

$probeSource = Join-Path $probeRoot "SettingsResilienceProbe.cs"
$probeExe = Join-Path $probeRoot "SettingsResilienceProbe.exe"

try {
@'
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Xml;

namespace LumaDeckApp
{
    internal static class SettingsResilienceProbe
    {
        private const string ExpectedSchema = "2";

        private static int Main()
        {
            try
            {
                var backupPath = SettingsService.SettingsPath + ".bak";
                var temporaryPath = SettingsService.SettingsPath + ".tmp";
                Directory.CreateDirectory(SettingsService.SettingsDirectory);

                var first = AppSettings.CreateDefault();
                first.ShowStartupFlyout = false;
                first.RefreshIntervalSeconds = 8;
                first.QuickBrightnessPresets = new List<int> { 15, 35, 65, 85 };
                SettingsService.Save(first);
                AssertSchema(SettingsService.SettingsPath);
                Assert(!File.Exists(temporaryPath), "successful save left a temporary settings file");

                var second = first.Clone();
                second.RefreshIntervalSeconds = 15;
                second.QuickBrightnessPresets = new List<int> { 10, 30, 60, 90 };
                SettingsService.Save(second);
                Assert(File.Exists(backupPath), "second save did not preserve the previous valid settings file");

                File.WriteAllText(SettingsService.SettingsPath, "<settings><broken>", System.Text.Encoding.UTF8);
                var recovered = SettingsService.Load();
                Assert(recovered.RefreshIntervalSeconds == 8, "backup recovery did not restore the previous refresh interval");
                Assert(recovered.QuickBrightnessPresets.SequenceEqual(new[] { 15, 35, 65, 85 }),
                    "backup recovery did not restore previous quick brightness values");
                AssertSchema(SettingsService.SettingsPath);
                Assert(File.Exists(backupPath), "backup recovery destroyed the valid backup");
                Assert(Directory.GetFiles(SettingsService.SettingsDirectory, "lumadeck-settings.corrupt-*.xml").Length == 1,
                    "corrupt primary settings were not preserved for diagnostics");
                Assert(!File.Exists(temporaryPath), "backup recovery left a temporary settings file");

                File.WriteAllText(SettingsService.SettingsPath,
                    "<settings>" +
                    "<showStartupFlyout>false</showStartupFlyout>" +
                    "<refreshIntervalSeconds>8</refreshIntervalSeconds>" +
                    "<defaultProfileKey>cinema</defaultProfileKey>" +
                    "<quickBrightnessPresets>12,34,56,78</quickBrightnessPresets>" +
                    "<profiles><profile key=\"cinema\" target=\"44\" /></profiles>" +
                    "</settings>",
                    System.Text.Encoding.UTF8);

                var migrated = SettingsService.Load();
                Assert(!migrated.ShowStartupFlyout, "legacy migration changed startup behavior");
                Assert(migrated.RefreshIntervalSeconds == 8, "legacy migration changed refresh interval");
                Assert(migrated.DefaultProfileKey == "cinema", "legacy migration changed the default profile");
                Assert(migrated.QuickBrightnessPresets.SequenceEqual(new[] { 12, 34, 56, 78 }),
                    "legacy migration changed quick brightness values");
                AssertSchema(SettingsService.SettingsPath);
                Assert(!File.Exists(temporaryPath), "legacy migration left a temporary settings file");

                Console.WriteLine("PASS settings use schema migration, atomic backup, and corrupt-primary recovery.");
                return 0;
            }
            catch (Exception error)
            {
                Console.Error.WriteLine("FAIL settings resilience probe: " + error.Message);
                return 1;
            }
        }

        private static void AssertSchema(string path)
        {
            var document = new XmlDocument();
            document.Load(path);
            Assert(document.DocumentElement != null, "settings XML has no root element");
            Assert(document.DocumentElement.GetAttribute("schemaVersion") == ExpectedSchema,
                "settings XML was not persisted with schema version " + ExpectedSchema);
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

& $csc /nologo /codepage:65001 /target:exe /platform:x64 /main:LumaDeckApp.SettingsResilienceProbe /out:$probeExe `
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
    Write-Host "FAIL settings resilience probe did not compile."
    exit $LASTEXITCODE
}

& $probeExe
exit $LASTEXITCODE
}
finally {
    if (Test-Path -LiteralPath $probeRoot) {
        Remove-Item -LiteralPath $probeRoot -Recurse -Force
    }
    if (Test-Path -LiteralPath $probeRoot) {
        throw "Settings resilience probe directory was not deleted."
    }
}

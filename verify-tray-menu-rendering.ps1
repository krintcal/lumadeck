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

$flyout = Get-Content -LiteralPath (Join-Path $root "TrayFlyout.cs") -Raw
if ($flyout -notmatch 'internal\s+static\s+Grid\s+BuildCommandPanel' -or
    $flyout -notmatch 'Theme\.ControlRadius\s*\(\s*\)') {
    Write-Host "FAIL inline command panel must expose the shared offscreen-renderable builder and theme geometry."
    exit 2
}

if ($flyout -match 'System\.Windows\.Forms|ContextMenuStrip|TrayMenuRenderer|\bContextMenu\b|\bMenuItem\b') {
    Write-Host "FAIL inline command panel source retains a second popup-window dependency."
    exit 3
}

$probeSource = Join-Path $diagnostics "tray-menu-render-probe.cs"
$probeExe = Join-Path $diagnostics "tray-menu-render-probe.exe"
$probePdb = [IO.Path]::ChangeExtension($probeExe, ".pdb")
$probeConfig = $probeExe + ".config"
$probePng = Join-Path $diagnostics "tray-menu-render-probe.png"
$probePngZh = Join-Path $diagnostics "tray-menu-render-probe-zh.png"

try {
@'
using System;
using System.Collections.Generic;
using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace LumaDeckApp
{
    internal static class TrayMenuRenderProbe
    {
        private static readonly AppCommandId[] ExpectedIds =
        {
            AppCommandId.OpenPanel,
            AppCommandId.RefreshDisplays,
            AppCommandId.OpenSettings,
            AppCommandId.OpenAbout,
            AppCommandId.Exit
        };

        private static List<Button> FindCommandButtons(DependencyObject root)
        {
            var buttons = new List<Button>();
            CollectCommandButtons(root, buttons);
            return buttons;
        }

        private static void CollectCommandButtons(
            DependencyObject root,
            IList<Button> buttons)
        {
            var button = root as Button;
            if (button != null && button.CommandParameter is AppCommandId)
            {
                buttons.Add(button);
            }
            var count = VisualTreeHelper.GetChildrenCount(root);
            for (var index = 0; index < count; index += 1)
            {
                CollectCommandButtons(
                    VisualTreeHelper.GetChild(root, index),
                    buttons);
            }
        }

        private static int RenderLanguage(
            AppLanguage language,
            string[] expectedLabels,
            string outputPath)
        {
            Localizer.CurrentLanguage = language;
            var executed = new List<AppCommandId>();
            var settingsAvailable = false;
            var commands = new AppCommandRegistry();
            commands.Register(AppCommandId.OpenPanel, "open_full_panel",
                delegate { executed.Add(AppCommandId.OpenPanel); });
            commands.Register(AppCommandId.RefreshDisplays, "refresh",
                delegate { executed.Add(AppCommandId.RefreshDisplays); });
            commands.Register(AppCommandId.OpenSettings, "settings",
                delegate { executed.Add(AppCommandId.OpenSettings); },
                delegate { return settingsAvailable; });
            commands.Register(AppCommandId.OpenAbout, "about",
                delegate { executed.Add(AppCommandId.OpenAbout); });
            commands.Register(AppCommandId.Exit, "exit",
                delegate { executed.Add(AppCommandId.Exit); });

            var panel = TrayFlyoutWindow.BuildCommandPanel(
                commands,
                WinTheme.Current());
            var buttons = FindCommandButtons(panel);
            if (buttons.Count != ExpectedIds.Length)
            {
                Console.WriteLine("FAIL expected five inline command buttons, found " + buttons.Count + ".");
                return 1;
            }

            if (panel.Children.Count != ExpectedIds.Length + 1 ||
                !(panel.Children[0] is Border))
            {
                Console.WriteLine("FAIL inline panel must contain one divider and five commands.");
                return 2;
            }

            for (var index = 0; index < ExpectedIds.Length; index += 1)
            {
                var item = buttons[index];
                if (!(item.CommandParameter is AppCommandId) ||
                    (AppCommandId)item.CommandParameter != ExpectedIds[index])
                {
                    Console.WriteLine("FAIL command item order differs at index " + index + ".");
                    return 3;
                }
                var header = item.Content as StackPanel;
                var label = header == null || header.Children.Count != 2
                    ? null
                    : header.Children[1] as TextBlock;
                if (label == null ||
                    !string.Equals(label.Text, expectedLabels[index], StringComparison.Ordinal))
                {
                    Console.WriteLine("FAIL icon-and-label header differs at index " + index + ".");
                    return 4;
                }
                var expectedEnabled =
                    ExpectedIds[index] != AppCommandId.OpenSettings;
                if (item.IsEnabled != expectedEnabled)
                {
                    Console.WriteLine("FAIL command availability differs at index " + index + ".");
                    return 12;
                }
                if (item.ToolTip != null)
                {
                    Console.WriteLine(
                        "FAIL labeled tray command at index " + index +
                        " must not create a redundant Tooltip HWND.");
                    return 14;
                }
            }

            settingsAvailable = true;
            TrayFlyoutWindow.RefreshCommandAvailability(panel, commands);
            if (!buttons[2].IsEnabled)
            {
                Console.WriteLine("FAIL command panel did not enable a newly available destination.");
                return 13;
            }
            settingsAvailable = false;
            TrayFlyoutWindow.RefreshCommandAvailability(panel, commands);

            panel.Measure(new Size(368, 1000));
            var width = 368;
            var height = Math.Max(1, (int)Math.Ceiling(panel.DesiredSize.Height));
            if (height < 80 || height > 120)
            {
                Console.WriteLine("FAIL inline command panel measured an implausible size: " + width + "x" + height + ".");
                return 5;
            }

            panel.Arrange(new Rect(0, 0, width, height));
            panel.UpdateLayout();

            for (var index = 0; index < ExpectedIds.Length; index += 1)
            {
                var item = buttons[index];
                item.ApplyTemplate();
                item.UpdateLayout();
                var itemBounds = item.TransformToAncestor(panel).TransformBounds(
                    new Rect(new Point(0, 0), item.RenderSize));
                if (itemBounds.Left < -0.5 ||
                    itemBounds.Top < -0.5 ||
                    itemBounds.Right > width + 0.5 ||
                    itemBounds.Bottom > height + 0.5)
                {
                    Console.WriteLine("FAIL menu item bounds exceed the arranged menu at index " + index + ".");
                    return 6;
                }

                var header = item.Content as FrameworkElement;
                if (header == null)
                {
                    Console.WriteLine("FAIL localized command content is missing at index " + index + ".");
                    return 7;
                }
                var labelBounds = header.TransformToAncestor(panel).TransformBounds(
                    new Rect(new Point(0, 0), header.RenderSize));
                if (header.DesiredSize.Width > header.RenderSize.Width + 0.5 ||
                    header.DesiredSize.Height > header.RenderSize.Height + 0.5 ||
                    labelBounds.Left < -0.5 ||
                    labelBounds.Top < -0.5 ||
                    labelBounds.Right > width + 0.5 ||
                    labelBounds.Bottom > height + 0.5)
                {
                    Console.WriteLine("FAIL localized label is clipped or out of bounds at index " + index + ".");
                    return 8;
                }

                if (item.IsEnabled)
                {
                    item.RaiseEvent(new RoutedEventArgs(Button.ClickEvent, item));
                }
            }

            if (executed.Count != ExpectedIds.Length - 1)
            {
                Console.WriteLine("FAIL real menu clicks executed " + executed.Count + " commands.");
                return 9;
            }
            var executionIndex = 0;
            for (var index = 0; index < ExpectedIds.Length; index += 1)
            {
                if (ExpectedIds[index] == AppCommandId.OpenSettings)
                {
                    continue;
                }
                if (executed[executionIndex] != ExpectedIds[index])
                {
                    Console.WriteLine("FAIL real menu click routed to the wrong command at index " + index + ".");
                    return 10;
                }
                executionIndex += 1;
            }

            var bitmap = new RenderTargetBitmap(width, height, 96, 96, PixelFormats.Pbgra32);
            bitmap.Render(panel);
            var pixels = new byte[width * height * 4];
            bitmap.CopyPixels(pixels, width * 4, 0);
            var nonTransparentPixels = 0;
            for (var offset = 3; offset < pixels.Length; offset += 4)
            {
                if (pixels[offset] != 0)
                {
                    nonTransparentPixels += 1;
                }
            }

            if (nonTransparentPixels < (width * height) / 3)
            {
                Console.WriteLine("FAIL offscreen WPF menu render is blank or mostly transparent.");
                return 11;
            }

            var encoder = new PngBitmapEncoder();
            encoder.Frames.Add(BitmapFrame.Create(bitmap));
            using (var stream = File.Create(outputPath))
            {
                encoder.Save(stream);
            }

            Console.WriteLine("PASS " + language + " inline command panel rendered " +
                width + "x" + height + " with bounded labels and routed clicks.");
            return 0;
        }

        [STAThread]
        private static int Main(string[] args)
        {
            var englishPath = args.Length > 0
                ? args[0]
                : Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "tray-menu-render-probe.png");
            var chinesePath = args.Length > 1
                ? args[1]
                : Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "tray-menu-render-probe-zh.png");
            SystemTheme.SetVisualModeOverride(false);

            var english = RenderLanguage(
                AppLanguage.English,
                new[] { "Displays", "Refresh", "Settings", "About", "Exit" },
                englishPath);
            if (english != 0)
            {
                return english;
            }

            return RenderLanguage(
                AppLanguage.Chinese,
                new[]
                {
                    "\u663E\u793A\u5668",
                    "\u5237\u65B0",
                    "\u8BBE\u7F6E",
                    "\u5173\u4E8E",
                    "\u9000\u51FA"
                },
                chinesePath);
        }
    }
}
'@ | Set-Content -LiteralPath $probeSource -Encoding UTF8

Remove-Item -LiteralPath $probeExe -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath $probePng -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath $probePngZh -Force -ErrorAction SilentlyContinue

& $csc /nologo /codepage:65001 /target:exe /platform:x64 /main:LumaDeckApp.TrayMenuRenderProbe /out:$probeExe `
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
    Write-Host "FAIL offscreen WPF command menu probe did not compile."
    exit $LASTEXITCODE
}

& $probeExe $probePng $probePngZh
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

if (-not (Test-Path -LiteralPath $probePng -PathType Leaf)) {
    Write-Host "FAIL offscreen WPF command menu probe did not create the English PNG artifact."
    exit 1
}
if (-not (Test-Path -LiteralPath $probePngZh -PathType Leaf)) {
    Write-Host "FAIL offscreen WPF command menu probe did not create the Chinese PNG artifact."
    exit 1
}

Write-Host "PASS tray command menu rendering stayed offscreen for English and Chinese."
}
finally {
    Remove-Item -LiteralPath @(
        $probeSource,
        $probeExe,
        $probePdb,
        $probeConfig
    ) -Force -ErrorAction SilentlyContinue
}

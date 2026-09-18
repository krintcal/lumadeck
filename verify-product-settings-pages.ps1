param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$required = @("SettingsPage.cs", "AboutPage.cs")
$missing = @($required | Where-Object {
    -not (Test-Path -LiteralPath (Join-Path $root $_) -PathType Leaf)
})
if ($missing.Count -gt 0) {
    Write-Host "FAIL Task 6 product pages are missing: $($missing -join ', ')."
    exit 1
}

$settingsSource = Get-Content -LiteralPath (Join-Path $root "SettingsPage.cs") -Raw
$aboutSource = Get-Content -LiteralPath (Join-Path $root "AboutPage.cs") -Raw
$quickSource = Get-Content -LiteralPath (Join-Path $root "QuickBrightnessPage.cs") -Raw
$themeSource = Get-Content -LiteralPath (Join-Path $root "Theme.cs") -Raw
$shellSource = Get-Content -LiteralPath (Join-Path $root "ProductShellWindow.cs") -Raw
$servicesSource = Get-Content -LiteralPath (Join-Path $root "Services.cs") -Raw
if ($settingsSource -match '\bWidth\s*=\s*560' -or
    $aboutSource -match '\bWidth\s*=\s*560' -or
    $quickSource -match '\bWidth\s*=\s*560' -or
    $settingsSource -notmatch 'MaxWidth\s*=\s*640' -or
    $aboutSource -notmatch 'MaxWidth\s*=\s*640' -or
    $quickSource -notmatch 'MaxWidth\s*=\s*640' -or
    $settingsSource -notmatch 'HorizontalAlignment\s*=\s*HorizontalAlignment\.Stretch' -or
    $aboutSource -notmatch 'HorizontalAlignment\s*=\s*HorizontalAlignment\.Stretch' -or
    $quickSource -notmatch 'HorizontalAlignment\s*=\s*HorizontalAlignment\.Stretch') {
    Write-Host "FAIL Settings, Quick Brightness, and About must use a stretchable 640-DIP maximum content track without fixed width."
    exit 1
}
if ($aboutSource -match 'actions\.Children\.Add\(resetSettingsButton\)' -or
    $aboutSource -notmatch 'BuildDangerButton' -or
    $aboutSource -notmatch '\bdangerSection\b') {
    Write-Host "FAIL Reset Settings must be isolated from diagnostics in a destructive section."
    exit 1
}
if ($aboutSource -match 'DialogService\.Confirm|MessageBox\.Show' -or
    $servicesSource -match 'internal\s+static\s+bool\s+Confirm\s*\(' -or
    $shellSource -notmatch 'new\s+AboutPage\s*\(\s*commands\s*,\s*ShowResetSettingsConfirmation\s*\)' -or
    $shellSource -notmatch 'private\s+void\s+ShowResetSettingsConfirmation\s*\(\s*Action\s+confirmed\s*\)') {
    Write-Host "FAIL Restore defaults must use the product shell's owned confirmation overlay instead of an ownerless MessageBox."
    exit 1
}
if ($themeSource -match 'new\s+ScaleTransform\(1, 1\)' -or
    $themeSource -notmatch 'AnimateOpacity') {
    Write-Host "FAIL press feedback must use crisp opacity/fill feedback without scale transforms."
    exit 1
}

$diagnostics = Join-Path $root "runtime\diagnostics"
New-Item -ItemType Directory -Path $diagnostics -Force | Out-Null
$probeSource = Join-Path $diagnostics "product-settings-pages-probe.cs"
$probeExe = Join-Path $diagnostics "product-settings-pages-probe.exe"
$probePdb = [IO.Path]::ChangeExtension($probeExe, ".pdb")
$probeConfig = $probeExe + ".config"

$source = @'
using System;
using System.Collections;
using System.Collections.Generic;
using System.ComponentModel;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;

namespace LumaDeckApp
{
    internal static class ProductSettingsPagesProbe
    {
        private static int failures;

        [STAThread]
        private static int Main()
        {
            Thread.CurrentThread.CurrentCulture = CultureInfo.GetCultureInfo("en-US");
            Thread.CurrentThread.CurrentUICulture = CultureInfo.GetCultureInfo("en-US");
            Localizer.CurrentLanguage = AppLanguage.English;
            SystemTheme.SetVisualModeOverride(false);

            Run("settings persistence", VerifySettingsPersistenceDiscardAndClone);
            Run("settings failure", VerifySettingsFailure);
            Run("settings root isolation", VerifySettingsRootIsolation);
            Run("cross-page settings merge", VerifyCrossPageSettingsMerge);
            Run("quick value editor states", VerifyQuickValueEditorStates);
            Run("live theme and effects", VerifyLiveThemeAndEffects);
            Run("stable theme roles", VerifyStableThemeRoles);
            Run("live close-hover role", VerifyLiveCloseHoverRole);
            Run("live primary-hover role", VerifyLivePrimaryHoverRole);
            Run("dynamic press motion", VerifyDynamicPressMotion);
            Run("backdrop seam", VerifyBackdropContract);
            Run("dirty guard", VerifyDirtyGuard);
            Run("guard keyboard focus contract", VerifyGuardKeyboardFocusContract);
            Run("controller settings propagation", VerifyControllerSettingsPropagation);
            Run("guarded Exit", VerifyGuardedExit);
            Run("external Exit signal lifecycle", VerifyExternalExitSignalLifecycle);
            Run("theme identity and subscriptions", VerifyThemeIdentityAndSubscriptions);
            Run("flyout theme identity", VerifyFlyoutThemeIdentity);
            Run("hidden System theme reopen", VerifyHiddenSystemThemeReopen);
            Run("live System preference notification", VerifyLiveSystemPreferenceNotification);
            Run("About and diagnostics", VerifyAboutAndDiagnostics);
            Run("About failure feedback", VerifyAboutFailureFeedback);
            Run("command result boundary", VerifyCommandResultBoundary);
            Run("immediate monitor presentation", VerifyImmediateMonitorPresentation);
            Run("Displays information hierarchy", VerifyDisplaysInformationHierarchy);
            Run("late monitor reconciliation", VerifyLateMonitorReconciliation);
            Run("ambiguous late merge interaction identity", VerifyAmbiguousLateMergeInteractionIdentity);
            Run("primary monitor read boundaries", VerifyPrimaryMonitorReadBoundaries);
            Run("English geometry", delegate { VerifyLocalizedGeometry(AppLanguage.English); });
            Run("Chinese geometry", delegate { VerifyLocalizedGeometry(AppLanguage.Chinese); });

            if (failures != 0)
            {
                Console.WriteLine("FAIL Task 6 runtime probe found " + failures + " issue(s).");
                return 1;
            }

            Console.WriteLine("PASS Settings, About, dirty guard, live theme/effects, diagnostics, identity, and lifecycle.");
            return 0;
        }

        private static void Run(string name, Action verification)
        {
            try
            {
                verification();
            }
            catch (Exception ex)
            {
                failures += 1;
                Console.WriteLine(
                    "FAIL " + name + " threw " + ex.GetType().Name + ": " + ex.Message + ".");
            }
        }

        private static void VerifySettingsRootIsolation()
        {
            var previous = Environment.GetEnvironmentVariable("LUMADECK_SETTINGS_ROOT");
            var fixtureRoot = Path.Combine(
                Path.GetTempPath(),
                "LumaDeck-Task6-SettingsRoot-" + Guid.NewGuid().ToString("N"));
            try
            {
                Environment.SetEnvironmentVariable("LUMADECK_SETTINGS_ROOT", fixtureRoot);
                Expect(
                    string.Equals(
                        SettingsService.SettingsDirectory,
                        Path.GetFullPath(fixtureRoot),
                        StringComparison.OrdinalIgnoreCase),
                    "SettingsService must honor an absolute verification root");
                SettingsService.Save(AppSettings.CreateDefault());
                Expect(
                    File.Exists(Path.Combine(fixtureRoot, "lumadeck-settings.xml")),
                    "default SettingsService.Save must remain inside the verification root");

                Environment.SetEnvironmentVariable("LUMADECK_SETTINGS_ROOT", "relative-settings");
                var rejected = false;
                try { var ignored = SettingsService.SettingsDirectory; }
                catch (InvalidOperationException) { rejected = true; }
                Expect(rejected, "SettingsService must reject a relative verification root");
            }
            finally
            {
                Environment.SetEnvironmentVariable("LUMADECK_SETTINGS_ROOT", previous);
                if (Directory.Exists(fixtureRoot)) { Directory.Delete(fixtureRoot, true); }
            }
        }

        private static void VerifySettingsPersistenceDiscardAndClone()
        {
            using (var fixture = new PersistenceFixture())
            {
                AppSettings persisted = null;
                AppSettings published = null;
                var source = AppSettings.CreateDefault();
                var page = new SettingsPage(source, delegate(AppSettings value)
                {
                    SettingsService.Save(value, fixture.SettingsPath);
                    persisted = value.Clone();
                });
                page.SettingsSaved += delegate(AppSettings value) { published = value; };

                Expect(!page.IsDirty, "Settings must start clean");
                Expect(
                    ((Button)Field(page, "saveButton")).Visibility == Visibility.Collapsed &&
                    ((Button)Field(page, "discardButton")).Visibility == Visibility.Collapsed,
                    "clean Settings must hide Save and Discard");
                Startup(page).IsChecked = false;
                SelectTag(Refresh(page), "15");
                SelectTag(ThemePreference(page), AppThemePreference.Dark.ToString());
                Motion(page).IsChecked = false;
                Material(page).IsChecked = false;
                Expect(page.IsDirty &&
                    ((Button)Field(page, "saveButton")).Visibility == Visibility.Visible &&
                    ((Button)Field(page, "discardButton")).Visibility == Visibility.Visible,
                    "editing Settings must reveal Save and Discard");

                page.Save();
                Expect(File.Exists(fixture.SettingsPath), "Settings Save must execute isolated production persistence");
                Expect(!page.IsDirty, "successful Settings Save must clear dirty state");
                Expect(
                    persisted != null &&
                    !persisted.ShowStartupFlyout &&
                    persisted.RefreshIntervalSeconds == 15 &&
                    persisted.ThemePreference == AppThemePreference.Dark &&
                    !persisted.EnableMotion &&
                    !persisted.EnableTransparency,
                    "Settings Save must persist launch, refresh, theme, motion, and material");
                Expect(
                    ((Button)Field(page, "saveButton")).Visibility == Visibility.Collapsed &&
                    ((Button)Field(page, "discardButton")).Visibility == Visibility.Collapsed,
                    "successful Settings Save must hide clean actions");
                Expect(
                    published != null && !object.ReferenceEquals(persisted, published),
                    "SettingsSaved must publish a clone");
                published.RefreshIntervalSeconds = 2;
                Expect(page.SavedSettings.RefreshIntervalSeconds == 15, "event mutation must not enter page state");

                Startup(page).IsChecked = true;
                SelectTag(Refresh(page), "2");
                page.Discard();
                Expect(
                    !page.IsDirty &&
                    !Startup(page).IsChecked.GetValueOrDefault(true) &&
                    SelectedTag(Refresh(page)) == "15",
                    "Discard must restore the last saved values");
                page.Dispose();
            }
        }

        private static void VerifySettingsFailure()
        {
            using (var fixture = new PersistenceFixture())
            {
                Directory.CreateDirectory(fixture.SettingsPath);
                var events = 0;
                var page = new SettingsPage(AppSettings.CreateDefault(), delegate(AppSettings value)
                {
                    SettingsService.Save(value, fixture.SettingsPath);
                });
                page.SettingsSaved += delegate(AppSettings value) { events += 1; };
                Startup(page).IsChecked = false;
                page.Save();
                Expect(page.IsDirty && events == 0, "failed Settings Save must stay dirty and suppress publication");
                Expect(
                    ((Button)Field(page, "saveButton")).Visibility == Visibility.Visible &&
                    ((Button)Field(page, "discardButton")).Visibility == Visibility.Visible,
                    "failed Settings Save must keep dirty actions visible");
                Expect(
                    ((TextBlock)Field(page, "statusText")).Text == Localizer.Get("settings_save_failed"),
                    "failed Settings Save must show inline status");
                Expect(page.SavedSettings.ShowStartupFlyout, "failed Settings Save must preserve saved snapshot");
                page.Dispose();
            }
        }

        private static void VerifyCrossPageSettingsMerge()
        {
            VerifyCrossPageSettingsMergeOrder(true);
            VerifyCrossPageSettingsMergeOrder(false);
        }

        private static void VerifyQuickValueEditorStates()
        {
            foreach (var language in new[]
                {
                    AppLanguage.English,
                    AppLanguage.Chinese
                })
            {
                Localizer.CurrentLanguage = language;
                foreach (var dark in new[] { false, true })
                {
                    SystemTheme.SetVisualModeOverride(dark);
                    AppSettings persisted = null;
                    var source = AppSettings.CreateDefault();
                    source.QuickBrightnessPresets =
                        new List<int> { 25, 50, 75, 100 };
                    var page = new QuickBrightnessPage(
                        source,
                        delegate(AppSettings value)
                        {
                            persisted = value.Clone();
                        });
                    page.Measure(new Size(640, 500));
                    page.Arrange(new Rect(0, 0, 640, 500));
                    page.UpdateLayout();

                    var context = language + "/" +
                        (dark ? "dark" : "light");
                    var editor = Field(page, "valueEditor");
                    var inputs = (TextBox[])Field(page, "inputs");
                    var labels = (TextBlock[])Field(editor, "labels");
                    var suffixes = (TextBlock[])Field(editor, "suffixes");
                    var errors = (TextBlock[])Field(editor, "errors");
                    var restore = (Button)Field(
                        page, "restoreDefaultsButton");
                    var discard = (Button)Field(page, "discardButton");
                    var save = (Button)Field(page, "saveButton");
                    var status = (TextBlock)Field(page, "statusText");

                    Expect(inputs.Length == 4 && labels.Length == 4 &&
                        suffixes.Length == 4 && errors.Length == 4,
                        context + " quick editor must expose four complete field groups");
                    for (var index = 0; index < inputs.Length; index += 1)
                    {
                        var expectedLabel = Localizer.Format(
                            "quick_value_label", index + 1);
                        Expect(labels[index].Text == expectedLabel &&
                            labels[index].Visibility == Visibility.Collapsed &&
                            suffixes[index].Text == "%",
                            context + " quick field " + (index + 1) +
                            " must retain an accessible hidden label and visible percent suffix");
                        Expect(
                            AutomationProperties.GetName(inputs[index]) ==
                                expectedLabel &&
                            !string.IsNullOrWhiteSpace(
                                AutomationProperties.GetHelpText(
                                    inputs[index])) &&
                            AutomationProperties.GetItemStatus(inputs[index]) ==
                                Localizer.Get("valid_status") &&
                            KeyboardNavigation.GetTabIndex(inputs[index]) ==
                                index,
                            context + " quick field " + (index + 1) +
                            " must expose its percent value and tab position");
                        Expect(errors[index].Visibility ==
                                Visibility.Collapsed &&
                            AutomationProperties.GetLiveSetting(errors[index]) ==
                                AutomationLiveSetting.Polite,
                            context + " quick field " + (index + 1) +
                            " must start with a collapsed polite local error");
                    }
                    Expect(page.GetType().GetField(
                            "previewRoot",
                            BindingFlags.Instance | BindingFlags.NonPublic) == null,
                        context + " quick editor must not retain a duplicate preview");
                    Expect(KeyboardNavigation.GetTabIndex(restore) == 4 &&
                        KeyboardNavigation.GetTabIndex(discard) == 5 &&
                        KeyboardNavigation.GetTabIndex(save) == 6,
                        context + " quick editor actions must follow the four fields");
                    Expect(save.Visibility == Visibility.Collapsed &&
                        discard.Visibility == Visibility.Collapsed,
                        context + " clean quick editor must hide Save and Discard");

                    inputs[0].Text = "26";
                    Expect(page.IsDirty &&
                        save.Visibility == Visibility.Visible &&
                        save.IsEnabled &&
                        discard.Visibility == Visibility.Visible &&
                        discard.IsEnabled,
                        context + " valid dirty quick editor must expose Save and Discard");

                    inputs[0].Text = "101";
                    Expect(!save.IsEnabled && discard.IsEnabled &&
                        errors.Count(delegate(TextBlock error)
                        {
                            return error.Visibility == Visibility.Visible;
                        }) == 1 &&
                        errors[0].Text ==
                            Localizer.Get("quick_value_range_error"),
                        context + " range error must remain field-local and block Save");

                    inputs[0].Text = "20";
                    inputs[1].Text = "20";
                    inputs[2].Text = "70";
                    inputs[3].Text = "90";
                    Expect(!save.IsEnabled && discard.IsEnabled &&
                        errors[0].Visibility == Visibility.Visible &&
                        errors[1].Visibility == Visibility.Visible &&
                        errors[0].Text ==
                            Localizer.Get("quick_value_duplicate_error") &&
                        errors[1].Text ==
                            Localizer.Get("quick_value_duplicate_error") &&
                        errors[2].Visibility == Visibility.Collapsed &&
                        errors[3].Visibility == Visibility.Collapsed,
                        context + " duplicate errors must mark every duplicate only");

                    var unsorted = new[] { "75", "25", "100", "50" };
                    for (var index = 0; index < inputs.Length; index += 1)
                    {
                        inputs[index].Text = unsorted[index];
                    }
                    page.Save();
                    var sorted = new[] { 25, 50, 75, 100 };
                    Expect(persisted != null &&
                        persisted.QuickBrightnessPresets.SequenceEqual(sorted) &&
                        inputs.Select(delegate(TextBox input)
                        {
                            return int.Parse(
                                input.Text,
                                CultureInfo.InvariantCulture);
                        }).SequenceEqual(sorted),
                        context + " unsorted Save must normalize persistence and fields");
                    Expect(status.Text ==
                            Localizer.Get("quick_brightness_sorted_saved") &&
                        !page.IsDirty &&
                        save.Visibility == Visibility.Collapsed &&
                        discard.Visibility == Visibility.Collapsed,
                        context + " sorted confirmation must leave the editor clean");
                    page.Dispose();
                }
            }

            Localizer.CurrentLanguage = AppLanguage.English;
            SystemTheme.SetVisualModeOverride(false);
        }

        private static void VerifyCrossPageSettingsMergeOrder(
            bool quickFirst)
        {
            using (var fixture = new PersistenceFixture())
            {
                var initial = AppSettings.CreateDefault();
                initial.DefaultProfileKey = "night";
                initial.Profiles = new List<ProfileSetting>
                {
                    new ProfileSetting
                    {
                        Key = "work",
                        TargetBrightness = 41,
                        MonitorOverrides = new List<MonitorProfileOverride>
                        {
                            new MonitorProfileOverride
                            {
                                MonitorId = "FIXTURE-MONITOR",
                                TargetBrightness = 37
                            }
                        }
                    }
                };
                var scheduler = new MonitorCommandScheduler();
                var shell = new ProductShellWindow(
                    initial,
                    new MonitorSnapshotService(
                        delegate { return Snapshot(); },
                        TimeSpan.FromSeconds(2)),
                    scheduler,
                    new AppCommandRegistry(),
                    delegate(AppSettings value)
                    {
                        SettingsService.Save(value, fixture.SettingsPath);
                    },
                    new NoopMonitorWriter(),
                    new RecordingWindowBackdropController());

                Expect(
                    shell.TryShowPage(ProductPage.QuickBrightness),
                    "Quick page must be created by first navigation");
                var quick = (QuickBrightnessPage)Field(
                    shell, "quickBrightnessPage");
                Expect(
                    shell.TryShowPage(ProductPage.Settings),
                    "Settings page must be created by first navigation");
                var settings = (SettingsPage)Field(shell, "settingsPage");
                Action saveQuick = delegate
                {
                    var inputs = (TextBox[])Field(quick, "inputs");
                    var values = new[] { 11, 44, 66, 88 };
                    for (var index = 0; index < inputs.Length; index += 1)
                    {
                        inputs[index].Text = values[index].ToString(
                            CultureInfo.InvariantCulture);
                    }
                    quick.Save();
                };
                Action saveSettings = delegate
                {
                    Startup(settings).IsChecked = false;
                    SelectTag(Refresh(settings), "15");
                    SelectTag(
                        ThemePreference(settings),
                        AppThemePreference.Dark.ToString());
                    Motion(settings).IsChecked = false;
                    Material(settings).IsChecked = false;
                    settings.Save();
                };

                if (quickFirst)
                {
                    saveQuick();
                    saveSettings();
                }
                else
                {
                    saveSettings();
                    saveQuick();
                }

                var document = new System.Xml.XmlDocument();
                document.Load(fixture.SettingsPath);
                var root = document.DocumentElement;
                Expect(
                    root != null &&
                    root.SelectSingleNode("showStartupFlyout").InnerText ==
                        "false" &&
                    root.SelectSingleNode("refreshIntervalSeconds").InnerText ==
                        "15" &&
                    root.SelectSingleNode("defaultProfileKey").InnerText ==
                        "night" &&
                    root.SelectSingleNode("themePreference").InnerText ==
                        "Dark" &&
                    root.SelectSingleNode("enableMotion").InnerText ==
                        "false" &&
                    root.SelectSingleNode("enableTransparency").InnerText ==
                        "false",
                    (quickFirst ? "Quick -> Settings" : "Settings -> Quick") +
                    " must preserve every non-quick settings field");
                var presetNode = root.SelectSingleNode(
                    "quickBrightnessPresets");
                Expect(
                    presetNode != null &&
                    presetNode.InnerText == "11,44,66,88",
                    (quickFirst ? "Quick -> Settings" : "Settings -> Quick") +
                    " must preserve the saved quick values");
                var profile = root.SelectSingleNode(
                    "profiles/profile[@key='work']");
                var monitorOverride = profile == null
                    ? null
                    : profile.SelectSingleNode(
                        "override[@monitorId='FIXTURE-MONITOR']");
                Expect(
                    profile != null &&
                    profile.Attributes["target"].Value == "41" &&
                    monitorOverride != null &&
                    monitorOverride.Attributes["target"].Value == "37",
                    (quickFirst ? "Quick -> Settings" : "Settings -> Quick") +
                    " must preserve compatibility profile XML");

                shell.AllowClose();
                shell.Close();
                scheduler.Dispose();
            }
        }

        private static void VerifyLiveThemeAndEffects()
        {
            var page = new SettingsPage(AppSettings.CreateDefault(), delegate(AppSettings value) { });
            var themeEvents = 0;
            EventHandler handler = delegate { themeEvents += 1; };
            Theme.ThemeChanged += handler;

            SelectTag(ThemePreference(page), AppThemePreference.Dark.ToString());
            Expect(SystemTheme.IsDarkMode && themeEvents == 1, "Dark selection must apply live and publish ThemeChanged once");
            SelectTag(ThemePreference(page), AppThemePreference.Light.ToString());
            Expect(!SystemTheme.IsDarkMode && themeEvents == 2, "Light selection must apply live");
            SelectTag(ThemePreference(page), AppThemePreference.System.ToString());
            Expect(themeEvents == 3, "System selection must apply live");

            Material(page).IsChecked = false;
            Expect(MotionPolicy.Current.UserEffectsEnabled,
                "material changes must not disable interface motion");
            Motion(page).IsChecked = false;
            Expect(!MotionPolicy.Current.AnimationsEnabled, "motion off must update MotionPolicy live");
            Motion(page).IsChecked = true;
            Expect(MotionPolicy.Current.UserEffectsEnabled, "motion on must update MotionPolicy live");
            var independent = AppSettings.CreateDefault();
            independent.EnableMotion = false;
            independent.EnableTransparency = true;
            Expect(!MotionPolicy.For(independent, true, false).AnimationsEnabled,
                "MotionPolicy must consume only EnableMotion");
            independent.EnableMotion = true;
            independent.EnableTransparency = false;
            Expect(!TransparencyPolicy.IsEnabled(independent, true, false),
                "TransparencyPolicy must consume only EnableTransparency");
            Expect(MotionPolicy.ContinuousInputMilliseconds == 0, "continuous brightness input must remain zero-duration");

            Theme.ThemeChanged -= handler;
            page.Discard();
            page.Dispose();
            SystemTheme.ApplyPreference(AppThemePreference.Light);
        }

        private static void VerifyStableThemeRoles()
        {
            SystemTheme.ApplyPreference(AppThemePreference.Light);
            var background = (SolidColorBrush)Theme.BgBrush();
            var surface = (SolidColorBrush)Theme.SurfaceBrush();
            var text = (SolidColorBrush)Theme.TextBrush();
            var accent = (SolidColorBrush)Theme.AccentBrush();
            var button = Theme.ActionButton("Probe", false);
            button.ApplyTemplate();
            var chrome = button.Template.FindName("Chrome", button) as Border;
            var checkBox = new CheckBox { Style = Theme.BuildCheckBoxStyle(), Content = "Check" };
            checkBox.ApplyTemplate();
            var checkChrome = checkBox.Template.FindName("Box", checkBox) as Border;
            var combo = new ComboBox { Style = Theme.BuildComboBoxStyle() };
            combo.Items.Add("One");
            combo.SelectedIndex = 0;
            combo.ApplyTemplate();
            var comboChrome = combo.Template.FindName("Chrome", combo) as Border;
            var beforeBackground = background.Color;
            var beforeText = text.Color;
            var beforeSurface = surface.Color;
            var beforeCard = ((SolidColorBrush)Theme.CardBrush()).Color;

            SystemTheme.ApplyPreference(AppThemePreference.Dark);
            PumpOnce();
            Expect(object.ReferenceEquals(background, Theme.BgBrush()), "theme background role must use one stable brush");
            Expect(object.ReferenceEquals(text, Theme.TextBrush()), "theme text role must use one stable brush");
            Expect(object.ReferenceEquals(accent, Theme.AccentBrush()), "theme accent role must use one stable brush");
            Expect(
                background.Color != beforeBackground &&
                text.Color != beforeText &&
                accent.Color != SystemTheme.AccentColor,
                "stable theme role colors must mutate in place");
            Expect(
                object.ReferenceEquals(button.Background, surface) &&
                chrome != null &&
                object.ReferenceEquals(chrome.Background, surface) &&
                ((SolidColorBrush)chrome.Background).Color != beforeSurface,
                "existing control and template children must observe the same mutated role brush");
            Expect(
                checkChrome != null &&
                comboChrome != null &&
                object.ReferenceEquals(checkChrome.Background, Theme.CardBrush()) &&
                object.ReferenceEquals(comboChrome.Background, Theme.CardBrush()) &&
                ((SolidColorBrush)checkChrome.Background).Color != beforeCard &&
                ((SolidColorBrush)comboChrome.Background).Color != beforeCard,
                "existing checkbox and combo templates must observe the shared mutable card role");
        }

        private static void VerifyLiveCloseHoverRole()
        {
            var owner = new Window();
            var titleBar = (Grid)Theme.BuildTitleBar("Probe", owner);
            var actions = titleBar.Children
                .OfType<StackPanel>()
                .First();
            var closeButton = actions.Children
                .OfType<Button>()
                .Last();
            var closeHover =
                Theme.CloseHoverBrush() as SolidColorBrush;
            Expect(
                closeHover != null &&
                string.Equals(
                    Convert.ToString(closeButton.Tag),
                    "Close",
                    StringComparison.Ordinal),
                "close button must expose the shared danger role to the hover adapter");

            var refresh = typeof(Theme).GetMethod(
                "RefreshPaletteForVerification",
                BindingFlags.Static | BindingFlags.NonPublic);
            var clear = typeof(Theme).GetMethod(
                "ClearPaletteVerificationOverride",
                BindingFlags.Static | BindingFlags.NonPublic);
            Expect(
                refresh != null && clear != null,
                "Theme must expose a controllable palette refresh seam for offscreen verification");
            if (closeHover == null || refresh == null || clear == null)
            {
                return;
            }

            var danger = Color.FromRgb(196, 43, 28);
            var highContrast = Color.FromRgb(13, 117, 211);
            try
            {
                refresh.Invoke(
                    null,
                    new object[] { false, highContrast, Colors.White });
                var role = closeHover;
                Expect(
                    role.Color == danger,
                    "normal close-hover role must use the product danger color");
                MotionPolicy.RefreshSystemPolicy(false, false);
                closeButton.RaiseEvent(new MouseEventArgs(
                    Mouse.PrimaryDevice,
                    0)
                {
                    RoutedEvent = Mouse.MouseEnterEvent
                });
                var appliedHover =
                    closeButton.Background as SolidColorBrush;
                Expect(
                    appliedHover != null &&
                    appliedHover.Color == danger,
                    "mounted close button must consume the danger role through the reduced-motion hover adapter");
                refresh.Invoke(
                    null,
                    new object[] { true, highContrast, Colors.White });
                Expect(
                    object.ReferenceEquals(role, closeHover) &&
                    role.Color == highContrast,
                    "existing close-hover role must keep brush identity and adopt the high-contrast Highlight color");
                refresh.Invoke(
                    null,
                    new object[] { false, highContrast, Colors.White });
                Expect(
                    object.ReferenceEquals(role, closeHover) &&
                    role.Color == danger,
                    "existing close-hover role must return to danger color without template reconstruction");
            }
            finally
            {
                MotionPolicy.RefreshSystemPolicy(true, false);
                clear.Invoke(null, null);
            }
        }

        private static void VerifyLivePrimaryHoverRole()
        {
            var primaryHoverMethod = typeof(Theme).GetMethod(
                "PrimaryHoverBrush",
                BindingFlags.Static | BindingFlags.NonPublic);
            Expect(
                primaryHoverMethod != null,
                "Theme must expose a shared primary-hover brush role");
            if (primaryHoverMethod == null)
            {
                return;
            }

            var role = primaryHoverMethod.Invoke(null, null) as SolidColorBrush;
            Expect(
                role != null,
                "primary-hover role must be a mutable solid brush");
            if (role == null)
            {
                return;
            }

            try
            {
                foreach (var isDark in new[] { false, true })
                {
                    SystemTheme.SetVisualModeOverride(isDark);
                    Theme.NotifyThemeChanged();
                    var normal = Theme.AccentBrush() as SolidColorBrush;
                    var primaryHover =
                        primaryHoverMethod.Invoke(null, null) as SolidColorBrush;
                    Expect(
                        object.ReferenceEquals(role, primaryHover) &&
                        normal != null &&
                        primaryHover.Color != normal.Color,
                        (isDark ? "dark" : "light") +
                        " primary hover must keep identity and differ from normal accent");
                }
            }
            finally
            {
                SystemTheme.SetVisualModeOverride(false);
                Theme.NotifyThemeChanged();
            }
        }

        private static void VerifyDynamicPressMotion()
        {
            var settings = AppSettings.CreateDefault();
            settings.EnableMotion = false;
            MotionPolicy.ApplySettings(settings);
            var button = Theme.ActionButton("Motion", false);
            Expect(!(button.RenderTransform is ScaleTransform),
                "press motion must bind without a fractional-pixel scale transform");

            settings.EnableMotion = true;
            MotionPolicy.ApplySettings(settings);
            button.RaiseEvent(new MouseButtonEventArgs(
                Mouse.PrimaryDevice, 0, MouseButton.Left)
            {
                RoutedEvent = UIElement.PreviewMouseLeftButtonDownEvent
            });
            PumpOnce();
            Expect(
                button.HasAnimatedProperties || button.Opacity < 1,
                "an existing button must query MotionPolicy when press occurs");

            settings.EnableMotion = false;
            MotionPolicy.ApplySettings(settings);
            PumpOnce();
            Expect(
                !button.HasAnimatedProperties &&
                Math.Abs(button.Opacity - 1) < 0.001,
                "disabling effects must clear animation and reset button opacity");
            Expect(MotionPolicy.ContinuousInputMilliseconds == 0, "continuous brightness input must remain zero-duration");
        }

        private static void VerifyBackdropContract()
        {
            var adapter = typeof(BackdropService).Assembly.GetType("LumaDeckApp.IDwmBackdropAdapter");
            var controller = typeof(BackdropService).Assembly.GetType("LumaDeckApp.IWindowBackdropController");
            var none = Enum.GetNames(typeof(BackdropKind)).Contains("None");
            Expect(adapter != null && controller != null, "backdrop must expose injectable adapter/controller seams");
            Expect(none, "disabled effects must have an explicit DWM None backdrop state");

            var dwm = new RecordingDwmBackdropAdapter();
            BackdropService.Apply(
                new IntPtr(1), BackdropKind.MainWindow, true, false, true, dwm);
            BackdropService.Apply(
                new IntPtr(1), BackdropKind.MainWindow, false, false, true, dwm);
            BackdropService.Apply(
                new IntPtr(1), BackdropKind.MainWindow, true, true, true, dwm);
            Expect(
                dwm.Kinds.SequenceEqual(new[]
                {
                    BackdropKind.MainWindow,
                    BackdropKind.None,
                    BackdropKind.None
                }),
                "backdrop adapter must receive enable, disable, and high-contrast transitions");

            var scheduler = new MonitorCommandScheduler();
            var windowBackdrop = new RecordingWindowBackdropController();
            var shell = new ProductShellWindow(
                AppSettings.CreateDefault(),
                new MonitorSnapshotService(
                    delegate { return Snapshot(); }, TimeSpan.FromSeconds(2)),
                scheduler,
                new AppCommandRegistry(),
                delegate(AppSettings value) { },
                new NoopMonitorWriter(),
                windowBackdrop);
            shell.RequestPage(ProductPage.Settings);
            MotionPolicy.ApplySettings(AppSettings.CreateDefault());
            windowBackdrop.Effects.Clear();
            Material((SettingsPage)shell.ActivePageContent).IsChecked = false;
            Material((SettingsPage)shell.ActivePageContent).IsChecked = true;
            Expect(
                windowBackdrop.Effects.Count >= 2 &&
                !windowBackdrop.Effects[windowBackdrop.Effects.Count - 2] &&
                windowBackdrop.Effects[windowBackdrop.Effects.Count - 1],
                "existing main shell must reapply backdrop as live effects change");
            var backdropCount = windowBackdrop.Effects.Count;
            var systemParametersChanged = typeof(Theme).GetMethod(
                "OnSystemParametersChanged",
                BindingFlags.Static | BindingFlags.NonPublic);
            Expect(
                systemParametersChanged != null,
                "Theme must observe live Windows high-contrast and animation policy changes");
            if (systemParametersChanged != null)
            {
                systemParametersChanged.Invoke(
                    null,
                    new object[]
                    {
                        null,
                        new PropertyChangedEventArgs("HighContrast")
                    });
                Expect(
                    windowBackdrop.Effects.Count == backdropCount + 1,
                    "high-contrast environment notification must reapply the existing shell backdrop");
            }
            shell.AllowClose();
            shell.Close();
            scheduler.Dispose();
        }

        private static void VerifyDirtyGuard()
        {
            var scheduler = new MonitorCommandScheduler();
            var commands = new AppCommandRegistry();
            var failSave = false;
            var shell = Shell(commands, scheduler, delegate(AppSettings value)
            {
                if (failSave) { throw new IOException("controlled failure"); }
            });

            shell.RequestPage(ProductPage.Settings);
            var settings = (SettingsPage)shell.ActivePageContent;
            Startup(settings).IsChecked = false;

            shell.RequestPage(ProductPage.About);
            var firstGuard = Field(shell, "activeGuard");
            shell.RequestPage(ProductPage.Displays);
            Expect(
                firstGuard != null &&
                object.ReferenceEquals(firstGuard, Field(shell, "activeGuard")) &&
                shell.ActivePage == ProductPage.Settings,
                "repeated navigation requests must keep one guard and the current page");
            Click((Button)Field(shell, "guardDiscardButton"));
            Expect(
                shell.ActivePage == ProductPage.Displays &&
                !shell.HasActiveDirtyGuard,
                "repeated navigation must resolve to the latest requested target");

            shell.RequestPage(ProductPage.Settings);
            settings = (SettingsPage)shell.ActivePageContent;
            Startup(settings).IsChecked = false;
            var hideBeforeNavigationWins = shell.HideCompletionCount;
            shell.Close();
            shell.RequestPage(ProductPage.About);
            Click((Button)Field(shell, "guardDiscardButton"));
            Expect(
                shell.ActivePage == ProductPage.About &&
                shell.HideCompletionCount == hideBeforeNavigationWins,
                "a later navigation request must replace an earlier hide target");

            shell.RequestPage(ProductPage.Settings);
            settings = (SettingsPage)shell.ActivePageContent;
            Startup(settings).IsChecked = false;
            var hideBeforeCloseWins = shell.HideCompletionCount;
            shell.RequestPage(ProductPage.About);
            shell.Close();
            Click((Button)Field(shell, "guardDiscardButton"));
            Expect(
                shell.HideCompletionCount == hideBeforeCloseWins + 1,
                "a later hide request must replace an earlier navigation target");

            shell.RequestPage(ProductPage.Settings);
            settings = (SettingsPage)shell.ActivePageContent;
            Startup(settings).IsChecked = false;
            shell.RequestPage(ProductPage.About);
            Expect(
                !((FrameworkElement)Field(shell, "navigationRail")).IsEnabled &&
                !((FrameworkElement)Field(shell, "pageHost")).IsEnabled &&
                KeyboardNavigation.GetTabNavigation((DependencyObject)Field(shell, "activeGuard")) == KeyboardNavigationMode.Cycle,
                "dirty guard must disable background navigation and establish a keyboard focus cycle");
            Click((Button)Field(shell, "guardCancelButton"));
            Expect(
                ((FrameworkElement)Field(shell, "navigationRail")).IsEnabled &&
                ((FrameworkElement)Field(shell, "pageHost")).IsEnabled &&
                settings.IsDirty,
                "Cancel must retain input and restore background enabled state");

            var commandRegistry = new AppCommandRegistry();
            commandRegistry.Register(AppCommandId.OpenPanel, "open_full_panel", delegate
            {
                shell.RequestPage(ProductPage.Displays);
            });
            commandRegistry.Execute(AppCommandId.OpenPanel);
            Click((Button)Field(shell, "guardDiscardButton"));
            Expect(shell.ActivePage == ProductPage.Displays && !settings.IsDirty, "Discard must leave the dirty page");

            shell.RequestPage(ProductPage.Settings);
            settings = (SettingsPage)shell.ActivePageContent;
            Startup(settings).IsChecked = !Startup(settings).IsChecked.GetValueOrDefault();
            failSave = true;
            shell.RequestPage(ProductPage.About);
            Click((Button)Field(shell, "guardSaveButton"));
            Expect(
                shell.ActivePage == ProductPage.Settings &&
                shell.HasActiveDirtyGuard &&
                settings.IsDirty,
                "guard Save failure must remain on the dirty page");
            Click((Button)Field(shell, "guardCancelButton"));
            failSave = false;

            shell.RequestPage(ProductPage.About);
            Click((Button)Field(shell, "guardSaveButton"));
            Expect(
                shell.ActivePage == ProductPage.About &&
                !shell.HasActiveDirtyGuard &&
                !settings.IsDirty,
                "guard Save success must clear dirty state and complete navigation");
            shell.RequestPage(ProductPage.Settings);
            settings = (SettingsPage)shell.ActivePageContent;
            Startup(settings).IsChecked =
                !Startup(settings).IsChecked.GetValueOrDefault();

            shell.Close();
            Expect(shell.HasActiveDirtyGuard && !Field<bool>(shell, "pagesDisposed"), "close must be guarded offscreen");
            Click((Button)Field(shell, "guardCancelButton"));

            InvokeEscape(shell);
            Expect(shell.HasActiveDirtyGuard, "Escape must route through the dirty guard");
            Click((Button)Field(shell, "guardCancelButton"));

            shell.WindowState = WindowState.Minimized;
            Method(shell, "OnStateChanged").Invoke(
                shell, new object[] { shell, EventArgs.Empty });
            PumpOnce();
            Expect(shell.HasActiveDirtyGuard && shell.WindowState != WindowState.Minimized, "minimize/hide must route through the dirty guard");
            Click((Button)Field(shell, "guardDiscardButton"));

            shell.AllowClose();
            shell.Close();
            scheduler.Dispose();
        }

        private static void VerifyGuardKeyboardFocusContract()
        {
            VerifyGuardFocusResolution("cancel");
            VerifyGuardFocusResolution("escape");
            VerifyGuardFocusResolution("save");
            VerifyGuardFocusResolution("discard");
            VerifyGuardFocusResolution("save-failure");
            VerifyGuardFocusResolution("hide");
            VerifyGuardFocusResolution("exit");
            VerifyGuardFocusResolution("closing");
        }

        private static void VerifyGuardFocusResolution(
            string resolution)
        {
            var scheduler = new MonitorCommandScheduler();
            var focus = new RecordingFocusController();
            var failSave = resolution == "save-failure";
            var exitResolved = false;
            var shell = new ProductShellWindow(
                AppSettings.CreateDefault(),
                new MonitorSnapshotService(
                    delegate { return Snapshot(); }, TimeSpan.FromSeconds(2)),
                scheduler,
                new AppCommandRegistry(),
                delegate(AppSettings value)
                {
                    if (failSave)
                    {
                        throw new IOException(
                            "controlled focus save failure");
                    }
                },
                new NoopMonitorWriter(),
                new RecordingWindowBackdropController(),
                focus);
            focus.Root = shell.Content as DependencyObject;
            shell.RequestPage(ProductPage.Settings);
            var settings = (SettingsPage)shell.ActivePageContent;
            var previous = Startup(settings);
            focus.Current = previous;
            previous.IsChecked = false;
            if (resolution == "hide")
            {
                shell.Close();
            }
            else if (resolution == "exit")
            {
                shell.RequestExit(delegate
                {
                    exitResolved = true;
                    shell.AllowClose();
                    shell.Close();
                });
            }
            else
            {
                shell.RequestPage(ProductPage.About);
            }
            PumpOnce();

            var save = (Button)Field(shell, "guardSaveButton");
            Expect(
                focus.Calls.Count == 1 &&
                object.ReferenceEquals(focus.Calls[0], save),
                resolution + " guard must send keyboard focus to Save at Dispatcher Input priority");
            Expect(
                !((FrameworkElement)Field(shell, "titleBar")).IsEnabled &&
                !((FrameworkElement)Field(shell, "navigationRail")).IsEnabled &&
                !((FrameworkElement)Field(shell, "pageHost")).IsEnabled,
                resolution + " guard must disable every background focus surface");

            if (resolution == "cancel")
            {
                Click((Button)Field(shell, "guardCancelButton"));
            }
            else if (resolution == "escape")
            {
                InvokeEscape(shell);
                PumpOnce();
            }
            else if (resolution == "save")
            {
                Click((Button)Field(shell, "guardSaveButton"));
            }
            else if (resolution == "save-failure")
            {
                Click((Button)Field(shell, "guardSaveButton"));
                Expect(
                    shell.HasActiveDirtyGuard &&
                    object.ReferenceEquals(focus.Current, save) &&
                    focus.Calls.Count == 1,
                    "failed guard Save must retain the guard and keyboard focus on Save");
                Click((Button)Field(shell, "guardCancelButton"));
                Expect(
                    object.ReferenceEquals(focus.Current, previous),
                    "Cancel after failed Save must restore the original Settings focus target");
                shell.AllowClose();
                shell.Close();
                scheduler.Dispose();
                return;
            }
            else if (resolution == "discard")
            {
                Click((Button)Field(shell, "guardDiscardButton"));
            }
            else if (resolution == "hide")
            {
                Click((Button)Field(shell, "guardDiscardButton"));
                Expect(
                    focus.Calls.Count == 1,
                    "guarded Hide must not focus the detached Settings target or hidden tree");
                shell.AllowClose();
                shell.Close();
                scheduler.Dispose();
                return;
            }
            else if (resolution == "exit")
            {
                Click((Button)Field(shell, "guardDiscardButton"));
                Expect(
                    exitResolved && focus.Calls.Count == 1,
                    "guarded Exit must not focus the detached Settings target or disposed tree");
                scheduler.Dispose();
                return;
            }
            else
            {
                shell.AllowClose();
                shell.Close();
                PumpOnce();
                Expect(
                    focus.Calls.Count == 1,
                    "closing with a guard must not restore focus into controls being disposed");
                scheduler.Dispose();
                return;
            }

            if (resolution == "cancel" ||
                resolution == "escape")
            {
                Expect(
                    focus.Calls.Count == 2 &&
                    object.ReferenceEquals(focus.Calls[1], previous) &&
                    focus.SuccessfulCalls.Count == 2,
                    resolution + " guard removal must restore the original keyboard focus target");
            }
            else
            {
                var destination = focus.Calls.LastOrDefault();
                var page = Field(shell, "pageHost") as ContentControl;
                var navigation = (IDictionary)Field(
                    shell,
                    "navigationButtons");
                var selectedNavigation =
                    navigation[ProductPage.About] as IInputElement;
                Expect(
                    shell.ActivePage == ProductPage.About &&
                    focus.Calls.Count == 2 &&
                    !focus.Calls.Contains(previous) &&
                    focus.SuccessfulCalls.Count == 2 &&
                    (IsDescendantOf(
                        destination,
                        page == null
                            ? null
                            : page.Content as DependencyObject) ||
                     object.ReferenceEquals(
                        destination,
                        selectedNavigation)),
                    resolution + " guard resolution must focus the new active page or selected navigation");
            }
            Expect(
                ((FrameworkElement)Field(shell, "titleBar")).IsEnabled &&
                ((FrameworkElement)Field(shell, "navigationRail")).IsEnabled &&
                ((FrameworkElement)Field(shell, "pageHost")).IsEnabled,
                resolution + " guard removal must restore all background enabled states");
            shell.AllowClose();
            shell.Close();
            scheduler.Dispose();
        }

        private static void VerifyControllerSettingsPropagation()
        {
            var snapshot = Snapshot(Monitor("CHAIN", true));
            var snapshots = new MonitorSnapshotService(
                delegate { return snapshot; }, TimeSpan.FromSeconds(2));
            snapshots.RefreshAsync().Wait();
            var scheduler = new MonitorCommandScheduler();
            var saveCount = 0;
            AppSettings persisted = null;
            var controller = new TrayController(
                TestApplication(),
                false,
                AppSettings.CreateDefault(),
                snapshots,
                scheduler,
                delegate(AppSettings value)
                {
                    saveCount += 1;
                    persisted = value.Clone();
                },
                new NoopMonitorWriter(),
                new RecordingClipboardSink(),
                new RecordingProcessLauncher(),
                delegate { },
                new RecordingWindowBackdropController());
            var flyout = controller.EnsureFlyoutWindow();
            flyout.RefreshDisplays();
            PumpUntil(
                delegate { return ((IDictionary)Field(flyout, "rows")).Count == 1; },
                4000,
                "controller flyout row");
            var row = FirstDictionaryValue(Field(flyout, "rows"));
            var button = ((IEnumerable<Button>)Field(row, "quickBrightnessButtons")).First();
            var shell = controller.EnsureProductWindow();
            shell.RequestPage(ProductPage.Settings);
            var page = (SettingsPage)shell.ActivePageContent;
            SelectTag(Refresh(page), "15");
            Motion(page).IsChecked = false;
            Material(page).IsChecked = false;
            page.Save();

            Expect(
                saveCount == 1 &&
                controller.SettingsUpdateCount == 1 &&
                flyout.SettingsUpdateCount == 1 &&
                persisted != null &&
                persisted.RefreshIntervalSeconds == 15 &&
                !persisted.EnableMotion &&
                !persisted.EnableTransparency,
                "real controller Settings save must persist and propagate exactly once");
            Expect(
                object.ReferenceEquals(page, shell.ActivePageContent) &&
                page.SavedSettings.RefreshIntervalSeconds == 15,
                "Settings save propagation must not flow back and reset the originating page");
            Expect(
                object.ReferenceEquals(row, FirstDictionaryValue(Field(flyout, "rows"))) &&
                object.ReferenceEquals(
                    button,
                    ((IEnumerable<Button>)Field(row, "quickBrightnessButtons")).First()),
                "Settings propagation must preserve existing flyout row and button identity");
            controller.Dispose();
        }

        private static void VerifyGuardedExit()
        {
            VerifyCleanExit();
            VerifyExitResolution("cancel", false, 0, true);
            VerifyExitResolution("discard", false, 1, false);
            VerifyExitResolution("save", false, 1, false);
            VerifyExitResolution("save", true, 0, true);
        }

        private static void VerifyExternalExitSignalLifecycle()
        {
            VerifyExternalExitCancelThenDiscard();
            VerifyExternalExitFailedSaveThenSave();
            VerifyExternalExitBurstCoalescing();
            VerifyDisposedExternalExitListener();
            VerifyExternalExitAfterDispatcherShutdown();
            VerifyExternalExitDispatcherShutdownRace();
        }

        private static void VerifyExternalExitCancelThenDiscard()
        {
            var scheduler = new MonitorCommandScheduler();
            var shutdowns = 0;
            var callbacks = 0;
            var app = TestApplication();
            var controller = CreateDirtyExitController(
                app,
                scheduler,
                delegate(AppSettings value) { },
                delegate { shutdowns += 1; });
            var shell = controller.EnsureProductWindow();
            MakeSettingsDirty(shell);

            using (var listener = CreateExternalExitListener(
                app,
                controller,
                delegate { callbacks += 1; }))
            {
                SignalExternalExit();
                PumpUntil(
                    delegate { return callbacks == 1 && shell.HasActiveDirtyGuard; },
                    2000,
                    "first dirty external exit signal");
                Click((Button)Field(shell, "guardCancelButton"));

                SignalExternalExit();
                PumpUntil(
                    delegate { return callbacks == 2 && shell.HasActiveDirtyGuard; },
                    2000,
                    "second dirty external exit signal after Cancel");
                Click((Button)Field(shell, "guardDiscardButton"));
            }

            Expect(
                callbacks == 2 && shutdowns == 1,
                "Cancel followed by Discard must route two external exit callbacks and one shutdown");
        }

        private static void VerifyExternalExitFailedSaveThenSave()
        {
            var scheduler = new MonitorCommandScheduler();
            var shutdowns = 0;
            var callbacks = 0;
            var failSave = true;
            var app = TestApplication();
            var controller = CreateDirtyExitController(
                app,
                scheduler,
                delegate(AppSettings value)
                {
                    if (failSave)
                    {
                        throw new IOException("controlled repeated exit save failure");
                    }
                },
                delegate { shutdowns += 1; });
            var shell = controller.EnsureProductWindow();
            MakeSettingsDirty(shell);

            using (var listener = CreateExternalExitListener(
                app,
                controller,
                delegate { callbacks += 1; }))
            {
                SignalExternalExit();
                PumpUntil(
                    delegate { return callbacks == 1 && shell.HasActiveDirtyGuard; },
                    2000,
                    "first failed-save external exit signal");
                var guard = Field(shell, "activeGuard");
                Click((Button)Field(shell, "guardSaveButton"));
                Expect(
                    shell.HasActiveDirtyGuard &&
                    object.ReferenceEquals(guard, Field(shell, "activeGuard")),
                    "failed external exit Save must retain its guard");

                failSave = false;
                SignalExternalExit();
                PumpUntil(
                    delegate { return callbacks == 2 && shell.HasActiveDirtyGuard; },
                    2000,
                    "second external exit signal after failed Save");
                Expect(
                    shell.HasActiveDirtyGuard &&
                    object.ReferenceEquals(guard, Field(shell, "activeGuard")),
                    "second external exit after failed Save must reuse the active guard");
                Click((Button)Field(shell, "guardSaveButton"));
            }

            Expect(
                callbacks == 2 && shutdowns == 1,
                "failed Save followed by successful Save must route two callbacks and one shutdown");
        }

        private static void VerifyExternalExitBurstCoalescing()
        {
            var scheduler = new MonitorCommandScheduler();
            var shutdowns = 0;
            var callbacks = 0;
            var app = TestApplication();
            var controller = CreateDirtyExitController(
                app,
                scheduler,
                delegate(AppSettings value) { },
                delegate { shutdowns += 1; });
            var shell = controller.EnsureProductWindow();
            MakeSettingsDirty(shell);

            using (var listener = CreateExternalExitListener(
                app,
                controller,
                delegate { callbacks += 1; }))
            {
                SignalExternalExit();
                PumpUntil(
                    delegate { return callbacks == 1 && shell.HasActiveDirtyGuard; },
                    2000,
                    "initial external exit guard");
                var guard = Field(shell, "activeGuard");

                SignalExternalExit();
                SignalExternalExit();
                PumpUntil(
                    delegate
                    {
                        return callbacks >= 2 &&
                            shell.HasActiveDirtyGuard &&
                            object.ReferenceEquals(
                                guard,
                                Field(shell, "activeGuard"));
                    },
                    2000,
                    "coalesced external exit burst");
                Expect(
                    shell.HasActiveDirtyGuard &&
                    object.ReferenceEquals(guard, Field(shell, "activeGuard")),
                    "external exit bursts must not stack dirty guards");
                Click((Button)Field(shell, "guardDiscardButton"));
            }

            Expect(
                shutdowns == 1,
                "coalesced external exit burst must preserve one final shutdown continuation");
        }

        private static void VerifyDisposedExternalExitListener()
        {
            var scheduler = new MonitorCommandScheduler();
            var callbacks = 0;
            var app = TestApplication();
            var controller = CreateDirtyExitController(
                app,
                scheduler,
                delegate(AppSettings value) { },
                delegate { });
            controller.EnsureProductWindow();

            var listener = CreateExternalExitListener(
                app,
                controller,
                delegate { callbacks += 1; });
            using (listener)
            using (var signal = EventWaitHandle.OpenExisting("LumaDeckApp.ExitSignal"))
            {
                listener.Dispose();
                signal.Set();
                PumpUntil(
                    delegate
                    {
                        return callbacks == 0 &&
                            Field<int>(listener, "handlesDisposed") == 1 &&
                            !((Thread)Field(listener, "worker")).IsAlive;
                    },
                    2000,
                    "disposed external exit listener cleanup");
            }

            Expect(
                callbacks == 0,
                "disposed external exit listener must suppress later callbacks");
            Expect(
                ((EventWaitHandle)Field(listener, "signal")).SafeWaitHandle.IsClosed &&
                ((EventWaitHandle)Field(listener, "stop")).SafeWaitHandle.IsClosed,
                "disposed external exit listener must close both event handles");
            controller.Dispose();
        }

        private static void VerifyExternalExitAfterDispatcherShutdown()
        {
            using (var fixture = new DispatcherShutdownFixture(false))
            {
                fixture.WaitForReady();
                Expect(
                    fixture.StartupFailure == null && fixture.Listener != null,
                    "shutdown fixture must create the production exit listener");
                if (fixture.StartupFailure != null || fixture.Listener == null)
                {
                    return;
                }

                fixture.ShutdownDispatcher();
                WaitUntil(
                    delegate { return fixture.DispatcherStopped.WaitOne(0); },
                    2000,
                    "dispatcher shutdown before external signal");
                SignalExternalExit();
                fixture.Listener.Dispose();
                fixture.WaitForListenerCleanup();
                Expect(
                    fixture.Callbacks == 0,
                    "shutdown dispatcher must suppress external exit callbacks without worker failure");
            }
        }

        private static void VerifyExternalExitDispatcherShutdownRace()
        {
            using (var fixture = new DispatcherShutdownFixture(true))
            {
                fixture.WaitForReady();
                Expect(
                    fixture.StartupFailure == null && fixture.Listener != null,
                    "shutdown-race fixture must create the production exit listener");
                if (fixture.StartupFailure != null || fixture.Listener == null)
                {
                    return;
                }

                SignalExternalExit();
                WaitUntil(
                    delegate { return fixture.DispatcherStopped.WaitOne(0); },
                    2000,
                    "dispatcher shutdown during exit dispatch");
                fixture.Listener.Dispose();
                fixture.WaitForListenerCleanup();
                Expect(
                    fixture.Callbacks == 0,
                    "dispatcher-close BeginInvoke rejection must not terminate the worker or invoke exit");
            }
        }

        private static TrayController CreateDirtyExitController(
            Application app,
            MonitorCommandScheduler scheduler,
            Action<AppSettings> save,
            Action shutdown)
        {
            return new TrayController(
                app,
                false,
                AppSettings.CreateDefault(),
                new MonitorSnapshotService(
                    delegate { return Snapshot(); }, TimeSpan.FromSeconds(2)),
                scheduler,
                save,
                new NoopMonitorWriter(),
                new RecordingClipboardSink(),
                new RecordingProcessLauncher(),
                shutdown,
                new RecordingWindowBackdropController());
        }

        private static void MakeSettingsDirty(ProductShellWindow shell)
        {
            shell.RequestPage(ProductPage.Settings);
            Startup((SettingsPage)shell.ActivePageContent).IsChecked = false;
        }

        private static void VerifyCleanExit()
        {
            var shutdowns = 0;
            var app = TestApplication();
            var controller = new TrayController(
                app,
                false,
                AppSettings.CreateDefault(),
                new MonitorSnapshotService(
                    delegate { return Snapshot(); }, TimeSpan.FromSeconds(2)),
                new MonitorCommandScheduler(),
                delegate(AppSettings value) { },
                new NoopMonitorWriter(),
                new RecordingClipboardSink(),
                new RecordingProcessLauncher(),
                delegate { shutdowns += 1; },
                new RecordingWindowBackdropController());
            controller.EnsureProductWindow();
            using (var listener = CreateExternalExitListener(app, controller, null))
            {
                if (listener == null)
                {
                    controller.Dispose();
                    return;
                }
                SignalExternalExit();
                PumpUntil(
                    delegate { return shutdowns == 1; },
                    2000,
                    "clean external exit signal");
            }
            Expect(
                shutdowns == 1,
                "external Exit must immediately continue when no page is dirty");
        }

        private static void VerifyExitResolution(
            string resolution,
            bool failSave,
            int expectedShutdowns,
            bool expectGuardAfterResolution)
        {
            var scheduler = new MonitorCommandScheduler();
            var shutdowns = 0;
            var app = TestApplication();
            var controller = new TrayController(
                app,
                false,
                AppSettings.CreateDefault(),
                new MonitorSnapshotService(
                    delegate { return Snapshot(); }, TimeSpan.FromSeconds(2)),
                scheduler,
                delegate(AppSettings value)
                {
                    if (failSave) { throw new IOException("controlled exit save failure"); }
                },
                new NoopMonitorWriter(),
                new RecordingClipboardSink(),
                new RecordingProcessLauncher(),
                delegate { shutdowns += 1; },
                new RecordingWindowBackdropController());
            var shell = controller.EnsureProductWindow();
            shell.RequestPage(ProductPage.Settings);
            var settings = (SettingsPage)shell.ActivePageContent;
            Startup(settings).IsChecked = false;
            using (var listener = CreateExternalExitListener(app, controller, null))
            {
                if (listener == null)
                {
                    controller.Dispose();
                    return;
                }
                SignalExternalExit();
                PumpUntil(
                    delegate { return shell.HasActiveDirtyGuard; },
                    2000,
                    "dirty external exit signal");
            }
            Expect(shell.HasActiveDirtyGuard, "dirty AppCommand Exit must open the shell guard");

            if (resolution == "cancel")
            {
                Click((Button)Field(shell, "guardCancelButton"));
            }
            else if (resolution == "discard")
            {
                Click((Button)Field(shell, "guardDiscardButton"));
            }
            else
            {
                Click((Button)Field(shell, "guardSaveButton"));
            }

            Expect(
                shutdowns == expectedShutdowns,
                "guarded Exit " + resolution + " must execute the injected shutdown continuation correctly");
            if (expectGuardAfterResolution)
            {
                Expect(
                    failSave ? shell.HasActiveDirtyGuard : !shell.HasActiveDirtyGuard,
                    "guarded Exit " + resolution + " must preserve the expected modal state");
                controller.Dispose();
            }
        }

        private static IDisposable CreateExternalExitListener(
            Application app,
            TrayController controller,
            Action callback)
        {
            var controllerExit = typeof(TrayController).GetMethod(
                "RequestExit",
                BindingFlags.Instance | BindingFlags.NonPublic,
                null,
                Type.EmptyTypes,
                null);
            var createSignal = typeof(Program).GetMethod(
                "CreateExitSignal",
                BindingFlags.Static | BindingFlags.NonPublic,
                null,
                new[] { typeof(Application), typeof(Action) },
                null);
            Expect(
                controllerExit != null && createSignal != null,
                "external exit signal must dispatch through TrayController.RequestExit");
            if (controllerExit == null || createSignal == null)
            {
                return null;
            }

            var requestExit = new Action(delegate
            {
                if (callback != null)
                {
                    callback();
                }
                controllerExit.Invoke(controller, null);
            });
            return (IDisposable)createSignal.Invoke(
                null,
                new object[] { app, requestExit });
        }

        private static void SignalExternalExit()
        {
            using (var signal = EventWaitHandle.OpenExisting("LumaDeckApp.ExitSignal"))
            {
                signal.Set();
            }
        }

        private static void VerifyHiddenSystemThemeReopen()
        {
            var dark = false;
            Func<SystemThemeValues> reader = delegate
            {
                return new SystemThemeValues
                {
                    IsDarkMode = dark,
                    AccentColor = Color.FromRgb(0, 103, 192),
                    TransparencyEffectsEnabled = true
                };
            };
            SystemTheme.RefreshPreference(AppThemePreference.System, reader);
            var scheduler = new MonitorCommandScheduler();
            var controller = new TrayController(
                TestApplication(),
                false,
                new AppSettings
                {
                    ThemePreference = AppThemePreference.System,
                    EnableMotion = true,
                    EnableTransparency = true
                },
                new MonitorSnapshotService(
                    delegate { return Snapshot(); }, TimeSpan.FromSeconds(2)),
                scheduler,
                delegate(AppSettings value) { },
                new NoopMonitorWriter(),
                new RecordingClipboardSink(),
                new RecordingProcessLauncher(),
                delegate { },
                new RecordingWindowBackdropController(),
                reader);
            var shell = controller.EnsureProductWindow();
            var before = shell.ThemeRefreshCount;
            dark = true;
            var reopened = controller.EnsureProductWindow();
            PumpOnce();
            Expect(
                object.ReferenceEquals(shell, reopened) &&
                SystemTheme.IsDarkMode &&
                shell.ThemeRefreshCount == before + 1,
                "reopening a hidden System-theme shell must publish one update on environment change");
            controller.EnsureProductWindow();
            PumpOnce();
            Expect(
                shell.ThemeRefreshCount == before + 1,
                "unchanged hidden System-theme reopen must not publish a duplicate update");
            controller.Dispose();
            SystemTheme.ApplyPreference(AppThemePreference.Light);
        }

        private static void VerifyLiveSystemPreferenceNotification()
        {
            var notificationType = typeof(TrayController).Assembly.GetType(
                "LumaDeckApp.SystemPreferenceNotificationSource",
                false);
            var notificationInterface =
                typeof(TrayController).Assembly.GetType(
                    "LumaDeckApp.ISystemPreferenceNotificationSource",
                    false);
            var constructor = typeof(TrayController)
                .GetConstructors(
                    BindingFlags.Instance | BindingFlags.NonPublic)
                .FirstOrDefault(delegate(ConstructorInfo candidate)
                {
                    var parameters = candidate.GetParameters();
                    return notificationInterface != null &&
                        parameters.Length > 0 &&
                        parameters[parameters.Length - 1].ParameterType ==
                            notificationInterface;
                });
            Expect(
                notificationType != null &&
                notificationInterface != null &&
                constructor != null,
                "TrayController must own an injectable System preference notification source");
            if (notificationType == null ||
                notificationInterface == null ||
                constructor == null)
            {
                return;
            }

            var notificationSource =
                Activator.CreateInstance(notificationType, true);
            var notify = notificationType.GetMethod(
                "NotifyPreferenceChanged",
                BindingFlags.Instance | BindingFlags.NonPublic);
            Expect(
                notify != null,
                "System preference source must share one notification path for Windows and injected events");
            if (notify == null)
            {
                return;
            }

            var dark = false;
            var accent = Color.FromRgb(0, 103, 192);
            var transparency = true;
            Func<SystemThemeValues> reader = delegate
            {
                return new SystemThemeValues
                {
                    IsDarkMode = dark,
                    AccentColor = accent,
                    TransparencyEffectsEnabled = transparency
                };
            };
            var snapshot = Snapshot(Monitor("LIVE-THEME", true));
            var snapshots = new MonitorSnapshotService(
                delegate { return snapshot; },
                TimeSpan.FromSeconds(2));
            var scheduler = new MonitorCommandScheduler();
            var backdrop = new RecordingWindowBackdropController();
            var app = TestApplication();
            var controller = (TrayController)constructor.Invoke(
                new object[]
                {
                    app,
                    false,
                    new AppSettings
                    {
                        ThemePreference = AppThemePreference.System,
                        EnableMotion = true,
                        EnableTransparency = true
                    },
                    snapshots,
                    scheduler,
                    new Action<AppSettings>(delegate(AppSettings value) { }),
                    new NoopMonitorWriter(),
                    new RecordingClipboardSink(),
                    new RecordingProcessLauncher(),
                    new Action(delegate { }),
                    backdrop,
                    reader,
                    notificationSource
                });
            var shell = controller.EnsureProductWindow();
            shell.RefreshDisplays();
            PumpUntil(
                delegate { return shell.HasSettledMonitorRefresh; },
                3000,
                "mounted shell monitor rows");
            var displays = (DisplaysPage)Field(shell, "displaysPage");
            var displayRow = FirstDictionaryValue(
                Field(displays, "monitorRows"));
            var displayPanel = (Panel)Field(displays, "monitorListPanel");

            var flyout = new TrayFlyoutWindow(
                (AppCommandRegistry)Field(controller, "commands"),
                new AppSettings
                {
                    ThemePreference = AppThemePreference.System,
                    EnableMotion = true,
                    EnableTransparency = true
                },
                snapshots,
                scheduler,
                new NoopMonitorWriter(),
                NullTrayWriteStateSink.Instance,
                backdrop,
                new WpfFlyoutEntranceAdapter());
            Method(flyout, "ReconcileMonitorRows").Invoke(
                flyout,
                new object[]
                {
                    snapshot.Monitors,
                    snapshot.Inventory,
                    snapshot.ReconciliationNamespace
                });
            typeof(TrayController).GetField(
                "flyout",
                BindingFlags.Instance | BindingFlags.NonPublic)
                .SetValue(controller, flyout);
            var flyoutRow = FirstDictionaryValue(Field(flyout, "rows"));
            var flyoutPanel = (Panel)Field(flyout, "listPanel");
            var shellThemeBefore = shell.ThemeRefreshCount;
            var flyoutThemeBefore = Field<int>(flyout, "themeRefreshCount");
            var backdropBefore = backdrop.Effects.Count;

            dark = true;
            accent = Color.FromRgb(0, 160, 0);
            transparency = false;
            notify.Invoke(notificationSource, null);
            PumpUntil(
                delegate
                {
                    return SystemTheme.IsDarkMode &&
                        shell.ThemeRefreshCount > shellThemeBefore &&
                        Field<int>(flyout, "themeRefreshCount") >
                            flyoutThemeBefore;
                },
                3000,
                "live System preference notification");

            Expect(
                SystemTheme.IsDarkMode &&
                SystemTheme.AccentColor == accent &&
                !SystemTheme.TransparencyEffectsEnabled,
                "System notification must refresh theme, accent, and transparency together");
            Expect(
                object.ReferenceEquals(
                    displayRow,
                    FirstDictionaryValue(Field(displays, "monitorRows"))) &&
                object.ReferenceEquals(
                    PropertyValue(displayRow, "Element"),
                    displayPanel.Children[0]) &&
                object.ReferenceEquals(
                    flyoutRow,
                    FirstDictionaryValue(Field(flyout, "rows"))) &&
                object.ReferenceEquals(
                    PropertyValue(flyoutRow, "Element"),
                    flyoutPanel.Children[0]),
                "live System refresh must preserve mounted shell and flyout row identity and order");
            Expect(
                backdrop.Effects.Count >= backdropBefore + 2 &&
                !backdrop.Effects[backdrop.Effects.Count - 1],
                "live transparency changes must reapply both mounted backdrops");

            controller.ApplyExternalSettings(new AppSettings
            {
                ThemePreference = AppThemePreference.Light,
                EnableMotion = true,
                EnableTransparency = true
            });
            var explicitShellCount = shell.ThemeRefreshCount;
            var explicitFlyoutCount = Field<int>(flyout, "themeRefreshCount");
            dark = false;
            accent = Color.FromRgb(200, 20, 20);
            transparency = true;
            notify.Invoke(notificationSource, null);
            PumpOnce();
            Expect(
                !SystemTheme.IsDarkMode &&
                shell.ThemeRefreshCount == explicitShellCount &&
                Field<int>(flyout, "themeRefreshCount") ==
                    explicitFlyoutCount,
                "System notifications must not override an explicit appearance preference");

            controller.Dispose();
            notify.Invoke(notificationSource, null);
            PumpOnce();
            Expect(
                shell.ThemeRefreshCount == explicitShellCount &&
                Field<int>(flyout, "themeRefreshCount") ==
                    explicitFlyoutCount,
                "controller disposal must unsubscribe the System preference source");
            SystemTheme.ApplyPreference(AppThemePreference.Light);
        }

        private static void VerifyAboutAndDiagnostics()
        {
            var localCommands = new AppCommandRegistry();
            var openLogs = 0;
            var copied = 0;
            var openedData = 0;
            var reset = 0;
            localCommands.Register(AppCommandId.OpenLogs, "open_log", delegate { openLogs += 1; });
            localCommands.Register(AppCommandId.CopyDiagnostics, "copy_diagnostics", delegate { copied += 1; });
            localCommands.Register(AppCommandId.OpenDataLocation, "open_data_location", delegate { openedData += 1; });
            localCommands.Register(AppCommandId.ResetSettings, "restore_defaults", delegate { reset += 1; });
            var about = new AboutPage(localCommands, delegate { return true; });
            Click((Button)Field(about, "openLogsButton"));
            Expect(
                ((TextBlock)Field(about, "statusText")).Text == Localizer.Get("about_log_opened"),
                "About must announce successful Open logs");
            Click((Button)Field(about, "copyDiagnosticsButton"));
            Click((Button)Field(about, "openDataLocationButton"));
            Click((Button)Field(about, "resetSettingsButton"));
            Expect(openLogs == 1 && copied == 1 && openedData == 1 && reset == 1,
                "About buttons must execute the shared command registry");
            var cancelled = new AboutPage(localCommands, delegate { return false; });
            Click((Button)Field(cancelled, "resetSettingsButton"));
            Expect(reset == 1, "cancelled reset confirmation must suppress the command");
            cancelled.Dispose();

            var confirmationScheduler = new MonitorCommandScheduler();
            var confirmationFocus = new RecordingFocusController();
            var confirmationShell = new ProductShellWindow(
                AppSettings.CreateDefault(),
                new MonitorSnapshotService(
                    delegate { return Snapshot(); },
                    TimeSpan.FromSeconds(2)),
                confirmationScheduler,
                localCommands,
                delegate(AppSettings value) { },
                new NoopMonitorWriter(),
                new RecordingWindowBackdropController(),
                confirmationFocus);
            confirmationFocus.Root =
                confirmationShell.Content as DependencyObject;
            confirmationShell.RequestPage(ProductPage.About);
            var shellAbout = (AboutPage)confirmationShell.ActivePageContent;
            Click((Button)Field(shellAbout, "resetSettingsButton"));
            var confirmationGuard = (Border)Field(
                confirmationShell,
                "activeGuard");
            var cancelReset = (Button)Field(
                confirmationShell,
                "guardCancelButton");
            var confirmReset = (Button)Field(
                confirmationShell,
                "guardSaveButton");
            Expect(
                confirmationGuard != null &&
                confirmationShell.HasActiveDirtyGuard &&
                reset == 1,
                "reset must open the owned guard before executing the command");
            Expect(
                KeyboardNavigation.GetTabNavigation(confirmationGuard) ==
                    KeyboardNavigationMode.Cycle &&
                object.ReferenceEquals(
                    FocusManager.GetFocusedElement(confirmationGuard),
                    cancelReset),
                "reset confirmation must trap focus and use Cancel as the safe default");
            PumpOnce();
            Expect(
                confirmationFocus.Calls.Count == 1 &&
                object.ReferenceEquals(
                    confirmationFocus.Calls[0],
                    cancelReset),
                "reset confirmation must move real keyboard focus to Cancel at Dispatcher Input priority");
            Expect(
                !((FrameworkElement)Field(confirmationShell, "titleBar")).IsEnabled &&
                !((FrameworkElement)Field(confirmationShell, "navigationRail")).IsEnabled &&
                !((FrameworkElement)Field(confirmationShell, "pageHost")).IsEnabled,
                "reset confirmation must make the background inert");
            Click(cancelReset);
            Expect(
                !confirmationShell.HasActiveDirtyGuard && reset == 1,
                "cancelling the owned reset confirmation must not execute reset");
            Click((Button)Field(shellAbout, "resetSettingsButton"));
            Click((Button)Field(confirmationShell, "guardSaveButton"));
            Expect(
                !confirmationShell.HasActiveDirtyGuard && reset == 2,
                "confirming reset must remove the guard and execute exactly once");
            confirmationShell.AllowClose();
            confirmationShell.Close();
            confirmationScheduler.Dispose();

            Expect(
                AutomationProperties.GetLiveSetting((TextBlock)Field(about, "statusText")) ==
                AutomationLiveSetting.Polite,
                "About status must be a polite Automation live region");
            Expect(
                about.ProductVersion == Assembly.GetExecutingAssembly().GetName().Version.ToString(),
                "About must display the executing assembly version");
            about.Dispose();

            var snapshot = Snapshot(
                Monitor("SECRET-MONITOR-ID", true),
                Monitor("READONLY-MONITOR-ID", false));
            var snapshotService = new MonitorSnapshotService(delegate { return snapshot; }, TimeSpan.FromSeconds(2));
            snapshotService.RefreshAsync().Wait();
            var scheduler = new MonitorCommandScheduler();
            var sink = new RecordingClipboardSink();
            var controller = new TrayController(
                TestApplication(), false, AppSettings.CreateDefault(),
                snapshotService, scheduler, delegate(AppSettings value) { },
                new NoopMonitorWriter(), sink);
            var registry = (AppCommandRegistry)Field(controller, "commands");
            registry.Execute(AppCommandId.CopyDiagnostics);
            var lines = (sink.Text ?? string.Empty).Split(new[] { Environment.NewLine }, StringSplitOptions.None);
            Expect(
                lines.Length == 5 &&
                lines[0].StartsWith("ProductVersion ", StringComparison.Ordinal) &&
                lines[1].StartsWith("WindowsVersion ", StringComparison.Ordinal) &&
                lines[2].StartsWith("Theme ", StringComparison.Ordinal) &&
                lines[3] == "ControllableCount 1" &&
                lines[4].StartsWith("LogPath ", StringComparison.Ordinal),
                "diagnostics must contain only the five approved fields");
            Expect(
                !sink.Text.Contains("SECRET-MONITOR-ID") &&
                !sink.Text.Contains("READONLY-MONITOR-ID") &&
                !sink.Text.Contains("error") &&
                sink.Writes == 1,
                "diagnostics must redact monitor IDs/raw errors and use the injected sink once");

            var shell = controller.EnsureProductWindow();
            shell.RequestPage(ProductPage.About);
            Click((Button)Field((AboutPage)shell.ActivePageContent, "copyDiagnosticsButton"));
            Expect(sink.Writes == 2, "the registered About page must use the controller command registry");
            controller.Dispose();
        }

        private static void VerifyAboutFailureFeedback()
        {
            var scheduler = new MonitorCommandScheduler();
            var controller = new TrayController(
                TestApplication(),
                false,
                AppSettings.CreateDefault(),
                new MonitorSnapshotService(
                    delegate { return Snapshot(); }, TimeSpan.FromSeconds(2)),
                scheduler,
                delegate(AppSettings value) { },
                new NoopMonitorWriter(),
                new ThrowingClipboardSink(),
                new ThrowingProcessLauncher(),
                delegate { },
                new RecordingWindowBackdropController());
            var shell = controller.EnsureProductWindow();
            shell.RequestPage(ProductPage.About);
            var about = (AboutPage)shell.ActivePageContent;
            Click((Button)Field(about, "copyDiagnosticsButton"));
            Expect(
                ((TextBlock)Field(about, "statusText")).Text ==
                Localizer.Get("about_command_failed"),
                "throwing clipboard sink must produce About error feedback");
            Click((Button)Field(about, "openLogsButton"));
            Expect(
                ((TextBlock)Field(about, "statusText")).Text ==
                Localizer.Get("about_command_failed"),
                "throwing process launcher must produce About error feedback");
            controller.Dispose();
        }

        private static void VerifyFlyoutThemeIdentity()
        {
            SystemTheme.ApplyPreference(AppThemePreference.Light);
            var commands = CompleteCommands();
            var snapshot = Snapshot(Monitor("TRAY-THEME", true));
            var snapshots = new MonitorSnapshotService(delegate { return snapshot; }, TimeSpan.FromSeconds(2));
            var scheduler = new MonitorCommandScheduler();
            var flyout = new TrayFlyoutWindow(
                commands,
                AppSettings.CreateDefault(),
                snapshots,
                scheduler,
                new NoopMonitorWriter());
            flyout.RefreshDisplays();
            PumpUntil(
                delegate { return ((IDictionary)Field(flyout, "rows")).Count == 1; },
                4000,
                "offscreen flyout row");
            var content = flyout.Content;
            var row = FirstDictionaryValue(Field(flyout, "rows"));
            var button = ((IEnumerable<Button>)Field(row, "quickBrightnessButtons")).First();
            var before = Field<int>(flyout, "themeRefreshCount");
            var border = (Border)Field(flyout, "outerBorder");
            var light = ((SolidColorBrush)border.Background).Color;
            var commandPanel = (Grid)Field(flyout, "commandPanel");
            var commandButton = commandPanel.Children
                .OfType<Button>()
                .First();
            var commandButtonBrush =
                (SolidColorBrush)commandButton.Background;
            var commandButtonLight = commandButtonBrush.Color;

            SystemTheme.ApplyPreference(AppThemePreference.Dark);
            PumpOnce();
            Expect(object.ReferenceEquals(content, flyout.Content), "ThemeChanged must preserve flyout content identity");
            Expect(object.ReferenceEquals(row, FirstDictionaryValue(Field(flyout, "rows"))), "ThemeChanged must preserve tray row identity");
            Expect(
                object.ReferenceEquals(
                    button,
                    ((IEnumerable<Button>)Field(row, "quickBrightnessButtons")).First()),
                "ThemeChanged must preserve tray quick-button identity");
            Expect(
                Field<int>(flyout, "themeRefreshCount") == before + 1,
                "ThemeChanged must refresh an existing flyout exactly once");
            Expect(
                ((SolidColorBrush)border.Background).Color != light,
                "ThemeChanged must update the existing flyout surface brush");
            Expect(
                object.ReferenceEquals(
                    commandButtonBrush,
                    commandButton.Background) &&
                commandButtonBrush.Color != commandButtonLight,
                "ThemeChanged must update the existing inline command role brush in place");
            flyout.Close();
            scheduler.Dispose();
        }

        private static void VerifyThemeIdentityAndSubscriptions()
        {
            var snapshot = Snapshot(Monitor("DISPLAY-THEME", true));
            var snapshotService = new MonitorSnapshotService(delegate { return snapshot; }, TimeSpan.FromSeconds(2));
            var scheduler = new MonitorCommandScheduler();
            var shell = Shell(new AppCommandRegistry(), scheduler, delegate(AppSettings value) { }, snapshotService);
            var displays = (DisplaysPage)Field(shell, "displaysPage");
            Refresh(displays);
            var row = FirstDictionaryValue(Field(displays, "monitorRows"));
            var nav = (IDictionary)Field(shell, "navigationButtons");
            var settingsButton = nav[ProductPage.Settings];
            var navBrush = ((Control)settingsButton).Foreground as SolidColorBrush;
            var content = shell.Content;
            var before = shell.ThemeRefreshCount;

            SystemTheme.ApplyPreference(AppThemePreference.Dark);
            PumpOnce();
            Expect(object.ReferenceEquals(content, shell.Content), "ThemeChanged must preserve shell content identity");
            Expect(
                object.ReferenceEquals(row, FirstDictionaryValue(Field(displays, "monitorRows"))),
                "ThemeChanged must preserve display row identity");
            Expect(
                object.ReferenceEquals(settingsButton, nav[ProductPage.Settings]),
                "ThemeChanged must preserve navigation button identity");
            Expect(
                shell.ThemeRefreshCount == before + 1,
                "ThemeChanged must refresh an open shell exactly once (before " +
                before + ", after " + shell.ThemeRefreshCount + ")");
            Expect(
                navBrush != null &&
                object.ReferenceEquals(navBrush, ((Control)settingsButton).Foreground),
                "existing navigation controls must keep their role brush identity");

            var subscribers = ThemeSubscriberTargets();
            Expect(
                subscribers.Count(delegate(object target)
                    {
                        return target is SettingsPage || target is AboutPage;
                    }) == 0,
                "Settings/About must not add duplicate ThemeChanged lifecycle subscriptions");

            shell.AllowClose();
            shell.Close();
            var closedCount = shell.ThemeRefreshCount;
            SystemTheme.ApplyPreference(AppThemePreference.Light);
            PumpOnce();
            Expect(shell.ThemeRefreshCount == closedCount, "closed shell must unsubscribe from ThemeChanged");

            var reopened = Shell(new AppCommandRegistry(), scheduler, delegate(AppSettings value) { }, snapshotService);
            var reopenedBefore = reopened.ThemeRefreshCount;
            SystemTheme.ApplyPreference(AppThemePreference.Dark);
            PumpOnce();
            Expect(reopened.ThemeRefreshCount == reopenedBefore + 1, "reopened shell must receive one ThemeChanged callback");
            reopened.AllowClose();
            reopened.Close();
            scheduler.Dispose();
        }

        private static void VerifyLocalizedGeometry(AppLanguage language)
        {
            Localizer.CurrentLanguage = language;
            var page = new SettingsPage(AppSettings.CreateDefault(), delegate(AppSettings value) { });
            page.Measure(new Size(640, 420));
            page.Arrange(new Rect(0, 0, 640, 420));
            page.UpdateLayout();
            Expect(((IList)Field(page, "settingGroups")).Count == 4, language + " Settings must use four divider groups");
            foreach (var button in new[] { (Button)Field(page, "saveButton"), (Button)Field(page, "discardButton") })
            {
                Expect(!string.IsNullOrWhiteSpace(AutomationProperties.GetName(button)), language + " Settings actions need automation names");
            }
            Expect(
                !string.IsNullOrWhiteSpace(AutomationProperties.GetName(Refresh(page))) &&
                !string.IsNullOrWhiteSpace(AutomationProperties.GetName(ThemePreference(page))),
                language + " Settings combo boxes need accessible names");
            Expect(
                AutomationProperties.GetName(Motion(page)) ==
                    Localizer.Get("interface_motion_setting") &&
                AutomationProperties.GetName(Material(page)) ==
                    Localizer.Get("window_material_setting") &&
                AutomationProperties.GetName(Motion(page)) !=
                    AutomationProperties.GetName(Material(page)),
                language + " motion and material need distinct accessible names");
            Material(page).IsChecked = !Material(page).IsChecked.GetValueOrDefault();
            page.Measure(new Size(640, 460));
            page.Arrange(new Rect(0, 0, 640, 460));
            page.UpdateLayout();
            foreach (var button in new[] { (Button)Field(page, "saveButton"), (Button)Field(page, "discardButton") })
            {
                Expect(Fits(button), language + " visible Settings action text must fit");
            }
            var materialBounds = Material(page).TransformToAncestor(page)
                .TransformBounds(new Rect(Material(page).RenderSize));
            var saveBounds = ((Button)Field(page, "saveButton"))
                .TransformToAncestor(page)
                .TransformBounds(new Rect(((Button)Field(page, "saveButton")).RenderSize));
            Expect(
                Motion(page).ActualHeight > 0 &&
                Material(page).ActualHeight > 0 &&
                materialBounds.Bottom + 8 <= saveBounds.Top,
                language + " appearance controls must not be clipped by the dirty action row");

            var scheduler = new MonitorCommandScheduler();
            var shell = Shell(new AppCommandRegistry(), scheduler, delegate(AppSettings value) { });
            shell.RequestPage(ProductPage.Settings);
            Startup((SettingsPage)shell.ActivePageContent).IsChecked = false;
            shell.RequestPage(ProductPage.About);
            foreach (var name in new[] { "guardCancelButton", "guardDiscardButton", "guardSaveButton" })
            {
                var button = (Button)Field(shell, name);
                Expect(Fits(button), language + " guard action text must fit");
                Expect(
                    !string.IsNullOrWhiteSpace(AutomationProperties.GetName(button)) &&
                    !string.IsNullOrWhiteSpace(Convert.ToString(button.ToolTip)),
                    language + " guard actions need tooltips and automation names");
            }
            shell.AllowClose();
            shell.Close();
            scheduler.Dispose();
            page.Dispose();

            var aboutCommands = CompleteCommands();
            var about = new AboutPage(
                aboutCommands,
                delegate(Action confirmed) { confirmed(); });
            about.Measure(new Size(640, 420));
            about.Arrange(new Rect(0, 0, 640, 420));
            about.UpdateLayout();
            Click((Button)Field(about, "copyDiagnosticsButton"));
            about.Measure(new Size(640, 420));
            about.Arrange(new Rect(0, 0, 640, 420));
            about.UpdateLayout();
            var aboutStatus = (TextBlock)Field(about, "statusText");
            Expect(
                Fits((Button)Field(about, "openLogsButton")) &&
                Fits((Button)Field(about, "copyDiagnosticsButton")) &&
                aboutStatus.ActualWidth <= 640 &&
                aboutStatus.ActualWidth <=
                    ((FrameworkElement)about.Content).ActualWidth + 0.1 &&
                aboutStatus.ActualHeight > 0,
                language + " About actions and live status must fit the shell content bounds " +
                "(open=" + ((Button)Field(about, "openLogsButton")).ActualWidth +
                ", copy=" + ((Button)Field(about, "copyDiagnosticsButton")).ActualWidth +
                ", status=" + aboutStatus.ActualWidth + "x" + aboutStatus.ActualHeight +
                ", text=" + aboutStatus.Text + ")");
            about.Dispose();
            Localizer.CurrentLanguage = AppLanguage.English;
        }

        private static void VerifyCommandResultBoundary()
        {
            var method = typeof(AppCommandRegistry).GetMethod(
                "TryExecute",
                BindingFlags.Instance | BindingFlags.NonPublic,
                null,
                new[] { typeof(AppCommandId), typeof(Exception).MakeByRefType() },
                null);
            Expect(method != null, "AppCommandRegistry must expose TryExecute with an exception result boundary");
        }

        private static void VerifyImmediateMonitorPresentation()
        {
            var scheduler = new MonitorCommandScheduler();
            var emptyService = new MonitorSnapshotService(
                new MonitorDiscoveryCoordinator(
                    delegate { return new List<MonitorInterop.DisplayInventoryItem>(); },
                    delegate { return new List<MonitorInfo>(); },
                    delegate { return new List<MonitorInfo>(); },
                    MonitorService.IsUnsupportedWmi),
                TimeSpan.FromSeconds(1));
            var displays = new DisplaysPage(
                AppSettings.CreateDefault(), emptyService, scheduler,
                new NoopMonitorWriter());
            var displayPanel = (StackPanel)Field(displays, "monitorListPanel");
            var displaySkeleton = displayPanel.Children[0] as Border;
            Expect(
                displaySkeleton != null &&
                displaySkeleton.Child is Grid &&
                Math.Abs(((Grid)displaySkeleton.Child).MinHeight - 158) < 0.1 &&
                displaySkeleton.HorizontalAlignment == HorizontalAlignment.Stretch,
                "Displays without last-good data must mount a geometry-stable skeleton row");

            var tray = new TrayFlyoutWindow(
                CompleteCommands(), AppSettings.CreateDefault(),
                emptyService, scheduler, new NoopMonitorWriter());
            var trayPanel = (StackPanel)Field(tray, "listPanel");
            var traySkeleton = trayPanel.Children[0] as Border;
            Expect(
                traySkeleton != null &&
                traySkeleton.Child is Grid &&
                ((Grid)traySkeleton.Child).MinHeight >= 154 &&
                traySkeleton.HorizontalAlignment == HorizontalAlignment.Stretch,
                "Tray without last-good data must mount a geometry-stable skeleton instead of centered loading text");
            tray.Close();
            displays.Dispose();

            var cachedSnapshot = Snapshot(Monitor("CACHED-NOW", true));
            var cachedService = new MonitorSnapshotService(
                delegate { return cachedSnapshot; }, TimeSpan.FromSeconds(1));
            cachedService.RefreshAsync().Wait();
            var cachedDisplays = new DisplaysPage(
                AppSettings.CreateDefault(), cachedService, scheduler,
                new NoopMonitorWriter());
            cachedDisplays.RefreshDisplays();
            Expect(((IDictionary)Field(cachedDisplays, "monitorRows")).Count == 1,
                "Displays must mount the last-good snapshot synchronously when refresh begins");
            var cachedTray = new TrayFlyoutWindow(
                CompleteCommands(), AppSettings.CreateDefault(),
                cachedService, scheduler, new NoopMonitorWriter());
            cachedTray.RefreshDisplays();
            Expect(((IDictionary)Field(cachedTray, "rows")).Count == 1,
                "Tray must mount the last-good snapshot synchronously when refresh begins");
            cachedTray.Close();
            cachedDisplays.Dispose();
            scheduler.Dispose();
        }

        private static void VerifyDisplaysInformationHierarchy()
        {
            var scheduler = new MonitorCommandScheduler();
            var loadingGate = new ManualResetEventSlim(false);
            var loadingSnapshot = Snapshot(Monitor("LOADING-READY", true));
            var loadingService = new MonitorSnapshotService(
                delegate
                {
                    loadingGate.Wait(TimeSpan.FromSeconds(3));
                    return loadingSnapshot;
                },
                TimeSpan.FromSeconds(4));
            var loadingPage = new DisplaysPage(
                AppSettings.CreateDefault(), loadingService, scheduler,
                new NoopMonitorWriter());
            try
            {
                loadingPage.RefreshDisplays();
                Expect(
                    loadingPage.IsMonitorRefreshPending,
                    "Displays loading hierarchy must exercise a pending refresh");
                var loadingStatus = (TextBlock)Field(loadingPage, "statusText");
                Expect(
                    loadingStatus.Visibility == Visibility.Collapsed &&
                    string.IsNullOrWhiteSpace(loadingStatus.Text),
                    "Displays loading must keep the page-level exceptional status collapsed and empty");
                Expect(
                    ((TextBlock)Field(loadingPage, "summaryText")).Text ==
                        Localizer.Get("scanning"),
                    "Displays loading must use the scanning summary as its only progress prose");
                Expect(
                    CountVisibleText(
                        loadingPage,
                        Localizer.Get("refreshing_displays")) == 0,
                    "Displays loading must not duplicate scanning with refreshing prose");
            }
            finally
            {
                loadingGate.Set();
                PumpUntil(
                    delegate { return !loadingPage.IsMonitorRefreshPending; },
                    3000,
                    "loading hierarchy refresh settlement");
                loadingPage.Dispose();
            }

            var capturedAt = new DateTime(
                2026, 8, 20, 1, 7, 0, DateTimeKind.Utc);
            var improvedAt = capturedAt.AddMinutes(5);
            var readySnapshot = SnapshotAt(
                capturedAt,
                Monitor("HIERARCHY-READY", true));
            var service = new MonitorSnapshotService(
                delegate { return readySnapshot; }, TimeSpan.FromSeconds(1));
            var page = new DisplaysPage(
                AppSettings.CreateDefault(), service, scheduler,
                new NoopMonitorWriter());
            var applyResult = Method(page, "ApplyRefreshResult");
            var metadataField = typeof(DisplaysPage).GetField(
                "collectionMetadataText",
                BindingFlags.Instance | BindingFlags.NonPublic);
            TextBlock metadata = null;
            try
            {
                Localizer.CurrentLanguage = AppLanguage.English;
                Expect(
                    Localizer.Get("last_refreshed_at") != "last_refreshed_at",
                    "Displays English localization must define concise last-refresh metadata");
                Expect(
                    Localizer.Get("ready_status_at") == "ready_status_at",
                    "Displays English localization must remove the tray-exit ready sentence");
                Localizer.CurrentLanguage = AppLanguage.Chinese;
                Expect(
                    Localizer.Get("last_refreshed_at") != "last_refreshed_at",
                    "Displays Chinese localization must define concise last-refresh metadata");
                Expect(
                    Localizer.Get("ready_status_at") == "ready_status_at",
                    "Displays Chinese localization must remove the tray-exit ready sentence");
                Localizer.CurrentLanguage = AppLanguage.English;

                applyResult.Invoke(
                    page,
                    new object[]
                    {
                        MonitorSnapshotResult.Succeeded(readySnapshot)
                    });
                var status = (TextBlock)Field(page, "statusText");
                var summary = (TextBlock)Field(page, "summaryText");
                Expect(
                    status.Visibility == Visibility.Collapsed &&
                    string.IsNullOrWhiteSpace(status.Text),
                    "Displays ready statusText must be collapsed and empty");
                Expect(
                    summary.Text ==
                        Localizer.Format("summary_controllable", 1, 1),
                    "Displays ready summary must contain only the controllable count");
                Expect(
                    metadataField != null,
                    "Displays must expose a dedicated collection metadata TextBlock");
                if (metadataField != null)
                {
                    metadata = (TextBlock)metadataField.GetValue(page);
                    var expectedMetadata = Localizer.Format(
                        "last_refreshed_at",
                        capturedAt.ToLocalTime().ToString(
                            "t", CultureInfo.CurrentCulture));
                    Expect(
                        metadata.Visibility == Visibility.Visible &&
                        metadata.Text == expectedMetadata,
                        "Displays ready collection metadata must contain only the localized refresh time");
                    Expect(
                        !metadata.Focusable &&
                        AutomationProperties.GetLiveSetting(metadata) ==
                            AutomationLiveSetting.Off,
                        "Displays collection metadata must be nonfocusable and not a live region");
                    Expect(
                        CountVisibleText(page, expectedMetadata) == 1,
                        "Displays ready content must expose one refresh-time metadata line");
                }

                var rows = (IDictionary)Field(page, "monitorRows");
                var retainedRow = FirstDictionaryValue(rows);
                var retainedSummary = summary.Text;
                var retainedMetadata = metadata == null
                    ? string.Empty
                    : metadata.Text;
                applyResult.Invoke(
                    page,
                    new object[]
                    {
                        MonitorSnapshotResult.TimedOutWith(readySnapshot)
                    });
                Expect(
                    status.Visibility == Visibility.Visible &&
                    status.Text == Localizer.Get("monitor_load_timeout"),
                    "Displays last-good timeout must use one page-level exceptional status");
                ExpectExceptionalStatusAutomation(
                    status,
                    Localizer.Get("monitor_load_timeout"),
                    "Displays last-good timeout");
                Expect(
                    rows.Count == 1 &&
                    object.ReferenceEquals(retainedRow, FirstDictionaryValue(rows)) &&
                    summary.Text == retainedSummary &&
                    (metadata == null || metadata.Text == retainedMetadata),
                    "Displays last-good timeout must preserve rows, count, and last-refresh metadata");

                applyResult.Invoke(
                    page,
                    new object[]
                    {
                        MonitorSnapshotResult.Failed(
                            new InvalidOperationException("controlled hierarchy failure"),
                            readySnapshot)
                    });
                Expect(
                    status.Visibility == Visibility.Visible &&
                    status.Text == Localizer.Get("enumeration_failed") &&
                    rows.Count == 1 &&
                    object.ReferenceEquals(retainedRow, FirstDictionaryValue(rows)) &&
                    summary.Text == retainedSummary &&
                    (metadata == null || metadata.Text == retainedMetadata),
                    "Displays last-good failure must preserve content metadata and show one exceptional status");
                ExpectExceptionalStatusAutomation(
                    status,
                    Localizer.Get("enumeration_failed"),
                    "Displays last-good failure");

                if (metadata != null)
                {
                    var originalDark = SystemTheme.IsDarkMode;
                    var summaryIdentity = summary;
                    var statusIdentity = status;
                    var metadataIdentity = metadata;
                    var summaryBrush = summary.Foreground as SolidColorBrush;
                    var statusBrush = status.Foreground as SolidColorBrush;
                    var metadataBrush = metadata.Foreground as SolidColorBrush;
                    Expect(
                        summaryBrush != null && statusBrush != null &&
                        metadataBrush != null,
                        "Displays theme verification requires mutable role brushes");
                    if (summaryBrush != null && statusBrush != null &&
                        metadataBrush != null)
                    {
                        var summaryColor = summaryBrush.Color;
                        var statusColor = statusBrush.Color;
                        var metadataColor = metadataBrush.Color;
                        try
                        {
                            SystemTheme.ApplyPreference(
                                originalDark
                                    ? AppThemePreference.Light
                                    : AppThemePreference.Dark);
                            PumpOnce();
                            page.ApplyTheme();
                            Expect(
                                SystemTheme.IsDarkMode != originalDark &&
                                object.ReferenceEquals(
                                    summaryIdentity,
                                    Field(page, "summaryText")) &&
                                object.ReferenceEquals(
                                    statusIdentity,
                                    Field(page, "statusText")) &&
                                object.ReferenceEquals(
                                    metadataIdentity,
                                    metadataField.GetValue(page)),
                                "Displays theme update must preserve summary, status, and metadata element identities");
                            Expect(
                                object.ReferenceEquals(
                                    summaryBrush, summary.Foreground) &&
                                object.ReferenceEquals(
                                    statusBrush, status.Foreground) &&
                                object.ReferenceEquals(
                                    metadataBrush, metadata.Foreground) &&
                                summaryBrush.Color != summaryColor &&
                                statusBrush.Color != statusColor &&
                                metadataBrush.Color != metadataColor,
                                "Displays theme update must mutate existing summary, status, and metadata role brushes");
                        }
                        finally
                        {
                            SystemTheme.ApplyPreference(
                                originalDark
                                    ? AppThemePreference.Dark
                                    : AppThemePreference.Light);
                            PumpOnce();
                            page.ApplyTheme();
                        }
                    }
                }

                var improvedSnapshot = SnapshotAt(
                    improvedAt,
                    Monitor("HIERARCHY-READY", true),
                    Monitor("HIERARCHY-LATE", true));
                Method(page, "OnSnapshotImproved").Invoke(
                    page,
                    new object[]
                    {
                        service,
                        new MonitorSnapshotAvailableEventArgs(
                            0, improvedSnapshot)
                    });
                PumpOnce();
                Expect(
                    status.Visibility == Visibility.Collapsed &&
                    string.IsNullOrWhiteSpace(status.Text) &&
                    summary.Text ==
                        Localizer.Format("summary_controllable", 2, 2),
                    "Displays late improved snapshot must update the count without ready prose");
                if (metadata != null)
                {
                    Expect(
                        metadata.Text == Localizer.Format(
                            "last_refreshed_at",
                            improvedAt.ToLocalTime().ToString(
                                "t", CultureInfo.CurrentCulture)),
                        "Displays late improved snapshot must update the successful refresh time");
                }
            }
            finally
            {
                Localizer.CurrentLanguage = AppLanguage.English;
                page.Dispose();
            }

            var emptySnapshot = SnapshotAt(capturedAt);
            var emptyPage = new DisplaysPage(
                AppSettings.CreateDefault(), service, scheduler,
                new NoopMonitorWriter());
            try
            {
                Method(emptyPage, "ApplyRefreshResult").Invoke(
                    emptyPage,
                    new object[]
                    {
                        MonitorSnapshotResult.Succeeded(emptySnapshot)
                    });
                var emptyStatus = (TextBlock)Field(emptyPage, "statusText");
                Expect(
                    emptyStatus.Visibility == Visibility.Collapsed &&
                    string.IsNullOrWhiteSpace(emptyStatus.Text) &&
                    ((TextBlock)Field(emptyPage, "summaryText")).Text ==
                        Localizer.Get("summary_no_displays"),
                    "Displays empty snapshot must rely on its content region and No displays summary");
            }
            finally
            {
                emptyPage.Dispose();
            }

            foreach (var failure in new[]
            {
                MonitorSnapshotResult.TimedOutWith(null),
                MonitorSnapshotResult.Failed(
                    new InvalidOperationException("controlled empty failure"),
                    null)
            })
            {
                var failurePage = new DisplaysPage(
                    AppSettings.CreateDefault(), service, scheduler,
                    new NoopMonitorWriter());
                try
                {
                    Method(failurePage, "ApplyRefreshResult").Invoke(
                        failurePage, new object[] { failure });
                    var diagnosis = failure.TimedOut
                        ? Localizer.Get("monitor_load_timeout")
                        : Localizer.Get("enumeration_failed");
                    var failureStatus =
                        (TextBlock)Field(failurePage, "statusText");
                    Expect(
                        failureStatus.Visibility == Visibility.Collapsed &&
                        string.IsNullOrWhiteSpace(failureStatus.Text) &&
                        ((TextBlock)Field(
                            failurePage,
                            "summaryText")).Visibility ==
                            Visibility.Collapsed &&
                        string.IsNullOrWhiteSpace(
                            ((TextBlock)Field(
                                failurePage,
                                "summaryText")).Text) &&
                        CountVisibleText(failurePage, diagnosis) == 1,
                        "Displays unknown failure must clear the count summary and expose one content diagnosis");
                }
                finally
                {
                    failurePage.Dispose();
                }
            }

            var unavailablePage = new DisplaysPage(
                AppSettings.CreateDefault(), service, scheduler,
                new NoopMonitorWriter());
            try
            {
                Method(unavailablePage, "ApplyRefreshResult").Invoke(
                    unavailablePage,
                    new object[]
                    {
                        MonitorSnapshotResult.Succeeded(
                            SnapshotAt(
                                capturedAt,
                                Monitor("HIERARCHY-UNAVAILABLE", false)))
                    });
                var unavailableStatus =
                    (TextBlock)Field(unavailablePage, "statusText");
                Expect(
                    unavailableStatus.Visibility == Visibility.Visible &&
                    unavailableStatus.Text ==
                        Localizer.Format("no_control_status", 1),
                    "Displays zero-controllable snapshot may expose one actionable page-level warning");
                ExpectExceptionalStatusAutomation(
                    unavailableStatus,
                    Localizer.Format("no_control_status", 1),
                    "Displays zero-controllable warning");
            }
            finally
            {
                unavailablePage.Dispose();
                scheduler.Dispose();
            }
        }

        private static void VerifyLateMonitorReconciliation()
        {
            var releaseInternal = new ManualResetEventSlim(false);
            var coordinator = new MonitorDiscoveryCoordinator(
                delegate { return new List<MonitorInterop.DisplayInventoryItem>(); },
                delegate { return new List<MonitorInfo> { Monitor("MERGE-EXTERNAL", true) }; },
                delegate
                {
                    releaseInternal.Wait(TimeSpan.FromSeconds(5));
                    var monitor = Monitor("MERGE-INTERNAL", true);
                    monitor.Source = MonitorSource.Internal;
                    return new List<MonitorInfo> { monitor };
                },
                MonitorService.IsUnsupportedWmi);
            var service = new MonitorSnapshotService(coordinator, TimeSpan.FromSeconds(1));
            var scheduler = new MonitorCommandScheduler();
            var displays = new DisplaysPage(
                AppSettings.CreateDefault(), service, scheduler,
                new NoopMonitorWriter());
            displays.RefreshDisplays();
            PumpUntil(
                delegate { return ((IDictionary)Field(displays, "monitorRows")).Count == 1; },
                2000,
                "first-useful display row");
            var firstRow = FirstDictionaryValue(Field(displays, "monitorRows"));
            var firstRowKey = Convert.ToString(
                PropertyValue(firstRow, "DeviceKey"));
            var firstGeneration = Field<long>(displays, "mountedGeneration");
            releaseInternal.Set();
            PumpUntil(
                delegate { return ((IDictionary)Field(displays, "monitorRows")).Count == 2; },
                2000,
                "late merged display row");
            Expect(
                object.ReferenceEquals(firstRow,
                    ((IDictionary)Field(displays, "monitorRows"))[firstRowKey]) &&
                Field<long>(displays, "mountedGeneration") == firstGeneration,
                "late same-generation data must reconcile mounted display rows in place");
            Method(displays, "ApplySnapshot").Invoke(
                displays,
                new object[]
                {
                    Snapshot(Monitor("MERGE-EXTERNAL", true)),
                    firstGeneration
                });
            Expect(((IDictionary)Field(displays, "monitorRows")).Count == 2,
                "a same-generation partial result must not replace an already merged Displays snapshot");

            var newerSnapshot = Snapshot(Monitor("NEWER-ROW", true));
            Method(displays, "OnSnapshotImproved").Invoke(
                displays,
                new object[]
                {
                    service,
                    new MonitorSnapshotAvailableEventArgs(
                        firstGeneration - 1,
                        newerSnapshot)
                });
            PumpOnce();
            Expect(
                ((IDictionary)Field(displays, "monitorRows")).Count == 2 &&
                !((IDictionary)Field(displays, "monitorRows")).Contains("NEWER-ROW"),
                "Displays must reject a late snapshot older than the mounted generation");

            var tray = new TrayFlyoutWindow(
                CompleteCommands(), AppSettings.CreateDefault(),
                service, scheduler, new NoopMonitorWriter());
            tray.RefreshDisplays();
            PumpUntil(
                delegate { return ((IDictionary)Field(tray, "rows")).Count == 2; },
                2000,
                "merged tray rows");
            var trayGeneration = Field<long>(tray, "mountedGeneration");
            Method(tray, "ApplySnapshot").Invoke(
                tray,
                new object[]
                {
                    Snapshot(Monitor("MERGE-EXTERNAL", true)),
                    trayGeneration
                });
            Expect(((IDictionary)Field(tray, "rows")).Count == 2,
                "a same-generation partial result must not replace an already merged Tray snapshot");
            Method(tray, "OnSnapshotImproved").Invoke(
                tray,
                new object[]
                {
                    service,
                    new MonitorSnapshotAvailableEventArgs(
                        trayGeneration - 1,
                        Snapshot(Monitor("STALE-TRAY", true)))
                });
            PumpOnce();
            Expect(
                !((IDictionary)Field(tray, "rows")).Contains("STALE-TRAY"),
                "Tray must reject a late snapshot older than the mounted generation");
            tray.Close();
            displays.Dispose();
            scheduler.Dispose();
        }

        private static void VerifyAmbiguousLateMergeInteractionIdentity()
        {
            var releaseInternal = new ManualResetEventSlim(false);
            var coordinator = new MonitorDiscoveryCoordinator(
                delegate { return new List<MonitorInterop.DisplayInventoryItem>(); },
                delegate
                {
                    return new List<MonitorInfo>
                    {
                        Monitor("AMBIGUOUS-SAME", true),
                        Monitor("AMBIGUOUS-SAME", true)
                    };
                },
                delegate
                {
                    releaseInternal.Wait(TimeSpan.FromSeconds(5));
                    var monitor = Monitor("LATE-INTERNAL", true);
                    monitor.Source = MonitorSource.Internal;
                    return new List<MonitorInfo> { monitor };
                },
                MonitorService.IsUnsupportedWmi);
            var service = new MonitorSnapshotService(
                coordinator, TimeSpan.FromSeconds(1));
            var scheduler = new MonitorCommandScheduler();
            var interaction = new MarkerInteractionState();
            var displays = new DisplaysPage(
                AppSettings.CreateDefault(),
                service,
                scheduler,
                new NoopMonitorWriter(),
                interaction);
            displays.RefreshDisplays();
            PumpUntil(
                delegate
                {
                    return ((IDictionary)Field(
                        displays, "monitorRows")).Count == 2;
                },
                2000,
                "ambiguous partial display rows");

            var partialRows = (IDictionary)Field(
                displays, "monitorRows");
            var retainedRow = FirstDictionaryValue(partialRows);
            var retainedControl = Field(
                retainedRow, "brightnessControl");
            var retainedSlider = (Slider)Field(
                retainedControl, "slider");
            var activeMarker = new object();
            retainedSlider.Tag = activeMarker;
            interaction.Marker = activeMarker;
            var partialNamespace = Field<long>(
                displays, "reconciliationNamespace");

            releaseInternal.Set();
            PumpUntil(
                delegate
                {
                    return ((IDictionary)Field(
                        displays, "monitorRows")).Count == 3;
                },
                2000,
                "ambiguous fuller same-generation merge");

            var mergedRows = (IDictionary)Field(
                displays, "monitorRows");
            var retained = false;
            foreach (DictionaryEntry entry in mergedRows)
            {
                if (object.ReferenceEquals(entry.Value, retainedRow))
                {
                    retained = true;
                    break;
                }
            }
            Expect(
                retained &&
                object.ReferenceEquals(
                    retainedControl,
                    Field(retainedRow, "brightnessControl")) &&
                object.ReferenceEquals(
                    retainedSlider,
                    Field(retainedControl, "slider")) &&
                object.ReferenceEquals(
                    activeMarker,
                    retainedSlider.Tag) &&
                interaction.SawMarker &&
                Field<long>(displays, "reconciliationNamespace") ==
                    partialNamespace,
                "ambiguous same-generation late merge must preserve row, control, active interaction marker, and reconciliation namespace");

            displays.Dispose();
            scheduler.Dispose();
        }

        private static void VerifyPrimaryMonitorReadBoundaries()
        {
            var physical = new MonitorInterop.PhysicalMonitor
            {
                hPhysicalMonitor = new IntPtr(17),
                szPhysicalMonitorDescription = "Primary probe"
            };
            var reader = new PrimaryPhysicalMonitorReader();
            var destroyed = 0;
            var discovered = MonitorInterop.OwnPrimaryPhysicalMonitors(
                "DISPLAY-PRIMARY",
                new[] { physical },
                reader,
                delegate { destroyed += 1; });
            var monitor = discovered.Single();
            Expect(
                reader.BrightnessReads == 1 && reader.VcpReads == 0 &&
                reader.CapabilityReads == 0 && destroyed == 1 &&
                monitor.Contrast == null && monitor.InputSource == null &&
                !monitor.InputSourceSupported && monitor.InputSources.Count == 0,
                "external primary discovery must read identity and brightness without contrast, input source, or MCCS capabilities");

            var transientCalls = 0;
            Func<IList<MonitorInfo>> transientRead = delegate
            {
                if (Interlocked.Increment(ref transientCalls) == 1)
                {
                    throw new TimeoutException("controlled transient WMI failure");
                }
                return new List<MonitorInfo>();
            };
            try { MonitorService.GetPrimaryInternalMonitors(transientRead); }
            catch (TimeoutException) { }
            MonitorService.GetPrimaryInternalMonitors(transientRead);
            Expect(transientCalls == 2,
                "transient WMI failures must not be negatively cached");

            var unsupportedCalls = 0;
            Func<IList<MonitorInfo>> unsupportedRead = delegate
            {
                Interlocked.Increment(ref unsupportedCalls);
                throw new COMException(
                    "controlled unsupported WMI failure",
                    unchecked((int)0x8004100C));
            };
            MonitorService.GetPrimaryInternalMonitors(unsupportedRead);
            MonitorService.GetPrimaryInternalMonitors(unsupportedRead);
            Expect(unsupportedCalls == 1,
                "recognized unsupported WMI must be negatively cached for the process lifetime");
        }

        private static List<object> ThemeSubscriberTargets()
        {
            var targets = new List<object>();
            var eventField = typeof(Theme).GetField(
                "ThemeChanged",
                BindingFlags.Static | BindingFlags.NonPublic);
            var handler = eventField == null ? null : eventField.GetValue(null) as Delegate;
            if (handler == null) { return targets; }
            foreach (var callback in handler.GetInvocationList())
            {
                if (callback.Target != null) { targets.Add(callback.Target); }
            }
            return targets;
        }

        private static ProductShellWindow Shell(
            AppCommandRegistry commands,
            MonitorCommandScheduler scheduler,
            Action<AppSettings> save,
            MonitorSnapshotService snapshots = null)
        {
            return new ProductShellWindow(
                AppSettings.CreateDefault(),
                snapshots ?? new MonitorSnapshotService(
                    delegate { return Snapshot(); }, TimeSpan.FromSeconds(2)),
                scheduler, commands, save, new NoopMonitorWriter());
        }

        private static AppCommandRegistry CompleteCommands()
        {
            var commands = new AppCommandRegistry();
            commands.Register(AppCommandId.OpenPanel, "open_full_panel", delegate { });
            commands.Register(AppCommandId.RefreshDisplays, "refresh", delegate { });
            commands.Register(AppCommandId.OpenSettings, "settings", delegate { });
            commands.Register(AppCommandId.OpenAbout, "about", delegate { });
            commands.Register(AppCommandId.OpenDataLocation, "open_data_location", delegate { });
            commands.Register(AppCommandId.ResetSettings, "restore_defaults", delegate { });
            commands.Register(AppCommandId.OpenLogs, "open_log", delegate { });
            commands.Register(AppCommandId.CopyDiagnostics, "copy_diagnostics", delegate { });
            commands.Register(AppCommandId.Exit, "exit", delegate { });
            return commands;
        }

        private static CheckBox Startup(SettingsPage page) { return (CheckBox)Field(page, "startupFlyout"); }
        private static ComboBox Refresh(SettingsPage page) { return (ComboBox)Field(page, "refreshInterval"); }
        private static ComboBox ThemePreference(SettingsPage page) { return (ComboBox)Field(page, "themePreference"); }
        private static CheckBox Motion(SettingsPage page) { return (CheckBox)Field(page, "interfaceMotion"); }
        private static CheckBox Material(SettingsPage page) { return (CheckBox)Field(page, "windowMaterial"); }

        private static void SelectTag(ComboBox combo, string tag)
        {
            foreach (ComboBoxItem item in combo.Items)
            {
                if (string.Equals(Convert.ToString(item.Tag), tag, StringComparison.OrdinalIgnoreCase))
                {
                    combo.SelectedItem = item;
                    return;
                }
            }
            throw new InvalidOperationException("Missing combo tag " + tag);
        }

        private static string SelectedTag(ComboBox combo)
        {
            var item = combo.SelectedItem as ComboBoxItem;
            return item == null ? string.Empty : Convert.ToString(item.Tag);
        }

        private static void InvokeEscape(ProductShellWindow shell)
        {
            var args = new KeyEventArgs(
                Keyboard.PrimaryDevice,
                new FakePresentationSource(),
                0,
                Key.Escape);
            args.RoutedEvent = Keyboard.KeyDownEvent;
            Method(shell, "OnWindowKeyDown").Invoke(shell, new object[] { shell, args });
        }

        private static bool Fits(Button button)
        {
            button.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity));
            var text = new TextBlock
            {
                Text = Convert.ToString(button.Content),
                FontFamily = button.FontFamily,
                FontSize = button.FontSize,
                FontWeight = button.FontWeight
            };
            text.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity));
            return button.DesiredSize.Width + 0.5 >= text.DesiredSize.Width + 24;
        }

        private static void Click(Button button)
        {
            button.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
            PumpOnce();
        }

        private static void Refresh(DisplaysPage page)
        {
            var settled = false;
            EventHandler handler = delegate { settled = true; };
            page.MonitorRefreshSettled += handler;
            page.RefreshDisplays();
            var deadline = DateTime.UtcNow.AddSeconds(4);
            while (!settled && DateTime.UtcNow < deadline) { PumpOnce(); Thread.Sleep(1); }
            page.MonitorRefreshSettled -= handler;
            Expect(settled, "offscreen display refresh must settle");
        }

        private static void PumpOnce()
        {
            var frame = new DispatcherFrame();
            Dispatcher.CurrentDispatcher.BeginInvoke(
                new Action(delegate { frame.Continue = false; }),
                DispatcherPriority.Background);
            Dispatcher.PushFrame(frame);
        }

        private static void PumpUntil(
            Func<bool> condition,
            int timeoutMilliseconds,
            string name)
        {
            var deadline = DateTime.UtcNow.AddMilliseconds(timeoutMilliseconds);
            while (!condition() && DateTime.UtcNow < deadline)
            {
                PumpOnce();
                Thread.Sleep(1);
            }
            Expect(condition(), "timed out waiting for " + name);
        }

        private static void WaitUntil(
            Func<bool> condition,
            int timeoutMilliseconds,
            string name)
        {
            var deadline = DateTime.UtcNow.AddMilliseconds(timeoutMilliseconds);
            while (!condition() && DateTime.UtcNow < deadline)
            {
                Thread.Sleep(1);
            }
            Expect(condition(), "timed out waiting for " + name);
        }

        private static MonitorInfo Monitor(string id, bool controllable)
        {
            return new MonitorInfo
            {
                Id = id,
                Name = "Probe",
                Source = MonitorSource.External,
                Controller = "DDC/CI",
                CanControl = controllable,
                Brightness = 50,
                MinBrightness = 0,
                MaxBrightness = 100
            };
        }

        private static MonitorSnapshot Snapshot(params MonitorInfo[] monitors)
        {
            return SnapshotAt(DateTime.UtcNow, monitors);
        }

        private static MonitorSnapshot SnapshotAt(
            DateTime capturedAt,
            params MonitorInfo[] monitors)
        {
            return new MonitorSnapshot(
                new List<MonitorInfo>(monitors),
                new List<MonitorInterop.DisplayInventoryItem>(),
                capturedAt);
        }

        private static int CountVisibleText(
            DependencyObject root,
            string expected)
        {
            if (root == null)
            {
                return 0;
            }

            var count = 0;
            var text = root as TextBlock;
            if (text != null && text.Visibility == Visibility.Visible &&
                string.Equals(text.Text, expected, StringComparison.Ordinal))
            {
                count += 1;
            }

            foreach (var child in LogicalTreeHelper.GetChildren(root))
            {
                var dependencyChild = child as DependencyObject;
                if (dependencyChild != null)
                {
                    count += CountVisibleText(dependencyChild, expected);
                }
            }
            return count;
        }

        private static void ExpectExceptionalStatusAutomation(
            TextBlock status,
            string message,
            string context)
        {
            var name = AutomationProperties.GetName(status);
            Expect(
                string.Equals(
                    name,
                    Localizer.Format("current_status", message),
                    StringComparison.Ordinal) &&
                name.IndexOf("{0}", StringComparison.Ordinal) < 0 &&
                name.IndexOf(message, StringComparison.Ordinal) >= 0,
                context +
                    " automation Name must be fully localized and include the actual message");
            Expect(
                string.Equals(
                    AutomationProperties.GetHelpText(status),
                    message,
                    StringComparison.Ordinal) &&
                string.Equals(
                    AutomationProperties.GetItemStatus(status),
                    message,
                    StringComparison.Ordinal) &&
                AutomationProperties.GetLiveSetting(status) ==
                    AutomationLiveSetting.Polite,
                context +
                    " must preserve HelpText, ItemStatus, and polite live-region behavior");
        }

        private static object FirstDictionaryValue(object value)
        {
            foreach (DictionaryEntry pair in (IDictionary)value) { return pair.Value; }
            return null;
        }

        private static bool IsDescendantOf(
            IInputElement target,
            DependencyObject root)
        {
            var current = target as DependencyObject;
            while (current != null)
            {
                if (object.ReferenceEquals(current, root))
                {
                    return true;
                }

                DependencyObject parent = null;
                try
                {
                    if (current is Visual)
                    {
                        parent = VisualTreeHelper.GetParent(current);
                    }
                }
                catch (InvalidOperationException)
                {
                }
                current = parent ?? LogicalTreeHelper.GetParent(current);
            }
            return false;
        }

        private static Application TestApplication()
        {
            var application = Application.Current;
            if (application == null)
            {
                application = new Application();
            }
            application.ShutdownMode = ShutdownMode.OnExplicitShutdown;
            return application;
        }

        private static object Field(object target, string name)
        {
            var field = target.GetType().GetField(
                name, BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public);
            if (field == null) { throw new MissingFieldException(target.GetType().FullName, name); }
            return field.GetValue(target);
        }

        private static T Field<T>(object target, string name)
        {
            return (T)Field(target, name);
        }

        private static MethodInfo Method(object target, string name)
        {
            var method = target.GetType().GetMethod(
                name,
                BindingFlags.Instance |
                BindingFlags.NonPublic |
                BindingFlags.DeclaredOnly);
            if (method == null) { throw new MissingMethodException(target.GetType().FullName, name); }
            return method;
        }

        private static object PropertyValue(object target, string name)
        {
            var property = target.GetType().GetProperty(
                name,
                BindingFlags.Instance |
                BindingFlags.NonPublic |
                BindingFlags.Public);
            if (property == null)
            {
                throw new MissingMemberException(
                    target.GetType().FullName,
                    name);
            }
            return property.GetValue(target, null);
        }

        private static void Expect(bool condition, string message)
        {
            if (condition) { return; }
            failures += 1;
            Console.WriteLine("FAIL " + message + ".");
        }

        private sealed class DispatcherShutdownFixture : IDisposable
        {
            private readonly bool shutdownDuringDispatch;
            private readonly Thread thread;
            internal readonly ManualResetEvent Ready = new ManualResetEvent(false);
            internal readonly ManualResetEvent DispatcherStopped = new ManualResetEvent(false);
            internal Dispatcher Dispatcher;
            internal ExitSignalListener Listener;
            internal Exception StartupFailure;
            internal int Callbacks;

            internal DispatcherShutdownFixture(bool shutdownDuringDispatch)
            {
                this.shutdownDuringDispatch = shutdownDuringDispatch;
                thread = new Thread(Run)
                {
                    IsBackground = true,
                    Name = "LumaDeckExitSignalShutdownProbe"
                };
                thread.SetApartmentState(ApartmentState.STA);
                thread.Start();
            }

            internal void WaitForReady()
            {
                WaitUntil(
                    delegate { return Ready.WaitOne(0); },
                    2000,
                    "shutdown fixture readiness");
            }

            internal void ShutdownDispatcher()
            {
                Dispatcher.Invoke(new Action(delegate
                {
                    Dispatcher.InvokeShutdown();
                }));
            }

            internal void WaitForListenerCleanup()
            {
                WaitUntil(
                    delegate
                    {
                        return Field<int>(Listener, "handlesDisposed") == 1 &&
                            !((Thread)Field(Listener, "worker")).IsAlive;
                    },
                    2000,
                    "shutdown listener cleanup");
                Expect(
                    ((EventWaitHandle)Field(Listener, "signal")).SafeWaitHandle.IsClosed &&
                    ((EventWaitHandle)Field(Listener, "stop")).SafeWaitHandle.IsClosed,
                    "shutdown listener cleanup must close both event handles");
            }

            public void Dispose()
            {
                if (Listener != null)
                {
                    Listener.Dispose();
                }
                WaitUntil(
                    delegate { return thread.Join(0); },
                    2000,
                    "shutdown fixture thread completion");
                Ready.Close();
                DispatcherStopped.Close();
            }

            private void Run()
            {
                try
                {
                    Dispatcher = Dispatcher.CurrentDispatcher;
                    Action beforeDispatch = null;
                    if (shutdownDuringDispatch)
                    {
                        beforeDispatch = new Action(delegate
                        {
                            Dispatcher.Invoke(new Action(delegate
                            {
                                Dispatcher.InvokeShutdown();
                            }));
                        });
                    }

                    var constructor = typeof(ExitSignalListener).GetConstructor(
                        BindingFlags.Instance |
                        BindingFlags.NonPublic |
                        BindingFlags.Public,
                        null,
                        new[]
                        {
                            typeof(Dispatcher),
                            typeof(Action),
                            typeof(Action)
                        },
                        null);
                    if (constructor == null)
                    {
                        throw new MissingMethodException(
                            typeof(ExitSignalListener).FullName,
                            ".ctor(Dispatcher, Action, Action)");
                    }

                    Listener = (ExitSignalListener)constructor.Invoke(
                        new object[]
                        {
                            Dispatcher,
                            new Action(delegate { Callbacks += 1; }),
                            beforeDispatch
                        });
                    Ready.Set();
                    Dispatcher.Run();
                }
                catch (Exception ex)
                {
                    StartupFailure = ex;
                    Ready.Set();
                }
                finally
                {
                    DispatcherStopped.Set();
                }
            }
        }

        private sealed class PersistenceFixture : IDisposable
        {
            private readonly string root;
            internal PersistenceFixture()
            {
                root = Path.Combine(Path.GetTempPath(), "LumaDeck-Task6-" + Guid.NewGuid().ToString("N"));
                Directory.CreateDirectory(root);
                SettingsPath = Path.Combine(root, "lumadeck-settings.xml");
            }
            internal string SettingsPath { get; private set; }
            public void Dispose()
            {
                if (Directory.Exists(root)) { Directory.Delete(root, true); }
            }
        }

        private sealed class RecordingClipboardSink : IClipboardSink
        {
            internal string Text;
            internal int Writes;
            public void SetText(string text) { Text = text; Writes += 1; }
        }

        private sealed class ThrowingClipboardSink : IClipboardSink
        {
            public void SetText(string text)
            {
                throw new InvalidOperationException("controlled clipboard failure");
            }
        }

        private sealed class RecordingProcessLauncher : IProcessLauncher
        {
            internal int Opens;
            public void Open(string path) { Opens += 1; }
        }

        private sealed class ThrowingProcessLauncher : IProcessLauncher
        {
            public void Open(string path)
            {
                throw new InvalidOperationException("controlled process failure");
            }
        }

        private sealed class RecordingDwmBackdropAdapter : IDwmBackdropAdapter
        {
            internal readonly List<BackdropKind> Kinds =
                new List<BackdropKind>();
            public bool SetBackdrop(IntPtr handle, BackdropKind kind)
            {
                Kinds.Add(kind);
                return true;
            }
        }

        private sealed class RecordingWindowBackdropController :
            IWindowBackdropController
        {
            internal readonly List<bool> Effects = new List<bool>();
            public bool Apply(
                Window window,
                BackdropKind kind,
                bool effectsEnabled)
            {
                Effects.Add(effectsEnabled);
                return true;
            }
        }

        private sealed class RecordingFocusController : IFocusController
        {
            internal readonly List<IInputElement> Calls =
                new List<IInputElement>();
            internal readonly List<IInputElement> SuccessfulCalls =
                new List<IInputElement>();
            internal IInputElement Current;
            internal DependencyObject Root;

            public IInputElement FocusedElement
            {
                get { return Current; }
            }

            public bool Focus(IInputElement target)
            {
                Calls.Add(target);
                if (!IsDescendantOf(target, Root))
                {
                    return false;
                }

                SuccessfulCalls.Add(target);
                Current = target;
                return true;
            }
        }

        private sealed class NoopMonitorWriter : IMonitorControlWriter
        {
            public void SetBrightness(MonitorInfo monitor, int value) { }
            public void SetContrast(MonitorInfo monitor, int value) { }
            public void SetInputSource(MonitorInfo monitor, int value) { }
        }

        private sealed class MarkerInteractionState :
            IDisplayControlInteractionState
        {
            internal object Marker;
            internal bool SawMarker;

            public bool IsInteracting(
                Slider slider,
                TextBox input)
            {
                if (slider != null &&
                    object.ReferenceEquals(slider.Tag, Marker))
                {
                    SawMarker = true;
                    return true;
                }

                return false;
            }
        }

        private sealed class PrimaryPhysicalMonitorReader :
            MonitorInterop.IPhysicalMonitorReader
        {
            internal int BrightnessReads;
            internal int VcpReads;
            internal int CapabilityReads;

            public bool GetBrightness(
                IntPtr handle,
                out uint minimum,
                out uint current,
                out uint maximum)
            {
                BrightnessReads += 1;
                minimum = 0;
                current = 55;
                maximum = 100;
                return true;
            }

            public bool GetVcpFeature(
                IntPtr handle,
                byte code,
                out uint current,
                out uint maximum)
            {
                VcpReads += 1;
                current = 0;
                maximum = 0;
                return false;
            }

            public bool GetLength(IntPtr handle, out uint length)
            {
                CapabilityReads += 1;
                length = 0;
                return false;
            }

            public bool Request(
                IntPtr handle,
                System.Text.StringBuilder capabilities,
                uint length)
            {
                CapabilityReads += 1;
                return false;
            }
        }

        private sealed class FakePresentationSource : PresentationSource
        {
            public override Visual RootVisual { get; set; }
            public override bool IsDisposed { get { return false; } }
            protected override CompositionTarget GetCompositionTargetCore() { return null; }
        }
    }
}
'@

try {
Set-Content -LiteralPath $probeSource -Value $source -Encoding UTF8
Remove-Item -LiteralPath @($probeExe, $probePdb, $probeConfig) -Force -ErrorAction SilentlyContinue

$csc = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (-not (Test-Path -LiteralPath $csc)) {
    $csc = "C:\Windows\Microsoft.NET\Framework\v4.0.30319\csc.exe"
}
$wpf = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\WPF"
if (-not (Test-Path -LiteralPath (Join-Path $wpf "PresentationCore.dll"))) {
    $wpf = "C:\Windows\Microsoft.NET\Framework\v4.0.30319\WPF"
}

& $csc /nologo /codepage:65001 /target:exe /platform:x64 `
    /main:LumaDeckApp.ProductSettingsPagesProbe /out:$probeExe `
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
    (Join-Path $root "AppCommands.cs") `
    (Join-Path $root "Program.cs") `
    (Join-Path $root "ProductShellWindow.cs") `
    (Join-Path $root "SettingsPage.cs") `
    (Join-Path $root "AboutPage.cs") `
    (Join-Path $root "DisplaysPage.cs") `
    (Join-Path $root "QuickBrightnessPage.cs") `
    (Join-Path $root "QuickValueEditor.cs") `
    (Join-Path $root "TrayController.cs") `
    (Join-Path $root "TrayFlyout.cs") `
    (Join-Path $root "WindowChromeService.cs") `
    (Join-Path $root "TrayFlyoutRows.cs") `
    (Join-Path $root "BrightnessControlState.cs") `
    (Join-Path $root "OpticalSignal.cs") `
    (Join-Path $root "SegmentedBrightnessRail.cs") `
    (Join-Path $root "TrayIconStateController.cs") `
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
    Write-Host "FAIL Task 6 runtime probe did not compile."
    exit $LASTEXITCODE
}

& $probeExe
$exitCode = $LASTEXITCODE
if ($exitCode -eq 0) {
    $program = Get-Content -LiteralPath (Join-Path $root "Program.cs") -Raw
    $release = Get-Content -LiteralPath (Join-Path $root "verify-release.ps1") -Raw
    if ($program -notmatch 'CreateExitSignal\s*\(\s*app\s*,\s*tray\.RequestExit\s*\)') {
        Write-Host "FAIL Program must connect the named exit signal to TrayController.RequestExit."
        $exitCode = 1
    }
    if ($release -notmatch '\[switch\]\s*\$CloseExistingInstance' -or
        $release -notmatch '(?s)if\s*\(\s*-not\s+\$CloseExistingInstance\s*\).*?FAIL.*?already running.*?exit\s+2') {
        Write-Host "FAIL release verification must fail closed for an existing instance unless -CloseExistingInstance is explicit."
        $exitCode = 1
    }
}
exit $exitCode
}
finally {
    Remove-Item -LiteralPath @(
        $probeSource,
        $probeExe,
        $probePdb,
        $probeConfig
    ) -Force -ErrorAction SilentlyContinue
}

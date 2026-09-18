using System;
using System.Collections;
using System.Collections.Generic;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;

namespace LumaDeckApp
{
    internal sealed class SettingsPage : UserControl, IProductPage
    {
        private readonly Action<AppSettings> saveSettings;
        private AppSettings savedSettings;
        private bool applyingControls;
        private bool disposed;
        private readonly Grid pageRoot;
        private readonly TextBlock titleText;
        private readonly TextBlock detailText;
        private readonly TextBlock statusText;
        private readonly CheckBox startupFlyout;
        private readonly ComboBox refreshInterval;
        private readonly TextBlock quickPresetsSummary;
        private readonly Button quickPresetsButton;
        private readonly ComboBox themePreference;
        private readonly CheckBox interfaceMotion;
        private readonly CheckBox windowMaterial;
        private readonly Grid footer;
        private readonly Button discardButton;
        private readonly Button saveButton;
        private readonly IList settingGroups = new List<Border>();

        internal SettingsPage(AppSettings settings)
            : this(settings, SettingsService.Save)
        {
        }

        internal SettingsPage(
            AppSettings settings,
            Action<AppSettings> saveSettings)
        {
            if (saveSettings == null)
            {
                throw new ArgumentNullException("saveSettings");
            }

            this.saveSettings = saveSettings;
            savedSettings = (settings ?? AppSettings.CreateDefault()).Clone();
            Background = Theme.BgBrush();

            pageRoot = new Grid
            {
                Background = Theme.BgBrush(),
                Margin = new Thickness(24, 18, 24, 20),
                MaxWidth = 640,
                HorizontalAlignment = HorizontalAlignment.Stretch
            };
            pageRoot.RowDefinitions.Add(
                new RowDefinition { Height = GridLength.Auto });
            pageRoot.RowDefinitions.Add(new RowDefinition());
            pageRoot.RowDefinitions.Add(
                new RowDefinition { Height = GridLength.Auto });

            var header = new StackPanel
            {
                Margin = new Thickness(0, 0, 0, 8)
            };
            titleText = new TextBlock
            {
                Text = Localizer.Get("settings"),
                FontSize = 22,
                FontWeight = FontWeights.SemiBold
            };
            detailText = new TextBlock
            {
                Text = Localizer.Get("settings_page_detail"),
                FontSize = 13,
                Margin = new Thickness(0, 3, 0, 0),
                TextWrapping = TextWrapping.Wrap
            };
            header.Children.Add(titleText);
            header.Children.Add(detailText);
            pageRoot.Children.Add(header);

            var groups = new Grid();
            groups.ColumnDefinitions.Add(new ColumnDefinition());
            groups.ColumnDefinitions.Add(new ColumnDefinition());
            groups.RowDefinitions.Add(
                new RowDefinition { Height = GridLength.Auto });
            groups.RowDefinitions.Add(
                new RowDefinition { Height = GridLength.Auto });
            var groupsScroll = new ScrollViewer
            {
                Content = groups,
                HorizontalAlignment = HorizontalAlignment.Stretch,
                VerticalScrollBarVisibility = ScrollBarVisibility.Auto,
                HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled
            };
            groupsScroll.Resources.Add(
                typeof(ScrollBar),
                Theme.BuildScrollBarStyle());
            Grid.SetRow(groupsScroll, 1);
            pageRoot.Children.Add(groupsScroll);

            startupFlyout = BuildCheckBox(
                "startup_flyout_setting",
                "settings_launch_detail");
            KeyboardNavigation.SetTabIndex(startupFlyout, 0);
            var launchGroup = BuildGroup(
                "settings_launch_title",
                "settings_launch_detail",
                startupFlyout);
            launchGroup.Margin = new Thickness(0, 0, 8, 8);
            groups.Children.Add(launchGroup);

            refreshInterval = BuildComboBox();
            AutomationProperties.SetName(
                refreshInterval,
                Localizer.Get("settings_refresh_title"));
            AutomationProperties.SetHelpText(
                refreshInterval,
                Localizer.Get("settings_refresh_detail"));
            KeyboardNavigation.SetTabIndex(refreshInterval, 1);
            foreach (var seconds in new[] { 2, 4, 8, 15 })
            {
                refreshInterval.Items.Add(new ComboBoxItem
                {
                    Content = seconds + "s",
                    Tag = seconds.ToString()
                });
            }
            var refreshGroup = BuildGroup(
                "settings_refresh_title",
                "settings_refresh_detail",
                refreshInterval);
            refreshGroup.Margin = new Thickness(8, 0, 0, 8);
            Grid.SetColumn(refreshGroup, 1);
            groups.Children.Add(refreshGroup);

            var presetControls = new Grid();
            presetControls.ColumnDefinitions.Add(new ColumnDefinition());
            presetControls.ColumnDefinitions.Add(
                new ColumnDefinition { Width = GridLength.Auto });
            quickPresetsSummary = new TextBlock
            {
                FontSize = 13,
                FontWeight = FontWeights.SemiBold,
                Foreground = Theme.TextBrush(),
                VerticalAlignment = VerticalAlignment.Center
            };
            AutomationProperties.SetName(
                quickPresetsSummary,
                Localizer.Get("quick_brightness_current_values"));
            presetControls.Children.Add(quickPresetsSummary);
            quickPresetsButton = Theme.BuildSecondaryButton(
                Localizer.Get("edit_quick_brightness"));
            quickPresetsButton.Content = Theme.BuildIconLabel(
                AppGlyphs.Brightness,
                Localizer.Get("edit_quick_brightness"),
                14);
            quickPresetsButton.ClearValue(FrameworkElement.WidthProperty);
            quickPresetsButton.MinWidth = 112;
            quickPresetsButton.Padding = new Thickness(14, 0, 14, 0);
            quickPresetsButton.HorizontalAlignment = HorizontalAlignment.Right;
            AutomationProperties.SetName(
                quickPresetsButton,
                Localizer.Get("edit_quick_brightness"));
            AutomationProperties.SetHelpText(
                quickPresetsButton,
                Localizer.Get("quick_brightness_detail"));
            KeyboardNavigation.SetTabIndex(quickPresetsButton, 2);
            quickPresetsButton.Click += delegate
            {
                var handler = QuickPresetsRequested;
                if (handler != null)
                {
                    handler();
                }
            };
            Grid.SetColumn(quickPresetsButton, 1);
            presetControls.Children.Add(quickPresetsButton);
            var presetGroup = BuildCompactGroup(
                "quick_brightness_settings_title",
                presetControls);
            presetGroup.Margin = new Thickness(0, 0, 8, 0);
            Grid.SetRow(presetGroup, 1);
            groups.Children.Add(presetGroup);

            themePreference = BuildComboBox();
            AutomationProperties.SetName(
                themePreference,
                Localizer.Get("settings_appearance_title"));
            AutomationProperties.SetHelpText(
                themePreference,
                Localizer.Get("settings_appearance_detail"));
            KeyboardNavigation.SetTabIndex(themePreference, 3);
            AddThemePreference(AppThemePreference.System, "theme_system");
            AddThemePreference(AppThemePreference.Light, "theme_light");
            AddThemePreference(AppThemePreference.Dark, "theme_dark");
            interfaceMotion = BuildCheckBox(
                "interface_motion_setting",
                "interface_motion_detail");
            KeyboardNavigation.SetTabIndex(interfaceMotion, 4);
            interfaceMotion.Margin = new Thickness(0, 6, 0, 0);
            windowMaterial = BuildCheckBox(
                "window_material_setting",
                "window_material_detail");
            KeyboardNavigation.SetTabIndex(windowMaterial, 5);
            windowMaterial.Margin = new Thickness(0, 6, 0, 0);
            var appearance = new StackPanel();
            appearance.Children.Add(themePreference);
            appearance.Children.Add(interfaceMotion);
            appearance.Children.Add(windowMaterial);
            var appearanceGroup = BuildGroup(
                "settings_appearance_title",
                "settings_appearance_detail",
                appearance);
            appearanceGroup.Margin = new Thickness(8, 0, 0, 0);
            Grid.SetRow(appearanceGroup, 1);
            Grid.SetColumn(appearanceGroup, 1);
            groups.Children.Add(appearanceGroup);

            footer = new Grid
            {
                Margin = new Thickness(0, 6, 0, 0),
                HorizontalAlignment = HorizontalAlignment.Stretch,
                Background = Theme.BgBrush()
            };
            footer.SetBinding(
                FrameworkElement.WidthProperty,
                new System.Windows.Data.Binding("ActualWidth")
                {
                    Source = groupsScroll
                });
            footer.ColumnDefinitions.Add(new ColumnDefinition());
            footer.ColumnDefinitions.Add(
                new ColumnDefinition { Width = GridLength.Auto });
            statusText = Theme.BuildInlineStatus(
                string.Empty, ThemeStatusKind.Information);
            AutomationProperties.SetName(
                statusText, Localizer.Get("current_status"));
            AutomationProperties.SetLiveSetting(
                statusText, AutomationLiveSetting.Polite);
            statusText.VerticalAlignment = VerticalAlignment.Center;
            statusText.Margin = new Thickness(0, 0, 12, 0);
            footer.Children.Add(statusText);

            var actions = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                HorizontalAlignment = HorizontalAlignment.Right
            };
            discardButton = BuildAction(
                Theme.BuildSecondaryButton(Localizer.Get("discard")),
                "discard");
            KeyboardNavigation.SetTabIndex(discardButton, 6);
            discardButton.Margin = new Thickness(0, 0, 8, 0);
            discardButton.Click += delegate { Discard(); };
            saveButton = BuildAction(
                Theme.BuildPrimaryButton(Localizer.Get("save")),
                "save");
            KeyboardNavigation.SetTabIndex(saveButton, 7);
            saveButton.Click += delegate { Save(); };
            actions.Children.Add(discardButton);
            actions.Children.Add(saveButton);
            Grid.SetColumn(actions, 1);
            footer.Children.Add(actions);
            Grid.SetRow(footer, 2);
            pageRoot.Children.Add(footer);

            startupFlyout.Checked += OnControlChanged;
            startupFlyout.Unchecked += OnControlChanged;
            refreshInterval.SelectionChanged += OnControlChanged;
            themePreference.SelectionChanged += OnThemePreferenceChanged;
            interfaceMotion.Checked += OnAppearancePolicyChanged;
            interfaceMotion.Unchecked += OnAppearancePolicyChanged;
            windowMaterial.Checked += OnAppearancePolicyChanged;
            windowMaterial.Unchecked += OnAppearancePolicyChanged;
            Content = pageRoot;
            ApplySettingsToControls(savedSettings);
            ApplyTheme();
        }

        public ProductPage Id { get { return ProductPage.Settings; } }
        public UIElement Element { get { return this; } }
        public bool IsDirty
        {
            get
            {
                var current = ReadControls();
                return current.ShowStartupFlyout != savedSettings.ShowStartupFlyout ||
                    current.RefreshIntervalSeconds != savedSettings.RefreshIntervalSeconds ||
                    current.ThemePreference != savedSettings.ThemePreference ||
                    current.EnableMotion != savedSettings.EnableMotion ||
                    current.EnableTransparency != savedSettings.EnableTransparency;
            }
        }

        internal AppSettings SavedSettings
        {
            get { return savedSettings.Clone(); }
        }

        internal event Action<AppSettings> SettingsSaved;
        internal event Action QuickPresetsRequested;

        public void OnActivated() { }

        public void Save()
        {
            var working = ReadControls();
            try
            {
                saveSettings(working);
                SystemTheme.ApplyPreference(working.ThemePreference);
                MotionPolicy.ApplySettings(working);
                TransparencyPolicy.ApplySettings(working);
                savedSettings = working.Clone();
                SetStatus(Localizer.Get("settings_saved"), ThemeStatusKind.Success);
                UpdateActionVisibility();
                var handler = SettingsSaved;
                if (handler != null)
                {
                    handler(working.Clone());
                }
            }
            catch (Exception ex)
            {
                Logger.Log("Settings save failed: " + ex);
                SetStatus(
                    Localizer.Get("settings_save_failed"),
                    ThemeStatusKind.Error);
                UpdateActionVisibility();
            }
        }

        public void Discard()
        {
            ApplySettingsToControls(savedSettings);
            SystemTheme.ApplyPreference(savedSettings.ThemePreference);
            MotionPolicy.ApplySettings(savedSettings);
            TransparencyPolicy.ApplySettings(savedSettings);
            SetStatus(string.Empty, ThemeStatusKind.Information);
            UpdateActionVisibility();
        }

        internal void UpdateSettings(AppSettings settings)
        {
            savedSettings =
                (settings ?? AppSettings.CreateDefault()).Clone();
            ApplySettingsToControls(savedSettings);
        }

        public void Dispose()
        {
            if (disposed)
            {
                return;
            }

            disposed = true;
            startupFlyout.Checked -= OnControlChanged;
            startupFlyout.Unchecked -= OnControlChanged;
            refreshInterval.SelectionChanged -= OnControlChanged;
            themePreference.SelectionChanged -= OnThemePreferenceChanged;
            interfaceMotion.Checked -= OnAppearancePolicyChanged;
            interfaceMotion.Unchecked -= OnAppearancePolicyChanged;
            windowMaterial.Checked -= OnAppearancePolicyChanged;
            windowMaterial.Unchecked -= OnAppearancePolicyChanged;
            SettingsSaved = null;
            QuickPresetsRequested = null;
        }

        internal void ApplyTheme()
        {
            Background = Theme.BgBrush();
            pageRoot.Background = Theme.BgBrush();
            titleText.Foreground = Theme.TextBrush();
            detailText.Foreground = Theme.MutedBrush();
            quickPresetsSummary.Foreground = Theme.TextBrush();
            foreach (Border group in settingGroups)
            {
                group.BorderBrush = Theme.BorderBrush();
            }
        }

        private Border BuildGroup(
            string titleKey,
            string detailKey,
            UIElement content)
        {
            var panel = new StackPanel();
            var title = Theme.BuildSectionTitle(Localizer.Get(titleKey));
            var detail = Theme.BuildHelperText(Localizer.Get(detailKey));
            detail.Margin = new Thickness(0, 2, 0, 3);
            panel.Children.Add(title);
            panel.Children.Add(detail);
            panel.Children.Add(content);
            var group = new Border
            {
                BorderBrush = Theme.BorderBrush(),
                BorderThickness = new Thickness(0, 0, 0, 1),
                Background = Theme.TransparentBrush(),
                Padding = new Thickness(0, 0, 0, 8),
                Margin = new Thickness(0, 0, 0, 6),
                Child = panel
            };
            settingGroups.Add(group);
            return group;
        }

        private Border BuildCompactGroup(
            string titleKey,
            UIElement content)
        {
            var panel = new StackPanel();
            panel.Children.Add(
                Theme.BuildSectionTitle(Localizer.Get(titleKey)));
            var contentElement = content as FrameworkElement;
            if (contentElement != null)
            {
                contentElement.Margin = new Thickness(0, 4, 0, 0);
            }
            panel.Children.Add(content);
            var group = new Border
            {
                BorderBrush = Theme.BorderBrush(),
                BorderThickness = new Thickness(0, 0, 0, 1),
                Background = Theme.TransparentBrush(),
                Padding = new Thickness(0, 0, 0, 8),
                Margin = new Thickness(0, 0, 0, 6),
                Child = panel
            };
            settingGroups.Add(group);
            return group;
        }

        private static CheckBox BuildCheckBox(string key, string helpKey)
        {
            var control = new CheckBox
            {
                Content = Localizer.Get(key),
                Foreground = Theme.TextBrush(),
                Style = Theme.BuildCheckBoxStyle()
            };
            AutomationProperties.SetName(control, Localizer.Get(key));
            AutomationProperties.SetHelpText(control, Localizer.Get(helpKey));
            control.FocusVisualStyle = Theme.BuildFocusVisualStyle();
            return control;
        }

        private static ComboBox BuildComboBox()
        {
            var control = new ComboBox
            {
                Height = 32,
                MinWidth = 180,
                MaxWidth = 240,
                HorizontalAlignment = HorizontalAlignment.Left,
                Style = Theme.BuildComboBoxStyle()
            };
            control.FocusVisualStyle = Theme.BuildFocusVisualStyle();
            return control;
        }

        private void AddThemePreference(
            AppThemePreference preference,
            string key)
        {
            themePreference.Items.Add(new ComboBoxItem
            {
                Content = Localizer.Get(key),
                Tag = preference.ToString()
            });
        }

        private static Button BuildAction(Button button, string key)
        {
            button.ClearValue(FrameworkElement.WidthProperty);
            button.MinWidth = 88;
            button.Padding = new Thickness(14, 0, 14, 0);
            button.ToolTip = Localizer.Get(key);
            AutomationProperties.SetName(button, Localizer.Get(key));
            AutomationProperties.SetHelpText(button, Localizer.Get(key));
            button.FocusVisualStyle = Theme.BuildFocusVisualStyle();
            return button;
        }

        private void OnControlChanged(object sender, RoutedEventArgs args)
        {
            UpdateAutomationStates();
            UpdateActionVisibility();
            if (!applyingControls)
            {
                SetStatus(string.Empty, ThemeStatusKind.Information);
            }
        }

        private void OnThemePreferenceChanged(
            object sender,
            SelectionChangedEventArgs args)
        {
            if (applyingControls)
            {
                return;
            }

            SystemTheme.ApplyPreference(ReadThemePreference());
            UpdateAutomationStates();
            UpdateActionVisibility();
            SetStatus(string.Empty, ThemeStatusKind.Information);
        }

        private void OnAppearancePolicyChanged(object sender, RoutedEventArgs args)
        {
            if (applyingControls)
            {
                return;
            }

            var working = ReadControls();
            MotionPolicy.ApplySettings(working);
            TransparencyPolicy.ApplySettings(working);
            UpdateAutomationStates();
            UpdateActionVisibility();
            SetStatus(string.Empty, ThemeStatusKind.Information);
        }

        private AppSettings ReadControls()
        {
            var result = savedSettings.Clone();
            result.ShowStartupFlyout =
                startupFlyout.IsChecked.GetValueOrDefault(true);
            result.RefreshIntervalSeconds =
                SettingsService.ClampRefreshInterval(
                    ReadSelectedInt(
                        refreshInterval,
                        AppSettings.DefaultRefreshIntervalSeconds));
            result.ThemePreference = ReadThemePreference();
            result.EnableMotion =
                interfaceMotion.IsChecked.GetValueOrDefault(true);
            result.EnableTransparency =
                windowMaterial.IsChecked.GetValueOrDefault(true);
            return result;
        }

        private AppThemePreference ReadThemePreference()
        {
            var item = themePreference.SelectedItem as ComboBoxItem;
            return SettingsService.ParseThemePreference(
                item == null ? null : Convert.ToString(item.Tag));
        }

        private void ApplySettingsToControls(AppSettings settings)
        {
            applyingControls = true;
            try
            {
                startupFlyout.IsChecked = settings.ShowStartupFlyout;
                SelectByTag(
                    refreshInterval,
                    SettingsService.ClampRefreshInterval(
                        settings.RefreshIntervalSeconds).ToString());
                SelectByTag(
                    themePreference,
                    settings.ThemePreference.ToString());
                interfaceMotion.IsChecked = settings.EnableMotion;
                windowMaterial.IsChecked = settings.EnableTransparency;
                UpdateQuickPresetsSummary(settings);
                UpdateAutomationStates();
            }
            finally
            {
                applyingControls = false;
            }
            UpdateActionVisibility();
        }

        private void UpdateQuickPresetsSummary(AppSettings settings)
        {
            var values = SettingsService.NormalizeQuickBrightnessPresets(
                settings == null ? null : settings.QuickBrightnessPresets);
            var labels = new List<string>();
            foreach (var value in values)
            {
                labels.Add(value + "%");
            }
            quickPresetsSummary.Text = string.Join("   ", labels.ToArray());
            AutomationProperties.SetHelpText(
                quickPresetsSummary,
                quickPresetsSummary.Text);
        }

        private void UpdateAutomationStates()
        {
            AutomationProperties.SetItemStatus(
                startupFlyout,
                Localizer.Get(
                    startupFlyout.IsChecked.GetValueOrDefault()
                        ? "selected"
                        : "not_selected"));
            AutomationProperties.SetItemStatus(
                interfaceMotion,
                Localizer.Get(
                    interfaceMotion.IsChecked.GetValueOrDefault()
                        ? "selected"
                        : "not_selected"));
            AutomationProperties.SetItemStatus(
                windowMaterial,
                Localizer.Get(
                    windowMaterial.IsChecked.GetValueOrDefault()
                        ? "selected"
                        : "not_selected"));

            var refreshItem =
                refreshInterval.SelectedItem as ComboBoxItem;
            AutomationProperties.SetItemStatus(
                refreshInterval,
                refreshItem == null
                    ? string.Empty
                    : Convert.ToString(refreshItem.Content));
            var themeItem =
                themePreference.SelectedItem as ComboBoxItem;
            AutomationProperties.SetItemStatus(
                themePreference,
                themeItem == null
                    ? string.Empty
                    : Convert.ToString(themeItem.Content));
        }

        private static int ReadSelectedInt(
            ComboBox combo,
            int fallback)
        {
            var item = combo.SelectedItem as ComboBoxItem;
            int value;
            return item != null &&
                int.TryParse(Convert.ToString(item.Tag), out value)
                ? value
                : fallback;
        }

        private static void SelectByTag(ComboBox combo, string tag)
        {
            foreach (var value in combo.Items)
            {
                var item = value as ComboBoxItem;
                if (item != null &&
                    string.Equals(
                        Convert.ToString(item.Tag),
                        tag,
                        StringComparison.OrdinalIgnoreCase))
                {
                    combo.SelectedItem = item;
                    return;
                }
            }
        }

        private void UpdateActionVisibility()
        {
            var visibility = IsDirty
                ? Visibility.Visible
                : Visibility.Collapsed;
            discardButton.Visibility = visibility;
            saveButton.Visibility = visibility;
            footer.Visibility = visibility == Visibility.Visible ||
                statusText.Visibility == Visibility.Visible
                ? Visibility.Visible
                : Visibility.Collapsed;
        }

        private void SetStatus(string text, ThemeStatusKind kind)
        {
            var themed = Theme.BuildInlineStatus(text, kind);
            statusText.Text = themed.Text;
            AutomationProperties.SetHelpText(statusText, statusText.Text);
            AutomationProperties.SetItemStatus(statusText, statusText.Text);
            statusText.Foreground = themed.Foreground;
            statusText.Visibility = themed.Visibility;
            Theme.RevealStatus(statusText);
            UpdateActionVisibility();
        }
    }
}

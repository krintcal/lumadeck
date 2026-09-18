using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;

namespace LumaDeckApp
{
    internal sealed class QuickBrightnessPage : UserControl, IProductPage
    {
        private readonly Action<AppSettings> saveSettings;
        private readonly TextBox[] inputs = new TextBox[4];
        private AppSettings originalSettings;
        private AppSettings workingSettings;
        private QuickValueEditor valueEditor;
        private Border editorBand;
        private TextBlock statusText;
        private Button restoreDefaultsButton;
        private Button discardButton;
        private Button saveButton;
        private bool forceDirty;
        private bool disposed;
        private int settingsUpdateCount;

        internal QuickBrightnessPage(AppSettings settings)
            : this(settings, SettingsService.Save)
        {
        }

        internal QuickBrightnessPage(
            AppSettings settings,
            Action<AppSettings> saveSettings)
        {
            if (saveSettings == null)
            {
                throw new ArgumentNullException("saveSettings");
            }

            this.saveSettings = saveSettings;
            originalSettings =
                (settings ?? AppSettings.CreateDefault()).Clone();
            originalSettings.QuickBrightnessPresets =
                SettingsService.NormalizeQuickBrightnessPresets(
                    originalSettings.QuickBrightnessPresets);
            workingSettings = originalSettings.Clone();

            Background = Theme.BgBrush();
            SnapsToDevicePixels = true;
            UseLayoutRounding = true;
            Content = BuildPage();
            ApplyValues(originalSettings.QuickBrightnessPresets);
        }

        internal event Action<AppSettings> SettingsSaved;

        public ProductPage Id
        {
            get { return ProductPage.QuickBrightness; }
        }

        public UIElement Element
        {
            get { return this; }
        }

        public bool IsDirty
        {
            get
            {
                if (forceDirty)
                {
                    return true;
                }

                var original = originalSettings.QuickBrightnessPresets;
                if (original == null || original.Count != inputs.Length)
                {
                    return true;
                }

                for (var index = 0; index < inputs.Length; index += 1)
                {
                    if (!string.Equals(
                        inputs[index].Text,
                        original[index].ToString(
                            CultureInfo.InvariantCulture),
                        StringComparison.Ordinal))
                    {
                        return true;
                    }
                }

                return false;
            }
        }

        internal int SettingsUpdateCount
        {
            get { return settingsUpdateCount; }
        }

        public void OnActivated()
        {
            UpdateActionState();
        }

        public void Save()
        {
            var orderChanged = valueEditor.GetValidation().OrderChanged;
            List<int> values;
            if (!TryReadValues(out values))
            {
                UpdateActionState();
                return;
            }

            var candidate = workingSettings.Clone();
            candidate.QuickBrightnessPresets = values;
            try
            {
                saveSettings(candidate);
            }
            catch (Exception ex)
            {
                Logger.Log("Quick brightness settings save failed: " + ex);
                SetStatus(
                    Localizer.Get("settings_save_failed"),
                    ThemeStatusKind.Error);
                UpdateActionState();
                return;
            }

            originalSettings = candidate.Clone();
            workingSettings = candidate.Clone();
            forceDirty = false;
            ApplyValues(values);
            SetStatus(
                Localizer.Get(
                    orderChanged
                        ? "quick_brightness_sorted_saved"
                        : "settings_saved"),
                ThemeStatusKind.Success);

            var handler = SettingsSaved;
            if (handler != null)
            {
                handler(originalSettings.Clone());
            }
        }

        public void Discard()
        {
            workingSettings = originalSettings.Clone();
            forceDirty = false;
            ApplyValues(originalSettings.QuickBrightnessPresets);
            SetStatus(string.Empty, ThemeStatusKind.Information);
        }

        internal void RestoreDefaults()
        {
            ApplyValues(AppSettings.DefaultQuickBrightnessPresets);
            forceDirty = true;
            UpdateActionState();
            SetStatus(string.Empty, ThemeStatusKind.Information);
        }

        internal void UpdateSettings(AppSettings settings)
        {
            settingsUpdateCount += 1;
            originalSettings =
                (settings ?? AppSettings.CreateDefault()).Clone();
            originalSettings.QuickBrightnessPresets =
                SettingsService.NormalizeQuickBrightnessPresets(
                    originalSettings.QuickBrightnessPresets);
            workingSettings = originalSettings.Clone();
            forceDirty = false;
            ApplyValues(originalSettings.QuickBrightnessPresets);
            SetStatus(string.Empty, ThemeStatusKind.Information);
        }

        internal void ApplyTheme()
        {
            Background = Theme.BgBrush();
            var root = Content as Panel;
            if (root != null)
            {
                root.Background = Theme.BgBrush();
            }

            editorBand.Background = Theme.TransparentBrush();
            editorBand.BorderBrush = Theme.BorderBrush();
            valueEditor.ApplyTheme();
        }

        internal bool TryReadValues(out List<int> values)
        {
            if (!RefreshValidationState(true, out values))
            {
                return false;
            }

            values.Sort();
            return true;
        }

        public void Dispose()
        {
            if (disposed)
            {
                return;
            }

            disposed = true;
            valueEditor.ValuesChanged -= OnEditorValuesChanged;
            valueEditor.Dispose();

            restoreDefaultsButton.Click -= OnRestoreDefaultsClicked;
            discardButton.Click -= OnDiscardClicked;
            saveButton.Click -= OnSaveClicked;
            SettingsSaved = null;
        }

        private UIElement BuildPage()
        {
            var root = new Grid
            {
                Margin = new Thickness(24, 18, 24, 20),
                Background = Theme.BgBrush(),
                MaxWidth = 640,
                HorizontalAlignment = HorizontalAlignment.Stretch
            };
            root.RowDefinitions.Add(
                new RowDefinition { Height = GridLength.Auto });
            root.RowDefinitions.Add(
                new RowDefinition { Height = GridLength.Auto });
            root.RowDefinitions.Add(
                new RowDefinition { Height = GridLength.Auto });
            root.RowDefinitions.Add(
                new RowDefinition { Height = GridLength.Auto });
            root.RowDefinitions.Add(
                new RowDefinition { Height = GridLength.Auto });

            var title = new TextBlock
            {
                Text = Localizer.Get("quick_brightness_page_title"),
                FontSize = 22,
                FontWeight = FontWeights.SemiBold,
                Foreground = Theme.TextBrush()
            };
            AutomationProperties.SetName(
                title, Localizer.Get("quick_brightness_page_title"));
            root.Children.Add(title);

            var detail = Theme.BuildHelperText(
                Localizer.Get("quick_brightness_page_detail"));
            detail.Margin = new Thickness(0, 4, 0, 0);
            detail.MaxWidth = 540;
            detail.HorizontalAlignment = HorizontalAlignment.Left;
            Grid.SetRow(detail, 1);
            root.Children.Add(detail);

            editorBand = BuildEditorBand();
            editorBand.Margin = new Thickness(0, 18, 0, 0);
            Grid.SetRow(editorBand, 2);
            root.Children.Add(editorBand);

            statusText = Theme.BuildInlineStatus(
                string.Empty, ThemeStatusKind.Information);
            statusText.Margin = new Thickness(0, 10, 0, 0);
            statusText.MinHeight = 18;
            AutomationProperties.SetLiveSetting(
                statusText, AutomationLiveSetting.Polite);
            AutomationProperties.SetName(
                statusText, Localizer.Get("current_status"));
            Grid.SetRow(statusText, 3);
            root.Children.Add(statusText);

            var actions = BuildActions();
            Grid.SetRow(actions, 4);
            root.Children.Add(actions);
            return root;
        }

        private Border BuildEditorBand()
        {
            var band = new Border
            {
                Background = Theme.TransparentBrush(),
                BorderBrush = Theme.BorderBrush(),
                BorderThickness = new Thickness(0, 0, 0, 1),
                Padding = new Thickness(0, 0, 0, 18)
            };
            var content = new StackPanel
            {
                Orientation = Orientation.Vertical
            };
            band.Child = content;

            valueEditor = new QuickValueEditor(
                workingSettings.QuickBrightnessPresets);
            valueEditor.ValuesChanged += OnEditorValuesChanged;
            for (var index = 0; index < inputs.Length; index += 1)
            {
                inputs[index] = valueEditor.Inputs[index];
            }

            content.Children.Add(valueEditor.Element);
            return band;
        }

        private UIElement BuildActions()
        {
            var actions = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                HorizontalAlignment = HorizontalAlignment.Right,
                Margin = new Thickness(0, 12, 0, 0)
            };
            restoreDefaultsButton = BuildActionButton(
                Localizer.Get("restore_defaults"), false, 132);
            KeyboardNavigation.SetTabIndex(restoreDefaultsButton, 4);
            restoreDefaultsButton.Margin = new Thickness(0, 0, 8, 0);
            restoreDefaultsButton.Click += OnRestoreDefaultsClicked;
            actions.Children.Add(restoreDefaultsButton);

            discardButton = BuildActionButton(
                Localizer.Get("discard"), false, 88);
            KeyboardNavigation.SetTabIndex(discardButton, 5);
            discardButton.Margin = new Thickness(0, 0, 8, 0);
            discardButton.Click += OnDiscardClicked;
            actions.Children.Add(discardButton);

            saveButton = BuildActionButton(
                Localizer.Get("save"), true, 88);
            KeyboardNavigation.SetTabIndex(saveButton, 6);
            saveButton.Click += OnSaveClicked;
            actions.Children.Add(saveButton);
            return actions;
        }

        private static Button BuildActionButton(
            string label, bool primary, double minimumWidth)
        {
            var button = Theme.ActionButton(label, primary);
            button.ClearValue(FrameworkElement.WidthProperty);
            button.MinWidth = minimumWidth;
            button.Padding = new Thickness(12, 0, 12, 0);
            button.ToolTip = label;
            AutomationProperties.SetName(button, label);
            AutomationProperties.SetHelpText(button, label);
            button.FocusVisualStyle = Theme.BuildFocusVisualStyle();
            return button;
        }

        private void ApplyValues(IEnumerable<int> values)
        {
            valueEditor.SetValues(values);

            List<int> ignored;
            RefreshValidationState(false, out ignored);
            UpdateActionState();
        }

        private bool RefreshValidationState(
            bool updateStatus,
            out List<int> values)
        {
            var validation = valueEditor.GetValidation();
            values = validation.NormalizedValues.ToList();
            var hasRangeError = false;
            var hasDuplicate = false;
            for (var index = 0; index < inputs.Length; index += 1)
            {
                string error;
                if (validation.FieldErrors.TryGetValue(index, out error))
                {
                    hasDuplicate |= string.Equals(
                        error,
                        Localizer.Get("quick_value_duplicate_error"),
                        StringComparison.Ordinal);
                    hasRangeError |= !string.Equals(
                        error,
                        Localizer.Get("quick_value_duplicate_error"),
                        StringComparison.Ordinal);
                    continue;
                }
            }

            if (updateStatus)
            {
                SetStatus(
                    hasRangeError
                        ? Localizer.Get("quick_brightness_invalid")
                        : hasDuplicate
                            ? Localizer.Get("quick_brightness_unique")
                            : string.Empty,
                    hasRangeError || hasDuplicate
                        ? ThemeStatusKind.Error
                        : ThemeStatusKind.Information);
            }

            return validation.IsValid;
        }

        private void UpdateActionState()
        {
            if (saveButton == null || discardButton == null)
            {
                return;
            }

            var isDirty = IsDirty;
            var visibility = isDirty
                ? Visibility.Visible
                : Visibility.Collapsed;
            saveButton.Visibility = visibility;
            discardButton.Visibility = visibility;
            saveButton.IsEnabled = isDirty &&
                valueEditor.GetValidation().IsValid;
            discardButton.IsEnabled = isDirty;
        }

        private void SetStatus(string text, ThemeStatusKind kind)
        {
            if (statusText == null)
            {
                return;
            }

            var themed = Theme.BuildInlineStatus(text, kind);
            statusText.Text = themed.Text;
            AutomationProperties.SetHelpText(statusText, statusText.Text);
            AutomationProperties.SetItemStatus(statusText, statusText.Text);
            statusText.Foreground = themed.Foreground;
            statusText.Visibility = themed.Visibility;
            Theme.RevealStatus(statusText);
        }

        private void OnEditorValuesChanged(object sender, EventArgs args)
        {
            List<int> ignored;
            RefreshValidationState(true, out ignored);
            UpdateActionState();
        }

        internal static bool IsDigits(string text)
        {
            if (string.IsNullOrEmpty(text))
            {
                return false;
            }

            for (var index = 0; index < text.Length; index += 1)
            {
                if (text[index] < '0' || text[index] > '9')
                {
                    return false;
                }
            }

            return true;
        }

        private void OnRestoreDefaultsClicked(
            object sender, RoutedEventArgs args)
        {
            RestoreDefaults();
        }

        private void OnDiscardClicked(
            object sender, RoutedEventArgs args)
        {
            Discard();
        }

        private void OnSaveClicked(
            object sender, RoutedEventArgs args)
        {
            Save();
        }
    }
}

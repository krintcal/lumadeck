using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Automation.Peers;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;

namespace LumaDeckApp
{
    internal sealed class QuickValueValidationResult
    {
        internal bool IsValid { get; set; }
        internal IList<int> NormalizedValues { get; set; }
        internal IDictionary<int, string> FieldErrors { get; set; }
        internal bool OrderChanged { get; set; }
    }

    internal sealed class QuickValueEditor : IDisposable
    {
        private readonly TextBox[] inputs = new TextBox[4];
        private readonly TextBlock[] labels = new TextBlock[4];
        private readonly TextBlock[] suffixes = new TextBlock[4];
        private readonly TextBlock[] errors = new TextBlock[4];
        private bool suppressChanges;
        private bool disposed;

        internal QuickValueEditor(IEnumerable<int> values)
        {
            Element = BuildElement(values);
        }

        internal FrameworkElement Element { get; private set; }

        internal IList<TextBox> Inputs
        {
            get { return inputs; }
        }

        internal event EventHandler ValuesChanged;

        internal QuickValueValidationResult GetValidation()
        {
            var parsed = new int?[inputs.Length];
            var fieldErrors = new Dictionary<int, string>();
            for (var index = 0; index < inputs.Length; index += 1)
            {
                int value;
                if (!int.TryParse(
                    inputs[index].Text,
                    NumberStyles.None,
                    CultureInfo.InvariantCulture,
                    out value) || value < 0 || value > 100)
                {
                    fieldErrors[index] =
                        Localizer.Get("quick_value_range_error");
                    continue;
                }

                parsed[index] = value;
            }

            for (var index = 0; index < parsed.Length; index += 1)
            {
                if (!parsed[index].HasValue)
                {
                    continue;
                }

                var value = parsed[index].Value;
                if (parsed.Count(delegate(int? candidate)
                    {
                        return candidate.HasValue &&
                            candidate.Value == value;
                    }) > 1)
                {
                    fieldErrors[index] =
                        Localizer.Get("quick_value_duplicate_error");
                }
            }

            var enteredValues = parsed
                .Where(delegate(int? value) { return value.HasValue; })
                .Select(delegate(int? value) { return value.Value; })
                .ToList();
            var normalizedValues = enteredValues
                .OrderBy(delegate(int value) { return value; })
                .ToList();
            var isValid = fieldErrors.Count == 0 &&
                enteredValues.Count == inputs.Length;
            RenderValidation(parsed, fieldErrors);
            return new QuickValueValidationResult
            {
                IsValid = isValid,
                NormalizedValues = normalizedValues,
                FieldErrors = fieldErrors,
                OrderChanged = isValid &&
                    !enteredValues.SequenceEqual(normalizedValues)
            };
        }

        internal void SetValues(IEnumerable<int> values)
        {
            var normalized =
                SettingsService.NormalizeQuickBrightnessPresets(values);
            suppressChanges = true;
            try
            {
                for (var index = 0; index < inputs.Length; index += 1)
                {
                    inputs[index].Text = normalized[index].ToString(
                        CultureInfo.InvariantCulture);
                    errors[index].Text = string.Empty;
                    errors[index].Visibility = Visibility.Collapsed;
                    Theme.SetInputErrorState(inputs[index], false);
                    UpdateErrorAutomation(index, null, false);
                    UpdateInputAutomation(index);
                }
            }
            finally
            {
                suppressChanges = false;
            }
        }

        internal void ApplyTheme()
        {
            Element.SetValue(Panel.BackgroundProperty, Theme.TransparentBrush());
            for (var index = 0; index < inputs.Length; index += 1)
            {
                labels[index].Foreground = Theme.TextBrush();
                inputs[index].Background = Theme.CardBrush();
                inputs[index].Foreground = Theme.TextBrush();
                inputs[index].BorderBrush = Theme.BorderBrush();
                inputs[index].FocusVisualStyle = Theme.BuildFocusVisualStyle();
                suffixes[index].Foreground = Theme.MutedBrush();
                errors[index].Foreground = Theme.ErrorBrush();
            }
        }

        public void Dispose()
        {
            if (disposed)
            {
                return;
            }

            disposed = true;
            for (var index = 0; index < inputs.Length; index += 1)
            {
                inputs[index].TextChanged -= OnInputTextChanged;
                inputs[index].PreviewTextInput -= OnPreviewTextInput;
                inputs[index].PreviewKeyDown -= OnInputKeyDown;
                inputs[index].LostKeyboardFocus -= OnInputLostKeyboardFocus;
                inputs[index].GotKeyboardFocus -= OnInputGotKeyboardFocus;
                DataObject.RemovePastingHandler(
                    inputs[index], OnInputPasting);
            }

            ValuesChanged = null;
        }

        private FrameworkElement BuildElement(IEnumerable<int> values)
        {
            var normalized =
                SettingsService.NormalizeQuickBrightnessPresets(values);
            var root = new Grid
            {
                Background = Theme.TransparentBrush()
            };
            for (var column = 0; column < 7; column += 1)
            {
                root.ColumnDefinitions.Add(new ColumnDefinition
                {
                    Width = column % 2 == 0
                        ? new GridLength(1, GridUnitType.Star)
                        : new GridLength(8)
                });
            }

            for (var index = 0; index < inputs.Length; index += 1)
            {
                var field = BuildField(
                    index,
                    normalized[index].ToString(
                        CultureInfo.InvariantCulture));
                Grid.SetColumn(field, index * 2);
                root.Children.Add(field);
            }

            return root;
        }

        private FrameworkElement BuildField(int index, string value)
        {
            var group = new StackPanel
            {
                MinWidth = 76,
                Orientation = Orientation.Vertical
            };
            var labelText = Localizer.Format(
                "quick_value_label", index + 1);
            var input = Theme.BuildInputTextBox(value);
            input.MinWidth = 64;
            input.Height = 32;
            input.MaxLength = 3;
            input.FontSize = 13;
            input.FontWeight = FontWeights.SemiBold;
            input.ToolTip = Localizer.Get("quick_value_help");
            input.FocusVisualStyle = Theme.BuildFocusVisualStyle();
            KeyboardNavigation.SetTabIndex(input, index);
            AutomationProperties.SetName(input, labelText);
            AutomationProperties.SetHelpText(
                input, Localizer.Get("quick_value_help"));
            input.TextChanged += OnInputTextChanged;
            input.PreviewTextInput += OnPreviewTextInput;
            input.PreviewKeyDown += OnInputKeyDown;
            input.LostKeyboardFocus += OnInputLostKeyboardFocus;
            input.GotKeyboardFocus += OnInputGotKeyboardFocus;
            DataObject.AddPastingHandler(input, OnInputPasting);
            inputs[index] = input;

            var visibleLabel = new TextBlock
            {
                Text = labelText,
                Tag = "QuickValueLabel",
                FontSize = 12,
                FontWeight = FontWeights.Medium,
                Foreground = Theme.TextBrush(),
                TextWrapping = TextWrapping.Wrap,
                Margin = new Thickness(0),
                Visibility = Visibility.Collapsed,
                IsHitTestVisible = false,
                Focusable = false
            };
            labels[index] = visibleLabel;

            var inputRow = new Grid();
            inputRow.ColumnDefinitions.Add(
                new ColumnDefinition
                {
                    Width = new GridLength(1, GridUnitType.Star)
                });
            inputRow.ColumnDefinitions.Add(
                new ColumnDefinition { Width = GridLength.Auto });
            inputRow.Children.Add(input);

            var suffix = new TextBlock
            {
                Text = "%",
                Tag = "PercentSuffix",
                Margin = new Thickness(5, 0, 2, 0),
                FontSize = 12,
                FontWeight = FontWeights.Medium,
                Foreground = Theme.MutedBrush(),
                VerticalAlignment = VerticalAlignment.Center,
                IsHitTestVisible = false,
                Focusable = false
            };
            suffixes[index] = suffix;
            Grid.SetColumn(suffix, 1);
            inputRow.Children.Add(suffix);
            group.Children.Add(inputRow);

            var error = new TextBlock
            {
                Text = string.Empty,
                Tag = "QuickValueError",
                Margin = new Thickness(0, 5, 0, 0),
                FontSize = 11,
                Foreground = Theme.ErrorBrush(),
                TextWrapping = TextWrapping.Wrap,
                Visibility = Visibility.Collapsed,
                Focusable = false
            };
            AutomationProperties.SetName(error, labelText);
            AutomationProperties.SetLiveSetting(
                error, AutomationLiveSetting.Polite);
            errors[index] = error;
            group.Children.Add(error);
            UpdateErrorAutomation(index, null, false);
            UpdateInputAutomation(index);
            return group;
        }

        private void RenderValidation(
            int?[] parsed,
            IDictionary<int, string> fieldErrors)
        {
            for (var index = 0; index < inputs.Length; index += 1)
            {
                string error;
                fieldErrors.TryGetValue(index, out error);
                var errorChanged = !string.Equals(
                    errors[index].Text,
                    error ?? string.Empty,
                    StringComparison.Ordinal);
                Theme.SetInputErrorState(inputs[index], error != null);
                errors[index].Text = error ?? string.Empty;
                errors[index].Visibility = error == null
                    ? Visibility.Collapsed
                    : Visibility.Visible;
                UpdateErrorAutomation(index, error, errorChanged);
                UpdateInputAutomation(index);
            }
        }

        private void UpdateErrorAutomation(
            int index,
            string error,
            bool raiseLiveRegionChanged)
        {
            var labelText = labels[index] == null
                ? Localizer.Format("quick_value_label", index + 1)
                : labels[index].Text;
            var message = error ?? string.Empty;
            AutomationProperties.SetName(
                errors[index],
                string.IsNullOrEmpty(message)
                    ? labelText
                    : labelText + ": " + message);
            AutomationProperties.SetHelpText(errors[index], message);
            AutomationProperties.SetItemStatus(errors[index], message);

            if (!raiseLiveRegionChanged || string.IsNullOrEmpty(message))
            {
                return;
            }

            var peer = UIElementAutomationPeer.FromElement(errors[index]) ??
                UIElementAutomationPeer.CreatePeerForElement(errors[index]);
            if (peer != null)
            {
                peer.RaiseAutomationEvent(
                    AutomationEvents.LiveRegionChanged);
            }
        }

        private void UpdateInputAutomation(int index)
        {
            var hasError = string.Equals(
                Convert.ToString(inputs[index].Tag),
                "Error",
                StringComparison.Ordinal);
            AutomationProperties.SetItemStatus(
                inputs[index],
                Localizer.Get(
                    hasError ? "invalid_status" : "valid_status"));
        }

        private void OnInputTextChanged(
            object sender, TextChangedEventArgs args)
        {
            if (suppressChanges || disposed)
            {
                return;
            }

            GetValidation();
            var handler = ValuesChanged;
            if (handler != null)
            {
                handler(this, EventArgs.Empty);
            }
        }

        private static void OnPreviewTextInput(
            object sender, TextCompositionEventArgs args)
        {
            args.Handled = !QuickBrightnessPage.IsDigits(args.Text);
        }

        private static void OnInputPasting(
            object sender, DataObjectPastingEventArgs args)
        {
            if (!args.SourceDataObject.GetDataPresent(
                DataFormats.UnicodeText, true) ||
                !QuickBrightnessPage.IsDigits(Convert.ToString(
                    args.SourceDataObject.GetData(
                        DataFormats.UnicodeText, true))))
            {
                args.CancelCommand();
            }
        }

        private void OnInputKeyDown(object sender, KeyEventArgs args)
        {
            if (args.Key == Key.Enter)
            {
                GetValidation();
                args.Handled = true;
                return;
            }

            if (args.Key != Key.Up && args.Key != Key.Down)
            {
                return;
            }

            var input = sender as TextBox;
            int value;
            if (input == null || !int.TryParse(input.Text, out value))
            {
                value = 0;
            }

            value = Math.Max(
                0,
                Math.Min(
                    100,
                    value + (args.Key == Key.Up ? 1 : -1)));
            input.Text = value.ToString(CultureInfo.InvariantCulture);
            input.SelectAll();
            args.Handled = true;
        }

        private void OnInputLostKeyboardFocus(
            object sender, KeyboardFocusChangedEventArgs args)
        {
            GetValidation();
        }

        private static void OnInputGotKeyboardFocus(
            object sender, KeyboardFocusChangedEventArgs args)
        {
            var input = sender as TextBox;
            if (input != null)
            {
                input.Dispatcher.BeginInvoke(
                    new Action(input.SelectAll),
                    DispatcherPriority.Input);
            }
        }
    }
}

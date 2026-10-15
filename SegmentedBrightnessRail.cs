using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace LumaDeckApp
{
    internal sealed class SegmentedBrightnessRail : IDisposable
    {
        private readonly IList<Button> buttons;
        private readonly Action<int> selected;
        private bool disposed;

        internal SegmentedBrightnessRail(
            IList<Button> buttons,
            IEnumerable<int> values,
            bool isEnabled,
            Action<int> selected)
        {
            if (buttons == null)
            {
                throw new ArgumentNullException("buttons");
            }

            this.buttons = buttons;
            this.selected = selected;

            var grid = BuildSegmentGrid();

            for (var index = 0; index < 4; index += 1)
            {
                var button = Theme.ActionButton(string.Empty, false);
                button.ClearValue(FrameworkElement.WidthProperty);
                button.Height = 28;
                button.Margin = new Thickness(0);
                button.Padding = new Thickness(0, 0, 0, 1);
                button.BorderThickness = new Thickness(1);
                button.BorderBrush = Theme.BorderBrush();
                button.Background = Theme.CardBrush();
                button.FontSize = 12;
                button.IsEnabled = isEnabled;
                KeyboardNavigation.SetTabIndex(button, index);
                button.FocusVisualStyle = Theme.BuildFocusVisualStyle();
                button.Click += OnButtonClicked;
                Grid.SetColumn(button, index * 2);
                buttons.Add(button);
                grid.Children.Add(button);

            }

            Element = new Border
            {
                Height = 30,
                CornerRadius = Theme.ControlRadius(),
                BorderBrush = Brushes.Transparent,
                BorderThickness = new Thickness(0),
                Background = Brushes.Transparent,
                Child = grid
            };
            UpdateValues(values);
        }

        internal Border Element { get; private set; }

        internal void ApplyTrayPresentation()
        {
            Element.Height = Theme.TrayPresetHostHeight;
            ((Grid)Element.Child).Height = Theme.TrayPresetHeight;
            foreach (var button in buttons)
            {
                button.Height = Theme.TrayPresetHeight;
                button.FontSize = Theme.TrayPresetFontSize;
            }
        }

        internal static Grid BuildSegmentGrid()
        {
            var grid = new Grid { Height = 28 };
            for (var index = 0; index < 7; index += 1)
            {
                grid.ColumnDefinitions.Add(new ColumnDefinition
                {
                    Width = index % 2 == 0
                        ? new GridLength(1, GridUnitType.Star)
                        : new GridLength(6)
                });
            }

            return grid;
        }

        internal void SetTabIndexBase(int tabIndexBase)
        {
            for (var index = 0; index < buttons.Count; index += 1)
            {
                KeyboardNavigation.SetTabIndex(
                    buttons[index],
                    tabIndexBase + index);
                buttons[index].FocusVisualStyle =
                    Theme.BuildFocusVisualStyle();
            }
        }

        internal void UpdateValues(IEnumerable<int> values)
        {
            var normalized =
                SettingsService.NormalizeQuickBrightnessPresets(values);
            for (var index = 0; index < buttons.Count; index += 1)
            {
                var value = normalized[index];
                var button = buttons[index];
                button.Content = value.ToString(CultureInfo.InvariantCulture);
                button.DataContext = value;
                button.ToolTip = Localizer.Format(
                    "set_brightness_to", value);
                AutomationProperties.SetName(
                    button, Convert.ToString(button.ToolTip));
                AutomationProperties.SetHelpText(
                    button, Convert.ToString(button.ToolTip));
            }
        }

        internal void SetEnabled(bool enabled)
        {
            foreach (var button in buttons)
            {
                button.IsEnabled = enabled;
            }
        }

        internal void SetSelectedValue(int value)
        {
            foreach (var button in buttons)
            {
                var segmentValue = button.DataContext is int
                    ? (int)button.DataContext
                    : int.MinValue;
                var isSelected = segmentValue == value;
                button.Background = isSelected
                    ? Theme.SelectedSurfaceBrush()
                    : Theme.CardBrush();
                button.BorderBrush = isSelected
                    ? Theme.AccentBrush()
                    : Theme.BorderBrush();
                button.BorderThickness = new Thickness(1);
                button.Foreground = isSelected
                    ? Theme.AccentTextBrush()
                    : Theme.MutedBrush();
                button.FontWeight = isSelected
                    ? FontWeights.SemiBold
                    : FontWeights.Medium;
                button.Tag = isSelected ? "Selected" : "Secondary";
                AutomationProperties.SetItemStatus(
                    button,
                    isSelected
                        ? Localizer.Format(
                            "selected_brightness", segmentValue)
                        : string.Empty);
            }
        }

        internal void ApplyTheme()
        {
            Element.Background = Brushes.Transparent;
            Element.BorderBrush = Brushes.Transparent;
            foreach (var button in buttons)
            {
                button.Background = Theme.CardBrush();
                button.BorderBrush = Theme.BorderBrush();
            }
        }

        public void Dispose()
        {
            if (disposed)
            {
                return;
            }

            disposed = true;
            foreach (var button in buttons)
            {
                button.Click -= OnButtonClicked;
            }
        }

        private void OnButtonClicked(object sender, RoutedEventArgs args)
        {
            var button = sender as Button;
            if (disposed || button == null || !(button.DataContext is int))
            {
                return;
            }

            if (selected != null)
            {
                selected((int)button.DataContext);
            }
        }
    }
}

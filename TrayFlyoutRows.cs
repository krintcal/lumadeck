using System;
using System.Collections.Generic;
using System.Globalization;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;

namespace LumaDeckApp
{
    internal sealed class BrightnessRow : IDisposable
    {
        private MonitorInfo monitor;
        private string displayName;
        private readonly MonitorCommandScheduler commandScheduler;
        private readonly IMonitorControlWriter monitorControlWriter;
        private readonly TextBox brightnessInput;
        private readonly TextBlock monitorNameText;
        private readonly TextBlock monitorMetaText;
        private readonly TextBlock writeStateText;
        private readonly BrightnessControlState brightnessState;
        private readonly Button retryButton;
        private readonly Button restoreButton;
        private readonly Panel recoveryPanel;
        private readonly FrameworkElement rowSection;
        private readonly FrameworkElement identityElement;
        private readonly Slider slider;
        private readonly List<Button> quickBrightnessButtons = new List<Button>();
        private readonly ITrayWriteStateSink trayWriteState;
        private readonly OpticalSignal opticalSignal;
        private readonly DispatcherTimer pendingTimer;
        private SegmentedBrightnessRail quickBrightnessRail;
        private int pendingBrightness;
        private long pendingDeadline;
        private long writeGeneration;
        private bool suppressValueChanged;
        private bool hasPendingWrite;
        private bool pendingFeedbackVisible;
        private volatile bool disposed;

        internal BrightnessRow(MonitorInfo monitor, WinTheme theme, MonitorCommandScheduler commandScheduler,
            string deviceKey, IEnumerable<int> quickBrightnessPresets)
            : this(
                monitor,
                theme,
                commandScheduler,
                deviceKey,
                quickBrightnessPresets,
                new MonitorControlWriter(),
                NullTrayWriteStateSink.Instance)
        {
        }

        internal BrightnessRow(
            MonitorInfo monitor,
            WinTheme theme,
            MonitorCommandScheduler commandScheduler,
            string deviceKey,
            IEnumerable<int> quickBrightnessPresets,
            IMonitorControlWriter monitorControlWriter)
            : this(
                monitor,
                theme,
                commandScheduler,
                deviceKey,
                quickBrightnessPresets,
                monitorControlWriter,
                NullTrayWriteStateSink.Instance)
        {
        }

        internal BrightnessRow(
            MonitorInfo monitor,
            WinTheme theme,
            MonitorCommandScheduler commandScheduler,
            string deviceKey,
            IEnumerable<int> quickBrightnessPresets,
            IMonitorControlWriter monitorControlWriter,
            ITrayWriteStateSink trayWriteState)
        {
            if (monitor == null)
            {
                throw new ArgumentNullException("monitor");
            }

            if (commandScheduler == null)
            {
                throw new ArgumentNullException("commandScheduler");
            }

            if (monitorControlWriter == null)
            {
                throw new ArgumentNullException("monitorControlWriter");
            }

            this.monitor = monitor;
            this.commandScheduler = commandScheduler;
            this.monitorControlWriter = monitorControlWriter;
            this.trayWriteState =
                trayWriteState ?? NullTrayWriteStateSink.Instance;
            BaseDeviceKey = CreateDeviceKey(monitor);
            DeviceKey = string.IsNullOrWhiteSpace(deviceKey) ? BaseDeviceKey : deviceKey;
            displayName = CleanName(monitor.Name);
            var minimum = monitor.MinBrightness.GetValueOrDefault(0);
            var maximum = monitor.MaxBrightness.GetValueOrDefault(100);
            pendingBrightness = ClampValue(monitor.Brightness.GetValueOrDefault(50), minimum, maximum);
            brightnessState = new BrightnessControlState(
                pendingBrightness,
                minimum,
                maximum);
            pendingBrightness = brightnessState.ConfirmedValue;

            var shell = new Grid
            {
                Margin = new Thickness(0, 0, 0, 8)
            };

            var section = new Border
            {
                Margin = new Thickness(0),
                Padding = Theme.TrayMonitorInsets,
                Background = Brushes.Transparent,
                BorderBrush = theme.GlassEdgeBrush,
                BorderThickness = new Thickness(0, 0, 0, 1)
            };
            rowSection = section;
            AutomationProperties.SetName(
                section, Localizer.Format("monitor_identity", displayName));
            AutomationProperties.SetHelpText(
                section,
                Localizer.Format("monitor_controls_help", displayName));
            KeyboardNavigation.SetTabNavigation(
                section, KeyboardNavigationMode.Local);
            KeyboardNavigation.SetControlTabNavigation(
                section, KeyboardNavigationMode.Local);
            shell.Children.Add(section);

            var root = new Grid();
            root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            section.Child = root;

            var top = new Grid { Margin = Theme.TrayIdentityMargin };
            top.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            top.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            top.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            root.Children.Add(top);

            var nameStack = new StackPanel
            {
                Orientation = Orientation.Vertical,
                VerticalAlignment = VerticalAlignment.Center
            };
            identityElement = nameStack;
            AutomationProperties.SetName(
                identityElement,
                Localizer.Format("monitor_identity", displayName));
            AutomationProperties.SetHelpText(
                identityElement,
                Localizer.Format(
                    "monitor_controls_help", displayName));
            KeyboardNavigation.SetTabIndex(identityElement, 0);
            identityElement.Focusable = true;
            identityElement.FocusVisualStyle =
                Theme.BuildFocusVisualStyle();
            top.Children.Add(nameStack);

            monitorNameText = new TextBlock
            {
                Text = displayName,
                FontSize = Theme.TrayMonitorNameFontSize,
                FontWeight = FontWeights.SemiBold,
                Foreground = theme.ValueBrush,
                VerticalAlignment = VerticalAlignment.Center,
                TextTrimming = TextTrimming.CharacterEllipsis
            };
            monitorNameText.ToolTip = displayName;
            nameStack.Children.Add(monitorNameText);

            monitorMetaText = new TextBlock
            {
                Text = BuildPrimaryMetaText(monitor),
                FontSize = Theme.TraySupportingFontSize,
                Foreground = theme.MutedTextBrush,
                Margin = new Thickness(0, 2, 0, 0),
                TextWrapping = TextWrapping.Wrap
            };
            nameStack.Children.Add(monitorMetaText);

            writeStateText = new TextBlock
            {
                Text = string.Empty,
                FontSize = Theme.TraySupportingFontSize,
                Foreground = theme.MutedTextBrush,
                Margin = new Thickness(0, 2, 0, 0),
                MinHeight = 14,
                Visibility = Visibility.Hidden,
                TextWrapping = TextWrapping.Wrap
            };
            AutomationProperties.SetName(
                writeStateText,
                Localizer.Format("current_status", displayName));
            AutomationProperties.SetLiveSetting(
                writeStateText, AutomationLiveSetting.Polite);
            nameStack.Children.Add(writeStateText);

            brightnessInput = Theme.BuildInputTextBox(pendingBrightness.ToString());
            brightnessInput.Width = Theme.TrayValueWidth;
            brightnessInput.MinWidth = Theme.TrayValueWidth;
            brightnessInput.Height = Theme.TrayValueHeight;
            brightnessInput.MaxLength = 3;
            brightnessInput.FontSize = Theme.TrayValueFontSize;
            brightnessInput.FontWeight = FontWeights.SemiBold;
            brightnessInput.ToolTip = Localizer.Get("enter_brightness");
            AutomationProperties.SetName(
                brightnessInput,
                Localizer.Format("value_for_monitor", displayName));
            AutomationProperties.SetHelpText(
                brightnessInput, Localizer.Get("enter_brightness"));
            KeyboardNavigation.SetTabIndex(brightnessInput, 1);
            brightnessInput.FocusVisualStyle =
                Theme.BuildFocusVisualStyle();
            brightnessInput.PreviewTextInput += OnBrightnessInputText;
            brightnessInput.PreviewKeyDown += OnBrightnessInputKeyDown;
            brightnessInput.GotKeyboardFocus += OnBrightnessInputFocus;
            brightnessInput.LostKeyboardFocus += OnBrightnessInputLostFocus;
            Grid.SetColumn(brightnessInput, 1);
            top.Children.Add(brightnessInput);

            opticalSignal = new OpticalSignal(
                brightnessInput,
                writeStateText,
                MotionPolicy.Current);
            pendingTimer = new DispatcherTimer(
                DispatcherPriority.Background,
                slider == null
                    ? Dispatcher.CurrentDispatcher
                    : brightnessInput.Dispatcher)
            {
                Interval = TimeSpan.FromMilliseconds(250)
            };
            pendingTimer.Tick += OnPendingTimerTick;

            var percentText = new TextBlock
            {
                Text = "%",
                FontSize = 12,
                Foreground = theme.MutedTextBrush,
                VerticalAlignment = VerticalAlignment.Center,
                Margin = new Thickness(4, 0, 0, 0)
            };
            Grid.SetColumn(percentText, 2);
            top.Children.Add(percentText);

            var controls = new Grid();
            controls.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(Theme.TrayControlSize) });
            controls.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            controls.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(Theme.TrayControlSize) });
            Grid.SetRow(controls, 1);
            root.Children.Add(controls);

            var decrease = BuildStepButton("-", Localizer.Get("brightness_down"));
            KeyboardNavigation.SetTabIndex(decrease, 3);
            decrease.Click += delegate { RunTransientInteraction(delegate { AdjustBrightness(-1); }); };
            controls.Children.Add(decrease);

            slider = new Slider
            {
                Minimum = minimum,
                Maximum = maximum,
                Value = pendingBrightness,
                TickFrequency = 1,
                SmallChange = 1,
                LargeChange = 1,
                IsSnapToTickEnabled = true,
                IsMoveToPointEnabled = true,
                IsEnabled = monitor.CanControl,
                Cursor = Cursors.Hand,
                Height = Theme.TraySliderHeight,
                Margin = Theme.TraySliderMargin,
                Style = WinTheme.BuildSliderStyle(theme)
            };
            AutomationProperties.SetName(
                slider,
                Localizer.Format("brightness_for_monitor", displayName));
            AutomationProperties.SetHelpText(
                slider,
                Localizer.Format("monitor_controls_help", displayName));
            KeyboardNavigation.SetTabIndex(slider, 2);
            slider.FocusVisualStyle = Theme.BuildFocusVisualStyle();
            slider.ToolTip =
                Localizer.Format("brightness_for_monitor", displayName);
            slider.PreviewMouseLeftButtonDown += OnSliderPointerDown;
            slider.PreviewMouseLeftButtonUp += OnSliderPointerUp;
            slider.LostMouseCapture += OnSliderPointerUp;
            slider.PreviewMouseWheel += OnSliderMouseWheel;
            slider.ValueChanged += OnSliderValueChanged;
            Grid.SetColumn(slider, 1);
            controls.Children.Add(slider);

            var increase = BuildStepButton("+", Localizer.Get("brightness_up"));
            KeyboardNavigation.SetTabIndex(increase, 4);
            increase.Click += delegate { RunTransientInteraction(delegate { AdjustBrightness(1); }); };
            Grid.SetColumn(increase, 2);
            controls.Children.Add(increase);

            var quickValues = BuildQuickBrightnessButtons(quickBrightnessPresets, monitor.CanControl);
            quickBrightnessRail.SetTabIndexBase(5);
            Grid.SetRow(quickValues, 2);
            root.Children.Add(quickValues);

            recoveryPanel = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                HorizontalAlignment = HorizontalAlignment.Left,
                Margin = new Thickness(0, 6, 0, 0),
                Visibility = Visibility.Collapsed
            };
            retryButton = BuildRecoveryButton(
                AppGlyphs.Refresh,
                Localizer.Get("retry"));
            retryButton.Click += OnRetryClicked;
            KeyboardNavigation.SetTabIndex(retryButton, 9);
            recoveryPanel.Children.Add(retryButton);
            restoreButton = BuildRecoveryButton(
                AppGlyphs.Undo,
                Localizer.Get("restore"));
            restoreButton.Margin = new Thickness(6, 0, 0, 0);
            restoreButton.Click += OnRestoreClicked;
            KeyboardNavigation.SetTabIndex(restoreButton, 10);
            recoveryPanel.Children.Add(restoreButton);
            Grid.SetRow(recoveryPanel, 3);
            root.Children.Add(recoveryPanel);
            UpdateQuickBrightnessSelection();

            Element = shell;
        }

        internal UIElement Element { get; private set; }
        internal FrameworkElement IdentityElement
        {
            get { return identityElement; }
        }
        internal string DeviceKey { get; private set; }
        private string BaseDeviceKey { get; set; }
        internal bool IsInteracting { get; private set; }
        internal bool HasPendingWrite { get { return hasPendingWrite; } }

        public void Dispose()
        {
            if (disposed)
            {
                return;
            }

            disposed = true;
            slider.PreviewMouseLeftButtonDown -= OnSliderPointerDown;
            slider.PreviewMouseLeftButtonUp -= OnSliderPointerUp;
            slider.LostMouseCapture -= OnSliderPointerUp;
            slider.PreviewMouseWheel -= OnSliderMouseWheel;
            slider.ValueChanged -= OnSliderValueChanged;
            brightnessInput.PreviewTextInput -= OnBrightnessInputText;
            brightnessInput.PreviewKeyDown -= OnBrightnessInputKeyDown;
            brightnessInput.GotKeyboardFocus -= OnBrightnessInputFocus;
            brightnessInput.LostKeyboardFocus -= OnBrightnessInputLostFocus;
            retryButton.Click -= OnRetryClicked;
            restoreButton.Click -= OnRestoreClicked;
            CancelPendingFeedback();
            hasPendingWrite = false;
            pendingTimer.Tick -= OnPendingTimerTick;
            if (quickBrightnessRail != null)
            {
                quickBrightnessRail.Dispose();
            }
            opticalSignal.Dispose();
        }

        internal void UpdateSnapshot(MonitorInfo updatedMonitor)
        {
            if (updatedMonitor == null)
            {
                throw new ArgumentNullException("updatedMonitor");
            }

            if (!string.Equals(BaseDeviceKey, CreateDeviceKey(updatedMonitor), StringComparison.OrdinalIgnoreCase))
            {
                throw new InvalidOperationException("Cannot update a brightness row with a different monitor.");
            }

            monitor = updatedMonitor;
            displayName = CleanName(updatedMonitor.Name);
            RefreshAutomationMetadata();
            monitorMetaText.Text = BuildPrimaryMetaText(updatedMonitor);

            var minimum = updatedMonitor.MinBrightness.GetValueOrDefault(0);
            var maximum = updatedMonitor.MaxBrightness.GetValueOrDefault(100);
            var brightness = updatedMonitor.Brightness.GetValueOrDefault(
                brightnessState.ConfirmedValue);
            if (!brightnessState.AcceptSnapshot(
                brightness,
                minimum,
                maximum,
                IsInteracting))
            {
                return;
            }

            slider.IsEnabled = updatedMonitor.CanControl;
            brightnessInput.IsEnabled = updatedMonitor.CanControl;
            if (quickBrightnessRail != null)
            {
                quickBrightnessRail.SetEnabled(
                    updatedMonitor.CanControl);
            }
            CancelPendingFeedback();
            ApplyVisibleValue(
                brightnessState.ConfirmedValue,
                brightnessState.Minimum,
                brightnessState.Maximum);
            SetWriteState(ControlWriteState.Idle, null, null);
        }

        internal void UpdateQuickBrightnessPresets(
            IEnumerable<int> quickBrightnessPresets)
        {
            if (quickBrightnessRail != null)
            {
                quickBrightnessRail.UpdateValues(
                    quickBrightnessPresets);
            }

            UpdateQuickBrightnessSelection();
        }

        internal void ApplyTheme(WinTheme theme)
        {
            if (theme == null)
            {
                return;
            }

            monitorNameText.Foreground = theme.ValueBrush;
            monitorMetaText.Foreground = theme.MutedTextBrush;
            brightnessInput.Background = Theme.CardBrush();
            brightnessInput.Foreground = Theme.TextBrush();
            brightnessInput.BorderBrush = Theme.BorderBrush();
            brightnessInput.Template = Theme.BuildInputTemplate();
            slider.Style = WinTheme.BuildSliderStyle(theme);
            opticalSignal.ApplyTheme();
            if (quickBrightnessRail != null)
            {
                quickBrightnessRail.ApplyTheme();
            }
            var shell = Element as Grid;
            if (shell != null && shell.Children.Count > 0)
            {
                var section = shell.Children[0] as Border;
                if (section != null)
                {
                    section.BorderBrush = theme.GlassEdgeBrush;
                }
            }
            UpdateQuickBrightnessSelection();
        }

        private void AdjustBrightness(int delta)
        {
            slider.Value = ClampValue((int)Math.Round(slider.Value) + delta, (int)slider.Minimum, (int)slider.Maximum);
        }

        private UIElement BuildQuickBrightnessButtons(IEnumerable<int> quickBrightnessPresets, bool isEnabled)
        {
            quickBrightnessRail = new SegmentedBrightnessRail(
                quickBrightnessButtons,
                quickBrightnessPresets,
                isEnabled,
                delegate(int value)
                {
                    RunTransientInteraction(
                        delegate { SetBrightness(value); });
                });
            quickBrightnessRail.ApplyTrayPresentation();
            quickBrightnessRail.Element.Margin =
                new Thickness(0, 8, 0, 0);
            return quickBrightnessRail.Element;
        }

        private void OnQuickBrightnessClicked(
            object sender, RoutedEventArgs args)
        {
            var button = sender as Button;
            if (button == null || !(button.DataContext is int))
            {
                return;
            }

            var value = (int)button.DataContext;
            RunTransientInteraction(
                delegate { SetBrightness(value); });
        }

        private void SetBrightness(int value)
        {
            slider.Value = ClampValue(value, (int)slider.Minimum, (int)slider.Maximum);
        }

        private void UpdateQuickBrightnessSelection()
        {
            if (slider == null)
            {
                return;
            }

            var current = (int)Math.Round(slider.Value);
            if (quickBrightnessRail != null)
            {
                quickBrightnessRail.SetSelectedValue(current);
            }
        }

        private void OnSliderPointerDown(object sender, EventArgs e)
        {
            BeginInteraction();
        }

        private void OnSliderPointerUp(object sender, EventArgs e)
        {
            EndInteraction();
        }

        private void OnSliderMouseWheel(object sender, MouseWheelEventArgs e)
        {
            RunTransientInteraction(delegate { AdjustBrightness(e.Delta > 0 ? 1 : -1); });
            e.Handled = true;
        }

        private void OnSliderValueChanged(object sender, RoutedPropertyChangedEventArgs<double> e)
        {
            if (disposed || suppressValueChanged)
            {
                return;
            }

            var requestedValue = ClampValue(
                (int)Math.Round(slider.Value),
                (int)slider.Minimum,
                (int)slider.Maximum);
            var generation = brightnessState.Request(requestedValue);
            ApplyVisibleValue(brightnessState.TargetValue);
            Theme.SetInputErrorState(brightnessInput, false);
            SetWriteState(ControlWriteState.Idle, null, null);
            hasPendingWrite = true;
            QueueBrightnessWrite(generation, brightnessState.TargetValue);
        }

        private void QueueBrightnessWrite(long generation, int brightnessValue)
        {
            writeGeneration = generation;
            SchedulePendingFeedback();
            var writeTarget = monitor;
            commandScheduler.Queue(DeviceKey, MonitorControlKind.Brightness, brightnessValue,
                delegate(int completedValue)
                {
                    monitorControlWriter.SetBrightness(
                        writeTarget, completedValue);
                },
                delegate(int completedValue, Exception error)
                {
                    OnBrightnessWriteCompleted(
                        generation,
                        writeTarget,
                        completedValue,
                        error);
                });
        }

        private void OnBrightnessInputText(object sender, TextCompositionEventArgs e)
        {
            for (var index = 0; index < e.Text.Length; index += 1)
            {
                if (!char.IsDigit(e.Text[index]))
                {
                    e.Handled = true;
                    return;
                }
            }
        }

        private void OnBrightnessInputKeyDown(object sender, KeyEventArgs e)
        {
            if (e.Key == Key.Enter)
            {
                BeginInteraction();
                CommitBrightnessInput();
                slider.Focus();
                EndInteraction();
                e.Handled = true;
            }
            else if (e.Key == Key.Up || e.Key == Key.Down)
            {
                CommitBrightnessInput();
                AdjustBrightness(e.Key == Key.Up ? 1 : -1);
                e.Handled = true;
            }
            else if (e.Key == Key.Escape)
            {
                BeginInteraction();
                brightnessInput.Text = brightnessState.TargetValue.ToString(
                    CultureInfo.InvariantCulture);
                slider.Focus();
                EndInteraction();
                e.Handled = true;
            }
        }

        private void OnBrightnessInputFocus(object sender, KeyboardFocusChangedEventArgs e)
        {
            BeginInteraction();
            brightnessInput.Dispatcher.BeginInvoke(new Action(brightnessInput.SelectAll), DispatcherPriority.Input);
        }

        private void OnBrightnessInputLostFocus(object sender, KeyboardFocusChangedEventArgs e)
        {
            CommitBrightnessInput();
            EndInteraction();
        }

        private void CommitBrightnessInput()
        {
            int value;
            if (!int.TryParse(brightnessInput.Text, out value))
            {
                brightnessInput.Text = brightnessState.TargetValue.ToString(
                    CultureInfo.InvariantCulture);
                return;
            }

            value = ClampValue(value, (int)slider.Minimum, (int)slider.Maximum);
            brightnessInput.Text = value.ToString();
            slider.Value = value;
        }

        private void OnBrightnessWriteCompleted(long generation, MonitorInfo writeTarget, int value, Exception error)
        {
            if (disposed)
            {
                return;
            }

            if (error != null && !(error is MonitorCommandSupersededException))
            {
                Logger.Log("Tray brightness write failed for " + writeTarget.Name + ": " + error);
            }

            if (slider.Dispatcher.HasShutdownStarted)
            {
                return;
            }

            slider.Dispatcher.BeginInvoke(new Action(delegate
            {
                if (disposed)
                {
                    return;
                }

                var result = brightnessState.Complete(
                    generation,
                    value,
                    error);
                if (!result.Accepted)
                {
                    return;
                }

                CancelPendingFeedback();
                hasPendingWrite = false;
                ApplyVisibleValue(result.VisibleValue);
                if (error is MonitorCommandSupersededException)
                {
                    Theme.SetInputErrorState(brightnessInput, false);
                    SetWriteState(ControlWriteState.Idle, null, null);
                    return;
                }

                if (result.Feedback == BrightnessFeedbackState.Confirmed)
                {
                    writeTarget.Brightness = value;
                    monitor.Brightness = value;
                    Theme.SetInputErrorState(brightnessInput, false);
                    SetWriteState(ControlWriteState.Succeeded, null, null);
                }
                else if (result.Feedback == BrightnessFeedbackState.Failed)
                {
                    ShowBrightnessFailure();
                }
                else
                {
                    Theme.SetInputErrorState(brightnessInput, false);
                    SetWriteState(ControlWriteState.Idle, null, null);
                }
            }), DispatcherPriority.Background);
        }

        private void OnRetryClicked(object sender, RoutedEventArgs args)
        {
            if (disposed || !brightnessState.FailedValue.HasValue)
            {
                return;
            }

            var request = brightnessState.Retry();
            ApplyVisibleValue(request.Value);
            Theme.SetInputErrorState(brightnessInput, false);
            SetWriteState(ControlWriteState.Idle, null, null);
            hasPendingWrite = true;
            QueueBrightnessWrite(request.Generation, request.Value);
        }

        private void OnRestoreClicked(object sender, RoutedEventArgs args)
        {
            if (disposed)
            {
                return;
            }

            ApplyVisibleValue(brightnessState.Restore());
            hasPendingWrite = false;
            CancelPendingFeedback();
            Theme.SetInputErrorState(brightnessInput, false);
            SetWriteState(ControlWriteState.Idle, null, null);
        }

        private void ShowBrightnessFailure()
        {
            var failedValue = brightnessState.FailedValue.GetValueOrDefault();
            var confirmedValue = brightnessState.ConfirmedValue;
            var message = Localizer.Format(
                "brightness_write_failed_value",
                failedValue,
                confirmedValue);
            var retryText = Localizer.Format("retry_failed_value", failedValue);
            var restoreText = Localizer.Format(
                "restore_confirmed_value",
                confirmedValue);
            Theme.SetInputErrorState(brightnessInput, true);
            brightnessInput.ToolTip = message;
            SetRecoveryButtonContent(
                retryButton,
                AppGlyphs.Refresh,
                retryText);
            retryButton.ToolTip = retryText;
            SetRecoveryButtonContent(
                restoreButton,
                AppGlyphs.Undo,
                restoreText);
            restoreButton.ToolTip = restoreText;
            AutomationProperties.SetName(retryButton, retryText);
            AutomationProperties.SetHelpText(retryButton, message);
            AutomationProperties.SetName(restoreButton, restoreText);
            AutomationProperties.SetHelpText(restoreButton, message);
            recoveryPanel.Visibility = Visibility.Visible;
            SetWriteState(ControlWriteState.Failed, null, message);
        }

        private void SetWriteState(
            ControlWriteState state,
            Exception error,
            string failureMessage)
        {
            monitorNameText.Text = displayName;
            recoveryPanel.Visibility = state == ControlWriteState.Failed
                ? Visibility.Visible
                : Visibility.Collapsed;
            brightnessInput.ToolTip = state == ControlWriteState.Failed
                ? failureMessage ?? Localizer.Get("control_update_failed")
                : Localizer.Get("enter_brightness");
            AutomationProperties.SetHelpText(
                brightnessInput, Convert.ToString(brightnessInput.ToolTip));
            var itemStatus = state == ControlWriteState.Pending
                ? Localizer.Get("writing_device")
                : state == ControlWriteState.Succeeded
                    ? Localizer.Get("device_synced")
                    : state == ControlWriteState.Failed
                        ? failureMessage ?? Localizer.Get("control_update_failed")
                        : string.Empty;
            AutomationProperties.SetItemStatus(writeStateText, itemStatus);
            AutomationProperties.SetHelpText(writeStateText, itemStatus);
            AutomationProperties.SetLiveSetting(
                writeStateText,
                state == ControlWriteState.Failed
                    ? AutomationLiveSetting.Assertive
                    : state == ControlWriteState.Idle
                        ? AutomationLiveSetting.Off
                        : AutomationLiveSetting.Polite);
            opticalSignal.Set(state, error, failureMessage);
        }

        private void SchedulePendingFeedback()
        {
            CancelPendingFeedback();
            pendingDeadline = PendingFeedbackTiming.CreateDeadline();
            pendingTimer.Interval = PendingFeedbackTiming.Delay;
            pendingTimer.Start();
        }

        private void OnPendingTimerTick(
            object sender,
            EventArgs args)
        {
            pendingTimer.Stop();
            if (PendingFeedbackTiming.RestartIfEarly(
                pendingTimer,
                pendingDeadline))
            {
                return;
            }
            if (disposed || !hasPendingWrite)
            {
                return;
            }

            if (!brightnessState.MarkPending(writeGeneration))
            {
                return;
            }

            pendingFeedbackVisible = true;
            SetWriteState(ControlWriteState.Pending, null, null);
            trayWriteState.SetPending(DeviceKey, true);
        }

        private void CancelPendingFeedback()
        {
            pendingTimer.Stop();
            if (pendingFeedbackVisible)
            {
                trayWriteState.SetPending(DeviceKey, false);
                pendingFeedbackVisible = false;
                SetWriteState(ControlWriteState.Idle, null, null);
            }
        }

        private void BeginInteraction()
        {
            IsInteracting = true;
        }

        private void EndInteraction()
        {
            IsInteracting = false;
        }

        private void RunTransientInteraction(Action action)
        {
            BeginInteraction();
            try
            {
                action();
            }
            finally
            {
                slider.Dispatcher.BeginInvoke(new Action(EndInteraction), DispatcherPriority.Input);
            }
        }

        private static Button BuildStepButton(string text, string tooltip)
        {
            var button = Theme.ActionButton(text, false);
            button.Width = Theme.TrayControlSize;
            button.Height = Theme.TrayControlSize;
            button.Padding = new Thickness(0);
            button.FontSize = 16;
            button.FontWeight = FontWeights.Normal;
            button.ToolTip = tooltip;
            AutomationProperties.SetName(button, tooltip);
            AutomationProperties.SetHelpText(button, tooltip);
            button.FocusVisualStyle = Theme.BuildFocusVisualStyle();
            return button;
        }

        private static Button BuildRecoveryButton(string glyph, string text)
        {
            var button = Theme.ActionButton(text, false);
            button.Height = 26;
            button.Padding = new Thickness(8, 0, 8, 0);
            button.Width = double.NaN;
            button.MinWidth = 0;
            SetRecoveryButtonContent(button, glyph, text);
            button.FocusVisualStyle = Theme.BuildFocusVisualStyle();
            AutomationProperties.SetName(button, text);
            AutomationProperties.SetHelpText(button, text);
            return button;
        }

        private static void SetRecoveryButtonContent(
            Button button,
            string glyph,
            string text)
        {
            var content = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                VerticalAlignment = VerticalAlignment.Center
            };
            content.Children.Add(AppGlyphs.BuildIcon(glyph, 12));
            content.Children.Add(new TextBlock
            {
                Text = text,
                Margin = new Thickness(5, 0, 0, 0),
                VerticalAlignment = VerticalAlignment.Center
            });
            button.Content = content;
        }

        private void RefreshAutomationMetadata()
        {
            var identity = Localizer.Format("monitor_identity", displayName);
            var help = Localizer.Format("monitor_controls_help", displayName);
            monitorNameText.Text = displayName;
            monitorNameText.ToolTip = displayName;
            AutomationProperties.SetName(rowSection, identity);
            AutomationProperties.SetHelpText(rowSection, help);
            AutomationProperties.SetName(identityElement, identity);
            AutomationProperties.SetHelpText(identityElement, help);
            AutomationProperties.SetName(
                brightnessInput,
                Localizer.Format("value_for_monitor", displayName));
            AutomationProperties.SetHelpText(
                brightnessInput,
                Localizer.Get("enter_brightness"));
            AutomationProperties.SetName(
                slider,
                Localizer.Format("brightness_for_monitor", displayName));
            AutomationProperties.SetHelpText(slider, help);
            slider.ToolTip = Localizer.Format(
                "brightness_for_monitor",
                displayName);
            AutomationProperties.SetName(
                writeStateText,
                Localizer.Format("current_status", displayName));
        }

        private void ApplyVisibleValue(int value)
        {
            ApplyVisibleValue(value, null, null);
        }

        private void ApplyVisibleValue(
            int value,
            int? minimum,
            int? maximum)
        {
            suppressValueChanged = true;
            try
            {
                if (minimum.HasValue && maximum.HasValue)
                {
                    slider.Minimum = minimum.Value;
                    slider.Maximum = maximum.Value;
                }

                pendingBrightness = ClampValue(
                    value,
                    (int)slider.Minimum,
                    (int)slider.Maximum);
                slider.Value = pendingBrightness;
                brightnessInput.Text = pendingBrightness.ToString(
                    CultureInfo.InvariantCulture);
                UpdateQuickBrightnessSelection();
            }
            finally
            {
                suppressValueChanged = false;
            }
        }

        private static int ClampValue(int value, int min, int max)
        {
            if (max < min)
            {
                min = 0;
                max = 100;
            }

            return Math.Max(min, Math.Min(max, value));
        }

        private static string CleanName(string name)
        {
            return string.IsNullOrWhiteSpace(name) ? Localizer.Get("display_fallback") : name.Trim();
        }

        internal static string CreateDeviceKey(MonitorInfo monitor)
        {
            return MonitorDeviceIdentity.CreateStableKey(monitor);
        }

        internal static List<string> CreateReconciliationDeviceKeys(IList<MonitorInfo> monitors, long reconciliationNamespace)
        {
            if (monitors == null)
            {
                throw new ArgumentNullException("monitors");
            }

            var counts = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
            foreach (var monitor in monitors)
            {
                var baseKey = CreateDeviceKey(monitor);
                int count;
                counts.TryGetValue(baseKey, out count);
                counts[baseKey] = count + 1;
            }

            var occurrences = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
            var keys = new List<string>(monitors.Count);
            foreach (var monitor in monitors)
            {
                var baseKey = CreateDeviceKey(monitor);
                int occurrence;
                occurrences.TryGetValue(baseKey, out occurrence);
                occurrence += 1;
                occurrences[baseKey] = occurrence;
                keys.Add(counts[baseKey] == 1
                    ? baseKey
                    : baseKey + "|AMBIGUOUS@" + reconciliationNamespace.ToString(CultureInfo.InvariantCulture) +
                        "|#" + occurrence.ToString(CultureInfo.InvariantCulture));
            }

            return keys;
        }

        [Obsolete("Compatibility probe only. Production reconciliation must use CreateReconciliationDeviceKeys.")]
        internal static List<string> CreateDeviceKeys(IList<MonitorInfo> monitors)
        {
            if (monitors == null)
            {
                throw new ArgumentNullException("monitors");
            }

            var occurrences = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
            var keys = new List<string>(monitors.Count);
            foreach (var monitor in monitors)
            {
                var baseKey = CreateLegacyDeviceKey(monitor);
                int occurrence;
                occurrences.TryGetValue(baseKey, out occurrence);
                occurrence += 1;
                occurrences[baseKey] = occurrence;
                keys.Add(occurrence == 1
                    ? baseKey
                    : baseKey + "|#" + occurrence.ToString(CultureInfo.InvariantCulture));
            }

            return keys;
        }

        private static string CreateLegacyDeviceKey(MonitorInfo monitor)
        {
            var id = NormalizeKeyPart(monitor.Id);
            if (id.Length > 0)
            {
                return id;
            }

            var source = NormalizeKeyPart(monitor.Source.ToString());
            var controller = NormalizeKeyPart(monitor.Controller);
            var name = NormalizeKeyPart(monitor.Name);
            return source + "|" + (controller.Length == 0 ? "CONTROLLER" : controller) + "|" +
                (name.Length == 0 ? "DISPLAY" : name);
        }

        private static string NormalizeKeyPart(string value)
        {
            return string.IsNullOrWhiteSpace(value) ? string.Empty : value.Trim().ToUpperInvariant();
        }

        private static string BuildPrimaryMetaText(MonitorInfo monitor)
        {
            return monitor.Source == MonitorSource.External
                ? Localizer.Get("external_display_label")
                : Localizer.Get("internal_display_label");
        }
    }
}

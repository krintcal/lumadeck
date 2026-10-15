using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;

namespace LumaDeckApp
{
    internal interface IMonitorControlWriter
    {
        void SetBrightness(MonitorInfo monitor, int value);
        void SetContrast(MonitorInfo monitor, int value);
        void SetInputSource(MonitorInfo monitor, int value);
    }

    internal sealed class MonitorControlWriter : IMonitorControlWriter
    {
        public void SetBrightness(MonitorInfo monitor, int value)
        {
            MonitorService.SetBrightness(monitor, value);
        }

        public void SetContrast(MonitorInfo monitor, int value)
        {
            MonitorService.SetContrast(monitor, value);
        }

        public void SetInputSource(MonitorInfo monitor, int value)
        {
            MonitorService.SetInputSource(monitor, value);
        }
    }

    internal interface IDisplayControlInteractionState
    {
        bool IsInteracting(Slider slider, TextBox input);
    }

    internal sealed class WpfDisplayControlInteractionState :
        IDisplayControlInteractionState
    {
        public bool IsInteracting(Slider slider, TextBox input)
        {
            return slider.IsMouseCaptureWithin ||
                slider.IsKeyboardFocusWithin ||
                input.IsKeyboardFocusWithin;
        }
    }

    internal sealed class DisplaysPage : UserControl, IProductPage, IDisplayRefreshTarget
    {
        private readonly AppState state;
        private readonly MonitorSnapshotService snapshotService;
        private readonly MonitorCommandScheduler commandScheduler;
        private readonly MonitorAdvancedCapabilitiesService
            advancedCapabilitiesService;
        private readonly IMonitorControlWriter monitorControlWriter;
        private readonly IDisplayControlInteractionState interactionState;
        private readonly ITrayWriteStateSink trayWriteState;
        private readonly Dictionary<string, MonitorControlRow> monitorRows =
            new Dictionary<string, MonitorControlRow>(StringComparer.OrdinalIgnoreCase);
        private AppSettings settings;
        private StackPanel monitorListPanel;
        private Button refreshButton;
        private TextBlock statusText;
        private Button refreshFailureButton;
        private TextBlock summaryText;
        private TextBlock collectionMetadataText;
        private bool refreshPending;
        private bool hasRenderedSnapshot;
        private bool hasSettledMonitorRefresh;
        private bool disposed;
        private int settingsUpdateCount;
        private long reconciliationNamespace;
        private long mountedGeneration;
        private int mountedMonitorCount;
        private Task lastRefreshTask = Task.FromResult(0);

        internal event EventHandler MonitorRefreshSettled;

        internal Task LastRefreshTask
        {
            get { return lastRefreshTask; }
        }

        internal DisplaysPage(
            AppSettings settings,
            MonitorSnapshotService snapshotService,
            MonitorCommandScheduler commandScheduler)
            : this(
                settings,
                snapshotService,
                commandScheduler,
                new MonitorControlWriter(),
                new WpfDisplayControlInteractionState(),
                NullTrayWriteStateSink.Instance)
        {
        }

        internal DisplaysPage(
            AppSettings settings,
            MonitorSnapshotService snapshotService,
            MonitorCommandScheduler commandScheduler,
            IMonitorControlWriter monitorControlWriter)
            : this(
                settings,
                snapshotService,
                commandScheduler,
                monitorControlWriter,
                new WpfDisplayControlInteractionState(),
                NullTrayWriteStateSink.Instance)
        {
        }

        internal DisplaysPage(
            AppSettings settings,
            MonitorSnapshotService snapshotService,
            MonitorCommandScheduler commandScheduler,
            IMonitorControlWriter monitorControlWriter,
            IDisplayControlInteractionState interactionState)
            : this(
                settings,
                snapshotService,
                commandScheduler,
                monitorControlWriter,
                interactionState,
                NullTrayWriteStateSink.Instance)
        {
        }

        internal DisplaysPage(
            AppSettings settings,
            MonitorSnapshotService snapshotService,
            MonitorCommandScheduler commandScheduler,
            IMonitorControlWriter monitorControlWriter,
            IDisplayControlInteractionState interactionState,
            ITrayWriteStateSink trayWriteState)
            : this(
                settings,
                snapshotService,
                commandScheduler,
                monitorControlWriter,
                interactionState,
                trayWriteState,
                null)
        {
        }

        internal DisplaysPage(
            AppSettings settings,
            MonitorSnapshotService snapshotService,
            MonitorCommandScheduler commandScheduler,
            IMonitorControlWriter monitorControlWriter,
            IDisplayControlInteractionState interactionState,
            ITrayWriteStateSink trayWriteState,
            MonitorAdvancedCapabilitiesService advancedCapabilitiesService)
        {
            if (snapshotService == null)
            {
                throw new ArgumentNullException("snapshotService");
            }

            if (commandScheduler == null)
            {
                throw new ArgumentNullException("commandScheduler");
            }

            if (monitorControlWriter == null)
            {
                throw new ArgumentNullException("monitorControlWriter");
            }

            if (interactionState == null)
            {
                throw new ArgumentNullException("interactionState");
            }

            this.settings = (settings ?? AppSettings.CreateDefault()).Clone();
            this.snapshotService = snapshotService;
            this.commandScheduler = commandScheduler;
            this.advancedCapabilitiesService =
                advancedCapabilitiesService ??
                new MonitorAdvancedCapabilitiesService();
            this.monitorControlWriter = monitorControlWriter;
            this.interactionState = interactionState;
            this.trayWriteState =
                trayWriteState ?? NullTrayWriteStateSink.Instance;
            state = new AppState();

            Background = Theme.BgBrush();
            SnapsToDevicePixels = true;
            UseLayoutRounding = true;
            Content = BuildPage();
            Loaded += OnLoaded;
            snapshotService.SnapshotImproved += OnSnapshotImproved;
        }

        public ProductPage Id
        {
            get { return ProductPage.Displays; }
        }

        public UIElement Element
        {
            get { return this; }
        }

        public bool IsDirty
        {
            get { return false; }
        }

        internal bool HasSettledMonitorRefresh
        {
            get { return hasSettledMonitorRefresh; }
        }

        internal bool IsMonitorRefreshPending
        {
            get { return refreshPending; }
        }

        internal int SettingsUpdateCount
        {
            get { return settingsUpdateCount; }
        }

        public void OnActivated()
        {
            if (IsLoaded)
            {
                RefreshDisplays();
            }
        }

        public void Save() { }

        public void Discard() { }

        public void Dispose()
        {
            if (disposed)
            {
                return;
            }

            disposed = true;
            Loaded -= OnLoaded;
            snapshotService.SnapshotImproved -= OnSnapshotImproved;
            DisposeMonitorRows();
            MonitorRefreshSettled = null;
        }

        internal void RefreshDisplays()
        {
            advancedCapabilitiesService.InvalidateAll();
            lastRefreshTask = LoadMonitorsAsync();
        }

        void IDisplayRefreshTarget.RefreshDisplays()
        {
            RefreshDisplays();
        }

        internal void UpdateSettings(AppSettings updatedSettings)
        {
            settingsUpdateCount += 1;
            settings = (updatedSettings ?? AppSettings.CreateDefault()).Clone();
            foreach (var row in monitorRows.Values)
            {
                row.UpdateQuickBrightnessPresets(
                    settings.QuickBrightnessPresets);
            }
        }

        internal void ApplyTheme()
        {
            Background = Theme.BgBrush();
            var root = Content as Panel;
            if (root != null)
            {
                root.Background = Theme.BgBrush();
            }
        }

        private void OnLoaded(object sender, RoutedEventArgs args)
        {
            RefreshDisplays();
        }

        private UIElement BuildPage()
        {
            var root = new Grid
            {
                Background = Theme.BgBrush(),
                Margin = Theme.DisplaysPageInsets
            };
            root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            root.RowDefinitions.Add(new RowDefinition());

            var header = new Grid { Margin = Theme.DisplaysHeaderMargin };
            header.ColumnDefinitions.Add(new ColumnDefinition());
            header.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            root.Children.Add(header);

            var title = new StackPanel { Orientation = Orientation.Vertical };
            title.Children.Add(new TextBlock
            {
                Text = Localizer.Get("displays_title"),
                FontSize = 22,
                FontWeight = FontWeights.SemiBold,
                Foreground = Theme.TextBrush()
            });
            title.Children.Add(new TextBlock
            {
                Text = Localizer.Get("display_controls_subtitle"),
                FontSize = 12,
                Foreground = Theme.MutedBrush(),
                TextWrapping = TextWrapping.Wrap,
                Margin = new Thickness(0, 3, 0, 0)
            });
            header.Children.Add(title);

            var actions = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                VerticalAlignment = VerticalAlignment.Center,
                HorizontalAlignment = HorizontalAlignment.Right
            };
            Grid.SetColumn(actions, 1);
            header.Children.Add(actions);

            summaryText = new TextBlock
            {
                Text = Localizer.Get("scanning"),
                FontSize = 12,
                FontWeight = FontWeights.Medium,
                Foreground = Theme.MutedBrush(),
                VerticalAlignment = VerticalAlignment.Center,
                Margin = new Thickness(0, 0, 12, 0)
            };
            actions.Children.Add(summaryText);

            refreshButton = Theme.ActionButton(AppGlyphs.Refresh, false);
            refreshButton.Width = 34;
            refreshButton.Height = 34;
            refreshButton.FontFamily = AppGlyphs.FontFamily;
            refreshButton.FontSize = 13;
            refreshButton.Padding = new Thickness(0);
            refreshButton.IsEnabled = !refreshPending;
            refreshButton.ToolTip = Localizer.Get("refresh_monitors");
            AutomationProperties.SetName(refreshButton, Localizer.Get("refresh_monitors"));
            AutomationProperties.SetHelpText(
                refreshButton, Localizer.Get("refresh_monitors"));
            KeyboardNavigation.SetTabIndex(refreshButton, 0);
            refreshButton.FocusVisualStyle = Theme.BuildFocusVisualStyle();
            refreshButton.Click += OnRefreshClicked;
            actions.Children.Add(refreshButton);

            statusText = new TextBlock
            {
                Text = string.Empty,
                FontSize = 12,
                Foreground = Theme.MutedBrush(),
                Margin = new Thickness(0, 12, 0, 0),
                TextWrapping = TextWrapping.Wrap,
                Visibility = Visibility.Collapsed
            };
            AutomationProperties.SetName(
                statusText,
                Localizer.Format("current_status", string.Empty));
            AutomationProperties.SetLiveSetting(
                statusText, AutomationLiveSetting.Polite);
            Grid.SetRow(statusText, 1);
            root.Children.Add(statusText);

            collectionMetadataText = new TextBlock
            {
                Text = string.Empty,
                FontSize = 12,
                Foreground = Theme.MutedBrush(),
                Margin = new Thickness(0, 8, 0, 0),
                TextWrapping = TextWrapping.Wrap,
                Focusable = false,
                Visibility = Visibility.Collapsed
            };
            AutomationProperties.SetLiveSetting(
                collectionMetadataText, AutomationLiveSetting.Off);
            Grid.SetRow(collectionMetadataText, 2);
            root.Children.Add(collectionMetadataText);

            monitorListPanel = new StackPanel
            {
                Orientation = Orientation.Vertical,
                Margin = new Thickness(0, 8, 0, 0)
            };

            var scroll = new ScrollViewer
            {
                VerticalScrollBarVisibility = ScrollBarVisibility.Auto,
                HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled,
                Content = monitorListPanel
            };
            scroll.Resources.Add(typeof(ScrollBar), Theme.BuildScrollBarStyle());
            scroll.Resources.Add(typeof(Thumb), Theme.BuildScrollThumbStyle());
            scroll.Resources.Add(typeof(RepeatButton), Theme.BuildScrollButtonStyle());
            Grid.SetRow(scroll, 3);
            root.Children.Add(scroll);

            ShowLoadingRow();
            return root;
        }

        private void OnRefreshClicked(object sender, RoutedEventArgs args)
        {
            RefreshDisplays();
        }

        private void SetStatus(string message, bool attention)
        {
            if (statusText != null)
            {
                statusText.Text = message ?? string.Empty;
                AutomationProperties.SetName(
                    statusText,
                    Localizer.Format("current_status", statusText.Text));
                AutomationProperties.SetHelpText(
                    statusText, statusText.Text);
                AutomationProperties.SetItemStatus(
                    statusText, statusText.Text);
                statusText.Visibility = string.IsNullOrWhiteSpace(message)
                    ? Visibility.Collapsed
                    : Visibility.Visible;
                statusText.Foreground = attention ? Theme.TextBrush() : Theme.MutedBrush();
                Theme.RevealStatus(statusText);
            }

        }

        private void UpdateSummary()
        {
            if (summaryText == null)
            {
                return;
            }

            if (state.Monitors == null || state.Monitors.Count == 0)
            {
                summaryText.Text = Localizer.Get("summary_no_displays");
                summaryText.Visibility = Visibility.Visible;
                return;
            }

            var controllable = state.Monitors.Count(
                delegate(MonitorInfo monitor) { return monitor.CanControl; });
            summaryText.Text = Localizer.Format(
                "summary_controllable", controllable, state.Monitors.Count);
            summaryText.Visibility = Visibility.Visible;
        }

        private void ClearSummary()
        {
            if (summaryText == null)
            {
                return;
            }

            summaryText.Text = string.Empty;
            summaryText.Visibility = Visibility.Collapsed;
        }

        private void UpdateCollectionMetadata(MonitorSnapshot snapshot)
        {
            if (collectionMetadataText == null)
            {
                return;
            }

            if (snapshot == null)
            {
                collectionMetadataText.Text = string.Empty;
                collectionMetadataText.Visibility = Visibility.Collapsed;
                return;
            }

            collectionMetadataText.Text = Localizer.Format(
                "last_refreshed_at",
                snapshot.CapturedAt.ToLocalTime().ToString(
                    "t", CultureInfo.CurrentCulture));
            collectionMetadataText.Visibility = Visibility.Visible;
        }

        private void UpdateSnapshotStatus()
        {
            var controllable = state.Monitors.Count(
                delegate(MonitorInfo monitor) { return monitor.CanControl; });
            if (state.Monitors.Count > 0 && controllable == 0)
            {
                SetStatus(
                    Localizer.Format("no_control_status", state.Monitors.Count),
                    true);
                return;
            }

            SetStatus(string.Empty, false);
        }

        private async Task LoadMonitorsAsync()
        {
            if (disposed || refreshPending)
            {
                return;
            }

            refreshPending = true;
            hasSettledMonitorRefresh = false;
            if (refreshButton != null)
            {
                refreshButton.IsEnabled = false;
            }

            var cachedSnapshot = snapshotService.LastSuccessfulSnapshot;
            if (!hasRenderedSnapshot && cachedSnapshot != null)
            {
                ApplySnapshot(
                    cachedSnapshot,
                    snapshotService.LastSuccessfulGeneration);
            }
            else if (!hasRenderedSnapshot)
            {
                ShowLoadingRow();
                summaryText.Text = Localizer.Get("scanning");
                summaryText.Visibility = Visibility.Visible;
                UpdateCollectionMetadata(null);
            }

            SetStatus(string.Empty, false);

            MonitorSnapshotResult result;
            try
            {
                result = await snapshotService.RefreshAsync().ConfigureAwait(false);
            }
            catch (Exception ex)
            {
                result = MonitorSnapshotResult.Failed(
                    ex, snapshotService.LastSuccessfulSnapshot);
            }

            if (disposed || Dispatcher.HasShutdownStarted)
            {
                return;
            }

            ObserveDispatcherOperation(Dispatcher.BeginInvoke(new Action(delegate
            {
                if (disposed)
                {
                    return;
                }

                try
                {
                    ApplyRefreshResult(result);
                }
                finally
                {
                    refreshPending = false;
                    if (refreshButton != null)
                    {
                        refreshButton.IsEnabled = true;
                    }

                    hasSettledMonitorRefresh = true;
                    OnMonitorRefreshSettled();
                }
            }), DispatcherPriority.Background));
        }

        private void ApplyRefreshResult(MonitorSnapshotResult result)
        {
            if (result == null)
            {
                if (!hasRenderedSnapshot)
                {
                    ShowRefreshFailureRow(Localizer.Get("enumeration_failed"));
                    ClearSummary();
                    SetStatus(string.Empty, true);
                    return;
                }

                SetStatus(Localizer.Get("enumeration_failed"), true);
                return;
            }

            var snapshotApplied = false;
            if (!hasRenderedSnapshot && result.Snapshot != null)
            {
                snapshotApplied = ApplySnapshot(
                    result.Snapshot, result.Generation);
            }

            if (result.TimedOut)
            {
                if (!hasRenderedSnapshot)
                {
                    ShowRefreshFailureRow(Localizer.Get("monitor_load_timeout"));
                    ClearSummary();
                    SetStatus(string.Empty, true);
                    return;
                }

                SetStatus(Localizer.Get("monitor_load_timeout"), true);
                return;
            }

            if (result.Error != null)
            {
                Logger.Log("DisplaysPage refresh failed: " + result.Error);
                if (!hasRenderedSnapshot)
                {
                    ShowRefreshFailureRow(Localizer.Get("enumeration_failed"));
                    ClearSummary();
                    SetStatus(string.Empty, true);
                    return;
                }

                SetStatus(Localizer.Get("enumeration_failed"), true);
                return;
            }

            if (result.Snapshot == null)
            {
                if (!hasRenderedSnapshot)
                {
                    ShowRefreshFailureRow(Localizer.Get("enumeration_failed"));
                    ClearSummary();
                    SetStatus(string.Empty, true);
                    return;
                }

                SetStatus(Localizer.Get("enumeration_failed"), true);
                return;
            }

            if (!snapshotApplied &&
                !ApplySnapshot(result.Snapshot, result.Generation))
            {
                return;
            }
            Logger.Log("Detected monitors: " + state.Monitors.Count);
            UpdateSnapshotStatus();
        }

        private bool ApplySnapshot(
            MonitorSnapshot snapshot,
            long generation)
        {
            if (snapshot == null || generation < mountedGeneration)
            {
                return false;
            }

            var monitors = snapshot.Monitors;
            if (hasRenderedSnapshot && generation == mountedGeneration &&
                monitors.Count < mountedMonitorCount)
            {
                return false;
            }

            var inventory = snapshot.Inventory;
            mountedGeneration = generation;
            mountedMonitorCount = monitors.Count;
            reconciliationNamespace =
                snapshot.ReconciliationNamespace;
            state.Monitors = OrderMonitors(monitors, inventory);
            hasRenderedSnapshot = true;
            RenderMonitorRows();
            UpdateSummary();
            UpdateCollectionMetadata(snapshot);
            return true;
        }

        private void OnSnapshotImproved(
            object sender,
            MonitorSnapshotAvailableEventArgs args)
        {
            if (disposed || args == null || args.Snapshot == null ||
                Dispatcher.HasShutdownStarted)
            {
                return;
            }

            ObserveDispatcherOperation(Dispatcher.BeginInvoke(
                new Action(delegate
                {
                    if (disposed || args.Generation < mountedGeneration)
                    {
                        return;
                    }

                    if (ApplySnapshot(args.Snapshot, args.Generation))
                    {
                        UpdateSnapshotStatus();
                    }
                }),
                DispatcherPriority.Background));
        }

        private static List<MonitorInfo> OrderMonitors(
            IEnumerable<MonitorInfo> monitors,
            IEnumerable<MonitorInterop.DisplayInventoryItem> inventory)
        {
            var displayInventory = inventory == null
                ? new List<MonitorInterop.DisplayInventoryItem>()
                : inventory.Where(delegate(MonitorInterop.DisplayInventoryItem item)
                {
                    return item != null;
                }).ToList();
            var primary = displayInventory.FirstOrDefault(
                delegate(MonitorInterop.DisplayInventoryItem item)
                {
                    return item.IsPrimary;
                });
            return (monitors ?? Enumerable.Empty<MonitorInfo>())
                .Where(delegate(MonitorInfo monitor) { return monitor != null; })
                .OrderBy(delegate(MonitorInfo monitor)
                {
                    return primary != null &&
                        string.Equals(
                            monitor.Id,
                            primary.DeviceName,
                            StringComparison.OrdinalIgnoreCase)
                        ? 0
                        : 1;
                })
                .ThenBy(delegate(MonitorInfo monitor)
                {
                    return monitor.CanControl ? 0 : 1;
                })
                .ThenBy(delegate(MonitorInfo monitor)
                {
                    return monitor.Source == MonitorSource.External ? 0 : 1;
                })
                .ThenBy(delegate(MonitorInfo monitor) { return monitor.Name; })
                .ToList();
        }

        private void RenderMonitorRows()
        {
            if (monitorListPanel == null)
            {
                return;
            }

            var controllable = state.Monitors.Where(
                delegate(MonitorInfo monitor) { return monitor.CanControl; }).ToList();
            var unavailable = state.Monitors.Where(
                delegate(MonitorInfo monitor) { return !monitor.CanControl; }).ToList();
            trayWriteState.SetControllableCount(controllable.Count);
            var deviceKeys = BrightnessRow.CreateReconciliationDeviceKeys(
                controllable,
                reconciliationNamespace);
            var nextRows =
                new Dictionary<string, MonitorControlRow>(StringComparer.OrdinalIgnoreCase);

            for (var index = 0; index < controllable.Count; index += 1)
            {
                var monitor = controllable[index];
                var deviceKey = deviceKeys[index];
                MonitorControlRow row;
                if (monitorRows.TryGetValue(deviceKey, out row))
                {
                    row.UpdateSnapshot(monitor);
                }
                else
                {
                    row = new MonitorControlRow(
                        this, monitor, commandScheduler, deviceKey);
                }

                nextRows.Add(deviceKey, row);
            }

            foreach (var existing in monitorRows)
            {
                if (!nextRows.ContainsKey(existing.Key))
                {
                    existing.Value.Dispose();
                    monitorListPanel.Children.Remove(existing.Value.Element);
                }
            }

            monitorRows.Clear();
            foreach (var row in nextRows)
            {
                monitorRows.Add(row.Key, row.Value);
            }

            for (var index = monitorListPanel.Children.Count - 1; index >= 0; index -= 1)
            {
                var child = monitorListPanel.Children[index];
                if (!nextRows.Values.Any(delegate(MonitorControlRow row)
                {
                    return object.ReferenceEquals(row.Element, child);
                }))
                {
                    monitorListPanel.Children.RemoveAt(index);
                }
            }

            for (var index = 0; index < deviceKeys.Count; index += 1)
            {
                WpfPanelChildOrder.Place(
                    monitorListPanel,
                    nextRows[deviceKeys[index]].Element,
                    index);
            }

            if (controllable.Count == 0 && unavailable.Count == 0)
            {
                monitorListPanel.Children.Add(
                    BuildEmptyRow(
                        Localizer.Get("no_displays"),
                        Localizer.Get("no_displays_detail")));
            }

            if (unavailable.Count > 0)
            {
                monitorListPanel.Children.Add(
                    BuildUnavailableExpander(unavailable));
            }
        }

        private void ShowLoadingRow()
        {
            if (monitorListPanel == null || hasRenderedSnapshot)
            {
                return;
            }

            monitorListPanel.Children.Clear();
            refreshFailureButton = null;
            monitorListPanel.Children.Add(BuildLoadingRow());
        }

        private void ShowRefreshFailureRow(string title)
        {
            if (monitorListPanel == null || hasRenderedSnapshot)
            {
                return;
            }

            while (monitorListPanel.Children.Count > 0)
            {
                monitorListPanel.Children.RemoveAt(
                    monitorListPanel.Children.Count - 1);
            }

            refreshFailureButton = BuildRefreshFailureButton();
            monitorListPanel.Children.Add(
                BuildEmptyRow(
                    title,
                    Localizer.Get("no_displays_detail"),
                    refreshFailureButton));
        }

        private void OnMonitorRefreshSettled()
        {
            var handler = MonitorRefreshSettled;
            if (handler != null)
            {
                handler(this, EventArgs.Empty);
            }
        }

        private static void ObserveDispatcherOperation(
            DispatcherOperation operation)
        {
            if (operation == null)
            {
                return;
            }

            operation.Task.ContinueWith(delegate(Task task)
            {
                Logger.Log(
                    "Displays page refresh dispatch failed: " + task.Exception);
            }, CancellationToken.None,
                TaskContinuationOptions.OnlyOnFaulted,
                TaskScheduler.Default);
        }

        private UIElement BuildLoadingRow()
        {
            var skeleton = (Grid)Theme.BuildMonitorSkeleton(false);
            var presets = (Grid)skeleton.Children[2];
            foreach (FrameworkElement preset in presets.Children)
            {
                preset.MaxWidth = Theme.DisplaysPresetMaxWidth;
            }
            var row = new Border
            {
                HorizontalAlignment = HorizontalAlignment.Stretch,
                Padding = Theme.DisplaysMonitorPadding,
                BorderBrush = Theme.BorderBrush(),
                BorderThickness = new Thickness(0, 1, 0, 0),
                Background = Theme.TransparentBrush(),
                Child = skeleton
            };
            return row;
        }

        private UIElement BuildEmptyRow(string title, string detail)
        {
            return BuildEmptyRow(title, detail, null);
        }

        private UIElement BuildEmptyRow(
            string title,
            string detail,
            UIElement action)
        {
            var row = new Border
            {
                Padding = Theme.DisplaysMonitorPadding,
                BorderBrush = Theme.BorderBrush(),
                BorderThickness = new Thickness(0, 1, 0, 1),
                Background = Theme.TransparentBrush()
            };
            var content = new Grid();
            content.ColumnDefinitions.Add(new ColumnDefinition());
            content.ColumnDefinitions.Add(
                new ColumnDefinition { Width = GridLength.Auto });
            row.Child = content;
            var stack = new StackPanel { Orientation = Orientation.Vertical };
            content.Children.Add(stack);
            stack.Children.Add(new TextBlock
            {
                Text = title,
                FontSize = 15,
                FontWeight = FontWeights.SemiBold,
                Foreground = Theme.TextBrush()
            });
            stack.Children.Add(new TextBlock
            {
                Text = detail,
                FontSize = 12,
                Foreground = Theme.MutedBrush(),
                Margin = new Thickness(0, 5, 0, 0),
                TextWrapping = TextWrapping.Wrap
            });
            if (action != null)
            {
                var actionElement = action as FrameworkElement;
                if (actionElement != null)
                {
                    actionElement.Margin = new Thickness(18, 0, 0, 0);
                    actionElement.VerticalAlignment = VerticalAlignment.Center;
                }
                Grid.SetColumn(action, 1);
                content.Children.Add(action);
            }
            return row;
        }

        private Button BuildRefreshFailureButton()
        {
            var label = Localizer.Get("retry");
            var button = Theme.BuildSecondaryButton(label);
            button.Content = Theme.BuildIconLabel(
                AppGlyphs.Refresh,
                label,
                14);
            button.ClearValue(FrameworkElement.WidthProperty);
            button.MinWidth = 92;
            button.Padding = new Thickness(14, 0, 14, 0);
            AutomationProperties.SetName(button, label);
            AutomationProperties.SetHelpText(
                button,
                Localizer.Get("refresh_monitors"));
            KeyboardNavigation.SetTabIndex(button, 1);
            button.Click += OnRefreshClicked;
            return button;
        }

        private Expander BuildUnavailableExpander(
            IList<MonitorInfo> unavailable)
        {
            var list = new StackPanel
            {
                Orientation = Orientation.Vertical,
                Margin = new Thickness(0, 8, 0, 0)
            };
            foreach (var monitor in unavailable)
            {
                list.Children.Add(BuildUnavailableRow(monitor));
            }

            var expander = new Expander
            {
                Header = Localizer.Format(
                    "unavailable_displays", unavailable.Count),
                IsExpanded = false,
                Foreground = Theme.TextBrush(),
                FontSize = 12,
                FontWeight = FontWeights.Medium,
                Margin = new Thickness(0, 12, 0, 0),
                Content = list
            };
            expander.Style = Theme.BuildDisclosureExpanderStyle();
            expander.ToolTip = Localizer.Get("detected_read_only_detail");
            AutomationProperties.SetName(
                expander,
                Localizer.Format(
                    "unavailable_displays", unavailable.Count));
            AutomationProperties.SetHelpText(
                expander,
                Localizer.Get("detected_read_only_detail"));
            AutomationProperties.SetItemStatus(
                expander, Localizer.Get("not_selected"));
            KeyboardNavigation.SetTabIndex(expander, 10);
            expander.FocusVisualStyle = Theme.BuildFocusVisualStyle();
            expander.Expanded += delegate
            {
                AutomationProperties.SetItemStatus(
                    expander, Localizer.Get("selected"));
            };
            expander.Collapsed += delegate
            {
                AutomationProperties.SetItemStatus(
                    expander, Localizer.Get("not_selected"));
            };
            return expander;
        }

        private UIElement BuildUnavailableRow(MonitorInfo monitor)
        {
            var row = new Grid { Margin = new Thickness(18, 6, 0, 10) };
            row.ColumnDefinitions.Add(new ColumnDefinition());
            row.ColumnDefinitions.Add(
                new ColumnDefinition { Width = GridLength.Auto });

            var identity = new StackPanel
            {
                Orientation = Orientation.Vertical
            };
            var unavailableName = new TextBlock
            {
                Text = CleanMonitorName(monitor.Name),
                FontSize = 13,
                FontWeight = FontWeights.Medium,
                Foreground = Theme.TextBrush(),
                TextTrimming = TextTrimming.CharacterEllipsis
            };
            unavailableName.ToolTip = unavailableName.Text;
            identity.Children.Add(unavailableName);
            identity.Children.Add(new TextBlock
            {
                Text = BuildPrimaryMonitorMeta(monitor),
                FontSize = 11,
                Foreground = Theme.MutedBrush(),
                Margin = new Thickness(0, 2, 0, 0),
                TextWrapping = TextWrapping.Wrap
            });
            row.Children.Add(identity);

            var reason = new TextBlock
            {
                Text = Localizer.Get("read_only"),
                FontSize = 11,
                Foreground = Theme.MutedBrush(),
                VerticalAlignment = VerticalAlignment.Center,
                Margin = new Thickness(12, 0, 0, 0),
                ToolTip = Localizer.Get("detected_read_only_detail")
            };
            Grid.SetColumn(reason, 1);
            row.Children.Add(reason);
            return row;
        }

        private static string CleanMonitorName(string name)
        {
            return string.IsNullOrWhiteSpace(name)
                ? Localizer.Get("display_fallback")
                : name.Trim();
        }

        private static string BuildPrimaryMonitorMeta(MonitorInfo monitor)
        {
            return monitor.Source == MonitorSource.External
                ? Localizer.Get("external_display_label")
                : Localizer.Get("internal_display_label");
        }

        private Button BuildStepButton(string text, string tooltip)
        {
            var button = Theme.ActionButton(text, false);
            button.Width = 30;
            button.Height = 30;
            button.FontSize = 14;
            button.Padding = new Thickness(0);
            button.ToolTip = tooltip;
            button.VerticalAlignment = VerticalAlignment.Center;
            AutomationProperties.SetName(button, tooltip);
            AutomationProperties.SetHelpText(button, tooltip);
            button.FocusVisualStyle = Theme.BuildFocusVisualStyle();
            return button;
        }

        private bool IsControlInteracting(Slider slider, TextBox input)
        {
            return interactionState.IsInteracting(slider, input);
        }

        private void DisposeMonitorRows()
        {
            foreach (var row in monitorRows.Values)
            {
                row.Dispose();
            }

            monitorRows.Clear();
        }

        private sealed class MonitorControlRow : IDisposable
        {
            private readonly DisplaysPage owner;
            private readonly MonitorCommandScheduler commandScheduler;
            private readonly TextBlock monitorNameText;
            private readonly TextBlock monitorMetaText;
            private readonly List<Button> quickBrightnessButtons =
                new List<Button>(4);
            private SegmentedBrightnessRail quickBrightnessRail;
            private readonly StackPanel advancedPanel;
            private readonly Expander moreControls;
            private readonly string baseDeviceKey;
            private readonly TextBlock advancedLoadingText;
            private InputSourceControl inputSourceControl;
            private TextBlock noAdditionalControlsText;
            private MonitorInfo monitor;
            private PanelValueControl brightnessControl;
            private PanelValueControl contrastControl;
            private long advancedGeneration;
            private long advancedRequestNamespace;
            private bool disposed;

            internal MonitorControlRow(
                DisplaysPage owner,
                MonitorInfo monitor,
                MonitorCommandScheduler commandScheduler,
                string deviceKey)
            {
                this.owner = owner;
                this.monitor = monitor;
                this.commandScheduler = commandScheduler;
                baseDeviceKey = BrightnessRow.CreateDeviceKey(monitor);
                DeviceKey = deviceKey;

                Element = new Border
                {
                    Padding = Theme.DisplaysMonitorPadding,
                    BorderBrush = Theme.BorderBrush(),
                    BorderThickness = new Thickness(0, 1, 0, 0),
                    Background = Theme.TransparentBrush(),
                    ToolTip = string.IsNullOrWhiteSpace(monitor.Id)
                        ? monitor.Name
                        : monitor.Id
                };
                AutomationProperties.SetName(
                    Element,
                    Localizer.Format(
                        "monitor_identity",
                        CleanMonitorName(monitor.Name)));
                AutomationProperties.SetHelpText(
                    Element,
                    Localizer.Format(
                        "monitor_controls_help",
                        CleanMonitorName(monitor.Name)));
                KeyboardNavigation.SetTabNavigation(
                    Element, KeyboardNavigationMode.Local);
                KeyboardNavigation.SetControlTabNavigation(
                    Element, KeyboardNavigationMode.Local);

                var root = new StackPanel
                {
                    Orientation = Orientation.Vertical
                };
                Element.Child = root;

                var header = new Grid
                {
                    Height = Theme.MonitorIdentityHeight
                };
                header.ColumnDefinitions.Add(new ColumnDefinition());
                header.ColumnDefinitions.Add(
                    new ColumnDefinition { Width = GridLength.Auto });
                root.Children.Add(header);

                var identity = new StackPanel
                {
                    Orientation = Orientation.Vertical
                };
                IdentityElement = identity;
                AutomationProperties.SetName(
                    IdentityElement,
                    Localizer.Format(
                        "monitor_identity",
                        CleanMonitorName(monitor.Name)));
                AutomationProperties.SetHelpText(
                    IdentityElement,
                    Localizer.Format(
                        "monitor_controls_help",
                        CleanMonitorName(monitor.Name)));
                KeyboardNavigation.SetTabIndex(IdentityElement, 0);
                IdentityElement.Focusable = true;
                IdentityElement.FocusVisualStyle =
                    Theme.BuildFocusVisualStyle();
                monitorNameText = new TextBlock
                {
                    Text = CleanMonitorName(monitor.Name),
                    FontSize = Theme.DisplaysMonitorNameFontSize,
                    LineHeight = Theme.DisplaysProMonitorNameLineHeight,
                    LineStackingStrategy = LineStackingStrategy.BlockLineHeight,
                    FontWeight = FontWeights.SemiBold,
                    Foreground = Theme.TextBrush(),
                    TextTrimming = TextTrimming.CharacterEllipsis
                };
                monitorNameText.ToolTip = CleanMonitorName(monitor.Name);
                identity.Children.Add(monitorNameText);
                monitorMetaText = new TextBlock
                {
                    Text = BuildPrimaryMonitorMeta(monitor),
                    FontSize = Theme.DisplaysProMonitorMetaFontSize,
                    LineHeight = Theme.DisplaysProMonitorMetaLineHeight,
                    LineStackingStrategy = LineStackingStrategy.BlockLineHeight,
                    Foreground = Theme.MutedBrush(),
                    Margin = Theme.DisplaysIdentityMetaMargin,
                    TextWrapping = TextWrapping.Wrap
                };
                identity.Children.Add(monitorMetaText);
                header.Children.Add(identity);

                brightnessControl = CreateBrightnessControl(monitor);
                brightnessControl.SetAutomationIdentity(
                    CleanMonitorName(monitor.Name));
                brightnessControl.Element.Margin =
                    new Thickness(0, 14, 0, 0);
                root.Children.Add(brightnessControl.Element);
                root.Children.Add(BuildQuickBrightnessRail(
                    owner.settings.QuickBrightnessPresets));

                advancedPanel = new StackPanel
                {
                    Orientation = Orientation.Vertical,
                    Margin = new Thickness(0, 8, 0, 0),
                    MinHeight = 32
                };
                advancedLoadingText = new TextBlock
                {
                    Text = Localizer.Get("scanning"),
                    FontSize = 12,
                    Foreground = Theme.MutedBrush(),
                    Margin = new Thickness(0, 2, 0, 4),
                    Visibility = Visibility.Collapsed
                };
                advancedPanel.Children.Add(advancedLoadingText);
                moreControls = new Expander
                {
                    Header = Localizer.Get("more_controls"),
                    IsExpanded = false,
                    Foreground = Theme.TextBrush(),
                    FontSize = 12,
                    FontWeight = FontWeights.Medium,
                    Margin = new Thickness(0, 10, 0, 0),
                    Content = advancedPanel
                };
                moreControls.Style =
                    Theme.BuildDisclosureExpanderStyle();
                moreControls.ToolTip = Localizer.Get("more_controls");
                AutomationProperties.SetName(
                    moreControls, Localizer.Get("more_controls"));
                AutomationProperties.SetHelpText(
                    moreControls,
                    Localizer.Format(
                        "monitor_controls_help",
                        CleanMonitorName(monitor.Name)));
                KeyboardNavigation.SetTabIndex(moreControls, 9);
                moreControls.FocusVisualStyle =
                    Theme.BuildFocusVisualStyle();
                AutomationProperties.SetItemStatus(
                    moreControls, Localizer.Get("not_selected"));
                moreControls.Expanded += OnMoreControlsExpanded;
                moreControls.Collapsed += delegate
                {
                    AutomationProperties.SetItemStatus(
                        moreControls, Localizer.Get("not_selected"));
                };
                root.Children.Add(moreControls);
            }

            internal string DeviceKey { get; private set; }
            internal Border Element { get; private set; }
            internal FrameworkElement IdentityElement { get; private set; }

            internal void UpdateSnapshot(MonitorInfo nextMonitor)
            {
                if (disposed || nextMonitor == null)
                {
                    return;
                }

                if (!string.Equals(
                    baseDeviceKey,
                    BrightnessRow.CreateDeviceKey(nextMonitor),
                    StringComparison.OrdinalIgnoreCase))
                {
                    throw new InvalidOperationException(
                        "Cannot update a monitor row with a different monitor.");
                }

                if (contrastControl != null)
                {
                    contrastControl.CancelPendingForReconciliation();
                }
                if (inputSourceControl != null)
                {
                    inputSourceControl.CancelPendingForReconciliation();
                }
                monitor = nextMonitor;
                advancedGeneration += 1;
                Element.ToolTip = string.IsNullOrWhiteSpace(monitor.Id)
                    ? monitor.Name
                    : monitor.Id;
                monitorNameText.Text = CleanMonitorName(monitor.Name);
                monitorNameText.ToolTip = monitorNameText.Text;
                monitorMetaText.Text = BuildPrimaryMonitorMeta(monitor);
                var brightnessAccepted = brightnessControl.UpdateSnapshot(
                    monitor.Brightness.GetValueOrDefault(50),
                    monitor.MinBrightness.GetValueOrDefault(0),
                    monitor.MaxBrightness.GetValueOrDefault(100));
                if (!brightnessAccepted)
                {
                    monitor.Brightness = brightnessControl.VisibleValue;
                }
                brightnessControl.SetAutomationIdentity(
                    CleanMonitorName(monitor.Name));
                if (brightnessAccepted)
                {
                    UpdateQuickBrightnessSelection();
                }
                if (moreControls.IsExpanded)
                {
                    StartAdvancedLoad();
                }
            }

        internal void UpdateQuickBrightnessPresets(
                IEnumerable<int> values)
            {
                if (quickBrightnessRail != null)
                {
                    quickBrightnessRail.UpdateValues(values);
                }

                UpdateQuickBrightnessSelection();
            }

            public void Dispose()
            {
                if (disposed)
                {
                    return;
                }

                disposed = true;
                advancedGeneration += 1;
                moreControls.Expanded -= OnMoreControlsExpanded;
                if (quickBrightnessRail != null)
                {
                    quickBrightnessRail.Dispose();
                }
                brightnessControl.Dispose();
                if (contrastControl != null)
                {
                    contrastControl.Dispose();
                }
                if (inputSourceControl != null)
                {
                    inputSourceControl.Dispose();
                }
            }

            private void OnMoreControlsExpanded(
                object sender,
                RoutedEventArgs args)
            {
                AutomationProperties.SetItemStatus(
                    moreControls,
                    Localizer.Get("selected"));
                StartAdvancedLoad();
            }

            private void StartAdvancedLoad()
            {
                if (disposed)
                {
                    return;
                }

                if (contrastControl == null &&
                    inputSourceControl == null)
                {
                    if (noAdditionalControlsText != null)
                    {
                        advancedPanel.Children.Remove(
                            noAdditionalControlsText);
                    }
                    advancedLoadingText.Visibility = Visibility.Visible;
                }

                var generation = ++advancedGeneration;
                advancedRequestNamespace =
                    owner.reconciliationNamespace;
                var capturedNamespace = advancedRequestNamespace;
                var capturedDeviceKey = DeviceKey;
                var task = owner.advancedCapabilitiesService.LoadAsync(
                    monitor,
                    generation);
                task.ContinueWith(
                    delegate(Task<MonitorAdvancedResult> completed)
                    {
                        var result = completed.Status ==
                                TaskStatus.RanToCompletion
                            ? completed.Result
                            : new MonitorAdvancedResult
                            {
                                DeviceKey = baseDeviceKey,
                                Generation = generation,
                                Error = completed.Exception
                            };
                        if (disposed || owner.Dispatcher.HasShutdownStarted)
                        {
                            return;
                        }

                        owner.Dispatcher.BeginInvoke(
                            new Action(delegate
                            {
                                ApplyAdvancedResult(
                                    result,
                                    capturedDeviceKey,
                                    capturedNamespace);
                            }),
                            DispatcherPriority.Background);
                    },
                    TaskScheduler.Default);
            }

            private void ApplyAdvancedResult(
                MonitorAdvancedResult result,
                string capturedDeviceKey,
                long capturedNamespace)
            {
                if (disposed ||
                    result == null ||
                    result.Generation != advancedGeneration ||
                    capturedNamespace != advancedRequestNamespace ||
                    capturedNamespace != owner.reconciliationNamespace ||
                    !string.Equals(
                        capturedDeviceKey,
                        DeviceKey,
                        StringComparison.OrdinalIgnoreCase) ||
                    !string.Equals(
                        result.DeviceKey,
                        baseDeviceKey,
                        StringComparison.OrdinalIgnoreCase))
                {
                    return;
                }

                advancedLoadingText.Visibility = Visibility.Collapsed;
                if (result.Error == null && result.State != null)
                {
                    monitor.Contrast = result.State.Contrast;
                    monitor.MinContrast = result.State.MinContrast;
                    monitor.MaxContrast = result.State.MaxContrast;
                    monitor.InputSource = result.State.InputSource;
                    monitor.InputSourceSupported =
                        result.State.InputSourceSupported;
                    monitor.SupportedInputSources = new List<int>(
                        result.State.SupportedInputSources ?? new int[0])
                        .AsReadOnly();
                }

                BuildAdvancedContent();
            }

            private PanelValueControl CreateBrightnessControl(
                MonitorInfo source)
            {
                return new PanelValueControl(
                    owner,
                    commandScheduler,
                    DeviceKey,
                    MonitorControlKind.Brightness,
                    Localizer.Get("brightness"),
                    "%",
                    source.Brightness.GetValueOrDefault(50),
                    source.MinBrightness.GetValueOrDefault(0),
                    source.MaxBrightness.GetValueOrDefault(100),
                    CaptureBrightnessWrite,
                    delegate(int value)
                    {
                        monitor.Brightness = value;
                        UpdateQuickBrightnessSelection();
                    });
            }

            private UIElement BuildQuickBrightnessRail(
                IEnumerable<int> values)
            {
                quickBrightnessRail =
                    new SegmentedBrightnessRail(
                        quickBrightnessButtons,
                        values,
                        true,
                        delegate(int value)
                        {
                            brightnessControl.SetValue(value);
                        });
                quickBrightnessRail.SetTabIndexBase(5);
                foreach (var button in quickBrightnessButtons)
                {
                    button.MaxWidth = Theme.DisplaysPresetMaxWidth;
                }
                quickBrightnessRail.Element.Margin =
                    Theme.MonitorPresetMargin();
                return quickBrightnessRail.Element;
            }

            private void OnQuickBrightnessClicked(
                object sender, RoutedEventArgs args)
            {
                var button = sender as Button;
                if (button != null && button.DataContext is int)
                {
                    brightnessControl.SetValue(
                        (int)button.DataContext);
                }
            }

            private void UpdateQuickBrightnessSelection()
            {
                var current = monitor.Brightness.GetValueOrDefault(-1);
                if (quickBrightnessRail != null)
                {
                    quickBrightnessRail.SetSelectedValue(current);
                }
            }

            private PanelValueControl CreateContrastControl(
                MonitorInfo source)
            {
                return new PanelValueControl(
                    owner,
                    commandScheduler,
                    DeviceKey,
                    MonitorControlKind.Contrast,
                    Localizer.Get("contrast"),
                    string.Empty,
                    source.Contrast.GetValueOrDefault(50),
                    source.MinContrast.GetValueOrDefault(0),
                    source.MaxContrast.GetValueOrDefault(100),
                    CaptureContrastWrite,
                    delegate(int value) { monitor.Contrast = value; });
            }

            private Action<int> CaptureBrightnessWrite()
            {
                var writeTarget = monitor;
                return delegate(int value)
                {
                    owner.monitorControlWriter.SetBrightness(
                        writeTarget, value);
                };
            }

            private Action<int> CaptureContrastWrite()
            {
                var writeTarget = monitor;
                return delegate(int value)
                {
                    owner.monitorControlWriter.SetContrast(
                        writeTarget, value);
                };
            }

            private Action<int> CaptureInputSourceWrite()
            {
                var writeTarget = monitor;
                return delegate(int value)
                {
                    owner.monitorControlWriter.SetInputSource(
                        writeTarget, value);
                };
            }

            private void BuildAdvancedContent()
            {
                advancedPanel.Children.Remove(advancedLoadingText);
                if (monitor.Contrast.HasValue)
                {
                    if (contrastControl == null)
                    {
                        contrastControl = CreateContrastControl(monitor);
                        advancedPanel.Children.Insert(
                            0, contrastControl.Element);
                    }
                    else
                    {
                        contrastControl.UpdateSnapshot(
                            monitor.Contrast.Value,
                            monitor.MinContrast.GetValueOrDefault(0),
                            monitor.MaxContrast.GetValueOrDefault(100));
                    }
                }
                else if (contrastControl != null)
                {
                    contrastControl.Dispose();
                    advancedPanel.Children.Remove(contrastControl.Element);
                    contrastControl = null;
                }

                if (monitor.InputSourceSupported &&
                    monitor.InputSource.HasValue)
                {
                    if (inputSourceControl == null)
                    {
                        inputSourceControl = new InputSourceControl(
                            owner,
                            commandScheduler,
                            DeviceKey,
                            monitor.SupportedInputSources,
                            monitor.InputSource.Value,
                            CaptureInputSourceWrite,
                            delegate(int value)
                            {
                                monitor.InputSource = value;
                            });
                        var inputIndex = contrastControl == null ? 0 : 1;
                        advancedPanel.Children.Insert(
                            inputIndex, inputSourceControl.Element);
                    }

                    inputSourceControl.Element.Margin = new Thickness(
                        0, contrastControl == null ? 2 : 10, 0, 4);
                    inputSourceControl.UpdateSnapshot(
                        monitor.SupportedInputSources,
                        monitor.InputSource.Value);
                }
                else if (inputSourceControl != null)
                {
                    inputSourceControl.Dispose();
                    advancedPanel.Children.Remove(
                        inputSourceControl.Element);
                    inputSourceControl = null;
                }

                if (contrastControl == null && inputSourceControl == null)
                {
                    if (noAdditionalControlsText == null)
                    {
                        noAdditionalControlsText = new TextBlock
                        {
                            Text = Localizer.Get("no_additional_controls"),
                            FontSize = 12,
                            Foreground = Theme.MutedBrush(),
                            Margin = new Thickness(0, 2, 0, 4)
                        };
                    }

                    if (!advancedPanel.Children.Contains(
                        noAdditionalControlsText))
                    {
                        advancedPanel.Children.Add(
                            noAdditionalControlsText);
                    }
                }
                else if (noAdditionalControlsText != null)
                {
                    advancedPanel.Children.Remove(
                        noAdditionalControlsText);
                }

                if (!advancedPanel.Children.Contains(advancedLoadingText))
                {
                    advancedPanel.Children.Add(advancedLoadingText);
                }
                advancedLoadingText.Visibility = Visibility.Collapsed;
            }

        }

        private sealed class InputSourceControl : IDisposable
        {
            private readonly DisplaysPage owner;
            private readonly MonitorCommandScheduler commandScheduler;
            private readonly string deviceKey;
            private readonly Func<Action<int>> captureApplyAction;
            private readonly Action<int> updateAction;
            private readonly string pendingKey;
            private readonly ComboBox selector;
            private readonly TextBlock statusText;
            private readonly DispatcherTimer pendingTimer;
            private int latestValue;
            private long writeGeneration;
            private long pendingDeadline;
            private bool suppressSelectionChanged;
            private bool hasPendingWrite;
            private bool pendingFeedbackVisible;
            private bool disposed;

            internal InputSourceControl(
                DisplaysPage owner,
                MonitorCommandScheduler commandScheduler,
                string deviceKey,
                IList<int> supportedValues,
                int initialValue,
                Func<Action<int>> captureApplyAction,
                Action<int> updateAction)
            {
                this.owner = owner;
                this.commandScheduler = commandScheduler;
                this.deviceKey = deviceKey;
                this.captureApplyAction = captureApplyAction;
                this.updateAction = updateAction;
                pendingKey = deviceKey + "|InputSource";
                latestValue = initialValue;

                Element = new Grid();
                Element.RowDefinitions.Add(
                    new RowDefinition { Height = GridLength.Auto });
                Element.RowDefinitions.Add(
                    new RowDefinition { Height = GridLength.Auto });
                Element.ColumnDefinitions.Add(new ColumnDefinition());
                Element.ColumnDefinitions.Add(
                    new ColumnDefinition { Width = GridLength.Auto });
                Element.Children.Add(new TextBlock
                {
                    Text = Localizer.Get("current_input_source"),
                    FontSize = 12,
                    Foreground = Theme.MutedBrush(),
                    VerticalAlignment = VerticalAlignment.Center
                });

                selector = new ComboBox
                {
                    Width = 148,
                    Height = 30,
                    Style = Theme.BuildComboBoxStyle(),
                    HorizontalAlignment = HorizontalAlignment.Right,
                    VerticalAlignment = VerticalAlignment.Center,
                    ToolTip = Localizer.Get("current_input_source")
                };
                AutomationProperties.SetName(
                    selector,
                    Localizer.Get("current_input_source"));
                AutomationProperties.SetHelpText(
                    selector,
                    Localizer.Get("current_input_source"));
                KeyboardNavigation.SetTabIndex(selector, 10);
                selector.FocusVisualStyle = Theme.BuildFocusVisualStyle();
                foreach (var value in
                    InputSourceNames.GetSelectableValues(
                        supportedValues,
                        initialValue))
                {
                    AddItem(value);
                }
                SelectValue(initialValue);
                selector.SelectionChanged += OnSelectionChanged;
                Grid.SetColumn(selector, 1);
                Element.Children.Add(selector);

                statusText = Theme.BuildInlineStatus(
                    string.Empty,
                    ThemeStatusKind.Information);
                statusText.Margin = new Thickness(0, 6, 0, 0);
                AutomationProperties.SetName(
                    statusText,
                    Localizer.Get("control_status"));
                Grid.SetRow(statusText, 1);
                Grid.SetColumnSpan(statusText, 2);
                Element.Children.Add(statusText);
                pendingTimer = new DispatcherTimer(
                    DispatcherPriority.Background,
                    selector.Dispatcher)
                {
                    Interval = TimeSpan.FromMilliseconds(250)
                };
                pendingTimer.Tick += OnPendingTimerTick;
            }

            internal Grid Element { get; private set; }

            internal bool HasPendingWrite
            {
                get { return hasPendingWrite; }
            }

            internal void CancelPendingForReconciliation()
            {
                CancelPendingFeedback();
            }

            internal void UpdateSnapshot(
                IList<int> supportedValues,
                int value)
            {
                CancelPendingFeedback();
                if (disposed ||
                    hasPendingWrite ||
                    selector.IsKeyboardFocusWithin ||
                    selector.IsDropDownOpen)
                {
                    return;
                }

                latestValue = value;
                ReplaceItems(
                    InputSourceNames.GetSelectableValues(
                        supportedValues,
                        value));
                SelectValue(value);
            }

            public void Dispose()
            {
                if (disposed)
                {
                    return;
                }

                disposed = true;
                writeGeneration += 1;
                selector.SelectionChanged -= OnSelectionChanged;
                CancelPendingFeedback();
                hasPendingWrite = false;
                pendingTimer.Tick -= OnPendingTimerTick;
            }

            private void AddItem(int value)
            {
                selector.Items.Add(new ComboBoxItem
                {
                    Content = InputSourceNames.GetName(value),
                    Tag = value
                });
            }

            private void ReplaceItems(
                IList<int> values)
            {
                if (SelectorValuesEqual(values))
                {
                    return;
                }

                suppressSelectionChanged = true;
                try
                {
                    selector.Items.Clear();
                    foreach (var value in values)
                    {
                        AddItem(value);
                    }
                }
                finally
                {
                    suppressSelectionChanged = false;
                }
            }

            private bool SelectorValuesEqual(
                IList<int> values)
            {
                if (selector.Items.Count != values.Count)
                {
                    return false;
                }

                for (var index = 0;
                    index < values.Count;
                    index += 1)
                {
                    var item =
                        selector.Items[index] as ComboBoxItem;
                    if (item == null ||
                        Convert.ToInt32(
                            item.Tag,
                            CultureInfo.InvariantCulture) !=
                        values[index])
                    {
                        return false;
                    }
                }

                return true;
            }

            private void SelectValue(int value)
            {
                ComboBoxItem match = null;
                foreach (ComboBoxItem item in selector.Items)
                {
                    if (Convert.ToInt32(
                        item.Tag,
                        CultureInfo.InvariantCulture) == value)
                    {
                        match = item;
                        break;
                    }
                }
                if (match == null)
                {
                    AddItem(value);
                    match = (ComboBoxItem)selector.Items[
                        selector.Items.Count - 1];
                }

                suppressSelectionChanged = true;
                try
                {
                    selector.SelectedItem = match;
                }
                finally
                {
                    suppressSelectionChanged = false;
                }
            }

            private void OnSelectionChanged(
                object sender,
                SelectionChangedEventArgs args)
            {
                if (disposed || suppressSelectionChanged)
                {
                    return;
                }

                var selected = selector.SelectedItem as ComboBoxItem;
                if (selected == null)
                {
                    return;
                }

                latestValue = Convert.ToInt32(
                    selected.Tag,
                    CultureInfo.InvariantCulture);
                updateAction(latestValue);
                hasPendingWrite = true;
                var generation = ++writeGeneration;
                SchedulePendingFeedback();
                var applyAction = captureApplyAction();
                commandScheduler.Queue(
                    deviceKey,
                    MonitorControlKind.InputSource,
                    latestValue,
                    applyAction,
                    delegate(int value, Exception error)
                    {
                        if (disposed ||
                            owner.Dispatcher.HasShutdownStarted)
                        {
                            return;
                        }

                        owner.Dispatcher.BeginInvoke(
                            new Action(delegate
                            {
                                ApplyWriteResult(
                                    generation,
                                    value,
                                    error);
                            }),
                            DispatcherPriority.Background);
                    });
            }

            private void ApplyWriteResult(
                long generation,
                int value,
                Exception error)
            {
                if (disposed || generation != writeGeneration)
                {
                    return;
                }

                if (error is MonitorCommandSupersededException)
                {
                    CancelPendingFeedback();
                    hasPendingWrite = false;
                    SetWriteState(ControlWriteState.Idle);
                    return;
                }

                CancelPendingFeedback();
                hasPendingWrite = false;
                if (error == null)
                {
                    latestValue = value;
                    updateAction(value);
                    SelectValue(value);
                    SetWriteState(ControlWriteState.Succeeded);
                    return;
                }

                Logger.Log(
                    "Input source failed: " + error.Message);
                SetWriteState(ControlWriteState.Failed);
            }

            private void SetWriteState(ControlWriteState state)
            {
                statusText.Text =
                    state == ControlWriteState.Pending
                        ? Localizer.Get("writing_device")
                        : state == ControlWriteState.Succeeded
                            ? Localizer.Get("device_synced")
                            : state == ControlWriteState.Failed
                                ? Localizer.Get("input_write_failed")
                                : string.Empty;
                statusText.Foreground =
                    state == ControlWriteState.Failed
                        ? Theme.ErrorBrush()
                        : Theme.AccentTextBrush();
                statusText.Visibility =
                    string.IsNullOrWhiteSpace(statusText.Text)
                        ? Visibility.Collapsed
                        : Visibility.Visible;
                AutomationProperties.SetHelpText(
                    statusText, statusText.Text);
                AutomationProperties.SetItemStatus(
                    statusText, statusText.Text);
                AutomationProperties.SetLiveSetting(
                    statusText,
                    state == ControlWriteState.Failed
                        ? AutomationLiveSetting.Assertive
                        : state == ControlWriteState.Idle
                            ? AutomationLiveSetting.Off
                            : AutomationLiveSetting.Polite);
                selector.ToolTip =
                    state == ControlWriteState.Failed
                        ? Localizer.Get("input_write_failed")
                        : Localizer.Get("current_input_source");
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

                pendingFeedbackVisible = true;
                SetWriteState(ControlWriteState.Pending);
                owner.trayWriteState.SetPending(pendingKey, true);
            }

            private void CancelPendingFeedback()
            {
                pendingTimer.Stop();
                if (pendingFeedbackVisible)
                {
                    owner.trayWriteState.SetPending(
                        pendingKey,
                        false);
                    pendingFeedbackVisible = false;
                    SetWriteState(ControlWriteState.Idle);
                }
            }
        }

        private sealed class PanelValueControl : IDisposable
        {
            private readonly DisplaysPage owner;
            private readonly MonitorCommandScheduler commandScheduler;
            private readonly string deviceKey;
            private readonly MonitorControlKind kind;
            private readonly string label;
            private readonly string defaultTooltip;
            private readonly Func<Action<int>> captureApplyAction;
            private readonly Action<int> updateAction;
            private readonly Slider slider;
            private readonly Button decrease;
            private readonly Button increase;
            private readonly TextBox valueInput;
            private readonly TextBlock errorText;
            private readonly BrightnessControlState brightnessState;
            private readonly Button retryButton;
            private readonly Button restoreButton;
            private readonly StackPanel recoveryPanel;
            private readonly OpticalSignal opticalSignal;
            private readonly DispatcherTimer pendingTimer;
            private readonly string pendingKey;
            private int latestValue;
            private long writeGeneration;
            private long pendingGeneration;
            private long pendingDeadline;
            private bool suppressValueChanged;
            private bool hasPendingWrite;
            private bool pendingFeedbackVisible;
            private bool disposed;

            internal PanelValueControl(
                DisplaysPage owner,
                MonitorCommandScheduler commandScheduler,
                string deviceKey,
                MonitorControlKind kind,
                string label,
                string unit,
                int initialValue,
                int min,
                int max,
                Func<Action<int>> captureApplyAction,
                Action<int> updateAction)
            {
                this.owner = owner;
                this.commandScheduler = commandScheduler;
                this.deviceKey = deviceKey;
                this.kind = kind;
                this.label = label;
                pendingKey = deviceKey + "|" + kind.ToString();
                this.captureApplyAction = captureApplyAction;
                this.updateAction = updateAction;
                defaultTooltip = Localizer.Get("enter_value");

                NormalizeRange(ref min, ref max);
                initialValue = ClampValue(initialValue, min, max);
                latestValue = initialValue;
                if (kind == MonitorControlKind.Brightness)
                {
                    brightnessState = new BrightnessControlState(
                        initialValue, min, max);
                }

                Element = new Grid();
                Element.RowDefinitions.Add(
                    new RowDefinition { Height = GridLength.Auto });
                Element.RowDefinitions.Add(
                    new RowDefinition { Height = GridLength.Auto });
                Theme.AddMonitorValueColumns(Element);

                Element.Children.Add(new TextBlock
                {
                    Text = label,
                    FontSize = kind == MonitorControlKind.Brightness
                        ? Theme.DisplaysProControlLabelFontSize
                        : Theme.CaptionFontSize,
                    Foreground = kind == MonitorControlKind.Brightness
                        ? Theme.TextBrush()
                        : Theme.MutedBrush(),
                    VerticalAlignment = VerticalAlignment.Center
                });

                var isContrast = kind == MonitorControlKind.Contrast;
                decrease = owner.BuildStepButton(
                    "-",
                    Localizer.Get(
                        isContrast ? "contrast_down" : "brightness_down"));
                KeyboardNavigation.SetTabIndex(decrease, 3);
                Grid.SetColumn(decrease, 1);
                Element.Children.Add(decrease);

                slider = new Slider
                {
                    Minimum = min,
                    Maximum = max,
                    Value = initialValue,
                    TickFrequency = 1,
                    SmallChange = 1,
                    LargeChange = 1,
                    IsSnapToTickEnabled = true,
                    IsMoveToPointEnabled = true,
                    Margin = new Thickness(8, 0, 8, 0),
                    Style = Theme.BuildCompactSliderStyle()
                };
                AutomationProperties.SetName(slider, label);
                AutomationProperties.SetHelpText(slider, label);
                KeyboardNavigation.SetTabIndex(slider, 2);
                slider.FocusVisualStyle = Theme.BuildFocusVisualStyle();
                Grid.SetColumn(slider, 2);
                Element.Children.Add(slider);

                increase = owner.BuildStepButton(
                    "+",
                    Localizer.Get(
                        isContrast ? "contrast_up" : "brightness_up"));
                KeyboardNavigation.SetTabIndex(increase, 4);
                Grid.SetColumn(increase, 3);
                Element.Children.Add(increase);

                var valuePanel = new StackPanel
                {
                    Orientation = Orientation.Horizontal,
                    Width = Theme.MonitorValueGroupWidth,
                    HorizontalAlignment = HorizontalAlignment.Right,
                    VerticalAlignment = VerticalAlignment.Center
                };
                Grid.SetColumn(valuePanel, 4);
                Element.Children.Add(valuePanel);

                valueInput = Theme.BuildInputTextBox(
                    initialValue.ToString());
                valueInput.Width = 46;
                valueInput.MinWidth = 46;
                valueInput.MaxLength = 3;
                valueInput.FontSize = isContrast
                    ? Theme.CaptionFontSize
                    : Theme.DisplaysBrightnessFontSize;
                valueInput.FontWeight = FontWeights.SemiBold;
                valueInput.ToolTip = defaultTooltip;
                AutomationProperties.SetName(valueInput, label);
                AutomationProperties.SetHelpText(
                    valueInput, defaultTooltip);
                KeyboardNavigation.SetTabIndex(valueInput, 1);
                valueInput.FocusVisualStyle =
                    Theme.BuildFocusVisualStyle();
                valuePanel.Children.Add(valueInput);

                if (!string.IsNullOrEmpty(unit))
                {
                    valuePanel.Children.Add(new TextBlock
                    {
                        Text = unit,
                        FontSize = 12,
                        Foreground = Theme.MutedBrush(),
                        VerticalAlignment = VerticalAlignment.Center,
                        Margin = new Thickness(3, 0, 0, 0)
                    });
                }

                errorText = Theme.BuildInlineStatus(
                    string.Empty, ThemeStatusKind.Error);
                AutomationProperties.SetName(
                    errorText, Localizer.Get("control_status"));
                AutomationProperties.SetHelpText(
                    errorText, Localizer.Get("available_status"));
                AutomationProperties.SetItemStatus(
                    errorText, Localizer.Get("available_status"));
                AutomationProperties.SetLiveSetting(
                    errorText, AutomationLiveSetting.Off);
                recoveryPanel = new StackPanel
                {
                    Orientation = Orientation.Vertical,
                    Margin = new Thickness(0, 6, 0, 0),
                    Visibility = Visibility.Collapsed
                };
                Grid.SetRow(recoveryPanel, 1);
                recoveryPanel.Children.Add(errorText);
                if (brightnessState != null)
                {
                    var retryLabel = Localizer.Get("retry");
                    var restoreLabel = Localizer.Get("restore");
                    retryButton = Theme.BuildSecondaryButton(
                        retryLabel);
                    restoreButton = Theme.BuildSecondaryButton(
                        restoreLabel);
                    retryButton.ToolTip = retryLabel;
                    restoreButton.ToolTip = restoreLabel;
                    AutomationProperties.SetName(
                        retryButton, retryLabel);
                    AutomationProperties.SetHelpText(
                        retryButton, retryLabel);
                    AutomationProperties.SetName(
                        restoreButton, restoreLabel);
                    AutomationProperties.SetHelpText(
                        restoreButton, restoreLabel);
                    retryButton.Margin = new Thickness(0, 6, 6, 0);
                    restoreButton.Margin = new Thickness(0, 6, 0, 0);
                    retryButton.Visibility = Visibility.Collapsed;
                    restoreButton.Visibility = Visibility.Collapsed;
                    retryButton.FocusVisualStyle =
                        Theme.BuildFocusVisualStyle();
                    restoreButton.FocusVisualStyle =
                        Theme.BuildFocusVisualStyle();
                    KeyboardNavigation.SetTabIndex(retryButton, 6);
                    KeyboardNavigation.SetTabIndex(restoreButton, 7);
                    var recoveryActions = new WrapPanel();
                    recoveryActions.Children.Add(retryButton);
                    recoveryActions.Children.Add(restoreButton);
                    recoveryPanel.Children.Add(recoveryActions);
                }
                Grid.SetColumn(recoveryPanel, 1);
                Grid.SetColumnSpan(recoveryPanel, 4);
                Element.Children.Add(recoveryPanel);
                opticalSignal = new OpticalSignal(
                    valueInput,
                    errorText,
                    MotionPolicy.Current);
                pendingTimer = new DispatcherTimer(
                    DispatcherPriority.Background,
                    valueInput.Dispatcher)
                {
                    Interval = TimeSpan.FromMilliseconds(250)
                };
                pendingTimer.Tick += OnPendingTimerTick;

                decrease.Click += OnDecreaseClicked;
                increase.Click += OnIncreaseClicked;
                if (retryButton != null)
                {
                    retryButton.Click += OnRetryClicked;
                    restoreButton.Click += OnRestoreClicked;
                }
                slider.PreviewMouseWheel += OnSliderMouseWheel;
                slider.ValueChanged += OnValueChanged;
                valueInput.PreviewTextInput += OnPreviewTextInput;
                valueInput.GotKeyboardFocus += OnInputGotKeyboardFocus;
                valueInput.LostKeyboardFocus += OnInputLostKeyboardFocus;
                valueInput.PreviewKeyDown += OnInputKeyDown;
            }

            internal Grid Element { get; private set; }

            internal void SetAutomationIdentity(string monitorName)
            {
                var identity = string.IsNullOrWhiteSpace(monitorName)
                    ? Localizer.Get("display_fallback")
                    : monitorName;
                var controlName = kind == MonitorControlKind.Brightness
                    ? Localizer.Format("brightness_for_monitor", identity)
                    : label + " - " + identity;
                AutomationProperties.SetName(slider, controlName);
                slider.ToolTip = controlName;
                AutomationProperties.SetHelpText(
                    slider,
                    Localizer.Format("monitor_controls_help", identity));
                AutomationProperties.SetName(
                    valueInput,
                    kind == MonitorControlKind.Brightness
                        ? Localizer.Format("value_for_monitor", identity)
                        : label + " - " + identity);
                AutomationProperties.SetHelpText(
                    valueInput, defaultTooltip);
            }

            internal bool HasPendingWrite
            {
                get
                {
                    return brightnessState != null
                        ? brightnessState.QueuedValue.HasValue
                        : hasPendingWrite;
                }
            }

            internal int VisibleValue
            {
                get
                {
                    return brightnessState != null
                        ? brightnessState.TargetValue
                        : latestValue;
                }
            }

            internal void CancelPendingForReconciliation()
            {
                CancelPendingFeedback();
            }

            internal void SetValue(int value)
            {
                slider.Value = ClampValue(
                    value,
                    (int)slider.Minimum,
                    (int)slider.Maximum);
            }

            internal bool UpdateSnapshot(int value, int min, int max)
            {
                if (disposed)
                {
                    return false;
                }

                NormalizeRange(ref min, ref max);
                value = ClampValue(value, min, max);
                if (brightnessState != null)
                {
                    if (!brightnessState.AcceptSnapshot(
                        value,
                        min,
                        max,
                        owner.IsControlInteracting(slider, valueInput)))
                    {
                        return false;
                    }

                    CancelPendingFeedback();
                    suppressValueChanged = true;
                    try
                    {
                        slider.Minimum = -1000000;
                        slider.Maximum = 1000000;
                        slider.Minimum = min;
                        slider.Maximum = max;
                    }
                    finally
                    {
                        suppressValueChanged = false;
                    }
                    ApplyVisibleValue(brightnessState.ConfirmedValue);
                    ClearInputError(valueInput);
                    SetWriteState(ControlWriteState.Idle, null, null);
                    return true;
                }

                CancelPendingFeedback();
                if (HasPendingWrite ||
                    owner.IsControlInteracting(slider, valueInput))
                {
                    return false;
                }

                suppressValueChanged = true;
                try
                {
                    slider.Minimum = -1000000;
                    slider.Maximum = 1000000;
                    slider.Minimum = min;
                    slider.Maximum = max;
                    slider.Value = value;
                    latestValue = value;
                    valueInput.Text = value.ToString();
                    ClearInputError(valueInput);
                }
                finally
                {
                    suppressValueChanged = false;
                }
                return true;
            }

            public void Dispose()
            {
                if (disposed)
                {
                    return;
                }

                disposed = true;
                CancelPendingFeedback();
                hasPendingWrite = false;
                pendingTimer.Tick -= OnPendingTimerTick;
                opticalSignal.Dispose();
                decrease.Click -= OnDecreaseClicked;
                increase.Click -= OnIncreaseClicked;
                if (retryButton != null)
                {
                    retryButton.Click -= OnRetryClicked;
                    restoreButton.Click -= OnRestoreClicked;
                }
                slider.PreviewMouseWheel -= OnSliderMouseWheel;
                slider.ValueChanged -= OnValueChanged;
                valueInput.PreviewTextInput -= OnPreviewTextInput;
                valueInput.GotKeyboardFocus -= OnInputGotKeyboardFocus;
                valueInput.LostKeyboardFocus -= OnInputLostKeyboardFocus;
                valueInput.PreviewKeyDown -= OnInputKeyDown;
            }

            private void OnDecreaseClicked(
                object sender, RoutedEventArgs args)
            {
                slider.Value = ClampValue(
                    (int)Math.Round(slider.Value) - 1,
                    (int)slider.Minimum,
                    (int)slider.Maximum);
            }

            private void OnIncreaseClicked(
                object sender, RoutedEventArgs args)
            {
                slider.Value = ClampValue(
                    (int)Math.Round(slider.Value) + 1,
                    (int)slider.Minimum,
                    (int)slider.Maximum);
            }

            private void OnSliderMouseWheel(
                object sender, MouseWheelEventArgs args)
            {
                slider.Value = ClampValue(
                    (int)Math.Round(slider.Value) +
                        (args.Delta > 0 ? 1 : -1),
                    (int)slider.Minimum,
                    (int)slider.Maximum);
                args.Handled = true;
            }

            private void OnInputGotKeyboardFocus(
                object sender, KeyboardFocusChangedEventArgs args)
            {
                valueInput.Dispatcher.BeginInvoke(
                    new Action(valueInput.SelectAll),
                    DispatcherPriority.Input);
            }

            private void OnInputLostKeyboardFocus(
                object sender, KeyboardFocusChangedEventArgs args)
            {
                CommitInput();
            }

            private void OnValueChanged(
                object sender,
                RoutedPropertyChangedEventArgs<double> args)
            {
                if (disposed || suppressValueChanged)
                {
                    return;
                }

                latestValue = ClampValue(
                    (int)Math.Round(slider.Value),
                    (int)slider.Minimum,
                    (int)slider.Maximum);
                valueInput.Text = latestValue.ToString();
                ClearInputError(valueInput);
                if (brightnessState != null)
                {
                    var brightnessGeneration = brightnessState.Request(
                        latestValue);
                    latestValue = brightnessState.TargetValue;
                    updateAction(latestValue);
                    hasPendingWrite = true;
                    QueueBrightnessWrite(brightnessGeneration, latestValue);
                    return;
                }

                updateAction(latestValue);
                hasPendingWrite = true;
                var generation = ++writeGeneration;
                SchedulePendingFeedback();
                var applyAction = captureApplyAction();

                commandScheduler.Queue(
                    deviceKey,
                    kind,
                    latestValue,
                    applyAction,
                    delegate(int value, Exception error)
                    {
                        if (disposed || owner.Dispatcher.HasShutdownStarted)
                        {
                            return;
                        }

                        owner.Dispatcher.BeginInvoke(new Action(delegate
                        {
                            ApplyControlWriteResult(
                                valueInput,
                                generation,
                                value,
                                error);
                        }), DispatcherPriority.Background);
                    });
            }

            private void OnRetryClicked(
                object sender, RoutedEventArgs args)
            {
                if (disposed || brightnessState == null ||
                    !brightnessState.FailedValue.HasValue)
                {
                    return;
                }

                var request = brightnessState.Retry();
                ApplyVisibleValue(request.Value);
                ClearInputError(valueInput);
                hasPendingWrite = true;
                QueueBrightnessWrite(request.Generation, request.Value);
            }

            private void OnRestoreClicked(
                object sender, RoutedEventArgs args)
            {
                if (disposed || brightnessState == null)
                {
                    return;
                }

                ApplyVisibleValue(brightnessState.Restore());
                hasPendingWrite = false;
                CancelPendingFeedback();
                ClearInputError(valueInput);
                SetWriteState(ControlWriteState.Idle, null, null);
            }

            private void QueueBrightnessWrite(long generation, int value)
            {
                writeGeneration = generation;
                pendingGeneration = generation;
                SchedulePendingFeedback();
                var applyAction = captureApplyAction();
                commandScheduler.Queue(
                    deviceKey,
                    kind,
                    value,
                    applyAction,
                    delegate(int completedValue, Exception error)
                    {
                        if (disposed || owner.Dispatcher.HasShutdownStarted)
                        {
                            return;
                        }

                        owner.Dispatcher.BeginInvoke(new Action(delegate
                        {
                            ApplyBrightnessWriteResult(
                                generation,
                                completedValue,
                                error);
                        }), DispatcherPriority.Background);
                    });
            }

            private void ApplyBrightnessWriteResult(
                long generation,
                int value,
                Exception error)
            {
                if (disposed)
                {
                    return;
                }

                var result = brightnessState.Complete(generation, value, error);
                if (!result.Accepted)
                {
                    return;
                }

                CancelPendingFeedback();
                hasPendingWrite = false;
                if (error is MonitorCommandSupersededException)
                {
                    ApplyVisibleValue(brightnessState.Restore());
                    ClearInputError(valueInput);
                    SetWriteState(ControlWriteState.Idle, null, null);
                    return;
                }

                ApplyVisibleValue(result.VisibleValue);
                if (result.Feedback == BrightnessFeedbackState.Confirmed)
                {
                    ClearInputError(valueInput);
                    SetWriteState(ControlWriteState.Succeeded, null, null);
                    return;
                }

                if (result.Feedback == BrightnessFeedbackState.Failed)
                {
                    ShowBrightnessFailure();
                    return;
                }

                ClearInputError(valueInput);
                SetWriteState(ControlWriteState.Idle, null, null);
            }

            private void ApplyControlWriteResult(
                TextBox input,
                long generation,
                int value,
                Exception error)
            {
                if (disposed || generation != writeGeneration)
                {
                    return;
                }

                if (error is MonitorCommandSupersededException)
                {
                    CancelPendingFeedback();
                    hasPendingWrite = false;
                    SetWriteState(ControlWriteState.Idle, null, null);
                    return;
                }

                CancelPendingFeedback();
                hasPendingWrite = false;
                if (error == null)
                {
                    updateAction(value);
                    ClearInputError(input);
                    SetWriteState(ControlWriteState.Succeeded, null, null);
                    return;
                }

                Logger.Log(label + " failed: " + error.Message);
                var message = Localizer.Get("control_update_failed");
                Theme.SetInputErrorState(input, true);
                input.ToolTip = message;
                SetWriteState(ControlWriteState.Failed, error, message);
            }

            private void ApplyVisibleValue(int value)
            {
                latestValue = ClampValue(
                    value,
                    (int)slider.Minimum,
                    (int)slider.Maximum);
                updateAction(latestValue);
                suppressValueChanged = true;
                try
                {
                    slider.Value = latestValue;
                    valueInput.Text = latestValue.ToString(
                        CultureInfo.InvariantCulture);
                }
                finally
                {
                    suppressValueChanged = false;
                }
            }

            private void ShowBrightnessFailure()
            {
                var failedValue = brightnessState.FailedValue.GetValueOrDefault();
                var confirmedValue = brightnessState.ConfirmedValue;
                var message = Localizer.Format(
                    "brightness_write_failed_value",
                    failedValue,
                    confirmedValue);
                var retryText = Localizer.Format(
                    "retry_failed_value", failedValue);
                var restoreText = Localizer.Format(
                    "restore_confirmed_value", confirmedValue);
                Logger.Log(label + " failed at " + failedValue + "%.");
                Theme.SetInputErrorState(valueInput, true);
                valueInput.ToolTip = message;
                retryButton.Content = retryText;
                retryButton.ToolTip = retryText;
                restoreButton.Content = restoreText;
                restoreButton.ToolTip = restoreText;
                AutomationProperties.SetName(retryButton, retryText);
                AutomationProperties.SetHelpText(retryButton, message);
                AutomationProperties.SetName(restoreButton, restoreText);
                AutomationProperties.SetHelpText(restoreButton, message);
                retryButton.Visibility = Visibility.Visible;
                restoreButton.Visibility = Visibility.Visible;
                recoveryPanel.Visibility = Visibility.Visible;
                SetWriteState(ControlWriteState.Failed, null, message);
            }

            private void SetWriteState(
                ControlWriteState state,
                Exception error,
                string failureMessage)
            {
                recoveryPanel.Visibility = state == ControlWriteState.Idle
                    ? Visibility.Collapsed
                    : Visibility.Visible;
                var itemStatus = state == ControlWriteState.Pending
                    ? Localizer.Get("writing_device")
                    : state == ControlWriteState.Succeeded
                        ? Localizer.Get("device_synced")
                        : state == ControlWriteState.Failed
                            ? failureMessage ??
                                Localizer.Get("control_update_failed")
                            : Localizer.Get("available_status");
                AutomationProperties.SetName(
                    errorText, Localizer.Get("control_status"));
                AutomationProperties.SetHelpText(errorText, itemStatus);
                AutomationProperties.SetItemStatus(errorText, itemStatus);
                AutomationProperties.SetLiveSetting(
                    errorText,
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

                pendingFeedbackVisible = true;
                if (brightnessState != null &&
                    !brightnessState.MarkPending(pendingGeneration))
                {
                    return;
                }

                SetWriteState(ControlWriteState.Pending, null, null);
                owner.trayWriteState.SetPending(pendingKey, true);
            }

            private void CancelPendingFeedback()
            {
                pendingTimer.Stop();
                if (pendingFeedbackVisible)
                {
                    owner.trayWriteState.SetPending(
                        pendingKey,
                        false);
                    pendingFeedbackVisible = false;
                    SetWriteState(ControlWriteState.Idle, null, null);
                }
            }

            private void ClearInputError(TextBox input)
            {
                Theme.SetInputErrorState(input, false);
                input.Foreground = Theme.TextBrush();
                input.ToolTip = defaultTooltip;
                errorText.Text = string.Empty;
                errorText.Visibility = Visibility.Collapsed;
                if (recoveryPanel != null)
                {
                    recoveryPanel.Visibility = Visibility.Collapsed;
                }
                if (retryButton != null)
                {
                    retryButton.Visibility = Visibility.Collapsed;
                    restoreButton.Visibility = Visibility.Collapsed;
                }
            }

            private void CommitInput()
            {
                int value;
                if (!int.TryParse(valueInput.Text, out value))
                {
                    valueInput.Text = latestValue.ToString();
                    return;
                }

                value = ClampValue(
                    value, (int)slider.Minimum, (int)slider.Maximum);
                valueInput.Text = value.ToString();
                slider.Value = value;
            }

            private void OnPreviewTextInput(
                object sender, TextCompositionEventArgs args)
            {
                for (var index = 0; index < args.Text.Length; index += 1)
                {
                    if (!char.IsDigit(args.Text[index]))
                    {
                        args.Handled = true;
                        return;
                    }
                }
            }

            private void OnInputKeyDown(object sender, KeyEventArgs args)
            {
                if (args.Key == Key.Enter)
                {
                    CommitInput();
                    slider.Focus();
                    args.Handled = true;
                }
                else if (args.Key == Key.Up || args.Key == Key.Down)
                {
                    CommitInput();
                    slider.Value = ClampValue(
                        (int)Math.Round(slider.Value) +
                            (args.Key == Key.Up ? 1 : -1),
                        (int)slider.Minimum,
                        (int)slider.Maximum);
                    args.Handled = true;
                }
                else if (args.Key == Key.Escape)
                {
                    valueInput.Text = latestValue.ToString();
                    slider.Focus();
                    args.Handled = true;
                }
            }

            private static void NormalizeRange(ref int min, ref int max)
            {
                if (max < min)
                {
                    min = 0;
                    max = 100;
                }
            }

            private static int ClampValue(int value, int min, int max)
            {
                return Math.Max(min, Math.Min(max, value));
            }
        }
    }
}

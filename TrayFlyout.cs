using System;
using System.ComponentModel;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Threading;

namespace LumaDeckApp
{
    internal sealed class TrayFlyoutWindow : Window
    {
        private const int DeactivationCloseDelayMilliseconds = 150;
        private WinTheme theme;
        private readonly AppCommandRegistry commands;
        private AppSettings settings;
        private readonly MonitorSnapshotService snapshotService;
        private readonly MonitorCommandScheduler commandScheduler;
        private readonly IMonitorControlWriter monitorControlWriter;
        private readonly ITrayWriteStateSink trayWriteState;
        private readonly IWindowBackdropController backdropController;
        private readonly IFlyoutEntranceAdapter entranceAdapter;
        private readonly RoundedWindowController roundedWindowController;
        private readonly ITrayFlyoutWindowAdapter windowAdapter;
        private readonly RenderPlacementScheduler placementScheduler;
        private readonly StackPanel listPanel;
        private readonly Grid commandPanel;
        private readonly ScrollViewer monitorScroll;
        private Button overflowButton;
        private TextBlock statusText;
        private readonly DispatcherTimer refreshTimer;
        private readonly DispatcherTimer deactivationCloseTimer;
        private readonly Dictionary<string, BrightnessRow> rows =
            new Dictionary<string, BrightnessRow>(StringComparer.OrdinalIgnoreCase);
        private bool sourceHookAttached;
        private bool closeRequested;
        private bool windowClosing;
        private int monitorLoadGeneration;
        private long mountedGeneration;
        private int mountedMonitorCount;
        private bool monitorLoadInProgress;
        private int commandPanelOpenedCount;
        private int deactivationCloseGeneration;
        private int scheduledDeactivationCloseGeneration;
        private int settingsUpdateCount;
        private int themeRefreshCount;
        private Border outerBorder;

        internal bool HasPendingDeactivatedClose { get; private set; }

        internal bool CommandsExpanded { get; private set; }

        internal int CommandPanelOpenedCount
        {
            get { return commandPanelOpenedCount; }
        }

        internal TrayFlyoutWindow(AppCommandRegistry commands, AppSettings settings,
            MonitorSnapshotService snapshotService, MonitorCommandScheduler commandScheduler)
            : this(
                commands,
                settings,
                snapshotService,
                commandScheduler,
                new MonitorControlWriter(),
                NullTrayWriteStateSink.Instance,
                new WindowBackdropController(),
                new WpfFlyoutEntranceAdapter())
        {
        }

        internal TrayFlyoutWindow(
            AppCommandRegistry commands,
            AppSettings settings,
            MonitorSnapshotService snapshotService,
            MonitorCommandScheduler commandScheduler,
            IMonitorControlWriter monitorControlWriter)
            : this(
                commands,
                settings,
                snapshotService,
                commandScheduler,
                monitorControlWriter,
                NullTrayWriteStateSink.Instance,
                new WindowBackdropController(),
                new WpfFlyoutEntranceAdapter())
        {
        }

        internal TrayFlyoutWindow(
            AppCommandRegistry commands,
            AppSettings settings,
            MonitorSnapshotService snapshotService,
            MonitorCommandScheduler commandScheduler,
            IMonitorControlWriter monitorControlWriter,
            ITrayWriteStateSink trayWriteState,
            IWindowBackdropController backdropController,
            IFlyoutEntranceAdapter entranceAdapter)
            : this(
                commands,
                settings,
                snapshotService,
                commandScheduler,
                monitorControlWriter,
                trayWriteState,
                backdropController,
                entranceAdapter,
                new RoundedWindowController(),
                new WpfTrayFlyoutWindowAdapter())
        {
        }

        internal TrayFlyoutWindow(
            AppCommandRegistry commands,
            AppSettings settings,
            MonitorSnapshotService snapshotService,
            MonitorCommandScheduler commandScheduler,
            IMonitorControlWriter monitorControlWriter,
            ITrayWriteStateSink trayWriteState,
            IWindowBackdropController backdropController,
            IFlyoutEntranceAdapter entranceAdapter,
            RoundedWindowController roundedWindowController,
            ITrayFlyoutWindowAdapter windowAdapter)
        {
            if (commands == null)
            {
                throw new ArgumentNullException("commands");
            }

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

            if (roundedWindowController == null)
            {
                throw new ArgumentNullException("roundedWindowController");
            }

            if (windowAdapter == null)
            {
                throw new ArgumentNullException("windowAdapter");
            }

            this.commands = commands;
            this.settings = (settings ?? new AppSettings()).Clone();
            this.snapshotService = snapshotService;
            this.commandScheduler = commandScheduler;
            this.monitorControlWriter = monitorControlWriter;
            this.trayWriteState =
                trayWriteState ?? NullTrayWriteStateSink.Instance;
            this.backdropController =
                backdropController ?? new WindowBackdropController();
            this.entranceAdapter =
                entranceAdapter ?? new WpfFlyoutEntranceAdapter();
            this.roundedWindowController = roundedWindowController;
            this.windowAdapter = windowAdapter;
            placementScheduler = new RenderPlacementScheduler(
                Dispatcher,
                CapturePlacementInputs,
                ApplyChromeAndPlacement);
            theme = WinTheme.Current();

            Width = 392;
            MinHeight = 0;
            MaxHeight = 420;
            WindowStartupLocation = WindowStartupLocation.Manual;
            WindowStyle = WindowStyle.None;
            ResizeMode = ResizeMode.NoResize;
            ShowInTaskbar = false;
            AllowsTransparency = false;
            Topmost = true;
            Background = theme.PanelBrush;
            Opacity = 0;
            SizeToContent = SizeToContent.Height;
            SourceInitialized += OnSourceInitialized;
            SizeChanged += OnFlyoutSizeChanged;
            Deactivated += OnDeactivated;
            Closing += OnClosing;
            PreviewKeyDown += OnPreviewKeyDown;
            SnapsToDevicePixels = true;
            UseLayoutRounding = true;
            FontFamily = new FontFamily("Segoe UI Variable Text, Microsoft YaHei UI, HarmonyOS Sans SC, MiSans, Segoe UI");
            TextOptions.SetTextFormattingMode(this, TextFormattingMode.Ideal);
            TextOptions.SetTextRenderingMode(this, TextRenderingMode.ClearType);

            var root = new Grid
            {
                HorizontalAlignment = HorizontalAlignment.Stretch,
                VerticalAlignment = VerticalAlignment.Center
            };
            root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });

            var header = BuildHeader();
            Grid.SetRow(header, 0);
            root.Children.Add(header);

            commandPanel = BuildCommandPanel(commands, theme);
            commandPanel.Visibility = Visibility.Collapsed;
            Grid.SetRow(commandPanel, 1);
            root.Children.Add(commandPanel);

            listPanel = new StackPanel
            {
                VerticalAlignment = VerticalAlignment.Center
            };
            listPanel.Children.Add(LoadingState());

            monitorScroll = new ScrollViewer
            {
                MaxHeight = 342,
                VerticalScrollBarVisibility = ScrollBarVisibility.Auto,
                HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled,
                Content = listPanel
            };
            Grid.SetRow(monitorScroll, 2);
            monitorScroll.Resources.Add(typeof(ScrollBar), Theme.BuildScrollBarStyle());
            monitorScroll.Resources.Add(typeof(Thumb), Theme.BuildScrollThumbStyle());
            monitorScroll.Resources.Add(typeof(RepeatButton), Theme.BuildScrollButtonStyle());
            root.Children.Add(monitorScroll);

            refreshTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(SettingsService.ClampRefreshInterval(this.settings.RefreshIntervalSeconds)) };
            refreshTimer.Tick += OnRefreshTimerTick;
            deactivationCloseTimer = new DispatcherTimer
            {
                Interval = TimeSpan.FromMilliseconds(DeactivationCloseDelayMilliseconds)
            };
            deactivationCloseTimer.Tick += OnDeactivationCloseTimerTick;

            outerBorder = new Border
            {
                Margin = new Thickness(0),
                Padding = Theme.TrayPanelInsets,
                Background = theme.PanelBrush,
                BorderBrush = theme.GlassEdgeBrush,
                BorderThickness = new Thickness(0),
                CornerRadius = new CornerRadius(0),
                Effect = null,
                Child = root
            };
            Content = outerBorder;
            Loaded += OnLoaded;
            Closed += OnClosed;
            snapshotService.SnapshotImproved += OnSnapshotImproved;
            Theme.ThemeChanged += OnThemeChanged;
        }

        internal void ShowNearWorkAreaCorner(bool openCommands)
        {
            SetCommandsExpanded(openCommands);
            if (!windowAdapter.IsVisible(this))
            {
                PlaceBeforeFirstShow();
                windowAdapter.Show(this);
            }
            windowAdapter.Activate(this);
            PlaceNearWorkAreaCorner();
        }

        internal void SetCommandsExpanded(bool expanded)
        {
            RefreshCommandAvailability(commandPanel, commands);
            if (CommandsExpanded == expanded)
            {
                return;
            }

            CommandsExpanded = expanded;
            commandPanel.Visibility = expanded
                ? Visibility.Visible
                : Visibility.Collapsed;
            monitorScroll.MaxHeight = expanded ? 252 : 342;
            if (expanded)
            {
                commandPanelOpenedCount += 1;
                if (IsLoaded)
                {
                    WpfPageTransitionAdapter.Apply(
                        commandPanel,
                        MotionPolicy.Current.AnimationsEnabled);
                }
            }

            PlaceNearWorkAreaCorner();
        }

        internal void RefreshDisplays()
        {
            BeginLoadMonitors();
        }

        internal void UpdateSettings(AppSettings updatedSettings)
        {
            settingsUpdateCount += 1;
            settings =
                (updatedSettings ?? AppSettings.CreateDefault()).Clone();
            refreshTimer.Interval = TimeSpan.FromSeconds(
                SettingsService.ClampRefreshInterval(
                    settings.RefreshIntervalSeconds));
            foreach (var row in rows.Values)
            {
                row.UpdateQuickBrightnessPresets(
                    settings.QuickBrightnessPresets);
            }
            ApplyVisualEffects();
        }

        internal int SettingsUpdateCount
        {
            get { return settingsUpdateCount; }
        }

        private void OnLoaded(object sender, RoutedEventArgs e)
        {
            PlaceNearWorkAreaCorner();
            entranceAdapter.Begin(
                this,
                MotionPolicy.Current.AnimationsEnabled);
            refreshTimer.Start();
            BeginLoadMonitors();
            windowAdapter.Focus(this);
        }

        private void OnSourceInitialized(object sender, EventArgs e)
        {
            windowAdapter.Attach(this);
            windowAdapter.ApplyToolWindowStyle();
            if (windowAdapter.Handle != IntPtr.Zero && !sourceHookAttached)
            {
                windowAdapter.AddHook(WndProc);
                sourceHookAttached = true;
            }
            ApplyVisualEffects();
            PlaceNearWorkAreaCorner();
        }

        private void OnFlyoutSizeChanged(
            object sender,
            SizeChangedEventArgs args)
        {
            PlaceNearWorkAreaCorner();
        }

        private void OnClosed(object sender, EventArgs e)
        {
            snapshotService.SnapshotImproved -= OnSnapshotImproved;
            CancelPendingDeactivatedClose();
            Closing -= OnClosing;
            Deactivated -= OnDeactivated;
            PreviewKeyDown -= OnPreviewKeyDown;
            SourceInitialized -= OnSourceInitialized;
            SizeChanged -= OnFlyoutSizeChanged;
            Theme.ThemeChanged -= OnThemeChanged;
            placementScheduler.Dispose();
            if (sourceHookAttached)
            {
                windowAdapter.RemoveHook(WndProc);
                sourceHookAttached = false;
            }
            roundedWindowController.Dispose();
            refreshTimer.Stop();
            refreshTimer.Tick -= OnRefreshTimerTick;
            deactivationCloseTimer.Tick -= OnDeactivationCloseTimerTick;

            foreach (var row in rows.Values)
            {
                row.Dispose();
            }

            rows.Clear();
        }

        private void OnThemeChanged(object sender, EventArgs args)
        {
            if (Dispatcher.CheckAccess())
            {
                ApplyTheme();
            }
            else
            {
                Dispatcher.BeginInvoke(new Action(ApplyTheme));
            }
        }

        private void ApplyTheme()
        {
            themeRefreshCount += 1;
            theme = WinTheme.Current();
            ApplyVisualEffects();
            if (outerBorder != null)
            {
                outerBorder.BorderBrush = theme.GlassEdgeBrush;
            }

            if (statusText != null)
            {
                statusText.Foreground = theme.MutedTextBrush;
            }
            if (overflowButton != null)
            {
                overflowButton.Foreground = theme.MutedTextBrush;
            }
        }

        internal void ApplyVisualEffects()
        {
            ApplyVisualEffects(
                TransparencyPolicy.IsEnabled(settings));
        }

        internal void ApplyVisualEffects(bool enabled)
        {
            var backdropApplied = backdropController.Apply(
                this,
                BackdropKind.TransientWindow,
                enabled);
            var useBackdrop = enabled && backdropApplied;
            Background = useBackdrop
                ? Brushes.Transparent
                : theme.PanelBrush;
            if (outerBorder != null)
            {
                outerBorder.Background = useBackdrop
                    ? CreateBackdropSurfaceBrush(theme.PanelBrush)
                    : theme.PanelBrush;
                outerBorder.Effect = null;
            }
            PlaceNearWorkAreaCorner();
        }

        private static Brush CreateBackdropSurfaceBrush(Brush source)
        {
            var solid = source as SolidColorBrush;
            if (solid == null)
            {
                return new SolidColorBrush(
                    Color.FromArgb(218, 30, 34, 37));
            }

            return new SolidColorBrush(Color.FromArgb(
                218,
                solid.Color.R,
                solid.Color.G,
                solid.Color.B));
        }

        private void OnClosing(object sender, CancelEventArgs e)
        {
            windowClosing = true;
        }

        private UIElement BuildHeader()
        {
            var header = new Grid
            {
                Margin = Theme.TrayHeaderMargin
            };
            header.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            header.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            header.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            header.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            var copy = new StackPanel
            {
                Orientation = Orientation.Vertical,
                VerticalAlignment = VerticalAlignment.Center
            };
            header.Children.Add(copy);

            copy.Children.Add(new TextBlock
            {
                Text = "LumaDeck",
                Foreground = theme.ValueBrush,
                FontSize = 13,
                FontWeight = FontWeights.SemiBold
            });

            statusText = new TextBlock
            {
                Text = Localizer.Get("loading_displays"),
                Foreground = theme.MutedTextBrush,
                FontSize = Theme.TraySupportingFontSize,
                Margin = new Thickness(0, 2, 0, 0),
                TextWrapping = TextWrapping.Wrap
            };
            AutomationProperties.SetName(
                statusText, Localizer.Get("current_status"));
            AutomationProperties.SetHelpText(
                statusText, Localizer.Get("loading_displays"));
            AutomationProperties.SetLiveSetting(
                statusText, AutomationLiveSetting.Polite);
            copy.Children.Add(statusText);

            overflowButton = BuildHeaderButton(AppGlyphs.More, Localizer.Get("more_commands"), delegate
            {
                SetCommandsExpanded(!CommandsExpanded);
            });
            Grid.SetColumn(overflowButton, 1);
            header.Children.Add(overflowButton);

            var closeButton = BuildCloseButton();
            Grid.SetColumn(closeButton, 2);
            header.Children.Add(closeButton);

            return header;
        }

        private Button BuildHeaderButton(string text, string tooltip, Action action)
        {
            var button = new Button
            {
                Content = AppGlyphs.BuildIcon(text, 14),
                Width = 30,
                Height = 30,
                Margin = new Thickness(0, 0, 2, 0),
                Padding = new Thickness(0),
                HorizontalAlignment = HorizontalAlignment.Right,
                VerticalAlignment = VerticalAlignment.Top,
                Background = Brushes.Transparent,
                BorderBrush = Brushes.Transparent,
                BorderThickness = new Thickness(0),
                Foreground = theme.MutedTextBrush,
                Template = Theme.BuildButtonTemplate(Theme.ControlRadius().TopLeft),
                Cursor = Cursors.Hand,
                Tag = "Secondary"
            };
            Theme.AttachDismissableToolTip(button, tooltip);
            AutomationProperties.SetName(button, tooltip);
            AutomationProperties.SetHelpText(button, tooltip);
            button.FocusVisualStyle = Theme.BuildFocusVisualStyle();
            button.Click += delegate { action(); };
            Theme.EnablePressMotion(button);
            WpfHoverFillAdapter.Bind(button);
            return button;
        }

        internal static Grid BuildCommandPanel(
            AppCommandRegistry commands,
            WinTheme theme)
        {
            if (commands == null)
            {
                throw new ArgumentNullException("commands");
            }

            if (theme == null)
            {
                throw new ArgumentNullException("theme");
            }

            var panel = new Grid
            {
                Margin = new Thickness(0, 0, 0, 8),
                SnapsToDevicePixels = true,
                UseLayoutRounding = true
            };
            for (var column = 0; column < 6; column += 1)
            {
                panel.ColumnDefinitions.Add(new ColumnDefinition());
            }
            panel.RowDefinitions.Add(
                new RowDefinition { Height = new GridLength(1) });
            panel.RowDefinitions.Add(
                new RowDefinition { Height = GridLength.Auto });
            panel.RowDefinitions.Add(
                new RowDefinition { Height = GridLength.Auto });

            var divider = new Border
            {
                Height = 1,
                Background = theme.GlassEdgeBrush,
                Margin = new Thickness(0),
                IsHitTestVisible = false
            };
            Grid.SetColumnSpan(divider, 6);
            panel.Children.Add(divider);

            AddCommandButton(
                panel,
                BuildCommandButton(commands, AppCommandId.OpenPanel, theme),
                1,
                0,
                2,
                new Thickness(0, 8, 3, 0));
            AddCommandButton(
                panel,
                BuildCommandButton(commands, AppCommandId.RefreshDisplays, theme),
                1,
                2,
                2,
                new Thickness(3, 8, 3, 0));
            AddCommandButton(
                panel,
                BuildCommandButton(commands, AppCommandId.OpenSettings, theme),
                1,
                4,
                2,
                new Thickness(3, 8, 0, 0));
            AddCommandButton(
                panel,
                BuildCommandButton(commands, AppCommandId.OpenAbout, theme),
                2,
                0,
                3,
                new Thickness(0, 6, 3, 0));
            AddCommandButton(
                panel,
                BuildCommandButton(commands, AppCommandId.Exit, theme),
                2,
                3,
                3,
                new Thickness(3, 6, 0, 0));

            RefreshCommandAvailability(panel, commands);
            return panel;
        }

        internal static void RefreshCommandAvailability(
            Panel panel,
            AppCommandRegistry commands)
        {
            if (panel == null)
            {
                throw new ArgumentNullException("panel");
            }

            if (commands == null)
            {
                throw new ArgumentNullException("commands");
            }

            foreach (var item in CommandButtons(panel))
            {
                item.IsEnabled =
                    commands.CanExecute((AppCommandId)item.CommandParameter);
                AutomationProperties.SetItemStatus(
                    item,
                    item.IsEnabled
                        ? Localizer.Get("available_status")
                        : Localizer.Get("unavailable_status"));
            }
        }

        private static Button BuildCommandButton(
            AppCommandRegistry commands,
            AppCommandId commandId,
            WinTheme theme)
        {
            var command = commands.Get(commandId);
            var visibleLabelKey = commandId == AppCommandId.OpenPanel
                ? "displays_title"
                : command.LabelKey;
            var button = new Button
            {
                Content = Theme.BuildIconLabel(
                    CommandGlyph(commandId),
                    Localizer.Get(visibleLabelKey),
                    14),
                CommandParameter = commandId,
                IsEnabled = command.IsEnabled,
                Height = 34,
                Padding = new Thickness(10, 0, 10, 0),
                HorizontalAlignment = HorizontalAlignment.Stretch,
                HorizontalContentAlignment = HorizontalAlignment.Left,
                Background = theme.GlassSurfaceBrush,
                BorderBrush = theme.GlassEdgeBrush,
                BorderThickness = new Thickness(1),
                Foreground = theme.TextBrush,
                FontSize = 12,
                FontWeight = FontWeights.Normal,
                Template = Theme.BuildButtonTemplate(
                    Theme.ControlRadius().TopLeft),
                Cursor = Cursors.Hand,
                Tag = "Secondary"
            };
            AutomationProperties.SetName(
                button,
                Localizer.Get(command.LabelKey));
            AutomationProperties.SetHelpText(
                button,
                Localizer.Get(command.LabelKey));
            AutomationProperties.SetItemStatus(
                button,
                button.IsEnabled
                    ? Localizer.Get("available_status")
                    : Localizer.Get("unavailable_status"));
            KeyboardNavigation.SetTabIndex(button, (int)commandId);
            button.FocusVisualStyle = Theme.BuildFocusVisualStyle();
            button.Click += delegate { commands.Execute(commandId); };
            Theme.EnablePressMotion(button);
            WpfHoverFillAdapter.Bind(button);
            return button;
        }

        private static void AddCommandButton(
            Grid panel,
            Button button,
            int row,
            int column,
            int columnSpan,
            Thickness margin)
        {
            button.Margin = margin;
            Grid.SetRow(button, row);
            Grid.SetColumn(button, column);
            if (columnSpan > 1)
            {
                Grid.SetColumnSpan(button, columnSpan);
            }
            panel.Children.Add(button);
        }

        private static IEnumerable<Button> CommandButtons(
            DependencyObject root)
        {
            if (root == null)
            {
                yield break;
            }

            var button = root as Button;
            if (button != null && button.CommandParameter is AppCommandId)
            {
                yield return button;
            }

            var count = VisualTreeHelper.GetChildrenCount(root);
            for (var index = 0; index < count; index += 1)
            {
                foreach (var child in CommandButtons(
                    VisualTreeHelper.GetChild(root, index)))
                {
                    yield return child;
                }
            }
        }

        private static string CommandGlyph(AppCommandId commandId)
        {
            if (commandId == AppCommandId.OpenPanel) { return AppGlyphs.Display; }
            if (commandId == AppCommandId.RefreshDisplays) { return AppGlyphs.Refresh; }
            if (commandId == AppCommandId.OpenSettings) { return AppGlyphs.Settings; }
            if (commandId == AppCommandId.OpenAbout) { return AppGlyphs.Info; }
            return AppGlyphs.Exit;
        }

        private Button BuildCloseButton()
        {
            var closeButton = BuildHeaderButton(AppGlyphs.Close, Localizer.Get("close_flyout"), RequestClose);
            closeButton.Tag = "Close";
            closeButton.Click += OnCloseFlyout;
            return closeButton;
        }

        private void OnCloseFlyout(object sender, RoutedEventArgs e)
        {
            RequestClose();
        }

        private void OnPreviewKeyDown(object sender, KeyEventArgs e)
        {
            if (e.Key == Key.Escape && e.OriginalSource is TextBox)
            {
                return;
            }

            if (e.Key == Key.Escape)
            {
                e.Handled = true;
                if (CommandsExpanded)
                {
                    SetCommandsExpanded(false);
                    overflowButton.Focus();
                    return;
                }
                RequestClose();
            }
        }

        private void OnDeactivated(object sender, EventArgs e)
        {
            ScheduleDeactivatedClose();
        }

        internal void ScheduleDeactivatedClose()
        {
            if (closeRequested || windowClosing)
            {
                return;
            }

            deactivationCloseGeneration += 1;
            scheduledDeactivationCloseGeneration = deactivationCloseGeneration;
            HasPendingDeactivatedClose = true;
            deactivationCloseTimer.Stop();
            deactivationCloseTimer.Start();
        }

        internal void CancelPendingDeactivatedClose()
        {
            deactivationCloseGeneration += 1;
            HasPendingDeactivatedClose = false;
            deactivationCloseTimer.Stop();
        }

        private void OnDeactivationCloseTimerTick(object sender, EventArgs e)
        {
            deactivationCloseTimer.Stop();
            var request = scheduledDeactivationCloseGeneration;
            if (!HasPendingDeactivatedClose ||
                request != deactivationCloseGeneration ||
                closeRequested ||
                windowClosing)
            {
                return;
            }

            HasPendingDeactivatedClose = false;
            RequestClose();
        }

        private void RequestClose()
        {
            if (closeRequested || windowClosing)
            {
                return;
            }

            CancelPendingDeactivatedClose();
            closeRequested = true;
            Close();
        }

        private IntPtr WndProc(IntPtr hwnd, int msg, IntPtr wParam, IntPtr lParam, ref bool handled)
        {
            const int WM_KEYDOWN = 0x0100;
            const int WM_SYSKEYDOWN = 0x0104;
            const int WM_SIZE = 0x0005;
            const int WM_DPICHANGED = 0x02E0;
            const int VK_ESCAPE = 0x1B;

            if ((msg == WM_KEYDOWN || msg == WM_SYSKEYDOWN) && wParam.ToInt32() == VK_ESCAPE)
            {
                handled = true;
                if (CommandsExpanded)
                {
                    SetCommandsExpanded(false);
                    overflowButton.Focus();
                    return IntPtr.Zero;
                }
                RequestClose();
            }

            if (msg == WM_SIZE || msg == WM_DPICHANGED)
            {
                PlaceNearWorkAreaCorner();
            }

            return IntPtr.Zero;
        }

        private void OnRefreshTimerTick(object sender, EventArgs e)
        {
            if (!IsVisible || rows.Values.Any(delegate(BrightnessRow row) { return row.IsInteracting; }))
            {
                return;
            }

            BeginLoadMonitors();
        }

        private void BeginLoadMonitors()
        {
            if (monitorLoadInProgress)
            {
                return;
            }

            monitorLoadInProgress = true;
            var generation = ++monitorLoadGeneration;
            var cachedSnapshot = snapshotService.LastSuccessfulSnapshot;
            if (rows.Count == 0 && cachedSnapshot != null)
            {
                ApplySnapshot(
                    cachedSnapshot,
                    snapshotService.LastSuccessfulGeneration);
            }

            if (rows.Count == 0)
            {
                ShowInitialLoadingState();
            }

            SetHeaderRefreshState(true, null);
            PlaceNearWorkAreaCorner();

            snapshotService.RefreshAsync().ContinueWith(delegate(Task<MonitorSnapshotResult> task)
            {
                Dispatcher.BeginInvoke(new Action(delegate
                {
                    ApplyMonitorLoadResult(generation, task);
                }), DispatcherPriority.Background);
            });
        }

        private void ApplyMonitorLoadResult(int generation, Task<MonitorSnapshotResult> task)
        {
            if (windowClosing || closeRequested)
            {
                return;
            }

            if (generation != monitorLoadGeneration)
            {
                return;
            }

            monitorLoadInProgress = false;
            MonitorSnapshotResult result;
            try
            {
                result = task.Result;
            }
            catch (Exception ex)
            {
                Logger.Log("Tray monitor load failed: " + ex);
                HandleRefreshFailure(Localizer.Get("enumeration_failed"), LoadErrorState());
                return;
            }

            if (result.TimedOut)
            {
                SeedCachedSnapshotIfEmpty(result);
                HandleRefreshFailure(Localizer.Get("monitor_load_timeout"), TimeoutState());
                return;
            }

            if (result.Error != null)
            {
                Logger.Log("Tray monitor load failed: " + result.Error);
                SeedCachedSnapshotIfEmpty(result);
                HandleRefreshFailure(Localizer.Get("enumeration_failed"), LoadErrorState());
                return;
            }

            if (result.Snapshot == null)
            {
                HandleRefreshFailure(Localizer.Get("enumeration_failed"), LoadErrorState());
                return;
            }

            ApplySnapshot(result.Snapshot, result.Generation);
            SetHeaderRefreshState(false,
                Localizer.Format("quick_status_ready", rows.Count, result.Snapshot.Monitors.Count));
            PlaceNearWorkAreaCorner();
        }

        private void SeedCachedSnapshotIfEmpty(MonitorSnapshotResult result)
        {
            if (rows.Count != 0 || !result.HasCachedSnapshot || result.Snapshot == null)
            {
                return;
            }

            ApplySnapshot(result.Snapshot, result.Generation);
        }

        private void ApplySnapshot(
            MonitorSnapshot snapshot,
            long generation)
        {
            if (snapshot == null || generation < mountedGeneration)
            {
                return;
            }

            var monitors = snapshot.Monitors;
            if (generation == mountedGeneration &&
                monitors.Count < mountedMonitorCount)
            {
                return;
            }

            ReconcileMonitorRows(
                monitors,
                snapshot.Inventory,
                snapshot.ReconciliationNamespace);
            mountedGeneration = generation;
            mountedMonitorCount = monitors.Count;
        }

        private void OnSnapshotImproved(
            object sender,
            MonitorSnapshotAvailableEventArgs args)
        {
            if (windowClosing || closeRequested || args == null ||
                args.Snapshot == null || Dispatcher.HasShutdownStarted)
            {
                return;
            }

            Dispatcher.BeginInvoke(new Action(delegate
            {
                if (windowClosing || closeRequested ||
                    args.Generation < mountedGeneration)
                {
                    return;
                }

                ApplySnapshot(args.Snapshot, args.Generation);
                SetHeaderRefreshState(
                    false,
                    Localizer.Format(
                        "quick_status_ready",
                        rows.Count,
                        args.Snapshot.Monitors.Count));
                PlaceNearWorkAreaCorner();
            }), DispatcherPriority.Background);
        }

        private void HandleRefreshFailure(string compactStatus, UIElement emptyState)
        {
            if (rows.Count > 0)
            {
                SetHeaderRefreshState(false, compactStatus);
            }
            else
            {
                ShowSingleState(emptyState);
                SetHeaderRefreshState(false, compactStatus);
            }

            PlaceNearWorkAreaCorner();
        }

        private void ReconcileMonitorRows(
            List<MonitorInfo> monitors,
            List<MonitorInterop.DisplayInventoryItem> displayInventory,
            long reconciliationNamespace)
        {
            var controllable = SelectControllableMonitors(monitors, displayInventory);
            trayWriteState.SetControllableCount(controllable.Count);
            var nextRows = new Dictionary<string, BrightnessRow>(StringComparer.OrdinalIgnoreCase);
            var deviceKeys = BrightnessRow.CreateReconciliationDeviceKeys(
                controllable, reconciliationNamespace);

            for (var monitorIndex = 0; monitorIndex < controllable.Count; monitorIndex += 1)
            {
                var monitor = controllable[monitorIndex];
                var deviceKey = deviceKeys[monitorIndex];

                BrightnessRow row;
                if (rows.TryGetValue(deviceKey, out row))
                {
                    row.UpdateSnapshot(monitor);
                }
                else
                {
                    row = new BrightnessRow(monitor, theme, commandScheduler, deviceKey,
                        settings.QuickBrightnessPresets,
                        monitorControlWriter,
                        trayWriteState);
                }

                nextRows.Add(row.DeviceKey, row);
            }

            foreach (var existing in rows)
            {
                if (!nextRows.ContainsKey(existing.Key))
                {
                    existing.Value.Dispose();
                    listPanel.Children.Remove(existing.Value.Element);
                }
            }

            rows.Clear();
            foreach (var row in nextRows)
            {
                rows.Add(row.Key, row.Value);
            }

            for (var index = listPanel.Children.Count - 1; index >= 0; index -= 1)
            {
                var child = listPanel.Children[index];
                if (!rows.Values.Any(delegate(BrightnessRow row) { return object.ReferenceEquals(row.Element, child); }))
                {
                    listPanel.Children.RemoveAt(index);
                }
            }

            if (rows.Count == 0)
            {
                listPanel.Children.Add(EmptyState());
                SetHeaderRefreshState(false, Localizer.Get("tray_empty"));
                return;
            }

            for (var index = 0; index < deviceKeys.Count; index += 1)
            {
                WpfPanelChildOrder.Place(
                    listPanel,
                    nextRows[deviceKeys[index]].Element,
                    index);
            }
        }

        private void ShowInitialLoadingState()
        {
            if (rows.Count != 0)
            {
                return;
            }

            listPanel.Children.Clear();
            listPanel.Children.Add(LoadingState());
        }

        private void ShowSingleState(UIElement state)
        {
            if (rows.Count != 0)
            {
                return;
            }

            listPanel.Children.Clear();
            listPanel.Children.Add(state);
            PlaceNearWorkAreaCorner();
        }

        private void SetHeaderRefreshState(bool refreshing, string message)
        {
            if (statusText == null)
            {
                return;
            }

            statusText.Text = string.IsNullOrWhiteSpace(message)
                ? (refreshing ? Localizer.Get("loading_displays") : string.Empty)
                : message;
            AutomationProperties.SetHelpText(statusText, statusText.Text);
            AutomationProperties.SetItemStatus(statusText, statusText.Text);
            PlaceNearWorkAreaCorner();
        }

        private UIElement EmptyState()
        {
            return BuildStatePanel(Localizer.Get("tray_empty"), Localizer.Get("no_controllable_detail"), true);
        }

        private UIElement LoadingState()
        {
            var skeleton = new Border
            {
                HorizontalAlignment = HorizontalAlignment.Stretch,
                Padding = new Thickness(12, 16, 12, 16),
                BorderBrush = theme.GlassEdgeBrush,
                BorderThickness = new Thickness(0, 1, 0, 1),
                Background = Theme.TransparentBrush(),
                Child = Theme.BuildMonitorSkeleton(true)
            };
            return skeleton;
        }

        private UIElement TimeoutState()
        {
            return BuildStatePanel(Localizer.Get("monitor_load_timeout"), string.Empty, true);
        }

        private UIElement LoadErrorState()
        {
            return BuildStatePanel(Localizer.Get("enumeration_failed"), string.Empty, true);
        }

        private UIElement BuildStatePanel(string title, string detail, bool canRetry)
        {
            var panel = new StackPanel
            {
                Margin = new Thickness(0, 14, 0, 12),
                HorizontalAlignment = HorizontalAlignment.Center,
                MaxWidth = 280
            };

            var titleBlock = Theme.BuildSectionTitle(title);
            titleBlock.TextAlignment = TextAlignment.Center;
            panel.Children.Add(titleBlock);

            var helper = Theme.BuildHelperText(detail);
            helper.Margin = new Thickness(0, 4, 0, canRetry ? 10 : 0);
            helper.TextAlignment = TextAlignment.Center;
            helper.Visibility = string.IsNullOrWhiteSpace(detail) ? Visibility.Collapsed : Visibility.Visible;
            panel.Children.Add(helper);

            if (canRetry)
            {
                var retryButton = Theme.BuildSecondaryButton(Localizer.Get("retry"));
                retryButton.HorizontalAlignment = HorizontalAlignment.Center;
                retryButton.Click += delegate { BeginLoadMonitors(); };
                panel.Children.Add(retryButton);
            }

            return panel;
        }

        private void PlaceNearWorkAreaCorner()
        {
            placementScheduler.Request();
        }

        private void PlaceBeforeFirstShow()
        {
            var content = Content as FrameworkElement;
            var width = Width > 0 ? Width : 392;
            var availableHeight = double.IsInfinity(MaxHeight)
                ? windowAdapter.WorkArea.Height
                : MaxHeight;
            if (content != null)
            {
                content.Measure(new Size(width, availableHeight));
            }

            var desiredHeight = content == null
                ? 1
                : content.DesiredSize.Height;
            if (!double.IsInfinity(MaxHeight))
            {
                desiredHeight = Math.Min(desiredHeight, MaxHeight);
            }

            windowAdapter.Place(
                this,
                windowAdapter.WorkArea,
                new Size(width, Math.Max(1, desiredHeight)));
        }

        private RenderPlacementInputs CapturePlacementInputs()
        {
            var width = ActualWidth > 0
                ? ActualWidth
                : (Width > 0 ? Width : DesiredSize.Width);
            var height = ActualHeight > 0
                ? ActualHeight
                : (Height > 0 ? Height : DesiredSize.Height);
            return new RenderPlacementInputs(
                windowAdapter.Handle,
                new Size(
                    Math.Max(1, width),
                    Math.Max(1, height)),
                windowAdapter.TransformToDevice,
                windowAdapter.WorkArea);
        }

        private void ApplyChromeAndPlacement(
            RenderPlacementInputs inputs)
        {
            roundedWindowController.Apply(
                inputs.Handle,
                inputs.DipSize,
                inputs.ToDevice,
                Theme.WindowRadius().TopLeft);
            windowAdapter.Place(
                this,
                inputs.WorkArea,
                inputs.DipSize);
        }

        private static List<MonitorInfo> SelectControllableMonitors(List<MonitorInfo> monitors, List<MonitorInterop.DisplayInventoryItem> inventory)
        {
            var controllable = monitors
                .Where(delegate(MonitorInfo monitor) { return monitor.CanControl; })
                .ToList();

            if (controllable.Count == 0)
            {
                return controllable;
            }

            var primary = inventory.FirstOrDefault(delegate(MonitorInterop.DisplayInventoryItem item) { return item.IsPrimary; });
            return controllable
                .OrderBy(delegate(MonitorInfo monitor)
                {
                    return primary != null && string.Equals(monitor.Id, primary.DeviceName, StringComparison.OrdinalIgnoreCase) ? 0 : 1;
                })
                .ThenBy(delegate(MonitorInfo monitor)
                {
                    return monitor.Source == MonitorSource.External ? 0 : 1;
                })
                .ThenBy(delegate(MonitorInfo monitor)
                {
                    return monitor.Name;
                })
                .ToList();
        }

    }

    internal sealed class WinTheme
    {
        private WinTheme()
        {
        }

        internal bool IsDark { get; private set; }
        internal Brush PanelBrush { get; private set; }
        internal Brush TextBrush { get; private set; }
        internal Brush MutedTextBrush { get; private set; }
        internal Brush ValueBrush { get; private set; }
        internal Brush AccentBrush { get; private set; }
        internal Brush TrackBrush { get; private set; }
        internal Brush HoverBrush { get; private set; }
        internal Color GlowColor { get; private set; }
        internal Brush GlassSurfaceBrush { get; private set; }
        internal Brush GlassEdgeBrush { get; private set; }

        internal static WinTheme Current()
        {
            var isDark = SystemTheme.IsDarkMode;

            return new WinTheme
            {
                IsDark = isDark,
                PanelBrush = Theme.SurfaceBrush(),
                TextBrush = Theme.TextBrush(),
                MutedTextBrush = Theme.MutedBrush(),
                ValueBrush = Theme.TextBrush(),
                AccentBrush = Theme.AccentBrush(),
                TrackBrush = Theme.SliderTrackBrush(),
                HoverBrush = Theme.HoverBrush(),
                GlowColor = Theme.Accent,
                GlassSurfaceBrush = Theme.CardBrush(),
                GlassEdgeBrush = Theme.BorderBrush()
            };
        }

        internal static Style BuildSliderStyle(WinTheme theme)
        {
            var style = new Style(typeof(Slider));
            style.Setters.Add(new Setter(Control.TemplateProperty, BuildSliderTemplate(theme)));
            style.Setters.Add(new Setter(Control.ForegroundProperty, theme.AccentBrush));
            style.Setters.Add(new Setter(Control.BackgroundProperty, theme.TrackBrush));
            return style;
        }

        private static ControlTemplate BuildSliderTemplate(WinTheme theme)
        {
            return Theme.BuildSliderTemplate(null, null, null);
        }
    }
}


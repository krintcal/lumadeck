using System;
using System.Collections.Generic;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;

namespace LumaDeckApp
{
    internal interface IFocusController
    {
        IInputElement FocusedElement { get; }
        bool Focus(IInputElement target);
    }

    internal sealed class KeyboardFocusController : IFocusController
    {
        public IInputElement FocusedElement
        {
            get { return Keyboard.FocusedElement; }
        }

        public bool Focus(IInputElement target)
        {
            var element = target as UIElement;
            if (element == null ||
                !element.IsEnabled ||
                !element.IsVisible ||
                !element.Focusable)
            {
                return false;
            }

            if (element.Focus())
            {
                return true;
            }

            return object.ReferenceEquals(
                Keyboard.Focus(target),
                target);
        }
    }

    internal sealed class ProductShellWindow : Window, IProductNavigator
    {
        private const int WmNcHitTest = 0x0084;
        private const int WmSize = 0x0005;
        private const int WmDpiChanged = 0x02E0;
        private const int HtClient = 1;
        private const int HtLeft = 10;
        private const int HtRight = 11;
        private const int HtTop = 12;
        private const int HtTopLeft = 13;
        private const int HtTopRight = 14;
        private const int HtBottom = 15;
        private const int HtBottomLeft = 16;
        private const int HtBottomRight = 17;
        private const double ResizeBorderThickness = 9;

        private readonly Dictionary<ProductPage, IProductPage> pages;
        private readonly ContentControl pageHost;
        private readonly Grid overlayHost;
        private readonly ColumnDefinition navigationColumn;
        private readonly Dictionary<ProductPage, Button> navigationButtons;
        private readonly Dictionary<ProductPage, TextBlock> navigationLabels;
        private readonly Dictionary<ProductPage, UIElement> navigationIcons;
        private readonly Dictionary<ProductPage, ToolTip> navigationToolTips;
        private readonly DisplaysPage displaysPage;
        private QuickBrightnessPage quickBrightnessPage;
        private SettingsPage settingsPage;
        private AboutPage aboutPage;
        private readonly AppCommandRegistry commands;
        private readonly Action<AppSettings> saveSettings;
        private readonly IWindowBackdropController backdropController;
        private readonly IFocusController focusController;
        private readonly RoundedWindowController roundedWindowController;
        private Border shellBorder;
        private Border navigationRail;
        private FrameworkElement titleBar;
        private AppSettings settings;
        private ProductPage activePage;
        private System.Windows.Interop.HwndSource hwndSource;
        private Border activeGuard;
        private Action pendingGuardAction;
        private bool pendingGuardFocusAfterContinuation;
        private Button guardSaveButton;
        private Button guardDiscardButton;
        private Button guardCancelButton;
        private bool allowClose;
        private bool pagesDisposed;
        private bool restoringWindowState;
        private int themeRefreshCount;
        private int hideCompletionCount;
        private bool navigationWasEnabled;
        private bool pageHostWasEnabled;
        private bool titleBarWasEnabled;
        private IInputElement previouslyFocusedElement;
        private IInputElement previouslyLogicalFocusedElement;
        private DispatcherOperation guardFocusOperation;
        private DispatcherOperation destinationFocusOperation;
        private DispatcherOperation iconLoadOperation;
        private DispatcherOperation roundedChromeOperation;
        private bool closingOrClosed;

        internal ProductShellWindow(
            AppSettings settings,
            MonitorSnapshotService snapshotService,
            MonitorCommandScheduler commandScheduler,
            AppCommandRegistry commands)
            : this(
                settings,
                snapshotService,
                commandScheduler,
                commands,
                null,
                null,
                null)
        {
        }

        internal ProductShellWindow(
            AppSettings settings,
            MonitorSnapshotService snapshotService,
            MonitorCommandScheduler commandScheduler,
            AppCommandRegistry commands,
            Action<AppSettings> saveSettings)
            : this(
                settings,
                snapshotService,
                commandScheduler,
                commands,
                saveSettings,
                null,
                null)
        {
        }

        internal ProductShellWindow(
            AppSettings settings,
            MonitorSnapshotService snapshotService,
            MonitorCommandScheduler commandScheduler,
            AppCommandRegistry commands,
            Action<AppSettings> saveSettings,
            IMonitorControlWriter monitorControlWriter)
            : this(
                settings,
                snapshotService,
                commandScheduler,
                commands,
                saveSettings,
                monitorControlWriter,
                null)
        {
        }

        internal ProductShellWindow(
            AppSettings settings,
            MonitorSnapshotService snapshotService,
            MonitorCommandScheduler commandScheduler,
            AppCommandRegistry commands,
            Action<AppSettings> saveSettings,
            IMonitorControlWriter monitorControlWriter,
            IWindowBackdropController backdropController)
            : this(
                settings,
                snapshotService,
                commandScheduler,
                commands,
                saveSettings,
                monitorControlWriter,
                backdropController,
                null)
        {
        }

        internal ProductShellWindow(
            AppSettings settings,
            MonitorSnapshotService snapshotService,
            MonitorCommandScheduler commandScheduler,
            AppCommandRegistry commands,
            Action<AppSettings> saveSettings,
            IMonitorControlWriter monitorControlWriter,
            IWindowBackdropController backdropController,
            IFocusController focusController)
            : this(
                settings,
                snapshotService,
                commandScheduler,
                commands,
                saveSettings,
                monitorControlWriter,
                backdropController,
                focusController,
                NullTrayWriteStateSink.Instance)
        {
        }

        internal ProductShellWindow(
            AppSettings settings,
            MonitorSnapshotService snapshotService,
            MonitorCommandScheduler commandScheduler,
            AppCommandRegistry commands,
            Action<AppSettings> saveSettings,
            IMonitorControlWriter monitorControlWriter,
            IWindowBackdropController backdropController,
            IFocusController focusController,
            ITrayWriteStateSink trayWriteState)
            : this(
                settings,
                snapshotService,
                commandScheduler,
                commands,
                saveSettings,
                monitorControlWriter,
                backdropController,
                focusController,
                trayWriteState,
                null)
        {
        }

        internal ProductShellWindow(
            AppSettings settings,
            MonitorSnapshotService snapshotService,
            MonitorCommandScheduler commandScheduler,
            AppCommandRegistry commands,
            Action<AppSettings> saveSettings,
            IMonitorControlWriter monitorControlWriter,
            IWindowBackdropController backdropController,
            IFocusController focusController,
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

            if (commands == null)
            {
                throw new ArgumentNullException("commands");
            }

            this.settings = (settings ?? AppSettings.CreateDefault()).Clone();
            MotionPolicy.ApplySettings(this.settings);
            TransparencyPolicy.ApplySettings(this.settings);
            this.commands = commands;
            this.saveSettings = saveSettings ?? SettingsService.Save;
            this.backdropController =
                backdropController ?? new WindowBackdropController();
            this.focusController =
                focusController ?? new KeyboardFocusController();
            roundedWindowController = new RoundedWindowController();
            pages = new Dictionary<ProductPage, IProductPage>();
            pageHost = new ContentControl
            {
                ClipToBounds = true
            };
            overlayHost = new Grid();
            navigationColumn =
                new ColumnDefinition { Width = new GridLength(154) };
            navigationButtons = new Dictionary<ProductPage, Button>();
            navigationLabels = new Dictionary<ProductPage, TextBlock>();
            navigationIcons = new Dictionary<ProductPage, UIElement>();
            navigationToolTips = new Dictionary<ProductPage, ToolTip>();

            displaysPage =
                new DisplaysPage(
                    this.settings,
                    snapshotService,
                    commandScheduler,
                    monitorControlWriter ?? new MonitorControlWriter(),
                    new WpfDisplayControlInteractionState(),
                    trayWriteState,
                    advancedCapabilitiesService);
            pages[ProductPage.Displays] = displaysPage;

            MinWidth = 640;
            MinHeight = 420;
            Width = 760;
            Height = 460;
            WindowStartupLocation = WindowStartupLocation.CenterScreen;
            WindowStyle = WindowStyle.None;
            ResizeMode = ResizeMode.CanResize;
            AllowsTransparency = false;
            BorderThickness = new Thickness(0);
            System.Windows.Shell.WindowChrome.SetWindowChrome(
                this,
                new System.Windows.Shell.WindowChrome
                {
                    CaptionHeight = 0,
                    ResizeBorderThickness =
                        new Thickness(ResizeBorderThickness),
                    GlassFrameThickness = new Thickness(0),
                    CornerRadius = new CornerRadius(0),
                    UseAeroCaptionButtons = false
                });
            Background = Theme.BgBrush();
            FontFamily = new FontFamily(
                "Segoe UI Variable Text, Microsoft YaHei UI, HarmonyOS Sans SC, MiSans, Segoe UI");
            ScheduleWindowIconLoad();
            Title = Localizer.Get("app_title");
            SnapsToDevicePixels = true;
            UseLayoutRounding = true;
            AutomationProperties.SetName(this, Title);

            Content = BuildShell();
            UpdateNavigationLayout(Width);
            SourceInitialized += OnSourceInitialized;
            SizeChanged += OnShellSizeChanged;
            StateChanged += OnStateChanged;
            Closing += OnClosing;
            Closed += OnClosed;
            KeyDown += OnWindowKeyDown;
            Theme.ThemeChanged += OnThemeChanged;

            TryShowPage(ProductPage.Displays);
        }

        internal event EventHandler MonitorRefreshSettled
        {
            add { displaysPage.MonitorRefreshSettled += value; }
            remove { displaysPage.MonitorRefreshSettled -= value; }
        }

        internal event Action<AppSettings> SettingsSaved;

        internal bool HasSettledMonitorRefresh
        {
            get { return displaysPage.HasSettledMonitorRefresh; }
        }

        internal bool IsMonitorRefreshPending
        {
            get { return displaysPage.IsMonitorRefreshPending; }
        }

        internal ProductPage ActivePage
        {
            get { return activePage; }
        }

        internal UIElement ActivePageContent
        {
            get { return pageHost.Content as UIElement; }
        }

        internal bool HasActiveDirtyGuard
        {
            get { return activeGuard != null; }
        }

        internal int ThemeRefreshCount
        {
            get { return themeRefreshCount; }
        }

        internal int HideCompletionCount
        {
            get { return hideCompletionCount; }
        }

        internal static bool IsPageImplemented(ProductPage page)
        {
            return page == ProductPage.Displays ||
                page == ProductPage.QuickBrightness ||
                page == ProductPage.Settings ||
                page == ProductPage.About;
        }

        public void Show(ProductPage page)
        {
            RequestPage(page);
        }

        internal void ShowPage(ProductPage page)
        {
            RequestPage(page);
        }

        internal void ApplyPreviewScale(int scalePercent)
        {
            var normalized =
                scalePercent == 150 || scalePercent == 200
                    ? scalePercent
                    : 100;
            var scale = normalized / 100.0;
            var content = Content as FrameworkElement;
            if (content != null)
            {
                content.LayoutTransform =
                    new ScaleTransform(scale, scale);
            }
            Width = 720 * scale;
            Height = 520 * scale;
        }

        internal bool RequestPage(ProductPage page)
        {
            EnsurePage(page);
            if (!pages.ContainsKey(page))
            {
                return false;
            }

            if (page == activePage)
            {
                return true;
            }

            return RequestLeave(
                delegate { TryShowPage(page); },
                true);
        }

        internal bool TryShowPage(ProductPage page)
        {
            EnsurePage(page);
            IProductPage target;
            if (!pages.TryGetValue(page, out target))
            {
                return false;
            }

            activePage = page;
            pageHost.Content = target.Element;
            WpfPageTransitionAdapter.Apply(
                target.Element as FrameworkElement,
                MotionPolicy.Current.AnimationsEnabled);
            target.OnActivated();
            UpdateNavigationSelection(page);
            return true;
        }

        internal void RefreshDisplays()
        {
            displaysPage.RefreshDisplays();
        }

        internal void UpdateSettings(AppSettings updatedSettings)
        {
            settings = (updatedSettings ?? AppSettings.CreateDefault()).Clone();
            displaysPage.UpdateSettings(settings);
            if (quickBrightnessPage != null)
            {
                quickBrightnessPage.UpdateSettings(settings);
            }
            if (settingsPage != null)
            {
                settingsPage.UpdateSettings(settings);
            }
            SystemTheme.ApplyPreference(settings.ThemePreference);
            MotionPolicy.ApplySettings(settings);
            TransparencyPolicy.ApplySettings(settings);
        }

        internal void AllowClose()
        {
            allowClose = true;
        }

        internal bool RequestExit(Action exitContinuation)
        {
            return RequestLeave(exitContinuation, false);
        }

        private UIElement BuildShell()
        {
            shellBorder = new Border
            {
                Background = Theme.BgBrush(),
                BorderBrush = Theme.BorderBrush(),
                BorderThickness = new Thickness(0),
                CornerRadius = new CornerRadius(0),
                ClipToBounds = true
            };
            KeyboardNavigation.SetTabNavigation(
                shellBorder, KeyboardNavigationMode.Cycle);

            var root = new Grid();
            root.RowDefinitions.Add(
                new RowDefinition { Height = new GridLength(40) });
            root.RowDefinitions.Add(new RowDefinition());
            shellBorder.Child = root;

            titleBar = Theme.BuildTitleBar(
                Localizer.Get("app_title"), this) as FrameworkElement;
            if (titleBar != null)
            {
                titleBar.Height = 40;
                titleBar.MouseLeftButtonDown += BeginWindowDrag;
                Grid.SetRow(titleBar, 0);
                root.Children.Add(titleBar);
            }

            var workspace = new Grid();
            workspace.ColumnDefinitions.Add(navigationColumn);
            workspace.ColumnDefinitions.Add(new ColumnDefinition());
            Grid.SetRow(workspace, 1);
            root.Children.Add(workspace);

            var navigation = BuildNavigation();
            Grid.SetColumn(navigation, 0);
            workspace.Children.Add(navigation);

            pageHost.Background = Theme.BgBrush();
            Grid.SetColumn(pageHost, 1);
            workspace.Children.Add(pageHost);

            overlayHost.Background = Brushes.Transparent;
            overlayHost.IsHitTestVisible = false;
            Grid.SetColumnSpan(overlayHost, 2);
            workspace.Children.Add(overlayHost);

            return shellBorder;
        }

        private UIElement BuildNavigation()
        {
            navigationRail = new Border
            {
                Background = Theme.SurfaceBrush(),
                BorderBrush = Theme.BorderBrush(),
                BorderThickness = new Thickness(0, 0, 1, 0),
                Padding = new Thickness(6, 8, 6, 8)
            };
            var stack = new StackPanel
            {
                Orientation = Orientation.Vertical
            };
            navigationRail.Child = stack;

            stack.Children.Add(CreateNavigationButton(
                ProductPage.Displays,
                AppGlyphs.Display,
                "displays_title"));
            stack.Children.Add(CreateNavigationButton(
                ProductPage.Settings,
                AppGlyphs.Settings,
                "settings"));
            stack.Children.Add(CreateNavigationButton(
                ProductPage.About,
                AppGlyphs.Info,
                "about"));

            return navigationRail;
        }

        private Button CreateNavigationButton(
            ProductPage page,
            string glyph,
            string labelKey)
        {
            var labelText = Localizer.Get(labelKey);
            var button = Theme.ActionButton(string.Empty, false);
            button.ClearValue(FrameworkElement.WidthProperty);
            button.Height = 38;
            button.HorizontalAlignment = HorizontalAlignment.Stretch;
            button.HorizontalContentAlignment = HorizontalAlignment.Stretch;
            button.Padding = new Thickness(0);
            button.Margin = new Thickness(0, 0, 0, 4);
            button.Background = Theme.TransparentBrush();
            button.BorderThickness = new Thickness(0);
            button.Template = Theme.BuildButtonTemplate(
                Theme.ContainerRadius().TopLeft);
            navigationToolTips.Add(
                page,
                Theme.AttachDismissableToolTip(button, labelText));
            button.IsEnabled = true;
            ToolTipService.SetShowOnDisabled(button, true);
            AutomationProperties.SetName(button, labelText);
            AutomationProperties.SetHelpText(button, Localizer.Get(labelKey));
            KeyboardNavigation.SetTabIndex(button, navigationButtons.Count);
            button.FocusVisualStyle = Theme.BuildFocusVisualStyle();

            var content = new Grid();
            content.ColumnDefinitions.Add(
                new ColumnDefinition { Width = new GridLength(38) });
            content.ColumnDefinitions.Add(new ColumnDefinition());

            var icon = AppGlyphs.BuildIcon(glyph, 16);
            icon.SetValue(TextBlock.ForegroundProperty, Theme.MutedBrush());
            content.Children.Add(icon);

            var label = new TextBlock
            {
                Text = labelText,
                FontSize = 13,
                FontWeight = FontWeights.Medium,
                Foreground = Theme.TextBrush(),
                VerticalAlignment = VerticalAlignment.Center,
                TextWrapping = TextWrapping.Wrap
            };
            Grid.SetColumn(label, 1);
            content.Children.Add(label);
            button.Content = content;
            button.Click += delegate
            {
                RequestPage(page);
            };

            navigationButtons.Add(page, button);
            navigationLabels.Add(page, label);
            navigationIcons.Add(page, icon);
            return button;
        }

        private void UpdateNavigationSelection(ProductPage page)
        {
            foreach (var pair in navigationButtons)
            {
                var selected = pair.Key == page ||
                    (page == ProductPage.QuickBrightness &&
                    pair.Key == ProductPage.Settings);
                pair.Value.Tag = selected ? "Selected" : "Normal";
                AutomationProperties.SetItemStatus(
                    pair.Value,
                    Localizer.Get(selected ? "selected" : "not_selected"));
                pair.Value.Background = selected
                    ? Theme.SelectedSurfaceBrush()
                    : Theme.TransparentBrush();
                navigationIcons[pair.Key].SetValue(
                    TextBlock.ForegroundProperty,
                    selected ? Theme.CommandAccentBrush() : Theme.MutedBrush());
            }
        }

        private void OnShellSizeChanged(
            object sender, SizeChangedEventArgs args)
        {
            UpdateNavigationLayout(ActualWidth);
            RequestRoundedWindowChrome();
        }

        internal void UpdateNavigationLayout(double availableWidth)
        {
            var compact = availableWidth < 720;
            navigationColumn.Width = compact
                ? new GridLength(56)
                : new GridLength(154);
            foreach (var pair in navigationLabels)
            {
                pair.Value.Visibility = compact
                    ? Visibility.Collapsed
                    : Visibility.Visible;
                var button = navigationButtons[pair.Key];
                var toolTip = navigationToolTips[pair.Key];
                if (!compact)
                {
                    toolTip.IsOpen = false;
                }
                button.ToolTip = compact ? toolTip : null;
            }
        }

        private void OnStateChanged(object sender, EventArgs args)
        {
            if (WindowState == WindowState.Minimized &&
                !restoringWindowState)
            {
                restoringWindowState = true;
                WindowState = WindowState.Normal;
                restoringWindowState = false;
                RequestHide();
            }

            ApplyRoundedWindowChrome();
        }

        private void OnSourceInitialized(object sender, EventArgs args)
        {
            hwndSource = PresentationSource.FromVisual(this)
                as System.Windows.Interop.HwndSource;
            if (hwndSource != null)
            {
                hwndSource.AddHook(WndProc);
            }

            ApplyBackdrop();
            ApplyRoundedWindowChrome();
        }

        private void OnClosing(
            object sender,
            System.ComponentModel.CancelEventArgs args)
        {
            if (!allowClose)
            {
                args.Cancel = true;
                RequestHide();
                return;
            }

            closingOrClosed = true;
            CancelPendingDestinationFocus();
            RemoveDirtyPageGuard(false);
            DisposePages();
        }

        private void OnClosed(object sender, EventArgs args)
        {
            closingOrClosed = true;
            if (iconLoadOperation != null &&
                iconLoadOperation.Status == DispatcherOperationStatus.Pending)
            {
                iconLoadOperation.Abort();
            }
            iconLoadOperation = null;
            if (roundedChromeOperation != null &&
                roundedChromeOperation.Status ==
                    DispatcherOperationStatus.Pending)
            {
                roundedChromeOperation.Abort();
            }
            roundedChromeOperation = null;
            CancelPendingGuardFocus();
            CancelPendingDestinationFocus();
            if (hwndSource != null)
            {
                hwndSource.RemoveHook(WndProc);
                hwndSource = null;
            }
            roundedWindowController.Dispose();

            SourceInitialized -= OnSourceInitialized;
            SizeChanged -= OnShellSizeChanged;
            StateChanged -= OnStateChanged;
            Closing -= OnClosing;
            Closed -= OnClosed;
            KeyDown -= OnWindowKeyDown;
            Theme.ThemeChanged -= OnThemeChanged;
        }

        private void ScheduleWindowIconLoad()
        {
            iconLoadOperation = Dispatcher.BeginInvoke(
                DispatcherPriority.Background,
                new Action(delegate
                {
                    iconLoadOperation = null;
                    if (!closingOrClosed)
                    {
                        Icon = AppIcons.LoadWindowIcon();
                    }
                }));
        }

        private void EnsurePage(ProductPage page)
        {
            if (pages.ContainsKey(page) || pagesDisposed)
            {
                return;
            }

            if (page == ProductPage.QuickBrightness)
            {
                quickBrightnessPage = new QuickBrightnessPage(
                    settings,
                    CommitQuickBrightnessSettings);
                quickBrightnessPage.SettingsSaved +=
                    OnQuickBrightnessSettingsSaved;
                pages[ProductPage.QuickBrightness] = quickBrightnessPage;
            }
            else if (page == ProductPage.Settings)
            {
                settingsPage = new SettingsPage(
                    settings,
                    CommitSettingsPageSettings);
                settingsPage.SettingsSaved += OnSettingsPageSaved;
                settingsPage.QuickPresetsRequested +=
                    OnQuickPresetsRequested;
                pages[ProductPage.Settings] = settingsPage;
            }
            else if (page == ProductPage.About)
            {
                aboutPage = new AboutPage(
                    commands,
                    ShowResetSettingsConfirmation);
                pages[ProductPage.About] = aboutPage;
            }
        }

        private void DisposePages()
        {
            if (pagesDisposed)
            {
                return;
            }

            pagesDisposed = true;
            if (quickBrightnessPage != null)
            {
                quickBrightnessPage.SettingsSaved -=
                    OnQuickBrightnessSettingsSaved;
            }
            if (settingsPage != null)
            {
                settingsPage.SettingsSaved -= OnSettingsPageSaved;
                settingsPage.QuickPresetsRequested -=
                    OnQuickPresetsRequested;
            }
            foreach (var page in pages.Values)
            {
                page.Dispose();
            }

            SettingsSaved = null;
        }

        private void OnQuickBrightnessSettingsSaved(AppSettings saved)
        {
            settings = (saved ?? AppSettings.CreateDefault()).Clone();
            displaysPage.UpdateSettings(settings);
            if (settingsPage != null && !settingsPage.IsDirty)
            {
                settingsPage.UpdateSettings(settings);
            }

            var handler = SettingsSaved;
            if (handler != null)
            {
                handler(settings.Clone());
            }
        }

        private void OnSettingsPageSaved(AppSettings saved)
        {
            settings = (saved ?? AppSettings.CreateDefault()).Clone();
            displaysPage.UpdateSettings(settings);
            if (quickBrightnessPage != null && !quickBrightnessPage.IsDirty)
            {
                quickBrightnessPage.UpdateSettings(settings);
            }
            ApplyBackdrop();

            var handler = SettingsSaved;
            if (handler != null)
            {
                handler(settings.Clone());
            }
        }

        private void OnQuickPresetsRequested()
        {
            RequestPage(ProductPage.QuickBrightness);
        }

        private void CommitQuickBrightnessSettings(AppSettings edited)
        {
            var merged = settings.Clone();
            merged.QuickBrightnessPresets =
                SettingsService.NormalizeQuickBrightnessPresets(
                    edited == null
                        ? null
                        : edited.QuickBrightnessPresets);
            saveSettings(merged);
            CopySettings(edited, merged);
            settings = merged.Clone();
        }

        private void CommitSettingsPageSettings(AppSettings edited)
        {
            var source = edited ?? AppSettings.CreateDefault();
            var merged = settings.Clone();
            merged.ShowStartupFlyout = source.ShowStartupFlyout;
            merged.RefreshIntervalSeconds = source.RefreshIntervalSeconds;
            merged.ThemePreference = source.ThemePreference;
            merged.EnableMotion = source.EnableMotion;
            merged.EnableTransparency = source.EnableTransparency;
            saveSettings(merged);
            CopySettings(edited, merged);
            settings = merged.Clone();
        }

        private static void CopySettings(
            AppSettings target,
            AppSettings source)
        {
            if (target == null || source == null)
            {
                return;
            }

            var copy = source.Clone();
            target.ShowStartupFlyout = copy.ShowStartupFlyout;
            target.RefreshIntervalSeconds = copy.RefreshIntervalSeconds;
            target.DefaultProfileKey = copy.DefaultProfileKey;
            target.ThemePreference = copy.ThemePreference;
            target.EnableMotion = copy.EnableMotion;
            target.EnableTransparency = copy.EnableTransparency;
            target.QuickBrightnessPresets =
                copy.QuickBrightnessPresets;
            target.Profiles = copy.Profiles;
        }

        private void OnWindowKeyDown(object sender, KeyEventArgs args)
        {
            if (args.Key == Key.Escape)
            {
                if (activeGuard != null)
                {
                    RemoveDirtyPageGuard();
                }
                else
                {
                    RequestHide();
                }
                args.Handled = true;
                return;
            }

            if (args.Key == Key.F5 ||
                (args.Key == Key.R &&
                (Keyboard.Modifiers & ModifierKeys.Control) ==
                    ModifierKeys.Control))
            {
                commands.Execute(AppCommandId.RefreshDisplays);
                args.Handled = true;
            }
        }

        private bool RequestLeave(
            Action action,
            bool focusAfterContinuation)
        {
            if (action == null)
            {
                return false;
            }

            IProductPage current;
            if (!pages.TryGetValue(activePage, out current) ||
                !current.IsDirty)
            {
                action();
                return true;
            }

            ShowDirtyPageGuard(
                current,
                action,
                focusAfterContinuation);
            return true;
        }

        private void RequestHide()
        {
            RequestLeave(
                delegate
                {
                    hideCompletionCount += 1;
                    Hide();
                },
                false);
        }

        private void ShowResetSettingsConfirmation(Action confirmed)
        {
            if (confirmed == null)
            {
                throw new ArgumentNullException("confirmed");
            }
            if (activeGuard != null)
            {
                return;
            }

            CancelPendingDestinationFocus();
            pendingGuardAction = null;
            pendingGuardFocusAfterContinuation = false;
            var content = new StackPanel
            {
                MinWidth = 360,
                MaxWidth = 520
            };
            content.Children.Add(new TextBlock
            {
                Text = Localizer.Get("restore_defaults_confirm"),
                Foreground = Theme.TextBrush(),
                FontSize = 15,
                FontWeight = FontWeights.SemiBold
            });
            content.Children.Add(new TextBlock
            {
                Text = Localizer.Get("restore_defaults_detail"),
                Foreground = Theme.MutedBrush(),
                FontSize = 12,
                TextWrapping = TextWrapping.Wrap,
                Margin = new Thickness(0, 6, 0, 16)
            });

            var actions = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                HorizontalAlignment = HorizontalAlignment.Right
            };
            guardCancelButton = BuildGuardButton(
                Theme.BuildSecondaryButton(Localizer.Get("cancel")),
                "cancel");
            guardDiscardButton = null;
            guardSaveButton = BuildGuardButton(
                Theme.BuildDangerButton(
                    Localizer.Get("restore_defaults")),
                "restore_defaults");
            KeyboardNavigation.SetTabIndex(guardCancelButton, 0);
            KeyboardNavigation.SetTabIndex(guardSaveButton, 1);
            guardCancelButton.Margin = new Thickness(0, 0, 8, 0);
            actions.Children.Add(guardCancelButton);
            actions.Children.Add(guardSaveButton);
            content.Children.Add(actions);

            activeGuard = new Border
            {
                Background = Theme.SurfaceBrush(),
                BorderBrush = Theme.BorderBrush(),
                BorderThickness = new Thickness(1),
                CornerRadius = Theme.ContainerRadius(),
                Padding = new Thickness(16),
                Child = content,
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center
            };
            AutomationProperties.SetName(
                activeGuard,
                Localizer.Get("restore_defaults_confirm"));
            AutomationProperties.SetHelpText(
                activeGuard,
                Localizer.Get("restore_defaults_detail"));
            AutomationProperties.SetLiveSetting(
                activeGuard,
                AutomationLiveSetting.Assertive);
            activeGuard.FocusVisualStyle = Theme.BuildFocusVisualStyle();
            KeyboardNavigation.SetTabNavigation(
                activeGuard,
                KeyboardNavigationMode.Cycle);
            KeyboardNavigation.SetControlTabNavigation(
                activeGuard,
                KeyboardNavigationMode.Cycle);
            FocusManager.SetIsFocusScope(activeGuard, true);
            overlayHost.Background = new SolidColorBrush(
                Color.FromArgb(72, 0, 0, 0));
            overlayHost.IsHitTestVisible = true;
            overlayHost.Children.Add(activeGuard);
            titleBarWasEnabled =
                titleBar == null || titleBar.IsEnabled;
            navigationWasEnabled = navigationRail.IsEnabled;
            pageHostWasEnabled = pageHost.IsEnabled;
            previouslyFocusedElement =
                focusController.FocusedElement;
            previouslyLogicalFocusedElement =
                FocusManager.GetFocusedElement(this);
            if (titleBar != null)
            {
                titleBar.IsEnabled = false;
            }
            navigationRail.IsEnabled = false;
            pageHost.IsEnabled = false;
            FocusManager.SetFocusedElement(
                activeGuard,
                guardCancelButton);
            ScheduleGuardFocus(activeGuard, guardCancelButton);

            guardCancelButton.Click += delegate
            {
                RemoveDirtyPageGuard();
            };
            guardSaveButton.Click += delegate
            {
                RemoveDirtyPageGuard();
                confirmed();
            };
        }

        private void ShowDirtyPageGuard(
            IProductPage current,
            Action requestedAction,
            bool focusAfterContinuation)
        {
            if (activeGuard != null)
            {
                pendingGuardAction = requestedAction;
                pendingGuardFocusAfterContinuation =
                    focusAfterContinuation;
                return;
            }

            pendingGuardAction = requestedAction;
            pendingGuardFocusAfterContinuation =
                focusAfterContinuation;
            CancelPendingDestinationFocus();
            var content = new StackPanel
            {
                MinWidth = 360,
                MaxWidth = 520
            };
            content.Children.Add(new TextBlock
            {
                Text = Localizer.Get("unsaved_changes_title"),
                Foreground = Theme.TextBrush(),
                FontSize = 15,
                FontWeight = FontWeights.SemiBold
            });
            content.Children.Add(new TextBlock
            {
                Text = Localizer.Get("unsaved_changes_detail"),
                Foreground = Theme.MutedBrush(),
                FontSize = 12,
                TextWrapping = TextWrapping.Wrap,
                Margin = new Thickness(0, 6, 0, 16)
            });

            var actions = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                HorizontalAlignment = HorizontalAlignment.Right
            };
            guardCancelButton = BuildGuardButton(
                Theme.BuildSecondaryButton(Localizer.Get("cancel")),
                "cancel");
            guardDiscardButton = BuildGuardButton(
                Theme.BuildSecondaryButton(Localizer.Get("discard")),
                "discard");
            guardSaveButton = BuildGuardButton(
                Theme.BuildPrimaryButton(Localizer.Get("save")),
                "save");
            KeyboardNavigation.SetTabIndex(guardCancelButton, 0);
            KeyboardNavigation.SetTabIndex(guardDiscardButton, 1);
            KeyboardNavigation.SetTabIndex(guardSaveButton, 2);
            guardCancelButton.Margin = new Thickness(0, 0, 8, 0);
            guardDiscardButton.Margin = new Thickness(0, 0, 8, 0);
            actions.Children.Add(guardCancelButton);
            actions.Children.Add(guardDiscardButton);
            actions.Children.Add(guardSaveButton);
            content.Children.Add(actions);

            activeGuard = new Border
            {
                Background = Theme.SurfaceBrush(),
                BorderBrush = Theme.BorderBrush(),
                BorderThickness = new Thickness(1),
                CornerRadius = Theme.ContainerRadius(),
                Padding = new Thickness(16),
                Child = content,
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center
            };
            AutomationProperties.SetName(
                activeGuard,
                Localizer.Get("unsaved_changes_title"));
            AutomationProperties.SetHelpText(
                activeGuard,
                Localizer.Get("unsaved_changes_detail"));
            AutomationProperties.SetLiveSetting(
                activeGuard,
                AutomationLiveSetting.Assertive);
            activeGuard.FocusVisualStyle = Theme.BuildFocusVisualStyle();
            KeyboardNavigation.SetTabNavigation(
                activeGuard,
                KeyboardNavigationMode.Cycle);
            KeyboardNavigation.SetControlTabNavigation(
                activeGuard,
                KeyboardNavigationMode.Cycle);
            FocusManager.SetIsFocusScope(activeGuard, true);
            overlayHost.Background = new SolidColorBrush(
                Color.FromArgb(72, 0, 0, 0));
            overlayHost.IsHitTestVisible = true;
            overlayHost.Children.Add(activeGuard);
            titleBarWasEnabled =
                titleBar == null || titleBar.IsEnabled;
            navigationWasEnabled = navigationRail.IsEnabled;
            pageHostWasEnabled = pageHost.IsEnabled;
            previouslyFocusedElement =
                focusController.FocusedElement;
            previouslyLogicalFocusedElement =
                FocusManager.GetFocusedElement(this);
            if (titleBar != null)
            {
                titleBar.IsEnabled = false;
            }
            navigationRail.IsEnabled = false;
            pageHost.IsEnabled = false;
            FocusManager.SetFocusedElement(
                activeGuard,
                guardSaveButton);
            ScheduleGuardFocus(activeGuard, guardSaveButton);

            guardCancelButton.Click += delegate
            {
                RemoveDirtyPageGuard();
            };
            guardDiscardButton.Click += delegate
            {
                current.Discard();
                var action = pendingGuardAction;
                var focusDestination =
                    pendingGuardFocusAfterContinuation;
                RemoveDirtyPageGuard(false);
                if (action != null)
                {
                    action();
                }
                if (focusDestination)
                {
                    ScheduleDestinationFocus();
                }
            };
            guardSaveButton.Click += delegate
            {
                current.Save();
                if (!current.IsDirty)
                {
                    var action = pendingGuardAction;
                    var focusDestination =
                        pendingGuardFocusAfterContinuation;
                    RemoveDirtyPageGuard(false);
                    if (action != null)
                    {
                        action();
                    }
                    if (focusDestination)
                    {
                        ScheduleDestinationFocus();
                    }
                }
            };
        }

        private static Button BuildGuardButton(
            Button button,
            string key)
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

        private void RemoveDirtyPageGuard()
        {
            RemoveDirtyPageGuard(true);
        }

        private void RemoveDirtyPageGuard(bool restoreKeyboardFocus)
        {
            if (activeGuard == null)
            {
                return;
            }

            CancelPendingGuardFocus();
            var keyboardTarget = previouslyFocusedElement;
            var logicalTarget = previouslyLogicalFocusedElement;
            overlayHost.Children.Remove(activeGuard);
            overlayHost.Background = Brushes.Transparent;
            overlayHost.IsHitTestVisible = false;
            if (titleBar != null)
            {
                titleBar.IsEnabled = titleBarWasEnabled;
            }
            navigationRail.IsEnabled = navigationWasEnabled;
            pageHost.IsEnabled = pageHostWasEnabled;
            activeGuard = null;
            pendingGuardAction = null;
            pendingGuardFocusAfterContinuation = false;
            guardSaveButton = null;
            guardDiscardButton = null;
            guardCancelButton = null;
            previouslyFocusedElement = null;
            previouslyLogicalFocusedElement = null;

            if (restoreKeyboardFocus &&
                !closingOrClosed &&
                !pagesDisposed)
            {
                var restored = focusController.Focus(keyboardTarget);
                var fallback = restored
                    ? keyboardTarget
                    : FindGuardFocusFallback();
                if (!restored && fallback != null)
                {
                    focusController.Focus(fallback);
                }
                FocusManager.SetFocusedElement(
                    this,
                    logicalTarget ?? fallback);
            }
        }

        private void ScheduleGuardFocus(
            Border guard,
            Button focusButton)
        {
            guardFocusOperation = Dispatcher.BeginInvoke(
                new Action(delegate
                {
                    guardFocusOperation = null;
                    var isCurrentGuardButton =
                        object.ReferenceEquals(
                            guardSaveButton,
                            focusButton) ||
                        object.ReferenceEquals(
                            guardDiscardButton,
                            focusButton) ||
                        object.ReferenceEquals(
                            guardCancelButton,
                            focusButton);
                    if (closingOrClosed ||
                        pagesDisposed ||
                        !object.ReferenceEquals(activeGuard, guard) ||
                        !isCurrentGuardButton)
                    {
                        return;
                    }

                    FocusManager.SetFocusedElement(
                        guard,
                        focusButton);
                    focusController.Focus(focusButton);
                }),
                DispatcherPriority.Input);
        }

        private void CancelPendingGuardFocus()
        {
            if (guardFocusOperation != null &&
                guardFocusOperation.Status ==
                    DispatcherOperationStatus.Pending)
            {
                guardFocusOperation.Abort();
            }
            guardFocusOperation = null;
        }

        private void ScheduleDestinationFocus()
        {
            CancelPendingDestinationFocus();
            var destinationPage = activePage;
            var destinationContent =
                pageHost.Content as DependencyObject;
            destinationFocusOperation = Dispatcher.BeginInvoke(
                new Action(delegate
                {
                    destinationFocusOperation = null;
                    if (closingOrClosed ||
                        pagesDisposed ||
                        activeGuard != null ||
                        activePage != destinationPage ||
                        !object.ReferenceEquals(
                            pageHost.Content,
                            destinationContent))
                    {
                        return;
                    }

                    var target =
                        FindFirstFocusable(destinationContent);
                    Button selectedNavigation;
                    navigationButtons.TryGetValue(
                        destinationPage,
                        out selectedNavigation);
                    if (target == null)
                    {
                        target = selectedNavigation;
                    }

                    var focused =
                        target != null &&
                        focusController.Focus(target);
                    if (!focused &&
                        selectedNavigation != null &&
                        !object.ReferenceEquals(
                            target,
                            selectedNavigation))
                    {
                        target = selectedNavigation;
                        focused = focusController.Focus(target);
                    }

                    if (focused)
                    {
                        FocusManager.SetFocusedElement(
                            this,
                            target);
                    }
                }),
                DispatcherPriority.Input);
        }

        private void CancelPendingDestinationFocus()
        {
            if (destinationFocusOperation != null &&
                destinationFocusOperation.Status ==
                    DispatcherOperationStatus.Pending)
            {
                destinationFocusOperation.Abort();
            }
            destinationFocusOperation = null;
        }

        private static IInputElement FindFirstFocusable(
            DependencyObject root)
        {
            if (root == null)
            {
                return null;
            }

            var element = root as UIElement;
            if (element != null &&
                element.IsEnabled &&
                element.Visibility == Visibility.Visible &&
                element.Focusable)
            {
                return element;
            }

            var count = 0;
            try
            {
                count = VisualTreeHelper.GetChildrenCount(root);
            }
            catch (InvalidOperationException)
            {
            }
            for (var index = 0; index < count; index++)
            {
                var candidate = FindFirstFocusable(
                    VisualTreeHelper.GetChild(root, index));
                if (candidate != null)
                {
                    return candidate;
                }
            }

            return null;
        }

        private IInputElement FindGuardFocusFallback()
        {
            Button navigation;
            if (navigationButtons.TryGetValue(
                activePage,
                out navigation) &&
                navigation.IsEnabled)
            {
                return navigation;
            }

            return pageHost.IsEnabled
                ? (IInputElement)pageHost
                : null;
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
            ApplyBackdrop();
        }

        private void ApplyBackdrop()
        {
            backdropController.Apply(
                this,
                BackdropKind.MainWindow,
                TransparencyPolicy.IsEnabled());
        }

        private void BeginWindowDrag(
            object sender, MouseButtonEventArgs args)
        {
            if (args.LeftButton != MouseButtonState.Pressed ||
                IsFromInteractiveElement(
                    args.OriginalSource as DependencyObject))
            {
                return;
            }

            if (args.ClickCount == 2)
            {
                WindowState = WindowState == WindowState.Maximized
                    ? WindowState.Normal
                    : WindowState.Maximized;
                return;
            }

            try
            {
                DragMove();
            }
            catch
            {
            }
        }

        private static bool IsFromInteractiveElement(
            DependencyObject source)
        {
            while (source != null)
            {
                if (source is ButtonBase ||
                    source is Slider ||
                    source is Thumb ||
                    source is ScrollBar ||
                    source is TextBoxBase ||
                    source is PasswordBox ||
                    source is ComboBox ||
                    source is ListBoxItem)
                {
                    return true;
                }

                source = VisualTreeHelper.GetParent(source);
            }

            return false;
        }

        private IntPtr WndProc(
            IntPtr hwnd,
            int msg,
            IntPtr wParam,
            IntPtr lParam,
            ref bool handled)
        {
            if (msg == WmSize || msg == WmDpiChanged)
            {
                RequestRoundedWindowChrome();
            }

            if (msg != WmNcHitTest || WindowState == WindowState.Maximized)
            {
                return IntPtr.Zero;
            }

            var point = PointFromScreen(new Point(
                GetSignedLowWord(lParam),
                GetSignedHighWord(lParam)));
            var left =
                point.X >= 0 && point.X <= ResizeBorderThickness;
            var right =
                point.X <= ActualWidth &&
                point.X >= ActualWidth - ResizeBorderThickness;
            var top =
                point.Y >= 0 && point.Y <= ResizeBorderThickness;
            var bottom =
                point.Y <= ActualHeight &&
                point.Y >= ActualHeight - ResizeBorderThickness;

            if (top && left)
            {
                handled = true;
                return new IntPtr(HtTopLeft);
            }

            if (top && right)
            {
                handled = true;
                return new IntPtr(HtTopRight);
            }

            if (bottom && left)
            {
                handled = true;
                return new IntPtr(HtBottomLeft);
            }

            if (bottom && right)
            {
                handled = true;
                return new IntPtr(HtBottomRight);
            }

            if (left)
            {
                handled = true;
                return new IntPtr(HtLeft);
            }

            if (right)
            {
                handled = true;
                return new IntPtr(HtRight);
            }

            if (top)
            {
                handled = true;
                return new IntPtr(HtTop);
            }

            if (bottom)
            {
                handled = true;
                return new IntPtr(HtBottom);
            }

            handled = false;
            return new IntPtr(HtClient);
        }

        private void RequestRoundedWindowChrome()
        {
            if (closingOrClosed ||
                roundedChromeOperation != null &&
                roundedChromeOperation.Status ==
                    DispatcherOperationStatus.Pending)
            {
                return;
            }

            roundedChromeOperation = Dispatcher.BeginInvoke(
                DispatcherPriority.Render,
                new Action(delegate
                {
                    roundedChromeOperation = null;
                    ApplyRoundedWindowChrome();
                }));
        }

        private void ApplyRoundedWindowChrome()
        {
            if (closingOrClosed || hwndSource == null)
            {
                return;
            }

            if (WindowState == WindowState.Maximized)
            {
                roundedWindowController.Clear(hwndSource.Handle);
                return;
            }

            var toDevice = hwndSource.CompositionTarget == null
                ? Matrix.Identity
                : hwndSource.CompositionTarget.TransformToDevice;
            roundedWindowController.Apply(
                hwndSource.Handle,
                new Size(
                    Math.Max(1, ActualWidth),
                    Math.Max(1, ActualHeight)),
                toDevice,
                Theme.WindowRadius().TopLeft);
        }

        private static int GetSignedLowWord(IntPtr value)
        {
            return (short)((long)value & 0xFFFF);
        }

        private static int GetSignedHighWord(IntPtr value)
        {
            return (short)(((long)value >> 16) & 0xFFFF);
        }
    }
}

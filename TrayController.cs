using System;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Effects;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Microsoft.Win32;
using Forms = System.Windows.Forms;
using Diagnostics = System.Diagnostics;

namespace LumaDeckApp
{
    internal interface ISystemPreferenceNotificationSource : IDisposable
    {
        event EventHandler PreferenceChanged;
    }

    internal sealed class SystemPreferenceNotificationSource :
        ISystemPreferenceNotificationSource
    {
        private bool disposed;

        internal SystemPreferenceNotificationSource()
        {
            SystemEvents.UserPreferenceChanged += OnUserPreferenceChanged;
        }

        public event EventHandler PreferenceChanged;

        private void OnUserPreferenceChanged(
            object sender,
            UserPreferenceChangedEventArgs args)
        {
            NotifyPreferenceChanged();
        }

        internal void NotifyPreferenceChanged()
        {
            if (disposed)
            {
                return;
            }

            var handler = PreferenceChanged;
            if (handler != null)
            {
                handler(this, EventArgs.Empty);
            }
        }

        public void Dispose()
        {
            if (disposed)
            {
                return;
            }

            disposed = true;
            SystemEvents.UserPreferenceChanged -= OnUserPreferenceChanged;
            PreferenceChanged = null;
        }
    }

    internal interface IProcessLauncher
    {
        void Open(string path);
    }

    internal sealed class ProcessLauncher : IProcessLauncher
    {
        public void Open(string path)
        {
            Diagnostics.Process.Start(path);
        }
    }

    internal static class NativeMethods
    {
        internal const int GWL_EXSTYLE = -20;
        internal const long WS_EX_TOOLWINDOW = 0x00000080L;
        internal const long WS_EX_APPWINDOW = 0x00040000L;

        [System.Runtime.InteropServices.DllImport("user32.dll", EntryPoint = "GetWindowLong")]
        private static extern int GetWindowLong32(IntPtr handle, int index);

        [System.Runtime.InteropServices.DllImport("user32.dll", EntryPoint = "SetWindowLong")]
        private static extern int SetWindowLong32(IntPtr handle, int index, int value);

        [System.Runtime.InteropServices.DllImport("user32.dll", EntryPoint = "GetWindowLongPtr")]
        private static extern IntPtr GetWindowLongPtr64(IntPtr handle, int index);

        [System.Runtime.InteropServices.DllImport("user32.dll", EntryPoint = "SetWindowLongPtr")]
        private static extern IntPtr SetWindowLongPtr64(IntPtr handle, int index, IntPtr value);

        internal static IntPtr GetWindowLongPtr(IntPtr handle, int index)
        {
            return IntPtr.Size == 8
                ? GetWindowLongPtr64(handle, index)
                : new IntPtr(GetWindowLong32(handle, index));
        }

        internal static IntPtr SetWindowLongPtr(IntPtr handle, int index, IntPtr value)
        {
            return IntPtr.Size == 8
                ? SetWindowLongPtr64(handle, index, value)
                : new IntPtr(SetWindowLong32(handle, index, value.ToInt32()));
        }
    }

    internal static class TrayPlacement
    {
        internal static void PlaceNearCursor(Window window)
        {
            var cursor = Forms.Cursor.Position;
            var work = Forms.Screen.FromPoint(cursor).WorkingArea;
            var desiredLeft = cursor.X - (window.ActualWidth / 2);
            var desiredTop = cursor.Y - window.ActualHeight - 12;

            if (desiredTop < work.Top + 8)
            {
                desiredTop = cursor.Y + 12;
            }

            window.Left = Clamp(desiredLeft, work.Left + 8, work.Right - window.ActualWidth - 8);
            window.Top = Clamp(desiredTop, work.Top + 8, work.Bottom - window.ActualHeight - 8);
        }

        internal static void PlaceNearPrimaryWorkAreaCorner(Window window)
        {
            var width = window.ActualWidth > 0 ? window.ActualWidth : window.Width;
            var height = window.ActualHeight > 0 ? window.ActualHeight : window.Height;

            PlaceNearPrimaryWorkAreaCorner(
                window,
                SystemParameters.WorkArea,
                new Size(width, height));
        }

        internal static void PlaceNearPrimaryWorkAreaCorner(
            Window window,
            Rect work,
            Size arrangedSize)
        {
            var width = arrangedSize.Width;
            var height = arrangedSize.Height;

            var left = Math.Max(work.Left + 8, work.Right - width - 10);
            var top = Math.Max(work.Top + 8, work.Bottom - height - 10);
            window.Left = left;
            window.Top = top;
        }

        private static double Clamp(double value, double minimum, double maximum)
        {
            if (maximum < minimum)
            {
                return minimum;
            }

            return Math.Max(minimum, Math.Min(maximum, value));
        }
    }

    internal sealed class TrayController : IDisposable, IProductNavigator, IDisplayRefreshTarget
    {
        private readonly Application app;
        private readonly AppCommandRegistry commands = new AppCommandRegistry();
        private readonly MonitorCommandScheduler commandScheduler;
        private readonly MonitorSnapshotService snapshotService;
        private readonly MonitorAdvancedCapabilitiesService
            advancedCapabilitiesService;
        private readonly Action<AppSettings> saveSettings;
        private readonly IMonitorControlWriter monitorControlWriter;
        private readonly IClipboardSink clipboardSink;
        private readonly IProcessLauncher processLauncher;
        private readonly Action shutdownApplication;
        private readonly IWindowBackdropController backdropController;
        private readonly Func<SystemThemeValues> readSystemTheme;
        private readonly ISystemPreferenceNotificationSource
            systemPreferenceNotifications;
        private readonly ITrayIconHost notifyIcon;
        private readonly TrayIconStateController trayIconState;
        private AppSettings settings;
        private TrayFlyoutWindow flyout;
        private ProductShellWindow productWindow;
        private int settingsUpdateCount;
        private bool disposed;
        private bool exitCompleted;

        internal TrayController(Application app)
            : this(app, true)
        {
        }

        internal TrayController(Application app, bool showNotifyIcon)
            : this(
                app,
                showNotifyIcon,
                null,
                null,
                null,
                null,
                null)
        {
        }

        internal TrayController(
            Application app,
            bool showNotifyIcon,
            AppSettings initialSettings,
            MonitorSnapshotService snapshotService,
            MonitorCommandScheduler commandScheduler,
            Action<AppSettings> saveSettings,
            IMonitorControlWriter monitorControlWriter)
            : this(
                app,
                showNotifyIcon,
                initialSettings,
                snapshotService,
                commandScheduler,
                saveSettings,
                monitorControlWriter,
                new ClipboardSink(),
                null,
                null,
                null)
        {
        }

        internal TrayController(
            Application app,
            bool showNotifyIcon,
            AppSettings initialSettings,
            MonitorSnapshotService snapshotService,
            MonitorCommandScheduler commandScheduler,
            Action<AppSettings> saveSettings,
            IMonitorControlWriter monitorControlWriter,
            IClipboardSink clipboardSink)
            : this(
                app,
                showNotifyIcon,
                initialSettings,
                snapshotService,
                commandScheduler,
                saveSettings,
                monitorControlWriter,
                clipboardSink,
                null,
                null,
                null)
        {
        }

        internal TrayController(
            Application app,
            bool showNotifyIcon,
            AppSettings initialSettings,
            MonitorSnapshotService snapshotService,
            MonitorCommandScheduler commandScheduler,
            Action<AppSettings> saveSettings,
            IMonitorControlWriter monitorControlWriter,
            IClipboardSink clipboardSink,
            IProcessLauncher processLauncher,
            Action shutdownApplication,
            IWindowBackdropController backdropController)
            : this(
                app,
                showNotifyIcon,
                initialSettings,
                snapshotService,
                commandScheduler,
                saveSettings,
                monitorControlWriter,
                clipboardSink,
                processLauncher,
                shutdownApplication,
                backdropController,
                null)
        {
        }

        internal TrayController(
            Application app,
            bool showNotifyIcon,
            AppSettings initialSettings,
            MonitorSnapshotService snapshotService,
            MonitorCommandScheduler commandScheduler,
            Action<AppSettings> saveSettings,
            IMonitorControlWriter monitorControlWriter,
            IClipboardSink clipboardSink,
            IProcessLauncher processLauncher,
            Action shutdownApplication,
            IWindowBackdropController backdropController,
            Func<SystemThemeValues> readSystemTheme)
            : this(
                app,
                showNotifyIcon,
                initialSettings,
                snapshotService,
                commandScheduler,
                saveSettings,
                monitorControlWriter,
                clipboardSink,
                processLauncher,
                shutdownApplication,
                backdropController,
                readSystemTheme,
                null)
        {
        }

        internal TrayController(
            Application app,
            bool showNotifyIcon,
            AppSettings initialSettings,
            MonitorSnapshotService snapshotService,
            MonitorCommandScheduler commandScheduler,
            Action<AppSettings> saveSettings,
            IMonitorControlWriter monitorControlWriter,
            IClipboardSink clipboardSink,
            IProcessLauncher processLauncher,
            Action shutdownApplication,
            IWindowBackdropController backdropController,
            Func<SystemThemeValues> readSystemTheme,
            ISystemPreferenceNotificationSource
                systemPreferenceNotifications)
        {
            if (app == null)
            {
                throw new ArgumentNullException("app");
            }

            this.app = app;
            this.snapshotService =
                snapshotService ?? new MonitorSnapshotService();
            advancedCapabilitiesService =
                new MonitorAdvancedCapabilitiesService();
            this.commandScheduler =
                commandScheduler ?? new MonitorCommandScheduler();
            this.saveSettings = saveSettings ?? SettingsService.Save;
            this.monitorControlWriter =
                monitorControlWriter ?? new MonitorControlWriter();
            this.clipboardSink =
                clipboardSink ?? new ClipboardSink();
            this.processLauncher =
                processLauncher ?? new ProcessLauncher();
            this.shutdownApplication =
                shutdownApplication ?? app.Shutdown;
            this.backdropController =
                backdropController ?? new WindowBackdropController();
            this.readSystemTheme = readSystemTheme;
            this.systemPreferenceNotifications =
                systemPreferenceNotifications ??
                new SystemPreferenceNotificationSource();
            settings = initialSettings == null
                ? SettingsService.Load()
                : initialSettings.Clone();
            MotionPolicy.ApplySettings(settings);
            TransparencyPolicy.ApplySettings(settings);
            if (!SystemTheme.HasVisualModeOverride)
            {
                if (settings.ThemePreference == AppThemePreference.System &&
                    readSystemTheme != null)
                {
                    SystemTheme.RefreshPreference(
                        settings.ThemePreference,
                        readSystemTheme);
                }
                else
                {
                    SystemTheme.ApplyPreference(settings.ThemePreference);
                }
            }
            RegisterCommands();
            this.systemPreferenceNotifications.PreferenceChanged +=
                OnSystemPreferenceChanged;

            notifyIcon = showNotifyIcon
                ? (ITrayIconHost)new NotifyIconHost()
                : new HeadlessTrayIconHost();
            notifyIcon.Text =
                TrimNotifyText(Localizer.Get("tray_tooltip"));
            trayIconState = new TrayIconStateController(notifyIcon);
            notifyIcon.Visible = showNotifyIcon;
            notifyIcon.MouseDown += OnTrayMouseDown;
            notifyIcon.MouseClick += OnTrayMouseClick;
        }

        private void RegisterCommands()
        {
            commands.Register(AppCommandId.OpenPanel, "open_full_panel",
                delegate { OpenProductPage(ProductPage.Displays); });
            commands.Register(AppCommandId.RefreshDisplays, "refresh", RefreshDisplays);
            commands.Register(AppCommandId.OpenSettings, "settings",
                delegate { OpenProductPage(ProductPage.Settings); },
                delegate
                {
                    return IsProductPageAvailable(ProductPage.Settings);
                });
            commands.Register(AppCommandId.OpenAbout, "about",
                delegate { OpenProductPage(ProductPage.About); });
            commands.Register(
                AppCommandId.OpenDataLocation,
                "open_data_location",
                OpenDataLocation);
            commands.Register(
                AppCommandId.ResetSettings,
                "restore_defaults",
                ResetSettings);
            commands.Register(AppCommandId.OpenLogs, "open_log", OpenLog);
            commands.Register(
                AppCommandId.CopyDiagnostics,
                "copy_diagnostics",
                CopyDiagnostics);
            commands.Register(AppCommandId.Exit, "exit", Exit);
        }

        internal void ShowStartupFlyout()
        {
            if (!settings.ShowStartupFlyout)
            {
                return;
            }

            app.Dispatcher.BeginInvoke(new Action(ShowStartupFlyoutCore), DispatcherPriority.ApplicationIdle);
        }

        public void Dispose()
        {
            if (disposed)
            {
                return;
            }

            disposed = true;
            systemPreferenceNotifications.PreferenceChanged -=
                OnSystemPreferenceChanged;

            notifyIcon.MouseDown -= OnTrayMouseDown;
            notifyIcon.MouseClick -= OnTrayMouseClick;

            if (flyout != null)
            {
                flyout.Closed -= OnFlyoutClosed;
                flyout.Close();
                flyout = null;
            }

            if (productWindow != null)
            {
                productWindow.SettingsSaved -= OnProductSettingsSaved;
                productWindow.Closed -= OnProductWindowClosed;
                productWindow.AllowClose();
                productWindow.Close();
                productWindow = null;
            }

            notifyIcon.Visible = false;
            trayIconState.Dispose();
            notifyIcon.Dispose();
            commandScheduler.Dispose();
            systemPreferenceNotifications.Dispose();
        }

        private void OnTrayMouseDown(object sender, Forms.MouseEventArgs e)
        {
            if (e.Button != Forms.MouseButtons.Left &&
                e.Button != Forms.MouseButtons.Right)
            {
                return;
            }

            Dispatch(delegate
            {
                if (flyout != null)
                {
                    flyout.CancelPendingDeactivatedClose();
                }
            });
        }

        private void OnTrayMouseClick(object sender, Forms.MouseEventArgs e)
        {
            if (e.Button == Forms.MouseButtons.Left)
            {
                Dispatch(ToggleStatusFlyoutCore);
            }
            else if (e.Button == Forms.MouseButtons.Right)
            {
                Dispatch(delegate { ShowStatusFlyoutCore(true); });
            }
        }

        private static string TrimNotifyText(string text)
        {
            if (string.IsNullOrEmpty(text))
            {
                return "LumaDeck";
            }

            return text.Length <= 63 ? text : text.Substring(0, 63);
        }

        private void Dispatch(Action action)
        {
            app.Dispatcher.BeginInvoke(action);
        }

        internal void VerifyTrayCommandInvocation()
        {
            app.Dispatcher.BeginInvoke(new Action(delegate
            {
                try
                {
                    commands.Execute(AppCommandId.Exit);
                }
                catch (Exception ex)
                {
                    Logger.Log("Tray command invocation verification failed: " + ex);
                    Environment.ExitCode = 3;
                    Exit();
                }
            }), DispatcherPriority.ApplicationIdle);
        }

        internal void OpenSettingsForVerification()
        {
            app.Dispatcher.BeginInvoke(new Action(delegate
            {
                OpenProductPage(ProductPage.Settings);
                var verificationWindow = productWindow;
                if (verificationWindow == null)
                {
                    return;
                }
                var captureTimer = new DispatcherTimer
                {
                    Interval = TimeSpan.FromMilliseconds(700)
                };
                captureTimer.Tick += delegate
                {
                    captureTimer.Stop();
                    CaptureWindowForVerification(
                        verificationWindow, "visual-settings");
                };
                captureTimer.Start();
            }), DispatcherPriority.ApplicationIdle);
        }

        internal void OpenPanelForVerification()
        {
            app.Dispatcher.BeginInvoke(new Action(delegate
            {
                OpenPanel();
                if (productWindow != null)
                {
                    productWindow.Activate();
                    CapturePanelWhenRefreshSettles(productWindow);
                }
            }), DispatcherPriority.ApplicationIdle);
        }

        internal void OpenPageForVerification(
            ProductPage page,
            int scalePercent)
        {
            app.Dispatcher.BeginInvoke(new Action(delegate
            {
                if (!OpenProductPage(page) || productWindow == null)
                {
                    Environment.ExitCode = 2;
                    app.Shutdown(2);
                    return;
                }

                productWindow.ApplyPreviewScale(scalePercent);
            }), DispatcherPriority.ApplicationIdle);
        }

        internal void OpenFlyoutForVerification()
        {
            app.Dispatcher.BeginInvoke(new Action(delegate
            {
                ShowStatusFlyoutCore(false);
            }), DispatcherPriority.ApplicationIdle);
        }

        private void CapturePanelWhenRefreshSettles(ProductShellWindow targetPanel)
        {
            var completed = false;
            var safetyTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(8) };
            EventHandler refreshSettled = null;

            Action capture = delegate
            {
                if (completed)
                {
                    return;
                }

                completed = true;
                safetyTimer.Stop();
                targetPanel.MonitorRefreshSettled -= refreshSettled;
                CaptureWindowForVerification(targetPanel, "visual-panel");
            };

            refreshSettled = delegate
            {
                app.Dispatcher.BeginInvoke(capture, DispatcherPriority.ContextIdle);
            };

            safetyTimer.Tick += delegate
            {
                if (completed)
                {
                    return;
                }

                completed = true;
                safetyTimer.Stop();
                targetPanel.MonitorRefreshSettled -= refreshSettled;
                Logger.Log("Full-panel visual capture timed out before monitor refresh settled.");
                Environment.ExitCode = 10;
                Exit();
            };

            targetPanel.MonitorRefreshSettled += refreshSettled;
            safetyTimer.Start();
            if (targetPanel.HasSettledMonitorRefresh && !targetPanel.IsMonitorRefreshPending)
            {
                refreshSettled(targetPanel, EventArgs.Empty);
            }
        }

        private static void CaptureWindowForVerification(Window window, string fileStem)
        {
            try
            {
                window.UpdateLayout();
                var width = Math.Max(1, (int)Math.Ceiling(window.ActualWidth));
                var height = Math.Max(1, (int)Math.Ceiling(window.ActualHeight));
                var bitmap = new RenderTargetBitmap(width, height, 96, 96, PixelFormats.Pbgra32);
                bitmap.Render(window);

                var encoder = new PngBitmapEncoder();
                encoder.Frames.Add(BitmapFrame.Create(bitmap));
                var diagnostics = System.IO.Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "runtime", "diagnostics");
                System.IO.Directory.CreateDirectory(diagnostics);
                var fileName = fileStem + (SystemTheme.IsDarkMode ? "-dark.png" : ".png");
                using (var stream = System.IO.File.Create(System.IO.Path.Combine(diagnostics, fileName)))
                {
                    encoder.Save(stream);
                }
            }
            catch (Exception ex)
            {
                Logger.Log("Visual capture failed for " + fileStem + ": " + ex);
            }
        }

        private void ShowStartupFlyoutCore()
        {
            ShowStatusFlyoutCore(false);
        }

        private void ToggleStatusFlyoutCore()
        {
            if (flyout != null &&
                (flyout.IsVisible || flyout.HasPendingDeactivatedClose))
            {
                flyout.CancelPendingDeactivatedClose();
                flyout.Close();
                return;
            }

            ShowStatusFlyoutCore(false);
        }

        private void ShowStatusFlyoutCore(bool openCommands)
        {
            RefreshSystemThemeForReopen();
            EnsureFlyoutWindow();
            flyout.CancelPendingDeactivatedClose();
            flyout.ShowNearWorkAreaCorner(openCommands);
        }

        internal TrayFlyoutWindow EnsureFlyoutWindow()
        {
            if (flyout == null)
            {
                flyout = new TrayFlyoutWindow(
                    commands,
                    settings,
                    snapshotService,
                    commandScheduler,
                    monitorControlWriter,
                    trayIconState,
                    backdropController,
                    new WpfFlyoutEntranceAdapter());
                flyout.Closed += OnFlyoutClosed;
            }

            return flyout;
        }

        private bool OpenProductPage(ProductPage page)
        {
            if (!IsProductPageAvailable(page))
            {
                return false;
            }

            EnsureProductWindow();

            if (!productWindow.RequestPage(page))
            {
                return false;
            }

            if (flyout != null)
            {
                flyout.Close();
                flyout = null;
            }

            if (!productWindow.IsVisible)
            {
                productWindow.Show();
            }

            if (productWindow.WindowState == WindowState.Minimized)
            {
                productWindow.WindowState = WindowState.Normal;
            }

            productWindow.Activate();
            return true;
        }

        internal ProductShellWindow EnsureProductWindow()
        {
            RefreshSystemThemeForReopen();
            if (productWindow == null)
            {
                productWindow = new ProductShellWindow(
                    settings,
                    snapshotService,
                    commandScheduler,
                    commands,
                    saveSettings,
                    monitorControlWriter,
                    backdropController,
                    null,
                    trayIconState,
                    advancedCapabilitiesService);
                productWindow.SettingsSaved +=
                    OnProductSettingsSaved;
                productWindow.Closed += OnProductWindowClosed;
            }

            return productWindow;
        }

        private void RefreshSystemThemeForReopen()
        {
            if (readSystemTheme == null)
            {
                SystemTheme.RefreshPreference(settings.ThemePreference);
            }
            else
            {
                SystemTheme.RefreshPreference(
                    settings.ThemePreference,
                    readSystemTheme);
            }
        }

        private void OnSystemPreferenceChanged(
            object sender,
            EventArgs args)
        {
            if (disposed)
            {
                return;
            }

            if (app.Dispatcher.CheckAccess())
            {
                RefreshLiveSystemPreference();
            }
            else
            {
                app.Dispatcher.BeginInvoke(
                    new Action(RefreshLiveSystemPreference),
                    DispatcherPriority.Background);
            }
        }

        private void RefreshLiveSystemPreference()
        {
            if (disposed ||
                settings.ThemePreference != AppThemePreference.System)
            {
                return;
            }

            if (readSystemTheme == null)
            {
                SystemTheme.RefreshPreference(
                    AppThemePreference.System);
            }
            else
            {
                SystemTheme.RefreshPreference(
                    AppThemePreference.System,
                    readSystemTheme);
            }
        }

        private static bool IsProductPageAvailable(ProductPage page)
        {
            return ProductShellWindow.IsPageImplemented(page);
        }

        internal int SettingsUpdateCount
        {
            get { return settingsUpdateCount; }
        }

        internal void ApplyExternalSettings(AppSettings updatedSettings)
        {
            settingsUpdateCount += 1;
            settings =
                (updatedSettings ?? AppSettings.CreateDefault()).Clone();
            SystemTheme.ApplyPreference(settings.ThemePreference);
            MotionPolicy.ApplySettings(settings);
            TransparencyPolicy.ApplySettings(settings);
            if (productWindow != null)
            {
                productWindow.UpdateSettings(settings);
            }

            if (flyout != null)
            {
                flyout.UpdateSettings(settings);
            }
        }

        private void OnProductSettingsSaved(AppSettings updatedSettings)
        {
            settingsUpdateCount += 1;
            settings =
                (updatedSettings ?? AppSettings.CreateDefault()).Clone();
            MotionPolicy.ApplySettings(settings);
            TransparencyPolicy.ApplySettings(settings);
            if (flyout != null)
            {
                flyout.UpdateSettings(settings);
            }
        }

        private void OnFlyoutClosed(object sender, EventArgs args)
        {
            var closedFlyout = sender as TrayFlyoutWindow;
            if (closedFlyout != null)
            {
                closedFlyout.Closed -= OnFlyoutClosed;
            }

            if (object.ReferenceEquals(flyout, closedFlyout))
            {
                flyout = null;
            }
        }

        private void OnProductWindowClosed(object sender, EventArgs args)
        {
            var closedWindow = sender as ProductShellWindow;
            if (closedWindow != null)
            {
                closedWindow.SettingsSaved -= OnProductSettingsSaved;
                closedWindow.Closed -= OnProductWindowClosed;
            }

            if (object.ReferenceEquals(productWindow, closedWindow))
            {
                productWindow = null;
            }
        }

        private void RefreshDisplays()
        {
            if (flyout != null)
            {
                flyout.RefreshDisplays();
            }

            if (productWindow != null && productWindow.IsLoaded)
            {
                productWindow.RefreshDisplays();
            }
        }

        private void OpenPanel()
        {
            OpenProductPage(ProductPage.Displays);
        }

        private void Exit()
        {
            if (productWindow != null)
            {
                productWindow.RequestExit(CompleteExit);
                return;
            }

            CompleteExit();
        }

        internal void RequestExit()
        {
            if (!disposed)
            {
                Exit();
            }
        }

        private void CompleteExit()
        {
            if (exitCompleted)
            {
                return;
            }

            exitCompleted = true;
            Dispose();
            shutdownApplication();
        }

        private void OpenLog()
        {
            Logger.EnsureLogFile();
            processLauncher.Open(Logger.LogPath);
        }

        private void OpenDataLocation()
        {
            System.IO.Directory.CreateDirectory(SettingsService.SettingsDirectory);
            processLauncher.Open(SettingsService.SettingsDirectory);
        }

        private void ResetSettings()
        {
            var defaults = AppSettings.CreateDefault();
            saveSettings(defaults);
            ApplyExternalSettings(defaults);
        }

        private void CopyDiagnostics()
        {
            clipboardSink.SetText(DiagnosticSummary.Build(
                settings,
                snapshotService.LastSuccessfulSnapshot));
        }

        void IProductNavigator.Show(ProductPage page)
        {
            OpenProductPage(page);
        }

        void IDisplayRefreshTarget.RefreshDisplays()
        {
            RefreshDisplays();
        }
    }

}


using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows;
using System.Windows.Threading;

namespace LumaDeckApp
{
    internal static class ExitSignalClient
    {
        internal const string SignalName = "LumaDeckApp.ExitSignal";
        private const int RetryTimeoutMilliseconds = 1500;
        private const int RetryDelayMilliseconds = 25;

        internal static bool SignalExistingInstanceToExit()
        {
            return TrySignal(
                delegate { return EventWaitHandle.OpenExisting(SignalName); },
                delegate(EventWaitHandle signal) { signal.Set(); },
                delegate { return DateTime.UtcNow; },
                Thread.Sleep,
                RetryTimeoutMilliseconds,
                RetryDelayMilliseconds);
        }

        internal static bool TrySignal(
            Func<EventWaitHandle> openSignal,
            Action<EventWaitHandle> setSignal,
            Func<DateTime> utcNow,
            Action<int> sleep,
            int timeoutMilliseconds,
            int retryDelayMilliseconds)
        {
            if (openSignal == null)
            {
                throw new ArgumentNullException("openSignal");
            }
            if (setSignal == null)
            {
                throw new ArgumentNullException("setSignal");
            }
            if (utcNow == null)
            {
                throw new ArgumentNullException("utcNow");
            }
            if (sleep == null)
            {
                throw new ArgumentNullException("sleep");
            }
            if (timeoutMilliseconds < 0)
            {
                throw new ArgumentOutOfRangeException("timeoutMilliseconds");
            }
            if (retryDelayMilliseconds <= 0)
            {
                throw new ArgumentOutOfRangeException("retryDelayMilliseconds");
            }

            var deadline = utcNow().AddMilliseconds(timeoutMilliseconds);
            while (true)
            {
                try
                {
                    using (var signal = openSignal())
                    {
                        setSignal(signal);
                        return true;
                    }
                }
                catch (WaitHandleCannotBeOpenedException)
                {
                    var remaining = deadline - utcNow();
                    if (remaining <= TimeSpan.Zero)
                    {
                        return false;
                    }

                    sleep(Math.Min(
                        retryDelayMilliseconds,
                        Math.Max(1, (int)Math.Ceiling(remaining.TotalMilliseconds))));
                }
            }
        }
    }

    internal sealed class PreviewOptions
    {
        internal bool IsPreview { get; set; }
        internal bool IsFlyout { get; set; }
        internal ProductPage Page { get; set; }
        internal bool? DarkTheme { get; set; }
        internal int ScalePercent { get; set; }
    }

    internal sealed class PreviewSettingsScope : IDisposable
    {
        private const string SettingsRootVariable = "LUMADECK_SETTINGS_ROOT";
        private const string PreviewSettingsParentVariable =
            "LUMADECK_PREVIEW_SETTINGS_PARENT";
        private readonly string previousSettingsRoot;
        private readonly string previewSettingsRoot;
        private bool disposed;

        private PreviewSettingsScope()
        {
            previousSettingsRoot =
                Environment.GetEnvironmentVariable(SettingsRootVariable);
            var configuredParent = Environment.GetEnvironmentVariable(
                PreviewSettingsParentVariable);
            string previewSettingsParent;
            if (configuredParent == null)
            {
                previewSettingsParent = Path.Combine(
                    Path.GetTempPath(),
                    "LumaDeck",
                    "preview-settings");
            }
            else
            {
                if (string.IsNullOrWhiteSpace(configuredParent) ||
                    !Path.IsPathRooted(configuredParent))
                {
                    throw new InvalidOperationException(
                        PreviewSettingsParentVariable +
                        " must be an absolute path.");
                }

                previewSettingsParent = Path.GetFullPath(configuredParent);
            }

            previewSettingsRoot = Path.Combine(
                previewSettingsParent,
                Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(previewSettingsRoot);
            Environment.SetEnvironmentVariable(
                SettingsRootVariable,
                previewSettingsRoot);
        }

        internal string RootPath
        {
            get { return previewSettingsRoot; }
        }

        internal static PreviewSettingsScope Create()
        {
            return new PreviewSettingsScope();
        }

        public void Dispose()
        {
            if (disposed)
            {
                return;
            }

            disposed = true;
            Environment.SetEnvironmentVariable(
                SettingsRootVariable,
                previousSettingsRoot);
            if (Directory.Exists(previewSettingsRoot))
            {
                Directory.Delete(previewSettingsRoot, true);
            }
        }
    }

    internal sealed class ExitSignalListener : IDisposable
    {
        private const string ExitSignalName = ExitSignalClient.SignalName;
        private readonly EventWaitHandle signal;
        private readonly EventWaitHandle stop;
        private readonly Thread worker;
        private readonly Dispatcher dispatcher;
        private readonly Action requestExit;
        private readonly Action beforeDispatcherBeginInvoke;
        private int disposed;
        private int handlesDisposed;

        internal ExitSignalListener(Application app, Action requestExit)
            : this(app.Dispatcher, requestExit, null)
        {
        }

        internal ExitSignalListener(
            Dispatcher dispatcher,
            Action requestExit,
            Action beforeDispatcherBeginInvoke)
        {
            this.dispatcher = dispatcher;
            this.requestExit = requestExit;
            this.beforeDispatcherBeginInvoke = beforeDispatcherBeginInvoke;
            signal = new EventWaitHandle(
                false,
                EventResetMode.AutoReset,
                ExitSignalName);
            stop = new EventWaitHandle(false, EventResetMode.ManualReset);
            worker = new Thread(WaitForSignals)
            {
                IsBackground = true,
                Name = "LumaDeckExitSignal"
            };
            worker.Start();
        }

        public void Dispose()
        {
            if (Interlocked.Exchange(ref disposed, 1) != 0)
            {
                return;
            }

            stop.Set();
            if (dispatcher.CheckAccess())
            {
                ThreadPool.QueueUserWorkItem(delegate
                {
                    worker.Join();
                    DisposeHandles();
                });
                return;
            }

            worker.Join();
            DisposeHandles();
        }

        private void WaitForSignals()
        {
            while (!IsDisposed())
            {
                var result = WaitForSignalOrStop();
                if (result == 1 || IsDisposed())
                {
                    return;
                }

                if (!TryDispatchExit())
                {
                    return;
                }
            }
        }

        private bool TryDispatchExit()
        {
            if (IsDisposed() ||
                dispatcher.HasShutdownStarted ||
                dispatcher.HasShutdownFinished)
            {
                return false;
            }

            if (beforeDispatcherBeginInvoke != null)
            {
                beforeDispatcherBeginInvoke();
            }

            try
            {
                dispatcher.BeginInvoke(new Action(delegate
                {
                    if (IsDisposed())
                    {
                        return;
                    }

                    Logger.Log("Exit signal received.");
                    requestExit();
                }));
                return true;
            }
            catch (InvalidOperationException)
            {
                return false;
            }
        }

        private int WaitForSignalOrStop()
        {
            try
            {
                return WaitHandle.WaitAny(new WaitHandle[] { signal, stop });
            }
            catch (ObjectDisposedException)
            {
                return 1;
            }
        }

        private bool IsDisposed()
        {
            return Interlocked.CompareExchange(ref disposed, 0, 0) != 0;
        }

        private void DisposeHandles()
        {
            if (Interlocked.Exchange(ref handlesDisposed, 1) != 0)
            {
                return;
            }

            signal.Dispose();
            stop.Dispose();
        }
    }

    internal static class Program
    {
        private const string ProductName = "LumaDeck";
        private const string ProductVersion = "1.0.0";
        private const int AttachParentProcess = -1;
        private const int StdOutputHandle = -11;
        private const int VerificationFailureExitCode = 3;
        private static Mutex singleInstance;
        private static Application currentApplication;
        private static bool verificationMode;

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool AttachConsole(int dwProcessId);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool FreeConsole();

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern IntPtr GetStdHandle(int nStdHandle);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool WriteFile(IntPtr hFile, byte[] lpBuffer, int nNumberOfBytesToWrite, out int lpNumberOfBytesWritten, IntPtr lpOverlapped);

        [STAThread]
        private static void Main(string[] args)
        {
            AppDomain.CurrentDomain.UnhandledException += OnUnhandledException;
            PreviewSettingsScope previewSettingsScope = null;

            try
            {
                Logger.Initialize();
                Localizer.CurrentLanguage = AppState.DetectLanguage();
                SystemTheme.Initialize();
                PreviewOptions preview;
                string previewError;
                if (!TryParsePreviewArguments(
                    args, out preview, out previewError))
                {
                    WriteSupportOutput("lumadeck-help.txt", previewError);
                    WriteConsole(previewError);
                    Environment.ExitCode = 2;
                    Logger.Log("Invalid preview arguments: " + previewError);
                    return;
                }
                previewSettingsScope = CreatePreviewSettingsScope(preview);
                verificationMode =
                    IsVerificationMode(args) || preview.IsPreview;
                var versionRequested = HasArgument(args, "--version") || HasArgument(args, "/version");
                var helpRequested = HasArgument(args, "--help") || HasArgument(args, "/help") || HasArgument(args, "-h") || HasArgument(args, "/?");
                var exitRequested = HasArgument(args, "--exit") || HasArgument(args, "/exit");
                var selfCheckRequested = HasArgument(args, "--self-check") || HasArgument(args, "/self-check");
                var verifyTrayCommandsRequested =
                    HasArgument(args, "--verify-tray-commands") ||
                    HasArgument(args, "/verify-tray-commands") ||
                    HasArgument(args, "--verify-tray-menu") ||
                    HasArgument(args, "/verify-tray-menu");
                var verifyTrayFailStartupRequested =
                    HasArgument(args, "--verify-tray-fail-startup");
                var verifyTrayFailDispatcherRequested =
                    HasArgument(args, "--verify-tray-fail-dispatcher");
                var verifyTrayFailAppDomainRequested =
                    HasArgument(args, "--verify-tray-fail-appdomain");
                if (preview.DarkTheme.HasValue &&
                    !preview.DarkTheme.Value)
                {
                    SystemTheme.SetVisualModeOverride(false);
                }
                else if (preview.DarkTheme.HasValue &&
                    preview.DarkTheme.Value)
                {
                    SystemTheme.SetVisualModeOverride(true);
                }

                if (verifyTrayFailStartupRequested)
                {
                    throw new InvalidOperationException("Controlled startup verification failure.");
                }

                if (versionRequested)
                {
                    var versionText = ProductName + " " + ProductVersion;
                    WriteSupportOutput("lumadeck-version.txt", versionText);
                    WriteConsole(versionText);
                    Logger.Log("Version requested without launching GUI.");
                    return;
                }

                if (helpRequested)
                {
                    WriteHelp();
                    Logger.Log("Help requested without launching GUI.");
                    return;
                }

                if (selfCheckRequested)
                {
                    WriteSelfCheck();
                    Logger.Log("Self-check completed without launching GUI.");
                    return;
                }

                bool created;
                singleInstance = new Mutex(true, "LumaDeckApp.SingleInstance", out created);
                if (!created)
                {
                    if (exitRequested)
                    {
                        if (SignalExistingInstanceToExit())
                        {
                            Logger.Log("Exit signal sent to running LumaDeck instance.");
                        }
                        else
                        {
                            Environment.ExitCode = 3;
                            Logger.Log("Exit signal timed out before the running LumaDeck instance became ready.");
                        }
                    }
                    else if (verificationMode)
                    {
                        Environment.ExitCode = 2;
                        Logger.Log("Verification startup skipped because another LumaDeck instance is already running.");
                    }
                    else
                    {
                        Logger.Log("Startup skipped because another LumaDeck instance is already running.");
                    }

                    singleInstance.Dispose();
                    singleInstance = null;
                    return;
                }

                if (exitRequested)
                {
                    Logger.Log("Exit was requested but no running LumaDeck instance was found.");
                    return;
                }

                var app = new Application
                {
                    ShutdownMode = ShutdownMode.OnExplicitShutdown
                };
                Theme.InstallApplicationResources(app);
                currentApplication = app;
                app.DispatcherUnhandledException += OnDispatcherUnhandledException;
                WpfFirstFrameWarmup.Prepare();

                Logger.Log("Application startup in tray mode.");
                using (var tray = new TrayController(app, !verificationMode))
                using (var exitSignal = CreateExitSignal(
                    app,
                    tray.RequestExit))
                {
                    if (verifyTrayFailDispatcherRequested)
                    {
                        app.Dispatcher.BeginInvoke(new Action(delegate
                        {
                            throw new InvalidOperationException(
                                "Controlled dispatcher verification failure.");
                        }), System.Windows.Threading.DispatcherPriority.ApplicationIdle);
                    }
                    else if (verifyTrayFailAppDomainRequested)
                    {
                        app.Dispatcher.BeginInvoke(new Action(delegate
                        {
                            OnUnhandledException(
                                null,
                                new UnhandledExceptionEventArgs(
                                    new InvalidOperationException(
                                        "Controlled AppDomain verification failure."),
                                    false));
                        }), System.Windows.Threading.DispatcherPriority.ApplicationIdle);
                    }
                    else if (verifyTrayCommandsRequested)
                    {
                        tray.VerifyTrayCommandInvocation();
                    }
                    else if (preview.IsPreview)
                    {
                        if (preview.IsFlyout)
                        {
                            tray.OpenFlyoutForVerification();
                        }
                        else
                        {
                            tray.OpenPageForVerification(
                                preview.Page,
                                preview.ScalePercent);
                        }
                    }
                    else
                    {
                        tray.ShowStartupFlyout();
                    }

                    app.Run();
                }
            }
            catch (Exception ex)
            {
                Logger.Log("Startup failed: " + ex);
                if (verificationMode)
                {
                    Environment.ExitCode = VerificationFailureExitCode;
                    ShutdownVerificationApplication();
                    return;
                }

                DialogService.ShowError(Localizer.Get("startup_failed"), ex.ToString());
            }
            finally
            {
                currentApplication = null;
                if (singleInstance != null)
                {
                    singleInstance.ReleaseMutex();
                    singleInstance.Dispose();
                    singleInstance = null;
                }
                if (previewSettingsScope != null)
                {
                    previewSettingsScope.Dispose();
                }
            }
        }

        internal static PreviewSettingsScope CreatePreviewSettingsScope(
            PreviewOptions preview)
        {
            return preview != null && preview.IsPreview
                ? PreviewSettingsScope.Create()
                : null;
        }

        private static void OnUnhandledException(object sender, UnhandledExceptionEventArgs args)
        {
            Logger.Log("Unhandled exception: " + args.ExceptionObject);
            if (verificationMode)
            {
                Environment.ExitCode = VerificationFailureExitCode;
                ShutdownVerificationApplication();
                return;
            }

            DialogService.ShowError(Localizer.Get("unhandled_error"), Convert.ToString(args.ExceptionObject));
        }

        private static void OnDispatcherUnhandledException(object sender, System.Windows.Threading.DispatcherUnhandledExceptionEventArgs args)
        {
            Logger.Log("Dispatcher exception: " + args.Exception);
            if (verificationMode)
            {
                Environment.ExitCode = VerificationFailureExitCode;
                args.Handled = true;
                ShutdownVerificationApplication();
                return;
            }

            DialogService.ShowError(Localizer.Get("unhandled_error"), Convert.ToString(args.Exception));
            args.Handled = true;
        }

        private static bool IsVerificationMode(string[] args)
        {
            return
                HasArgument(args, "--verify-tray-commands") ||
                HasArgument(args, "/verify-tray-commands") ||
                HasArgument(args, "--verify-tray-menu") ||
                HasArgument(args, "/verify-tray-menu") ||
                HasArgument(args, "--verify-tray-fail-startup") ||
                HasArgument(args, "--verify-tray-fail-dispatcher") ||
                HasArgument(args, "--verify-tray-fail-appdomain");
        }

        internal static bool TryParsePreviewArguments(
            string[] args,
            out PreviewOptions options,
            out string error)
        {
            options = new PreviewOptions
            {
                Page = ProductPage.Displays,
                ScalePercent = 100
            };
            error = string.Empty;
            string pageValue = null;
            string scaleValue = null;
            var previewTargetSeen = false;
            var previewFlyout = false;
            var light = false;
            var dark = false;
            var themeCount = 0;

            for (var index = 0;
                args != null && index < args.Length;
                index += 1)
            {
                var arg = args[index] ?? string.Empty;
                if (string.Equals(
                    arg,
                    "--preview-settings",
                    StringComparison.OrdinalIgnoreCase) ||
                    string.Equals(
                        arg,
                        "/preview-settings",
                        StringComparison.OrdinalIgnoreCase))
                {
                    if (previewTargetSeen)
                    {
                        error = "Choose only one preview target.";
                        return false;
                    }
                    previewTargetSeen = true;
                    pageValue = "settings";
                    continue;
                }

                if (string.Equals(
                    arg,
                    "--preview-panel",
                    StringComparison.OrdinalIgnoreCase) ||
                    string.Equals(
                        arg,
                        "/preview-panel",
                        StringComparison.OrdinalIgnoreCase))
                {
                    if (previewTargetSeen)
                    {
                        error = "Choose only one preview target.";
                        return false;
                    }
                    previewTargetSeen = true;
                    pageValue = "displays";
                    continue;
                }

                if (string.Equals(
                    arg,
                    "--preview-flyout",
                    StringComparison.OrdinalIgnoreCase))
                {
                    if (previewTargetSeen)
                    {
                        error = "Choose only one preview target.";
                        return false;
                    }
                    previewTargetSeen = true;
                    previewFlyout = true;
                    continue;
                }

                if (string.Equals(
                    arg,
                    "--preview-page",
                    StringComparison.OrdinalIgnoreCase))
                {
                    if (previewTargetSeen ||
                        index + 1 >= args.Length)
                    {
                        error = previewTargetSeen
                            ? "Choose only one preview target."
                            : "--preview-page requires displays, quick, settings, or about.";
                        return false;
                    }
                    previewTargetSeen = true;
                    pageValue = args[index + 1];
                    index += 1;
                    continue;
                }

                if (string.Equals(
                    arg,
                    "--visual-theme-light",
                    StringComparison.OrdinalIgnoreCase))
                {
                    themeCount += 1;
                    if (themeCount > 1)
                    {
                        error = "Choose only one visual verification theme.";
                        return false;
                    }
                    light = true;
                    continue;
                }

                if (string.Equals(
                    arg,
                    "--visual-theme-dark",
                    StringComparison.OrdinalIgnoreCase))
                {
                    themeCount += 1;
                    if (themeCount > 1)
                    {
                        error = "Choose only one visual verification theme.";
                        return false;
                    }
                    dark = true;
                    continue;
                }

                if (string.Equals(
                    arg,
                    "--visual-scale",
                    StringComparison.OrdinalIgnoreCase))
                {
                    if (scaleValue != null ||
                        index + 1 >= args.Length)
                    {
                        error = scaleValue != null
                            ? "Choose only one visual scale."
                            : "--visual-scale requires 100, 150, or 200.";
                        return false;
                    }
                    scaleValue = args[index + 1];
                    index += 1;
                    continue;
                }

                if (arg.StartsWith(
                        "--preview-",
                        StringComparison.OrdinalIgnoreCase) ||
                    arg.StartsWith(
                        "--visual-",
                        StringComparison.OrdinalIgnoreCase))
                {
                    error = "Unknown or malformed preview argument: " + arg;
                    return false;
                }
            }

            if (light && dark)
            {
                error =
                    "Choose only one visual verification theme: " +
                    "--visual-theme-light or --visual-theme-dark.";
                return false;
            }

            options.IsPreview = previewTargetSeen;
            options.IsFlyout = previewFlyout;
            if (!options.IsPreview && (light || dark || scaleValue != null))
            {
                error =
                    "Visual theme and scale arguments require " +
                    "--preview-page or --preview-flyout.";
                return false;
            }
            if (previewFlyout && scaleValue != null)
            {
                error = "--visual-scale is supported only with --preview-page.";
                return false;
            }

            var parsedPage = new PreviewOptions
            {
                Page = ProductPage.Displays,
                ScalePercent = 100
            };
            if (!previewFlyout &&
                !TryParsePreviewPage(pageValue, out parsedPage))
            {
                error =
                    "--preview-page requires displays, quick, settings, " +
                    "or about.";
                return false;
            }
            if (!previewFlyout)
            {
                options.Page = parsedPage.Page;
            }

            if (scaleValue != null)
            {
                int scale;
                if (!int.TryParse(scaleValue, out scale) ||
                    (scale != 100 && scale != 150 && scale != 200))
                {
                    error = "--visual-scale requires 100, 150, or 200.";
                    return false;
                }
                options.ScalePercent = scale;
            }

            options.DarkTheme = dark
                ? (bool?)true
                : light
                    ? (bool?)false
                    : null;
            return true;
        }

        private static bool TryParsePreviewPage(
            string value,
            out PreviewOptions options)
        {
            options = new PreviewOptions
            {
                IsPreview = value != null,
                Page = ProductPage.Displays,
                ScalePercent = 100
            };
            if (value == null)
            {
                return true;
            }

            if (string.Equals(
                value, "displays", StringComparison.OrdinalIgnoreCase))
            {
                options.Page = ProductPage.Displays;
                return true;
            }
            if (string.Equals(
                value, "quick", StringComparison.OrdinalIgnoreCase))
            {
                options.Page = ProductPage.QuickBrightness;
                return true;
            }
            if (string.Equals(
                value, "settings", StringComparison.OrdinalIgnoreCase))
            {
                options.Page = ProductPage.Settings;
                return true;
            }
            if (string.Equals(
                value, "about", StringComparison.OrdinalIgnoreCase))
            {
                options.Page = ProductPage.About;
                return true;
            }
            return false;
        }

        private static void ShutdownVerificationApplication()
        {
            var app = currentApplication;
            if (app == null)
            {
                return;
            }

            if (app.Dispatcher.CheckAccess())
            {
                app.Shutdown(VerificationFailureExitCode);
                return;
            }

            app.Dispatcher.BeginInvoke(new Action(delegate
            {
                app.Shutdown(VerificationFailureExitCode);
            }));
        }

        private static bool HasArgument(string[] args, string value)
        {
            if (args == null)
            {
                return false;
            }

            foreach (var arg in args)
            {
                if (string.Equals(arg, value, StringComparison.OrdinalIgnoreCase))
                {
                    return true;
                }
            }

            return false;
        }

        private static ExitSignalListener CreateExitSignal(
            Application app,
            Action requestExit)
        {
            if (app == null)
            {
                throw new ArgumentNullException("app");
            }
            if (requestExit == null)
            {
                throw new ArgumentNullException("requestExit");
            }

            return new ExitSignalListener(app, requestExit);
        }

        private static bool SignalExistingInstanceToExit()
        {
            return ExitSignalClient.SignalExistingInstanceToExit();
        }

        private static void WriteSelfCheck()
        {
            var baseDirectory = AppDomain.CurrentDomain.BaseDirectory;
            var runtimeDirectory = System.IO.Path.Combine(baseDirectory, "runtime");
            var logsDirectory = System.IO.Path.Combine(runtimeDirectory, "logs");
            var diagnosticsDirectory = System.IO.Path.Combine(runtimeDirectory, "diagnostics");
            System.IO.Directory.CreateDirectory(logsDirectory);
            System.IO.Directory.CreateDirectory(diagnosticsDirectory);

            var exePath = System.IO.Path.Combine(baseDirectory, "LumaDeck.exe");
            var trayIconPath = System.IO.Path.Combine(baseDirectory, "assets", "lumen-tray.ico");
            var outputPath = System.IO.Path.Combine(diagnosticsDirectory, "lumadeck-self-check.json");
            var json =
                "{" + Environment.NewLine +
                "  \"Timestamp\": \"" + JsonEscape(DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss")) + "\"," + Environment.NewLine +
                "  \"ProductName\": \"" + JsonEscape(ProductName) + "\"," + Environment.NewLine +
                "  \"ProductVersion\": \"" + JsonEscape(ProductVersion) + "\"," + Environment.NewLine +
                "  \"ExecutableExists\": " + JsonBool(System.IO.File.Exists(exePath)) + "," + Environment.NewLine +
                "  \"TrayIconAssetExists\": " + JsonBool(System.IO.File.Exists(trayIconPath)) + "," + Environment.NewLine +
                "  \"TrayIconPath\": \"" + JsonEscape(trayIconPath) + "\"," + Environment.NewLine +
                "  \"RuntimeLogsDirectoryExists\": " + JsonBool(System.IO.Directory.Exists(logsDirectory)) + "," + Environment.NewLine +
                "  \"RuntimeDiagnosticsDirectoryExists\": " + JsonBool(System.IO.Directory.Exists(diagnosticsDirectory)) + "," + Environment.NewLine +
                "  \"LogPath\": \"" + JsonEscape(Logger.LogPath) + "\"," + Environment.NewLine +
                "  \"IsDarkMode\": " + JsonBool(SystemTheme.IsDarkMode) + "," + Environment.NewLine +
                "  \"AccentColor\": \"" + JsonEscape(SystemTheme.AccentColor.ToString()) + "\"," + Environment.NewLine +
                "  \"WouldLaunchGui\": false" + Environment.NewLine +
                "}";

            System.IO.File.WriteAllText(outputPath, json, System.Text.Encoding.UTF8);
        }

        private static void WriteHelp()
        {
            var helpText =
                ProductName + " " + ProductVersion + Environment.NewLine +
                "Windows tray brightness controller." + Environment.NewLine +
                Environment.NewLine +
                "Commands:" + Environment.NewLine +
                "  --help                Show this help without launching the tray UI." + Environment.NewLine +
                "  --version             Print the product version without launching the tray UI." + Environment.NewLine +
                "  --self-check          Write runtime diagnostics without launching the tray UI." + Environment.NewLine +
                "  --verify-tray-commands  Invoke the tray command registry without opening UI, then exit." + Environment.NewLine +
                "  --verify-tray-menu      Compatibility alias for --verify-tray-commands." + Environment.NewLine +
                "  --preview-page PAGE  Open displays, quick, settings, or about for visual verification." + Environment.NewLine +
                "  --preview-flyout    Open the real tray flyout for visual verification." + Environment.NewLine +
                "  --visual-theme-light  Force light visuals for verification without changing Windows settings." + Environment.NewLine +
                "  --visual-theme-dark   Force dark visuals for verification without changing Windows settings." + Environment.NewLine +
                "  --visual-scale N      Render preview at 100, 150, or 200 percent." + Environment.NewLine +
                "  --exit                Ask a running tray instance to exit.";
            WriteSupportOutput("lumadeck-help.txt", helpText);
            WriteConsole(helpText);
        }

        private static void WriteSupportOutput(string fileName, string text)
        {
            try
            {
                var diagnosticsDirectory = System.IO.Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "runtime", "diagnostics");
                System.IO.Directory.CreateDirectory(diagnosticsDirectory);
                System.IO.File.WriteAllText(System.IO.Path.Combine(diagnosticsDirectory, fileName), text + Environment.NewLine, Encoding.UTF8);
            }
            catch
            {
            }
        }

        private static void WriteConsole(string text)
        {
            try
            {
                var output = text + Environment.NewLine;
                var bytes = Encoding.UTF8.GetBytes(output);
                int written;
                var handle = GetStdHandle(StdOutputHandle);
                if (handle != IntPtr.Zero && handle.ToInt64() != -1 && WriteFile(handle, bytes, bytes.Length, out written, IntPtr.Zero))
                {
                    return;
                }

                if (AttachConsole(AttachParentProcess))
                {
                    try
                    {
                        using (var stream = new System.IO.FileStream("CONOUT$", System.IO.FileMode.Open, System.IO.FileAccess.Write))
                        {
                            stream.Write(bytes, 0, bytes.Length);
                        }
                    }
                    finally
                    {
                        FreeConsole();
                    }
                }
            }
            catch
            {
            }
        }

        private static string JsonBool(bool value)
        {
            return value ? "true" : "false";
        }

        private static string JsonEscape(string value)
        {
            if (value == null)
            {
                return string.Empty;
            }

            return value
                .Replace("\\", "\\\\")
                .Replace("\"", "\\\"")
                .Replace("\r", "\\r")
                .Replace("\n", "\\n");
        }
    }
}

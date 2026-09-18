using System;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.Linq;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Threading;

namespace LumaDeckApp
{
    internal static class ProductShellRuntimeProbe
    {
        private static int failures;

        [STAThread]
        private static int Main()
        {
            Thread.CurrentThread.CurrentCulture =
                CultureInfo.GetCultureInfo("en-US");
            Thread.CurrentThread.CurrentUICulture =
                CultureInfo.GetCultureInfo("en-US");
            Localizer.CurrentLanguage = AppLanguage.English;
            SystemTheme.SetVisualModeOverride(false);

            VerifyRoundedWindowOwnership();
            VerifyOffscreenCornerPixels();
            VerifyRenderPlacementCoalescing();
            VerifyNativeCapabilityBoundaries();
            VerifyAdvancedNativeOwnership();
            VerifyOrdinalNativeWrites();
            VerifyAdvancedServiceCacheAndCopies();
            VerifyInputSourceCopyChain();
            VerifyMccsCapabilitiesParser();
            VerifyInputSourceSemantics();
            VerifyShellNavigation();
            VerifyCommandToolTipDismissal();
            VerifyResponsiveProductPages();
            VerifyDisplaysPage();
            VerifyBrightnessWriteRecoveryAndRetry();
            VerifyLazyAdvancedDisclosureAndStaleReplacement();
            VerifyLocalFirstAndDelayedPendingFeedback();
            VerifyTrayRowReconciliation();
            VerifyInputSourceControl();
            VerifyMotionConsumers();
            VerifyMonitorSkeletonGeometry();
            VerifyHoverFillBindingLifecycle();
            VerifyHoverFillRoles();
            VerifyAccentTextContrast();
            VerifyDisposedPageIgnoresSnapshotCompletion();
            VerifyExitSignalReadiness();

            if (failures != 0)
            {
                Console.WriteLine(
                    "FAIL product shell runtime probe found " +
                    failures + " issue(s).");
                return 1;
            }

            Console.WriteLine(
                "PASS product shell navigation and DisplaysPage runtime equivalence.");
            return 0;
        }

        private static void VerifyRoundedWindowOwnership()
        {
            var regions = new ControlledWindowRegionAdapter();
            var corners = new ControlledDwmCornerAdapter();
            var controller = new RoundedWindowController(regions, corners);

            controller.Apply(
                new IntPtr(0x4100),
                new Size(320, 180),
                new Matrix(1.25, 0, 0, 1.5, 0, 0),
                12);
            Expect(
                corners.Preferences.SequenceEqual(new[] { 2 }) &&
                regions.Created.Count == 0 &&
                regions.SetHandles.Count == 0,
                "successful DWM rounding must be the sole window outline and must not also install a hard-edged GDI region");

            corners.Result = false;
            controller.Apply(
                new IntPtr(0x4100),
                new Size(320, 180),
                new Matrix(1.25, 0, 0, 1.5, 0, 0),
                12);
            Expect(
                regions.Created.Count == 1 &&
                regions.Created[0].Width == 400 &&
                regions.Created[0].Height == 270 &&
                regions.Created[0].EllipseWidth == 30 &&
                regions.Created[0].EllipseHeight == 36,
                "rounded window fallback must scale size and the exact 12 DIP radius per DPI axis");
            Expect(
                regions.SetHandles.SequenceEqual(new[] { new IntPtr(0x5100) }) &&
                regions.Deleted.Count == 0,
                "successful SetWindowRgn must transfer candidate ownership without DeleteObject");

            regions.NextSetSucceeds = false;
            controller.Apply(
                new IntPtr(0x4100),
                new Size(321, 181),
                Matrix.Identity,
                12);
            Expect(
                regions.Deleted.SequenceEqual(new[] { new IntPtr(0x5101) }),
                "failed SetWindowRgn must delete only its still-owned candidate");

            regions.NextSetSucceeds = true;
            corners.Result = true;
            controller.Apply(
                new IntPtr(0x4100),
                new Size(322, 182),
                Matrix.Identity,
                12);
            Expect(
                regions.SetHandles.Last() == IntPtr.Zero,
                "a later successful DWM request must clear a previously installed fallback region");
            controller.Dispose();
            Expect(
                regions.Deleted.SequenceEqual(new[] { new IntPtr(0x5101) }) &&
                regions.SetHandles.Count == 3,
                "replacement and disposal must not delete regions already transferred to the window manager");

            Console.WriteLine(
                "METRIC window-chrome dwm=" + corners.Preferences.Count +
                " created=" + regions.Created.Count +
                " set=" + regions.SetHandles.Count +
                " deleted=" + regions.Deleted.Count);
        }

        private static void VerifyRenderPlacementCoalescing()
        {
            VerifyIndependentFlyoutPlacementTriggers();

            var regions = new ControlledWindowRegionAdapter();
            var native = new ControlledFlyoutWindowAdapter
            {
                Handle = new IntPtr(0x6100),
                ToDevice = Matrix.Identity,
                WorkArea = new Rect(0, 0, 1920, 1080)
            };
            var scheduler = new MonitorCommandScheduler();
            var chrome = new RoundedWindowController(
                regions,
                new ControlledDwmCornerAdapter());
            var flyout = CreateOffscreenFlyout(
                scheduler,
                chrome,
                native);
            MountOffscreen(flyout);

            flyout.ShowNearWorkAreaCorner(false);
            Expect(
                native.Calls.Count >= 2 &&
                native.Calls[0] == "Place" &&
                native.Calls[1] == "Show",
                "the flyout must receive a concrete work-area position before its HWND is first shown");
            InvokePrivate(flyout, "OnSourceInitialized", flyout, EventArgs.Empty);
            InvokePrivate(
                flyout,
                "OnLoaded",
                flyout,
                new RoutedEventArgs(FrameworkElement.LoadedEvent));
            InvokePrivate(flyout, "SetHeaderRefreshState", true, "Loading");
            InvokePrivate(flyout, "SetHeaderRefreshState", false, "Ready");
            InvokePrivate(
                flyout,
                "OnFlyoutSizeChanged",
                flyout,
                null);
            native.Dispatch(0x0005);
            native.ToDevice = new Matrix(1.25, 0, 0, 1.5, 0, 0);
            native.Dispatch(0x02E0);
            PumpDispatcherThrough(DispatcherPriority.Render);
            Expect(
                native.Placements.Count == 2 &&
                native.AddHookCount == 1 &&
                regions.Created.Count == 0 &&
                Math.Abs(native.Placements[1].ToDevice.M11 - 1.25) < 0.001 &&
                Math.Abs(native.Placements[1].ToDevice.M22 - 1.5) < 0.001,
                "real flyout open, Loaded, status, size, WM_SIZE, and WM_DPICHANGED paths must coalesce, capture the updated nonuniform source DPI, and avoid a second GDI outline when DWM succeeds");

            InvokePrivate(flyout, "SetHeaderRefreshState", false, "Ready");
            InvokePrivate(flyout, "SetHeaderRefreshState", false, "Ready");
            PumpDispatcherThrough(DispatcherPriority.Render);
            Expect(
                native.Placements.Count == 2,
                "unchanged status-only requests must not execute another placement");

            native.ToDevice = new Matrix(1.2501, 0, 0, 1.5001, 0, 0);
            native.Dispatch(0x02E0);
            PumpDispatcherThrough(DispatcherPriority.Render);
            Expect(
                native.Placements.Count == 2,
                "pixel-equivalent DPI changes must deduplicate after reading the live composition transform");

            native.ToDevice = new Matrix(1.5, 0, 0, 1.75, 0, 0);
            native.Dispatch(0x02E0);
            var callbacksBeforeClose = native.CallbackCount;
            InvokePrivate(flyout, "OnClosed", flyout, EventArgs.Empty);
            PumpDispatcherThrough(DispatcherPriority.Render);
            var chromeDisposed = false;
            try
            {
                chrome.Apply(
                    native.Handle,
                    new Size(100, 100),
                    Matrix.Identity,
                    12);
            }
            catch (ObjectDisposedException)
            {
                chromeDisposed = true;
            }
            Expect(
                native.Placements.Count == 2 &&
                native.RemoveHookCount == 1 &&
                native.CallbackCount == callbacksBeforeClose &&
                chromeDisposed,
                "closing the real flyout lifecycle must abort queued placement, remove its hook once, and suppress later callbacks");
            native.Dispatch(0x0005);
            PumpDispatcherThrough(DispatcherPriority.Render);
            Expect(
                native.Placements.Count == 2 &&
                native.CallbackCount == callbacksBeforeClose,
                "native callbacks must remain detached after close");
            scheduler.Dispose();
            Console.WriteLine(
                "METRIC flyout-placement routes=7 integration=7 first-turn=1 unchanged=0 pixel-dedupe=1 cleanup=1");
        }

        private static void VerifyIndependentFlyoutPlacementTriggers()
        {
            VerifySingleFlyoutPlacementTrigger(
                "open",
                false,
                delegate(TrayFlyoutWindow flyout, ControlledFlyoutWindowAdapter native)
                {
                    flyout.ShowNearWorkAreaCorner(false);
                });
            VerifySingleFlyoutPlacementTrigger(
                "source-initialized",
                false,
                delegate(TrayFlyoutWindow flyout, ControlledFlyoutWindowAdapter native)
                {
                    InvokePrivate(flyout, "OnSourceInitialized", flyout, EventArgs.Empty);
                });
            VerifySingleFlyoutPlacementTrigger(
                "loaded",
                false,
                delegate(TrayFlyoutWindow flyout, ControlledFlyoutWindowAdapter native)
                {
                    InvokePrivate(
                        flyout,
                        "OnLoaded",
                        flyout,
                        new RoutedEventArgs(FrameworkElement.LoadedEvent));
                });
            VerifySingleFlyoutPlacementTrigger(
                "status-content",
                false,
                delegate(TrayFlyoutWindow flyout, ControlledFlyoutWindowAdapter native)
                {
                    InvokePrivate(
                        flyout,
                        "SetHeaderRefreshState",
                        true,
                        "A deliberately changed refresh status that invalidates layout");
                });
            VerifySingleFlyoutPlacementTrigger(
                "size-changed",
                false,
                delegate(TrayFlyoutWindow flyout, ControlledFlyoutWindowAdapter native)
                {
                    InvokePrivate(
                        flyout,
                        "OnFlyoutSizeChanged",
                        flyout,
                        null);
                });
            VerifySingleFlyoutPlacementTrigger(
                "WM_SIZE",
                true,
                delegate(TrayFlyoutWindow flyout, ControlledFlyoutWindowAdapter native)
                {
                    native.WorkArea = new Rect(0, 0, 1918, 1078);
                    native.Dispatch(0x0005);
                });
            VerifySingleFlyoutPlacementTrigger(
                "WM_DPICHANGED",
                true,
                delegate(TrayFlyoutWindow flyout, ControlledFlyoutWindowAdapter native)
                {
                    native.ToDevice = new Matrix(1.25, 0, 0, 1.5, 0, 0);
                    native.Dispatch(0x02E0);
                });
        }

        private static void VerifySingleFlyoutPlacementTrigger(
            string name,
            bool attachSourceFirst,
            Action<TrayFlyoutWindow, ControlledFlyoutWindowAdapter> trigger)
        {
            var regions = new ControlledWindowRegionAdapter();
            var native = new ControlledFlyoutWindowAdapter
            {
                Handle = new IntPtr(0x6200),
                ToDevice = Matrix.Identity,
                WorkArea = new Rect(0, 0, 1920, 1080)
            };
            var scheduler = new MonitorCommandScheduler();
            var flyout = CreateOffscreenFlyout(
                scheduler,
                new RoundedWindowController(
                    regions,
                    new ControlledDwmCornerAdapter()),
                native);
            MountOffscreen(flyout);

            if (attachSourceFirst)
            {
                InvokePrivate(
                    flyout,
                    "OnSourceInitialized",
                    flyout,
                    EventArgs.Empty);
                PumpDispatcherThrough(DispatcherPriority.Render);
                native.Placements.Clear();
            }

            trigger(flyout, native);
            PumpDispatcherThrough(DispatcherPriority.Render);
            var expectedPlacements = name == "open" ? 2 : 1;
            Expect(
                native.Placements.Count == expectedPlacements,
                "flyout " + name +
                " trigger must execute its expected pre-show and render-priority placements");

            InvokePrivate(flyout, "OnClosed", flyout, EventArgs.Empty);
            scheduler.Dispose();
        }

        private static void VerifyOffscreenCornerPixels()
        {
            var samples = new List<string>();
            CornerFixture lightFallbackFixture = null;
            foreach (var dark in new[] { false, true })
            {
                foreach (var backdrop in new[] { false, true })
                {
                    var regions = new ControlledWindowRegionAdapter();
                    var corners = new ControlledDwmCornerAdapter
                    {
                        Result = backdrop
                    };
                    var native = new ControlledFlyoutWindowAdapter
                    {
                        Handle = new IntPtr(0x7100),
                        ToDevice = Matrix.Identity,
                        WorkArea = new Rect(0, 0, 1920, 1080)
                    };
                    var scheduler = new MonitorCommandScheduler();
                    var flyout = CreateOffscreenFlyout(
                        scheduler,
                        new RoundedWindowController(regions, corners),
                        native);
                    MountOffscreen(flyout);
                    InvokePrivate(flyout, "OnSourceInitialized", flyout, EventArgs.Empty);
                    PumpDispatcherThrough(DispatcherPriority.Render);

                    var capturedInputs = native.Placements[0];
                    if (backdrop)
                    {
                        Expect(
                            regions.Created.Count == 0 &&
                            regions.SetHandles.Count == 0,
                            "the DWM path must not create a second, hard-edged HWND region");
                        samples.Add(
                            (dark ? "dark" : "light") +
                            "/dwm=no-gdi-region");
                        InvokePrivate(
                            flyout,
                            "OnClosed",
                            flyout,
                            EventArgs.Empty);
                        scheduler.Dispose();
                        continue;
                    }

                    var fixture = new CornerFixture(
                        capturedInputs.DipSize,
                        capturedInputs.ToDevice,
                        12,
                        dark
                            ? System.Drawing.Color.FromArgb(255, 24, 26, 29)
                            : System.Drawing.Color.FromArgb(255, 243, 245, 247),
                        dark
                            ? System.Drawing.Color.FromArgb(255, 35, 38, 42)
                            : System.Drawing.Color.FromArgb(255, 251, 252, 253),
                        backdrop);
                    if (!dark && !backdrop)
                    {
                        lightFallbackFixture = fixture;
                    }
                    using (var bitmap = regions.RenderAppliedFixture(fixture))
                    {
                        var cornerPixels = new[]
                        {
                            bitmap.GetPixel(0, 0),
                            bitmap.GetPixel(bitmap.Width - 1, 0),
                            bitmap.GetPixel(0, bitmap.Height - 1),
                            bitmap.GetPixel(
                                bitmap.Width - 1,
                                bitmap.Height - 1)
                        };
                        Expect(
                            cornerPixels.All(delegate(System.Drawing.Color pixel)
                            {
                                return pixel.ToArgb() == fixture.Desktop.ToArgb() &&
                                    !(pixel.R == 0 && pixel.G == 0 && pixel.B == 0);
                            }),
                            "light/dark backdrop and fallback fixtures must expose the intended desktop at all four rounded HWND corners");
                        samples.Add(
                            (dark ? "dark" : "light") + "/" +
                            (backdrop ? "backdrop" : "fallback") + "=" +
                            ColorHex(cornerPixels[0]));
                    }
                    InvokePrivate(flyout, "OnClosed", flyout, EventArgs.Empty);
                    scheduler.Dispose();
                }
            }

            var mutatedRegions = new ControlledWindowRegionAdapter
            {
                NextSetSucceeds = false
            };
            var mutatedCorners = new ControlledDwmCornerAdapter
            {
                Result = false
            };
            var mutatedNative = new ControlledFlyoutWindowAdapter
            {
                Handle = new IntPtr(0x7200),
                ToDevice = Matrix.Identity,
                WorkArea = new Rect(0, 0, 1920, 1080)
            };
            var mutatedScheduler = new MonitorCommandScheduler();
            var mutatedFlyout = CreateOffscreenFlyout(
                mutatedScheduler,
                new RoundedWindowController(mutatedRegions, mutatedCorners),
                mutatedNative);
            MountOffscreen(mutatedFlyout);
            InvokePrivate(mutatedFlyout, "OnSourceInitialized", mutatedFlyout, EventArgs.Empty);
            PumpDispatcherThrough(DispatcherPriority.Render);
            Expect(
                lightFallbackFixture != null &&
                mutatedNative.Placements.Count == 1 &&
                mutatedNative.Placements[0].DipSize ==
                    lightFallbackFixture.DipSize &&
                mutatedNative.Placements[0].ToDevice ==
                    lightFallbackFixture.ToDevice,
                "positive and mutation runs must reuse identical immutable size and DPI fixture inputs");
            using (var mutation = mutatedRegions.RenderAppliedFixture(
                lightFallbackFixture))
            {
                var failedCorners = new[]
                {
                    mutation.GetPixel(0, 0),
                    mutation.GetPixel(mutation.Width - 1, 0),
                    mutation.GetPixel(0, mutation.Height - 1),
                    mutation.GetPixel(mutation.Width - 1, mutation.Height - 1)
                }.Count(delegate(System.Drawing.Color pixel)
                {
                    return pixel.ToArgb() !=
                        lightFallbackFixture.Desktop.ToArgb();
                });
                Expect(
                    mutatedRegions.SetHandles.Count == 1 &&
                    mutatedRegions.AppliedRegion == null &&
                    failedCorners == 4,
                    "changing only production SetWindowRegion success must fail the immutable fixture contract at all four HWND corners");
            }
            InvokePrivate(mutatedFlyout, "OnClosed", mutatedFlyout, EventArgs.Empty);
            mutatedScheduler.Dispose();

            Console.WriteLine(
                "METRIC corner-pixels " + string.Join(" ", samples.ToArray()) +
                " mutation=REJECTED");
        }

        private static string ColorHex(System.Drawing.Color color)
        {
            return string.Format(
                CultureInfo.InvariantCulture,
                "#{0:X2}{1:X2}{2:X2}{3:X2}",
                color.A,
                color.R,
                color.G,
                color.B);
        }

        private static void PumpDispatcherThrough(DispatcherPriority priority)
        {
            var frame = new DispatcherFrame();
            Dispatcher.CurrentDispatcher.BeginInvoke(
                new Action(delegate { frame.Continue = false; }),
                priority);
            Dispatcher.PushFrame(frame);
        }

        private static void VerifyExitSignalReadiness()
        {
            var now = DateTime.UtcNow;
            var openAttempts = 0;
            var setCalls = 0;
            var signalName = "LumaDeckExitSignalProbe-" +
                Guid.NewGuid().ToString("N");
            EventWaitHandle endpoint = null;

            try
            {
                var delivered = ExitSignalClient.TrySignal(
                    delegate
                    {
                        openAttempts += 1;
                        if (openAttempts == 3)
                        {
                            endpoint = new EventWaitHandle(
                                false,
                                EventResetMode.AutoReset,
                                signalName);
                        }
                        return EventWaitHandle.OpenExisting(signalName);
                    },
                    delegate(EventWaitHandle signal)
                    {
                        setCalls += 1;
                        signal.Set();
                    },
                    delegate { return now; },
                    delegate(int milliseconds)
                    {
                        now = now.AddMilliseconds(milliseconds);
                    },
                    100,
                    10);

                Expect(
                    delivered &&
                    openAttempts == 3 &&
                    setCalls == 1 &&
                    endpoint.WaitOne(0) &&
                    !endpoint.WaitOne(0),
                    "exit signal must retry startup readiness then set the endpoint exactly once");

                now = DateTime.UtcNow;
                openAttempts = 0;
                setCalls = 0;
                var timedOut = !ExitSignalClient.TrySignal(
                    delegate
                    {
                        openAttempts += 1;
                        throw new WaitHandleCannotBeOpenedException();
                    },
                    delegate(EventWaitHandle signal)
                    {
                        setCalls += 1;
                        signal.Set();
                    },
                    delegate { return now; },
                    delegate(int milliseconds)
                    {
                        now = now.AddMilliseconds(milliseconds);
                    },
                    30,
                    10);

                Expect(
                    timedOut && openAttempts == 4 && setCalls == 0,
                    "exit signal must report bounded readiness timeout without signaling");
            }
            finally
            {
                if (endpoint != null)
                {
                    endpoint.Close();
                }
            }
        }

        private static void VerifyAdvancedNativeOwnership()
        {
            var target = Monitor(
                "DISPLAY-ADVANCED",
                "Matched Physical Panel",
                44);
            target.PhysicalMonitorOrdinal = 1;
            var destroyed = false;
            var destroyCount = 0;
            var unmatchedHandle = new IntPtr(0x3111);
            var matchedHandle = new IntPtr(0x3222);
            var reader = new ControlledPhysicalMonitorReader(
                128,
                "vcp(10 12 60(11 12 0F 10))",
                delegate { return destroyed; });
            var state = MonitorInterop.OwnAdvancedPhysicalMonitor(
                target,
                target.Id,
                new[]
                {
                    new MonitorInterop.PhysicalMonitor
                    {
                        hPhysicalMonitor = unmatchedHandle,
                        szPhysicalMonitorDescription = target.Name
                    },
                    new MonitorInterop.PhysicalMonitor
                    {
                        hPhysicalMonitor = matchedHandle,
                        szPhysicalMonitorDescription = target.Name
                    }
                },
                reader,
                delegate
                {
                    destroyCount += 1;
                    destroyed = true;
                });

            Expect(
                state != null &&
                state.Contrast == 52 &&
                state.MinContrast == 0 &&
                state.MaxContrast == 88 &&
                state.InputSource == 0x11 &&
                state.InputSourceSupported &&
                state.SupportedInputSources.SequenceEqual(
                    new[] { 0x11, 0x12, 0x0F, 0x10 }) &&
                reader.VcpHandles.SequenceEqual(
                    new[] { matchedHandle, matchedHandle }) &&
                reader.VcpCodes.SequenceEqual(
                    new byte[] { 0x12, 0x60 }) &&
                reader.CapabilityHandles.SequenceEqual(
                    new[] { matchedHandle }) &&
                reader.RequestAfterDestroyCount == 0 &&
                destroyCount == 1 &&
                destroyed,
                "advanced native read must use logical identity plus physical ordinal for duplicate descriptions, finish all reads while owned, and destroy the array exactly once");
            ExpectReadOnly(
                state.SupportedInputSources,
                "advanced native input sources must be immutable");

            var exceptionDestroyCount = 0;
            var throwingReader = new ControlledPhysicalMonitorReader(
                128,
                "vcp(60(11 12))",
                delegate { return false; });
            throwingReader.ThrowOnVcp = true;
            var threw = false;
            try
            {
                MonitorInterop.OwnAdvancedPhysicalMonitor(
                    target,
                    target.Id,
                    new[]
                    {
                        new MonitorInterop.PhysicalMonitor
                        {
                            hPhysicalMonitor = unmatchedHandle,
                            szPhysicalMonitorDescription = target.Name
                        },
                        new MonitorInterop.PhysicalMonitor
                        {
                            hPhysicalMonitor = matchedHandle,
                            szPhysicalMonitorDescription = target.Name
                        }
                    },
                    throwingReader,
                    delegate { exceptionDestroyCount += 1; });
            }
            catch (InvalidOperationException)
            {
                threw = true;
            }
            Expect(
                threw &&
                throwingReader.VcpHandles.SequenceEqual(
                    new[] { matchedHandle }) &&
                exceptionDestroyCount == 1,
                "advanced native owner must destroy exactly once when a matched read throws");

            var primaryDestroyCount = 0;
            var primaryReader = new ControlledPhysicalMonitorReader(
                0,
                string.Empty,
                delegate { return primaryDestroyCount != 0; });
            var primary = MonitorInterop.OwnPrimaryPhysicalMonitors(
                target.Id,
                new[]
                {
                    new MonitorInterop.PhysicalMonitor
                    {
                        hPhysicalMonitor = unmatchedHandle,
                        szPhysicalMonitorDescription = target.Name
                    },
                    new MonitorInterop.PhysicalMonitor
                    {
                        hPhysicalMonitor = matchedHandle,
                        szPhysicalMonitorDescription = target.Name
                    }
                },
                primaryReader,
                delegate { primaryDestroyCount += 1; });
            Expect(
                primary.Count == 2 &&
                primary[0].PhysicalMonitorOrdinal == 0 &&
                primary[1].PhysicalMonitorOrdinal == 1 &&
                primaryReader.BrightnessHandles.SequenceEqual(
                    new[] { unmatchedHandle, matchedHandle }) &&
                primaryDestroyCount == 1,
                "primary enumeration must assign each physical-array index as a stable ordinal and destroy once");
            Console.WriteLine(
                "METRIC advanced-native vcp-calls=" +
                reader.VcpCodes.Count + " capability-calls=" +
                reader.CapabilityHandles.Count + " destroy-calls=" +
                destroyCount + " exception-destroy-calls=" +
                exceptionDestroyCount);
        }

        private static void VerifyAdvancedServiceCacheAndCopies()
        {
            var target = Monitor(
                "DISPLAY-ADVANCED-CACHE",
                "Advanced Cache Panel",
                50);
            target.PhysicalMonitorOrdinal = 1;
            var entered = new ManualResetEvent(false);
            var release = new ManualResetEvent(false);
            var sourceValues = new List<int>
            {
                0x11,
                0x12,
                0x0F
            };
            var readCount = 0;
            var capturedOrdinal = -1;
            var service = new MonitorAdvancedCapabilitiesService(
                delegate(MonitorInfo capturedTarget)
                {
                    capturedOrdinal = capturedTarget.PhysicalMonitorOrdinal;
                    var call = Interlocked.Increment(ref readCount);
                    if (call == 1)
                    {
                        entered.Set();
                        release.WaitOne();
                    }

                    return new MonitorAdvancedState
                    {
                        Contrast = 52,
                        MinContrast = 0,
                        MaxContrast = 88,
                        InputSource = 0x11,
                        InputSourceSupported = true,
                        SupportedInputSources = sourceValues
                    };
                });

            var firstTask = service.LoadAsync(target, 11);
            var secondTask = service.LoadAsync(target, 12);
            Expect(
                entered.WaitOne(2000) &&
                readCount == 1 &&
                capturedOrdinal == 1,
                "two concurrent advanced loads for one stable key must share one native read and preserve physical ordinal in the captured target copy");
            release.Set();
            PumpUntil(
                delegate { return firstTask.IsCompleted && secondTask.IsCompleted; },
                4000,
                "coalesced advanced reads");
            var first = firstTask.Result;
            var second = secondTask.Result;
            Expect(
                first.Error == null &&
                second.Error == null &&
                first.Generation == 11 &&
                second.Generation == 12 &&
                first.DeviceKey == BrightnessRow.CreateDeviceKey(target) &&
                !object.ReferenceEquals(first, second) &&
                !object.ReferenceEquals(first.State, second.State) &&
                !object.ReferenceEquals(
                    first.State.SupportedInputSources,
                    second.State.SupportedInputSources),
                "coalesced callers must receive caller generations and independent immutable result copies");
            ExpectReadOnly(
                first.State.SupportedInputSources,
                "advanced service result values must be read-only");
            sourceValues[0] = 0x01;
            sourceValues.Add(0x02);
            Expect(
                first.State.SupportedInputSources.SequenceEqual(
                    new[] { 0x11, 0x12, 0x0F }),
                "advanced service results must not retain the reader's mutable list");

            var cached = service.LoadAsync(target, 13).Result;
            Expect(
                readCount == 1 &&
                cached.Generation == 13 &&
                cached.State.SupportedInputSources.SequenceEqual(
                    new[] { 0x11, 0x12, 0x0F }),
                "successful advanced state must be cached by stable device key");
            service.Invalidate(first.DeviceKey);
            var afterInvalidation = service.LoadAsync(target, 14).Result;
            Expect(
                readCount == 2 &&
                afterInvalidation.Generation == 14,
                "advanced invalidation must make the next load read again");
            service.InvalidateAll();
            service.LoadAsync(target, 15).Wait();
            Expect(
                readCount == 3,
                "advanced invalidate-all must clear successful cached state");

            var failureReads = 0;
            var failureService = new MonitorAdvancedCapabilitiesService(
                delegate(MonitorInfo ignored)
                {
                    failureReads += 1;
                    throw new InvalidOperationException(
                        "Injected transient advanced failure.");
                });
            var failedFirst = failureService.LoadAsync(target, 21).Result;
            var failedSecond = failureService.LoadAsync(target, 22).Result;
            Expect(
                failedFirst.Error != null &&
                failedSecond.Error != null &&
                failureReads == 2,
                "transient advanced failures must not be cached as success");

            var staleReads = 0;
            var staleOldEntered = new ManualResetEvent(false);
            var staleNewEntered = new ManualResetEvent(false);
            var staleOldRelease = new ManualResetEvent(false);
            var staleNewRelease = new ManualResetEvent(false);
            var staleOldReturned = new ManualResetEvent(false);
            var staleService = new MonitorAdvancedCapabilitiesService(
                delegate(MonitorInfo ignored)
                {
                    var call = Interlocked.Increment(ref staleReads);
                    if (call == 1)
                    {
                        staleOldEntered.Set();
                        staleOldRelease.WaitOne();
                        staleOldReturned.Set();
                        return AdvancedState(61, 0x12);
                    }

                    staleNewEntered.Set();
                    staleNewRelease.WaitOne();
                    return AdvancedState(72, 0x11);
                });
            var staleTask = staleService.LoadAsync(target, 31);
            Expect(
                staleOldEntered.WaitOne(2000),
                "in-flight invalidation advanced read did not enter");
            staleService.Invalidate(
                BrightnessRow.CreateDeviceKey(target));
            var postInvalidation = staleService.LoadAsync(target, 32);
            var newReadStarted = staleNewEntered.WaitOne(2000);
            Expect(
                newReadStarted && staleReads == 2,
                "invalidation must immediately retire the old in-flight generation and start a second native read");
            staleNewRelease.Set();
            if (!newReadStarted)
            {
                staleOldRelease.Set();
            }
            PumpUntil(
                delegate { return postInvalidation.IsCompleted; },
                4000,
                "post-invalidation advanced read");
            var postInvalidationResult = postInvalidation.Result;
            Expect(
                postInvalidationResult.Error == null &&
                postInvalidationResult.Generation == 32 &&
                postInvalidationResult.State.Contrast == 72,
                "the post-invalidation caller must receive only the new generation's state");
            staleOldRelease.Set();
            Expect(
                staleOldReturned.WaitOne(2000),
                "the retired old advanced read did not return");
            PumpUntil(
                delegate { return staleTask.IsCompleted; },
                2000,
                "retired old advanced caller");
            var staleCached = staleService.LoadAsync(target, 33).Result;
            Expect(
                staleReads == 2 &&
                staleCached.Error == null &&
                staleCached.Generation == 33 &&
                staleCached.State.Contrast == 72,
                "a retired old completion must neither overwrite nor remove the new generation cache");

            var boundedRelease = new ManualResetEvent(false);
            var boundedFirstEntered = new ManualResetEvent(false);
            var boundedSecondEntered = new ManualResetEvent(false);
            var boundedReads = 0;
            var boundedActive = 0;
            var boundedMaximumActive = 0;
            var boundedGate = new object();
            var boundedService = new MonitorAdvancedCapabilitiesService(
                delegate(MonitorInfo ignored)
                {
                    var call = Interlocked.Increment(ref boundedReads);
                    var active = Interlocked.Increment(ref boundedActive);
                    lock (boundedGate)
                    {
                        boundedMaximumActive = Math.Max(
                            boundedMaximumActive,
                            active);
                    }
                    if (call == 1)
                    {
                        boundedFirstEntered.Set();
                    }
                    if (call == 2)
                    {
                        boundedSecondEntered.Set();
                    }

                    boundedRelease.WaitOne();
                    Interlocked.Decrement(ref boundedActive);
                    return AdvancedState(80 + call, 0x11);
                });
            var boundedKey = BrightnessRow.CreateDeviceKey(target);
            var boundedCallers = new List<Task<MonitorAdvancedResult>>();
            boundedCallers.Add(boundedService.LoadAsync(target, 40));
            Expect(
                boundedFirstEntered.WaitOne(2000),
                "bounded advanced read did not enter its first generation");
            boundedService.Invalidate(boundedKey);
            boundedCallers.Add(boundedService.LoadAsync(target, 41));
            Expect(
                boundedSecondEntered.WaitOne(2000),
                "bounded advanced read did not enter its replacement generation");
            Task<MonitorAdvancedResult> boundedLatest = boundedCallers[1];
            for (var generation = 42; generation < 54; generation += 1)
            {
                boundedService.Invalidate(boundedKey);
                boundedLatest = boundedService.LoadAsync(
                    target,
                    generation);
                boundedCallers.Add(boundedLatest);
            }
            Thread.Sleep(100);
            Expect(
                boundedReads == 2 && boundedMaximumActive == 2,
                "repeated invalidation must bound each key to two executing readers and one latest waiting generation");
            boundedRelease.Set();
            PumpUntil(
                delegate
                {
                    return boundedLatest.IsCompleted &&
                        boundedCallers.All(
                            delegate(Task<MonitorAdvancedResult> caller)
                            {
                                return caller.IsCompleted;
                            });
                },
                4000,
                "bounded invalidation generations");
            Expect(
                boundedLatest.Result.Error == null &&
                boundedLatest.Result.State.Contrast == 83 &&
                boundedReads == 3 &&
                boundedMaximumActive == 2,
                "only the latest waiting generation may start after a bounded reader slot opens");
            Console.WriteLine(
                "METRIC advanced-cache reads=3 transient-failure-reads=" +
                failureReads + " invalidated-inflight-reads=" + staleReads +
                " bounded-reads=" + boundedReads +
                " bounded-max-active=" + boundedMaximumActive);
        }

        private static void VerifyOrdinalNativeWrites()
        {
            var target = Monitor(
                "DISPLAY-WRITE-ORDINAL",
                "Duplicate Physical Panel",
                44);
            target.PhysicalMonitorOrdinal = 1;
            var firstHandle = new IntPtr(0x4111);
            var secondHandle = new IntPtr(0x4222);
            var physicals = new[]
            {
                new MonitorInterop.PhysicalMonitor
                {
                    hPhysicalMonitor = firstHandle,
                    szPhysicalMonitorDescription = target.Name
                },
                new MonitorInterop.PhysicalMonitor
                {
                    hPhysicalMonitor = secondHandle,
                    szPhysicalMonitorDescription = target.Name
                }
            };
            var codes = new byte[] { 0x10, 0x12, 0x60 };
            var values = new uint[] { 48, 57, 0x12 };
            var successDestroyCount = 0;

            for (var index = 0; index < codes.Length; index += 1)
            {
                var writer = new ControlledPhysicalMonitorWriter();
                var updated = MonitorInterop.OwnSetExternalVcpFeature(
                    target,
                    target.Id,
                    physicals,
                    writer,
                    delegate { successDestroyCount += 1; },
                    codes[index],
                    values[index]);
                Expect(
                    updated &&
                    writer.Handles.SequenceEqual(new[] { secondHandle }) &&
                    writer.Codes.SequenceEqual(new[] { codes[index] }) &&
                    writer.Values.SequenceEqual(new[] { values[index] }),
                    "brightness, contrast, and input-source writes must select only duplicate-description physical ordinal 1");
            }
            Expect(
                successDestroyCount == 3,
                "each successful ordinal write owner must destroy its physical array exactly once");

            var exceptionDestroyCount = 0;
            var throwingWriter = new ControlledPhysicalMonitorWriter
            {
                ThrowOnSet = true
            };
            var threw = false;
            try
            {
                MonitorInterop.OwnSetExternalVcpFeature(
                    target,
                    target.Id,
                    physicals,
                    throwingWriter,
                    delegate { exceptionDestroyCount += 1; },
                    0x10,
                    49);
            }
            catch (InvalidOperationException)
            {
                threw = true;
            }
            Expect(
                threw &&
                throwingWriter.Handles.SequenceEqual(
                    new[] { secondHandle }) &&
                exceptionDestroyCount == 1,
                "an ordinal write exception must target only the selected handle and destroy the physical array exactly once");

            var unknown = Monitor(
                target.Id,
                target.Name,
                target.Brightness.Value);
            unknown.PhysicalMonitorOrdinal = -1;
            var legacySingleDestroyCount = 0;
            var legacySingleWriter = new ControlledPhysicalMonitorWriter();
            var legacySingleUpdated =
                MonitorInterop.OwnSetExternalVcpFeature(
                    unknown,
                    unknown.Id,
                    new[] { physicals[0] },
                    legacySingleWriter,
                    delegate { legacySingleDestroyCount += 1; },
                    0x10,
                    50);
            Expect(
                legacySingleUpdated &&
                legacySingleWriter.Handles.SequenceEqual(
                    new[] { firstHandle }) &&
                legacySingleDestroyCount == 1,
                "an unknown legacy ordinal may preserve single-physical-monitor writes without broadcasting");

            var legacyMultiDestroyCount = 0;
            var legacyMultiWriter = new ControlledPhysicalMonitorWriter();
            var legacyMultiUpdated =
                MonitorInterop.OwnSetExternalVcpFeature(
                    unknown,
                    unknown.Id,
                    physicals,
                    legacyMultiWriter,
                    delegate { legacyMultiDestroyCount += 1; },
                    0x10,
                    51);
            Expect(
                !legacyMultiUpdated &&
                legacyMultiWriter.Handles.Count == 0 &&
                legacyMultiDestroyCount == 1,
                "an unknown ordinal with multiple physical monitors must fail conservatively without broadcasting");

            var mismatch = Monitor(
                target.Id,
                "Changed Physical Panel",
                target.Brightness.Value);
            mismatch.PhysicalMonitorOrdinal = 1;
            var mismatchDestroyCount = 0;
            var mismatchWriter = new ControlledPhysicalMonitorWriter();
            var mismatchUpdated =
                MonitorInterop.OwnSetExternalVcpFeature(
                    mismatch,
                    mismatch.Id,
                    physicals,
                    mismatchWriter,
                    delegate { mismatchDestroyCount += 1; },
                    0x12,
                    52);
            Expect(
                !mismatchUpdated &&
                mismatchWriter.Handles.Count == 0 &&
                mismatchDestroyCount == 1,
                "ordinal writes must reject a mismatched physical descriptor without writing another handle");

            Console.WriteLine(
                "METRIC ordinal-write successful-writes=3 success-destroys=" +
                successDestroyCount + " exception-destroys=" +
                exceptionDestroyCount + " legacy-single-writes=" +
                legacySingleWriter.Handles.Count +
                " legacy-multi-writes=" + legacyMultiWriter.Handles.Count);
        }

        private static void VerifyMccsCapabilitiesParser()
        {
            ExpectValues(
                "vcp(10 12 60(11 12 0F 10))",
                0x11, 0x12, 0x0F, 0x10);
            ExpectValues(
                "(vcp(60(11120f10)))",
                0x11, 0x12, 0x0F, 0x10);
            ExpectValues(
                "VCP(60(1b 11))",
                0x1B, 0x11);
            ExpectValues(
                "vcp(10 12)",
                new int[0]);
            ExpectValues(
                "vcp(60(11 12 11 0F 12))",
                0x11, 0x12, 0x0F);
            ExpectMalformedDoesNotThrow(
                "vcp(60(11 12)");
            ExpectMalformedDoesNotThrow(
                "vcp(60(111))");
            ExpectMalformedDoesNotThrow(
                "vcp(60(11 12) invalid)");
            ExpectValues(
                "60(11 12) vcp(10 12)",
                new int[0]);
            ExpectValues(
                "vcp(14(60(11 12)) 10 12)",
                new int[0]);
            ExpectValues(
                "vcp(14(05 08 0B) 60(0F 10) 62(01 02))",
                0x0F, 0x10);
            ExpectMalformedDoesNotThrow(
                "vcp(14(05 08) 60(11 zz))");
        }

        private static void VerifyNativeCapabilityBoundaries()
        {
            var handle = new IntPtr(0x1234);

            var zeroReader =
                new ControlledCapabilitiesReader(
                    0,
                    "vcp(60(11 12))");
            var zeroValues = MonitorInterop.ReadInputSources(
                handle,
                zeroReader);
            Expect(
                zeroValues.Count == 0 &&
                zeroReader.RequestCount == 0,
                "zero capability length must return empty without allocating or requesting");
            ExpectReadOnly(
                zeroValues,
                "zero capability length must return a read-only list");

            var maximumReader =
                new ControlledCapabilitiesReader(
                    65536,
                    "vcp(60(11 12))");
            var maximumValues = MonitorInterop.ReadInputSources(
                handle,
                maximumReader);
            Expect(
                maximumValues.SequenceEqual(
                    new[] { 0x11, 0x12 }) &&
                maximumReader.RequestCount == 1 &&
                maximumReader.LastCapacity == 65536 &&
                maximumReader.LastRequestedLength == 65536 &&
                maximumReader.LastHandle == handle,
                "maximum capability length must allocate and request exactly 65,536 characters");

            var oversizedReader =
                new ControlledCapabilitiesReader(
                    65537,
                    "vcp(60(11 12))");
            var oversizedValues = MonitorInterop.ReadInputSources(
                handle,
                oversizedReader);
            Expect(
                oversizedValues.Count == 0 &&
                oversizedReader.RequestCount == 0,
                "capability length above 65,536 must be rejected before allocation or request");

            var destroyed = false;
            var destroyCount = 0;
            var physicals =
                new[]
                {
                    new MonitorInterop.PhysicalMonitor
                    {
                        hPhysicalMonitor = handle,
                        szPhysicalMonitorDescription =
                            "Native Boundary A"
                    },
                    new MonitorInterop.PhysicalMonitor
                    {
                        hPhysicalMonitor = new IntPtr(0x5678),
                        szPhysicalMonitorDescription =
                            "Native Boundary B"
                    }
                };
            var physicalReader =
                new ControlledPhysicalMonitorReader(
                    128,
                    "vcp(60(0F 10 11 12))",
                    delegate { return destroyed; });
            var discovered =
                MonitorInterop.OwnPhysicalMonitors(
                    "DISPLAY-NATIVE",
                    physicals,
                    physicalReader,
                    delegate
                    {
                        destroyCount += 1;
                        destroyed = true;
                    });
            Expect(
                discovered.Count == 2 &&
                discovered.All(
                    delegate(
                        MonitorInterop.ExternalMonitor monitor)
                    {
                        return monitor.InputSources.SequenceEqual(
                            new[]
                            {
                                0x0F,
                                0x10,
                                0x11,
                                0x12
                            });
                    }) &&
                physicalReader.RequestAfterDestroyCount == 0 &&
                physicalReader.CapabilityHandles.SequenceEqual(
                    new[]
                    {
                        handle,
                        new IntPtr(0x5678)
                    }) &&
                destroyCount == 1 &&
                destroyed,
                "physical-array owner must parse every monitor before exactly-once destruction");

            var exceptionDestroyCount = 0;
            var throwingPhysicalReader =
                new ControlledPhysicalMonitorReader(
                    128,
                    "vcp(60(11 12))",
                    delegate { return false; });
            throwingPhysicalReader.ThrowOnBrightness = true;
            var ownerThrew = false;
            try
            {
                MonitorInterop.OwnPhysicalMonitors(
                    "DISPLAY-OWNER-EXCEPTION",
                    physicals,
                    throwingPhysicalReader,
                    delegate
                    {
                        exceptionDestroyCount += 1;
                    });
            }
            catch (InvalidOperationException)
            {
                ownerThrew = true;
            }
            Expect(
                ownerThrew &&
                exceptionDestroyCount == 1,
                "physical-array owner must destroy exactly once when discovery throws");

            var exceptionMonitor =
                MonitorInterop.CreateExternalMonitor(
                    "DISPLAY-EXCEPTION",
                    "Capability Exception",
                    true,
                    3,
                    99,
                    47,
                    true,
                    53,
                    91,
                    true,
                    0x12,
                    delegate
                    {
                        throw new InvalidOperationException(
                            "Injected capability failure.");
                    });
            Expect(
                exceptionMonitor.BrightnessSupported &&
                exceptionMonitor.MinimumBrightness == 3 &&
                exceptionMonitor.MaximumBrightness == 99 &&
                exceptionMonitor.CurrentBrightness == 47 &&
                exceptionMonitor.Contrast == 53 &&
                exceptionMonitor.MaxContrast == 91 &&
                exceptionMonitor.InputSourceSupported &&
                exceptionMonitor.InputSource == 0x12 &&
                exceptionMonitor.InputSources.Count == 0,
                "capability exceptions must retain brightness, contrast, and current input discovery");
            ExpectReadOnly(
                exceptionMonitor.InputSources,
                "capability exceptions must expose an empty read-only source list");
        }

        private static void VerifyInputSourceCopyChain()
        {
            var discoveryBacking =
                new List<int> { 0x11, 0x12, 0x1B };
            IList<int> discoveryValues =
                discoveryBacking.AsReadOnly();
            var external =
                MonitorInterop.CreateExternalMonitor(
                    "DISPLAY-COPY",
                    "Copy Chain",
                    true,
                    0,
                    100,
                    50,
                    true,
                    50,
                    100,
                    true,
                    0x11,
                    delegate { return discoveryValues; });
            external.PhysicalMonitorOrdinal = 1;
            Expect(
                !object.ReferenceEquals(
                    discoveryValues,
                    external.InputSources) &&
                external.InputSources.SequenceEqual(
                    new[] { 0x11, 0x12, 0x1B }),
                "discovery to ExternalMonitor must copy input-source values");
            ExpectReadOnly(
                external.InputSources,
                "ExternalMonitor input-source values must be read-only");
            discoveryBacking[0] = 0x01;
            discoveryBacking.Add(0x02);
            Expect(
                external.InputSources.SequenceEqual(
                    new[] { 0x11, 0x12, 0x1B }),
                "ExternalMonitor values must ignore discovery-list mutation");

            var externalBacking =
                new List<int>(external.InputSources);
            external.InputSources =
                externalBacking.AsReadOnly();
            var monitor =
                MonitorService.CreateExternalMonitorInfo(
                    external);
            Expect(
                !object.ReferenceEquals(
                    external.InputSources,
                    monitor.SupportedInputSources) &&
                monitor.PhysicalMonitorOrdinal == 1 &&
                monitor.SupportedInputSources.SequenceEqual(
                    new[] { 0x11, 0x12, 0x1B }),
                "ExternalMonitor to MonitorInfo must preserve physical ordinal and copy input-source values");
            ExpectReadOnly(
                monitor.SupportedInputSources,
                "MonitorInfo supported input-source values must be read-only");
            externalBacking[0] = 0x03;
            externalBacking.Add(0x04);
            Expect(
                monitor.SupportedInputSources.SequenceEqual(
                    new[] { 0x11, 0x12, 0x1B }),
                "MonitorInfo values must ignore ExternalMonitor-list mutation");

            var monitorBacking =
                new List<int>(monitor.SupportedInputSources);
            monitor.SupportedInputSources =
                monitorBacking.AsReadOnly();
            var snapshot = Snapshot(monitor);
            monitorBacking[0] = 0x0F;
            monitorBacking.Add(0x10);
            var firstRead = snapshot.Monitors;
            var secondRead = snapshot.Monitors;
            Expect(
                !object.ReferenceEquals(
                    firstRead[0],
                    secondRead[0]) &&
                !object.ReferenceEquals(
                    firstRead[0].SupportedInputSources,
                    secondRead[0].SupportedInputSources) &&
                firstRead[0].PhysicalMonitorOrdinal == 1 &&
                secondRead[0].PhysicalMonitorOrdinal == 1 &&
                firstRead[0].SupportedInputSources.SequenceEqual(
                    secondRead[0].SupportedInputSources) &&
                firstRead[0].SupportedInputSources.SequenceEqual(
                    new[] { 0x11, 0x12, 0x1B }),
                "successive snapshot reads must preserve physical ordinal and return distinct monitor and nested list instances with equal values");
            ExpectReadOnly(
                firstRead[0].SupportedInputSources,
                "snapshot supported input-source values must be read-only");

            var ordinalZero = Monitor(
                monitor.Id,
                monitor.Name,
                monitor.Brightness.Value);
            ordinalZero.PhysicalMonitorOrdinal = 0;
            var ordinalKeys = BrightnessRow.CreateReconciliationDeviceKeys(
                new[] { ordinalZero, monitor },
                404);
            Expect(
                BrightnessRow.CreateDeviceKey(ordinalZero) !=
                    BrightnessRow.CreateDeviceKey(monitor) &&
                ordinalKeys.Distinct(StringComparer.OrdinalIgnoreCase).Count() == 2 &&
                ordinalKeys.All(
                    delegate(string key)
                    {
                        return key.IndexOf(
                            "AMBIGUOUS",
                            StringComparison.OrdinalIgnoreCase) < 0;
                    }),
                "physical ordinal must distinguish advanced-cache and row identities for duplicate descriptions");
        }

        private static void VerifyInputSourceSemantics()
        {
            Expect(
                InputSourceNames.GetName(0x11) == "HDMI-1" &&
                InputSourceNames.GetName(0x12) == "HDMI-2" &&
                InputSourceNames.GetName(0x0F) == "DisplayPort-1" &&
                InputSourceNames.GetName(0x10) == "DisplayPort-2",
                "input-source labels must use standard MCCS semantic values");
            Expect(
                InputSourceNames.GetName(0x1B) == "Input 0x1B",
                "unknown input-source labels must use invariant hexadecimal");

            var reported = InputSourceNames.GetSelectableValues(
                new List<int> { 0x1B, 0x11, 0x1B },
                0x2A);
            Expect(
                reported.SequenceEqual(
                    new[] { 0x1B, 0x11, 0x2A }),
                "reported input sources must retain first order, unknown values, and an unreported current value");
            Expect(
                reported.All(
                    delegate(int value)
                    {
                        return InputSourceNames.GetName(value) !=
                            "USB-C";
                    }),
                "input-source semantics must not invent a universal USB-C option");

            var fallback = InputSourceNames.GetSelectableValues(
                new int[0],
                null);
            Expect(
                fallback.SequenceEqual(
                    new[] { 0x0F, 0x10, 0x11, 0x12 }),
                "input-source fallback must contain only conservative DisplayPort and HDMI values");

            var mutableValues =
                new List<int> { 0x11, 0x12, 0x1B };
            var sourceMonitor = Monitor(
                "DISPLAY-IMMUTABLE",
                "Immutable Panel",
                50);
            sourceMonitor.SupportedInputSources = mutableValues;
            var snapshot = Snapshot(sourceMonitor);
            mutableValues[0] = 0x01;
            mutableValues.Add(0x02);
            var copiedValues =
                snapshot.Monitors[0].SupportedInputSources;
            Expect(
                copiedValues != null &&
                copiedValues.SequenceEqual(
                    new[] { 0x11, 0x12, 0x1B }),
                "monitor snapshots must copy supported input-source values");
            ExpectReadOnly(
                copiedValues,
                "monitor snapshots must expose supported input-source values as read-only");
        }

        private static void ExpectValues(
            string capabilities,
            params int[] expected)
        {
            IList<int> actual;
            try
            {
                actual =
                    MccsCapabilitiesParser.ParseInputSourceValues(
                        capabilities);
            }
            catch (Exception ex)
            {
                Expect(
                    false,
                    "MCCS parser threw " +
                    ex.GetType().Name +
                    " for " +
                    capabilities);
                return;
            }

            Expect(
                actual != null &&
                actual.SequenceEqual(expected),
                "MCCS parser values for " + capabilities);
            ExpectReadOnly(
                actual,
                "MCCS parser must return a read-only value list");
        }

        private static void ExpectMalformedDoesNotThrow(
            string capabilities)
        {
            try
            {
                var values =
                    MccsCapabilitiesParser.ParseInputSourceValues(
                        capabilities);
                Expect(
                    values != null && values.Count == 0,
                    "malformed MCCS capabilities must return an empty list");
                ExpectReadOnly(
                    values,
                    "malformed MCCS capabilities must return a read-only list");
            }
            catch (Exception ex)
            {
                Expect(
                    false,
                    "malformed MCCS capabilities threw " +
                    ex.GetType().Name);
            }
        }

        private static void ExpectReadOnly(
            IList<int> values,
            string message)
        {
            if (values == null)
            {
                Expect(false, message);
                return;
            }

            try
            {
                values.Add(0x7F);
                Expect(false, message);
            }
            catch (NotSupportedException)
            {
                Expect(true, message);
            }
        }

        private static void VerifyShellNavigation()
        {
            var feed = new SnapshotFeed();
            feed.Enqueue(Snapshot(Monitor("DISPLAY-A", "Panel A", 40)));
            var scheduler = new MonitorCommandScheduler();
            var commands = new AppCommandRegistry();
            var warmup = Stopwatch.StartNew();
            WpfFirstFrameWarmup.Prepare();
            WpfFirstFrameWarmup.Prepare();
            warmup.Stop();
            Console.WriteLine(
                "METRIC wpf-first-frame-warmup-ms=" +
                warmup.ElapsedMilliseconds);
            GC.Collect();
            GC.WaitForPendingFinalizers();
            GC.Collect();
            var firstFrame = Stopwatch.StartNew();
            var shell = new ProductShellWindow(
                AppSettings.CreateDefault(),
                new MonitorSnapshotService(feed.Next, TimeSpan.FromSeconds(2)),
                scheduler,
                commands);
            var constructedMilliseconds = firstFrame.ElapsedMilliseconds;

            var shellBorder = (Border)Field(shell, "shellBorder");
            var windowChrome = System.Windows.Shell.WindowChrome.GetWindowChrome(
                shell);
            Expect(
                shellBorder.CornerRadius == new CornerRadius(0) &&
                shellBorder.BorderThickness == new Thickness(0) &&
                windowChrome != null &&
                windowChrome.CaptionHeight == 0 &&
                windowChrome.GlassFrameThickness == new Thickness(0),
                "the product shell must use one DWM-owned outline over a full-client WPF surface without a second rounded border");

            var initialContent = shell.ActivePageContent;
            Expect(
                Field(shell, "quickBrightnessPage") == null &&
                Field(shell, "settingsPage") == null &&
                Field(shell, "aboutPage") == null,
                "inactive product pages must not be constructed before first navigation");
            var content = (FrameworkElement)shell.Content;
            content.Measure(new Size(820, 560));
            var measureMilliseconds = firstFrame.ElapsedMilliseconds;
            content.Arrange(new Rect(0, 0, 820, 560));
            var arrangeMilliseconds = firstFrame.ElapsedMilliseconds;
            content.UpdateLayout();
            var layoutMilliseconds = firstFrame.ElapsedMilliseconds;
            var renderCheckpoint = false;
            Dispatcher.CurrentDispatcher.BeginInvoke(
                new Action(delegate { renderCheckpoint = true; }),
                DispatcherPriority.Render);
            PumpUntil(
                delegate { return renderCheckpoint; },
                1000,
                "initial shell render-priority checkpoint");
            var checkpointMilliseconds = firstFrame.ElapsedMilliseconds;
            var firstFrameBitmap =
                new System.Windows.Media.Imaging.RenderTargetBitmap(
                    820,
                    560,
                    96,
                    96,
                    PixelFormats.Pbgra32);
            firstFrameBitmap.Render(content);
            var blankPixelFraction = BlankPixelFraction(firstFrameBitmap);
            firstFrame.Stop();
            Expect(
                firstFrame.ElapsedMilliseconds <= 100,
                "product shell construction, initial layout, render checkpoint, and offscreen frame must complete within 100ms");
            Expect(
                blankPixelFraction < 0.50,
                "the first render-priority frame must not be predominantly white or transparent");
            Console.WriteLine(
                "METRIC shell-first-frame-ms=" +
                firstFrame.ElapsedMilliseconds);
            Console.WriteLine(
                "METRIC shell-first-frame-blank-percent=" +
                (blankPixelFraction * 100).ToString(
                    "0.00", CultureInfo.InvariantCulture));
            Console.WriteLine(
                "METRIC shell-first-frame-phases constructed=" +
                constructedMilliseconds + " layout=" +
                layoutMilliseconds + " measure=" +
                measureMilliseconds + " arrange=" +
                arrangeMilliseconds + " checkpoint=" +
                checkpointMilliseconds + " rendered=" +
                firstFrame.ElapsedMilliseconds);
            PumpDispatcherUntilIdle(
                4000,
                "deferred product shell icon load");
            Expect(
                Field(shell, "iconLoadOperation") == null,
                "deferred window icon operation must settle after the first frame is scheduled");
            Expect(
                shell.ActivePage == ProductPage.Displays &&
                initialContent is DisplaysPage,
                "shell must host Displays initially");
            var navigation =
                (IDictionary)Field(shell, "navigationButtons");
            Expect(
                !navigation.Contains(ProductPage.QuickBrightness),
                "preset editing must live under Settings, not primary navigation");
            Expect(
                shell.TryShowPage(ProductPage.Settings) &&
                shell.ActivePageContent is SettingsPage,
                "Settings navigation must select the registered page");
            var firstSettingsPage = Field(shell, "settingsPage");
            var presetLinkField = firstSettingsPage.GetType().GetField(
                "quickPresetsButton",
                System.Reflection.BindingFlags.Instance |
                System.Reflection.BindingFlags.NonPublic);
            object firstQuickPage = null;
            Expect(
                presetLinkField != null,
                "Settings must expose a secondary brightness preset editor link");
            if (presetLinkField != null)
            {
                var presetLink = (Button)presetLinkField.GetValue(
                    firstSettingsPage);
                Expect(
                    presetLink.Content is StackPanel,
                    "Settings preset command must use the shared icon-and-label treatment");
                presetLink.RaiseEvent(
                    new RoutedEventArgs(Button.ClickEvent));
                Expect(
                    shell.ActivePage == ProductPage.QuickBrightness &&
                    shell.ActivePageContent is QuickBrightnessPage,
                    "Settings preset link must open the cached editor page");
                firstQuickPage = Field(shell, "quickBrightnessPage");
                shell.TryShowPage(ProductPage.Settings);
            }
            Expect(
                shell.TryShowPage(ProductPage.Displays) &&
                shell.ActivePage == ProductPage.Displays &&
                object.ReferenceEquals(initialContent, shell.ActivePageContent),
                "returning from Settings must reuse the Displays page");
            Expect(
                shell.TryShowPage(ProductPage.Settings) &&
                object.ReferenceEquals(
                    firstSettingsPage, Field(shell, "settingsPage")),
                "returning to Settings must reuse its lazy page object");
            shell.TryShowPage(ProductPage.Displays);

            shell.UpdateNavigationLayout(700);
            Expect(
                Math.Abs(NavigationWidth(shell) - 56) < 0.1,
                "700px shell must use the reachable 56px rail");
            var compactSettingsButton =
                NavigationButton(shell, ProductPage.Settings);
            var compactToolTip = compactSettingsButton.ToolTip as ToolTip;
            Expect(
                compactToolTip != null &&
                Convert.ToString(compactToolTip.Content) ==
                    Localizer.Get("settings"),
                "compact navigation must retain a themed icon explanation");
            Expect(
                NavigationLabel(
                    shell, ProductPage.Settings).Visibility ==
                    Visibility.Collapsed,
                "700px shell must hide navigation labels");

            shell.UpdateNavigationLayout(820);
            Expect(
                Math.Abs(NavigationWidth(shell) - 154) < 0.1,
                "820px shell must restore the 154px rail");

            var settingsButton =
                NavigationButton(shell, ProductPage.Settings);
            var settingsLabel =
                NavigationLabel(shell, ProductPage.Settings);
            Expect(
                double.IsNaN(settingsButton.Width) &&
                settingsButton.HorizontalAlignment == HorizontalAlignment.Stretch,
                "navigation buttons must stretch instead of keeping action width");
            Expect(
                settingsButton.IsEnabled &&
                settingsButton.ToolTip == null &&
                AutomationProperties.GetName(settingsButton) == settingsLabel.Text,
                "labeled navigation must not open a redundant Tooltip HWND");
            Expect(
                shell.TryShowPage(ProductPage.Displays) &&
                object.ReferenceEquals(
                    initialContent, shell.ActivePageContent),
                "returning to Displays must reuse its page object");
            Expect(
                shell.TryShowPage(ProductPage.QuickBrightness) &&
                object.ReferenceEquals(
                    firstQuickPage, Field(shell, "quickBrightnessPage")),
                "returning to Quick brightness must reuse its lazy page object");
            Expect(
                shell.TryShowPage(ProductPage.About) &&
                shell.ActivePageContent is AboutPage,
                "About navigation must create the real page");
            var firstAboutPage = Field(shell, "aboutPage");
            shell.TryShowPage(ProductPage.Displays);
            Expect(
                shell.TryShowPage(ProductPage.About) &&
                object.ReferenceEquals(
                    firstAboutPage, Field(shell, "aboutPage")),
                "returning to About must reuse its lazy page object");
            shell.TryShowPage(ProductPage.Displays);

            content.Measure(new Size(820, 560));
            content.Arrange(new Rect(0, 0, 820, 560));
            content.UpdateLayout();
            var naturalLabel = new TextBlock
            {
                Text = settingsLabel.Text,
                FontFamily = settingsLabel.FontFamily,
                FontSize = settingsLabel.FontSize,
                FontStyle = settingsLabel.FontStyle,
                FontWeight = settingsLabel.FontWeight,
                FontStretch = settingsLabel.FontStretch
            };
            naturalLabel.Measure(
                new Size(double.PositiveInfinity, double.PositiveInfinity));
            Expect(
                settingsLabel.Visibility == Visibility.Visible &&
                settingsLabel.ActualWidth + 0.5 >= naturalLabel.DesiredSize.Width,
                "Settings must fit without trimming at 820px");

            shell.AllowClose();
            shell.Close();
            scheduler.Dispose();
        }

        private static void VerifyCommandToolTipDismissal()
        {
            var owner = new Window();
            var titleBar = (Grid)Theme.BuildTitleBar("Probe", owner);
            var captionActions = titleBar.Children
                .OfType<StackPanel>()
                .First();
            var captionButton = captionActions.Children
                .OfType<Button>()
                .First();
            var captionToolTip = captionButton.ToolTip as ToolTip;
            Expect(
                captionToolTip != null &&
                captionToolTip.Style != null &&
                Convert.ToString(captionToolTip.Content) ==
                    Localizer.Get("minimize"),
                "icon-only caption commands must prebuild a themed Tooltip");
            captionButton.RaiseEvent(
                new RoutedEventArgs(Button.ClickEvent));
            Expect(
                !ToolTipService.GetIsEnabled(captionButton),
                "caption command activation must suppress its Tooltip before the window changes");
            captionButton.RaiseEvent(
                new System.Windows.Input.MouseEventArgs(
                    System.Windows.Input.Mouse.PrimaryDevice,
                    0)
                {
                    RoutedEvent = UIElement.MouseLeaveEvent
                });
            Expect(
                ToolTipService.GetIsEnabled(captionButton),
                "caption Tooltip must become available again after pointer leave");
            owner.Close();

            var scheduler = new MonitorCommandScheduler();
            var native = new ControlledFlyoutWindowAdapter
            {
                Handle = new IntPtr(0x6300),
                ToDevice = Matrix.Identity,
                WorkArea = new Rect(0, 0, 1920, 1080)
            };
            var flyout = CreateOffscreenFlyout(
                scheduler,
                new RoundedWindowController(
                    new ControlledWindowRegionAdapter(),
                    new ControlledDwmCornerAdapter()),
                native);
            MountOffscreen(flyout);
            var commandPanel = (Grid)Field(flyout, "commandPanel");
            var monitorScroll = (ScrollViewer)Field(flyout, "monitorScroll");
            Expect(
                Grid.GetRow(commandPanel) < Grid.GetRow(monitorScroll) &&
                commandPanel.RowDefinitions.Count == 3,
                "secondary tray commands must use two compact rows above the bottom-anchored brightness controls");
            var overflowButton = (Button)Field(flyout, "overflowButton");
            var overflowToolTip = overflowButton.ToolTip as ToolTip;
            Expect(
                overflowToolTip != null &&
                overflowToolTip.Style != null &&
                Convert.ToString(overflowToolTip.Content) ==
                    Localizer.Get("more_commands"),
                "tray command entry must prebuild a themed Tooltip");
            overflowButton.RaiseEvent(
                new RoutedEventArgs(Button.ClickEvent));
            Expect(
                flyout.CommandsExpanded &&
                !ToolTipService.GetIsEnabled(overflowButton) &&
                !overflowToolTip.IsOpen,
                "tray command click must dismiss its Tooltip while opening commands");
            InvokePrivate(flyout, "OnClosed", flyout, EventArgs.Empty);
            scheduler.Dispose();
        }

        private static void VerifyResponsiveProductPages()
        {
            var pages = new List<KeyValuePair<string, UserControl>>
            {
                new KeyValuePair<string, UserControl>(
                    "Settings",
                    new SettingsPage(
                        AppSettings.CreateDefault(),
                        delegate(AppSettings value) { })),
                new KeyValuePair<string, UserControl>(
                    "Quick brightness",
                    new QuickBrightnessPage(
                        AppSettings.CreateDefault(),
                        delegate(AppSettings value) { })),
                new KeyValuePair<string, UserControl>(
                    "About",
                    new AboutPage(
                        new AppCommandRegistry(),
                        delegate(Action confirmed) { confirmed(); }))
            };

            try
            {
                foreach (var entry in pages)
                {
                    var page = entry.Value;
                    var root = page.Content as FrameworkElement;
                    Expect(root != null, entry.Key + " must expose a layout root");
                    if (root == null)
                    {
                        continue;
                    }

                    Expect(
                        double.IsNaN(root.Width) &&
                        Math.Abs(root.MaxWidth - 640) < 0.1 &&
                        root.HorizontalAlignment == HorizontalAlignment.Stretch,
                        entry.Key + " must use a stretchable 640-DIP maximum content track");

                    foreach (var viewportWidth in new[] { 520.0, 666.0, 960.0 })
                    {
                        LayoutPage(page, viewportWidth, 720);
                        var expectedWidth = Math.Min(640, viewportWidth - 48);
                        Expect(
                            Math.Abs(root.ActualWidth - expectedWidth) < 0.6,
                            entry.Key + " must fill the available content width and remain bounded at viewport " +
                            viewportWidth.ToString("0", CultureInfo.InvariantCulture) +
                            " (actual " + root.ActualWidth.ToString("0.0", CultureInfo.InvariantCulture) + ")");
                    }

                    foreach (var scale in new[] { 1.25, 1.50, 2.00 })
                    {
                        var logicalWidth = 820 / scale;
                        LayoutPage(page, logicalWidth, 720 / scale);
                        Expect(
                            root.ActualWidth <= 640.1 &&
                            (root.ActualWidth + root.Margin.Left + root.Margin.Right) * scale <= 820.6,
                            entry.Key + " must fit without horizontal clipping at " +
                            (scale * 100).ToString("0", CultureInfo.InvariantCulture) + "% scale");
                    }
                }
            }
            finally
            {
                foreach (var entry in pages)
                {
                    var disposable = entry.Value as IDisposable;
                    if (disposable != null)
                    {
                        disposable.Dispose();
                    }
                }
            }
        }

        private static void LayoutPage(
            FrameworkElement page,
            double width,
            double height)
        {
            page.Measure(new Size(width, height));
            page.Arrange(new Rect(0, 0, width, height));
            page.UpdateLayout();
        }

        private static double BlankPixelFraction(
            System.Windows.Media.Imaging.BitmapSource bitmap)
        {
            var stride = bitmap.PixelWidth * 4;
            var pixels = new byte[stride * bitmap.PixelHeight];
            bitmap.CopyPixels(pixels, stride, 0);
            var blank = 0;
            var total = bitmap.PixelWidth * bitmap.PixelHeight;
            for (var index = 0; index < pixels.Length; index += 4)
            {
                var blue = pixels[index];
                var green = pixels[index + 1];
                var red = pixels[index + 2];
                var alpha = pixels[index + 3];
                if (alpha < 240 ||
                    (red >= 250 && green >= 250 && blue >= 250))
                {
                    blank += 1;
                }
            }

            return total == 0 ? 1 : (double)blank / total;
        }

        private static void VerifyDisplaysPage()
        {
            var feed = new SnapshotFeed();
            feed.Enqueue(SnapshotWithPrimary(
                "DISPLAY-A",
                Monitor("DISPLAY-A", "Zulu Panel A", 40),
                Monitor("DISPLAY-B", "Middle Panel B", 55)));
            var interaction = new ControlledInteractionState();
            var writer = new ControlledMonitorWriter();
            var scheduler = new MonitorCommandScheduler();
            var page = new DisplaysPage(
                AppSettings.CreateDefault(),
                new MonitorSnapshotService(feed.Next, TimeSpan.FromSeconds(2)),
                scheduler,
                writer,
                interaction);

            Refresh(page);
            var firstA = FindRow(page, "DISPLAY-A");
            var firstB = FindRow(page, "DISPLAY-B");
            var brightnessA = Field(firstA, "brightnessControl");
            var sliderA = (Slider)Field(brightnessA, "slider");
            Expect(firstA != null && firstB != null, "initial rows must exist");
            var readyElement = (FrameworkElement)Property(firstA, "Element");
            var loadingElement = (FrameworkElement)typeof(DisplaysPage)
                .GetMethod(
                    "BuildLoadingRow",
                    System.Reflection.BindingFlags.Instance |
                    System.Reflection.BindingFlags.NonPublic)
                .Invoke(page, null);
            var readyStack = (StackPanel)((Border)readyElement).Child;
            var loadingGrid = (Grid)((Border)loadingElement).Child;
            var readyBands = readyStack.Children.Cast<FrameworkElement>()
                .ToArray();
            var readyControl = (Grid)Property(brightnessA, "Element");
            var loadingControl = (Grid)loadingGrid.Children[1];
            var readyIdentity = (FrameworkElement)Property(
                firstA, "IdentityElement");
            var readyRail = (FrameworkElement)Property(
                Field(firstA, "quickBrightnessRail"), "Element");
            var loadingRail = (FrameworkElement)loadingGrid.Children[2];
            var readyDisclosure = (FrameworkElement)Field(firstA, "moreControls");
            var loadingDisclosure = (FrameworkElement)loadingGrid.Children[3];
            var readyValueGroup = readyControl.Children
                .OfType<StackPanel>()
                .First(item => Grid.GetColumn(item) == 4);
            var loadingValueGroup = loadingControl.Children
                .OfType<StackPanel>()
                .First(item => Grid.GetColumn(item) == 4);
            var readyParent = VisualTreeHelper.GetParent(readyElement) as Panel;
            Expect(readyParent != null, "mounted ready row must have a panel parent");
            var readyParentIndex = readyParent.Children.IndexOf(readyElement);
            readyParent.Children.Remove(readyElement);
            var readyHost = new Border { Child = readyElement };
            var loadingHost = new Border { Child = loadingElement };
            foreach (var scale in new[] { 1.0, 1.25, 1.5, 2.0 })
            {
                LayoutAndRenderScaledRow(readyHost, readyElement, scale);
                LayoutAndRenderScaledRow(loadingHost, loadingElement, scale);
                var scaleName = (scale * 100).ToString(
                    "0", CultureInfo.InvariantCulture) + "%";
                Console.WriteLine(
                    "METRIC monitor-row-heights-" + scaleName + " ready=" +
                    readyHost.ActualHeight + " loading=" +
                    loadingHost.ActualHeight);
                ExpectSamePixelBounds(
                    BoundsRelativeTo(readyElement, readyHost),
                    BoundsRelativeTo(loadingElement, loadingHost),
                    "monitor total", scaleName);
                for (var band = 0; band < readyBands.Length; band += 1)
                {
                    ExpectSamePixelBounds(
                        BoundsRelativeTo(readyBands[band], readyHost),
                        BoundsRelativeTo(
                            loadingGrid.Children[band] as FrameworkElement,
                            loadingHost),
                        "monitor band " + band, scaleName);
                }
                for (var column = 0;
                    column < readyControl.ColumnDefinitions.Count;
                    column += 1)
                {
                    var readyWidth =
                        readyControl.ColumnDefinitions[column].Width;
                    var loadingWidth =
                        loadingControl.ColumnDefinitions[column].Width;
                    Expect(
                        readyWidth.GridUnitType == loadingWidth.GridUnitType &&
                        Math.Abs(readyWidth.Value - loadingWidth.Value) < 0.1,
                        "loading brightness column " + column +
                        " must share the mounted production GridLength at " +
                        scaleName);
                    ExpectSamePixelBounds(
                        ColumnBoundsRelativeTo(
                            readyControl, column, readyHost),
                        ColumnBoundsRelativeTo(
                            loadingControl, column, loadingHost),
                        "brightness column " + column, scaleName);
                }
                ExpectSamePixelBounds(
                    BoundsRelativeTo(readyIdentity, readyHost),
                    BoundsRelativeTo(
                        loadingGrid.Children[0] as FrameworkElement,
                        loadingHost),
                    "monitor identity", scaleName);
                ExpectSamePixelBounds(
                    BoundsRelativeTo(readyControl, readyHost),
                    BoundsRelativeTo(loadingControl, loadingHost),
                    "brightness control", scaleName);
                ExpectSamePixelBounds(
                    BoundsRelativeTo(readyRail, readyHost),
                    BoundsRelativeTo(loadingRail, loadingHost),
                    "preset rail", scaleName);
                ExpectSamePixelBounds(
                    BoundsRelativeTo(readyDisclosure, readyHost),
                    BoundsRelativeTo(loadingDisclosure, loadingHost),
                    "disclosure", scaleName);
                ExpectSamePixelBounds(
                    BoundsRelativeTo(readyValueGroup, readyHost),
                    BoundsRelativeTo(loadingValueGroup, loadingHost),
                        "value group", scaleName);
            }
            readyHost.Child = null;
            readyElement.LayoutTransform = Transform.Identity;
            readyParent.Children.Insert(readyParentIndex, readyElement);
            loadingHost.Child = null;
            loadingElement.LayoutTransform = Transform.Identity;

            interaction.Active = true;
            feed.Enqueue(SnapshotWithPrimary(
                "DISPLAY-B",
                Monitor("DISPLAY-B", "Middle Panel B", 58),
                Monitor("DISPLAY-A", "Zulu Panel A", 30)));
            Refresh(page);
            Expect(
                object.ReferenceEquals(firstA, FindRow(page, "DISPLAY-A")) &&
                object.ReferenceEquals(firstB, FindRow(page, "DISPLAY-B")),
                "reordered snapshots must reuse stable row objects");
            Expect(
                HasDisplayRowOrder(page, firstB, firstA),
                "Displays must move retained rows into B,A visual and UIA order");
            Expect(
                Math.Abs(sliderA.Value - 40) < 0.1,
                "active interaction must suppress snapshot slider replacement");

            feed.Enqueue(SnapshotWithPrimary(
                "DISPLAY-B",
                Monitor("DISPLAY-B", "Middle Panel B", 59),
                Monitor("DISPLAY-C", "Alpha Panel C", 48),
                Monitor("DISPLAY-A", "Zulu Panel A", 31)));
            Refresh(page);
            var firstC = FindRow(page, "DISPLAY-C");
            Expect(
                object.ReferenceEquals(firstA, FindRow(page, "DISPLAY-A")) &&
                object.ReferenceEquals(firstB, FindRow(page, "DISPLAY-B")) &&
                firstC != null,
                "inserting C must retain the existing Displays rows");
            Expect(
                HasDisplayRowOrder(page, firstB, firstC, firstA),
                "Displays must move retained rows around inserted C into B,C,A visual and UIA order");

            interaction.Active = false;
            feed.Enqueue(Snapshot(
                Monitor("DISPLAY-A", "Zulu Panel A", 35)));
            Refresh(page);
            Expect(
                object.ReferenceEquals(firstA, FindRow(page, "DISPLAY-A")) &&
                RowCount(page) == 1,
                "updated snapshots must reuse retained rows and remove missing rows");
            Expect(
                (bool)Field(firstB, "disposed") &&
                (bool)Field(firstC, "disposed"),
                "removed rows must be disposed before detachment");
            Expect(
                Math.Abs(sliderA.Value - 35) < 0.1,
                "inactive rows must accept snapshot values");

            var writeTarget = (MonitorInfo)Field(firstA, "monitor");
            writer.Block(60);
            sliderA.Value = 60;
            Expect(
                ((MonitorInfo)Field(firstA, "monitor")).Brightness == 60,
                "local model must update before a blocked scheduler write");
            Expect(
                (bool)Property(brightnessA, "HasPendingWrite"),
                "blocked write must expose pending state");
            Expect(
                writer.Entered.WaitOne(2000),
                "controlled brightness write did not enter");
            Expect(
                object.ReferenceEquals(writeTarget, writer.LastTarget),
                "queued write must retain its captured monitor target");

            feed.Enqueue(SnapshotWithPrimary(
                "DISPLAY-B",
                Monitor("DISPLAY-B", "Middle Panel B", 50),
                Monitor("DISPLAY-A", "Zulu Panel A", 10)));
            Refresh(page);
            Expect(
                object.ReferenceEquals(firstA, FindRow(page, "DISPLAY-A")) &&
                HasDisplayRowOrder(
                    page,
                    FindRow(page, "DISPLAY-B"),
                    firstA) &&
                Math.Abs(sliderA.Value - 60) < 0.1 &&
                (bool)Property(brightnessA, "HasPendingWrite"),
                "pending Displays write and control identity must survive moving A behind B");

            sliderA.Value = 70;
            sliderA.Value = 80;
            PumpOnce();
            Expect(
                (bool)Property(brightnessA, "HasPendingWrite"),
                "stale or superseded completion must not clear newer pending state");
            writer.Release();
            PumpUntil(
                delegate
                {
                    return !(bool)Property(
                        brightnessA, "HasPendingWrite");
                },
                4000,
                "latest brightness completion");
            Expect(
                writer.Values.Count == 2 &&
                writer.Values[0] == 60 &&
                writer.Values[1] == 80,
                "scheduler must execute the blocked value and latest queued value only");
            Expect(
                ((MonitorInfo)Field(firstA, "monitor")).Brightness == 80,
                "latest completion must preserve the local model");

            writer.FailValue = 90;
            sliderA.Value = 90;
            Expect(
                ((MonitorInfo)Field(firstA, "monitor")).Brightness == 90,
                "erroring write must still update the local model immediately");
            PumpUntil(
                delegate
                {
                    return !(bool)Property(
                        brightnessA, "HasPendingWrite");
                },
                4000,
                "error completion");
            var errorText = (TextBlock)Field(brightnessA, "errorText");
            Expect(
                errorText.Visibility == Visibility.Visible &&
                !string.IsNullOrWhiteSpace(errorText.Text),
                "non-superseded write error must remain visible");

            var refreshFailureButton = (Button)page.GetType().GetMethod(
                "BuildRefreshFailureButton",
                System.Reflection.BindingFlags.Instance |
                System.Reflection.BindingFlags.NonPublic).Invoke(page, null);
            Expect(
                AutomationProperties.GetName(
                    refreshFailureButton) ==
                    Localizer.Get("retry") &&
                refreshFailureButton.Content is StackPanel,
                "display discovery failure must offer an inline retry command");

            writer.FailValue = -1;
            writer.DelayAfterReleaseMilliseconds = 600;
            writer.Block(95);
            sliderA.Value = 95;
            Expect(
                writer.Entered.WaitOne(2000),
                "disposal write did not enter");
            page.Dispose();
            var textAfterDispose = errorText.Text;
            var writeCompletionObserved = new ManualResetEvent(false);
            scheduler.Queue(
                Convert.ToString(Property(firstA, "DeviceKey")),
                MonitorControlKind.InputSource,
                1,
                delegate(int value) { },
                delegate(int value, Exception error)
                {
                    writeCompletionObserved.Set();
                });
            writer.Release();
            PumpUntil(
                delegate
                {
                    return writer.Returned.WaitOne(0) &&
                        writeCompletionObserved.WaitOne(0);
                },
                4000,
                "disposed write and production completion");
            PumpDispatcherUntilIdle(
                4000, "disposed write dispatcher barrier");
            Expect(
                (bool)Field(brightnessA, "disposed") &&
                errorText.Text == textAfterDispose,
                "disposed row must ignore delayed completion mutation");

            scheduler.Dispose();
        }

        private static void VerifyBrightnessWriteRecoveryAndRetry()
        {
            var settings = AppSettings.CreateDefault();
            settings.QuickBrightnessPresets = new List<int>
            {
                68, 72, 75, 90
            };
            var feed = new SnapshotFeed();
            feed.Enqueue(Snapshot(Monitor(
                "DISPLAY-RECOVERY",
                "Recovery Panel",
                68)));
            var writer = new ControlledMonitorWriter();
            var scheduler = new MonitorCommandScheduler();
            var page = new DisplaysPage(
                settings,
                new MonitorSnapshotService(
                    feed.Next,
                    TimeSpan.FromSeconds(2)),
                scheduler,
                writer,
                new ControlledInteractionState());
            Refresh(page);

            var row = FindRow(page, "DISPLAY-RECOVERY");
            var control = Field(row, "brightnessControl");
            var slider = (Slider)Field(control, "slider");
            var input = (TextBox)Field(control, "valueInput");
            var buttons = (IList)Field(row, "quickBrightnessButtons");
            var stateField = control.GetType().GetField(
                "brightnessState",
                System.Reflection.BindingFlags.Instance |
                System.Reflection.BindingFlags.NonPublic);
            Expect(stateField != null,
                "brightness controls must own a BrightnessControlState");
            if (stateField == null)
            {
                page.Dispose();
                scheduler.Dispose();
                return;
            }
            var state = stateField.GetValue(control);
            Expect((int)Property(state, "ConfirmedValue") == 68 &&
                slider.Value == 68,
                "mounted brightness must initialize confirmation from its snapshot");

            writer.FailValue = 72;
            var target = FindPreset(buttons, 72);
            target.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
            Expect(slider.Value == 72 && input.Text == "72" &&
                Convert.ToString(target.Tag) == "Selected",
                "preset target must become visible before its writer completes");
            PumpUntil(delegate
            {
                return Convert.ToString(Property(state, "Feedback")) == "Failed";
            }, 4000, "brightness failure completion");

            var error = (TextBlock)Field(control, "errorText");
            var confirmed = FindPreset(buttons, 68);
            var retry = (Button)Field(control, "retryButton");
            var restore = (Button)Field(control, "restoreButton");
            var recovery = (StackPanel)Field(control, "recoveryPanel");
            Expect(slider.Value == 68 && input.Text == "68" &&
                Convert.ToString(confirmed.Tag) == "Selected",
                "failed brightness must restore slider, input, and preset selection to confirmation");
            Expect(HasVisibleAncestors(error) && error.Text.Contains("72") &&
                error.Text.Contains("68"),
                "failed brightness status must identify attempted and confirmed values");
            Expect(retry.Visibility == Visibility.Visible && retry.IsEnabled &&
                retry.Focusable && !string.IsNullOrWhiteSpace(
                    AutomationProperties.GetName(retry)),
                "Retry must be visible, enabled, keyboard focusable, and named");
            Expect(restore.Visibility == Visibility.Visible && restore.IsEnabled &&
                restore.Focusable && !string.IsNullOrWhiteSpace(
                    AutomationProperties.GetName(restore)),
                "Restore must be visible, enabled, keyboard focusable, and named");

            feed.Enqueue(Snapshot(Monitor(
                "DISPLAY-RECOVERY",
                "Recovery Panel",
                68)));
            Refresh(page);
            PumpOnce();
            Expect(slider.Value == 68 && input.Text == "68" &&
                HasVisibleAncestors(recovery) && retry.Visibility == Visibility.Visible &&
                restore.Visibility == Visibility.Visible &&
                retry.IsEnabled && restore.IsEnabled &&
                (int?)Property(state, "FailedValue") == 72 &&
                error.Text.Contains("72") && error.Text.Contains("68"),
                "idle refresh must preserve failed brightness recovery until an explicit resolution");

            writer.FailValue = -1;
            var retryCount = writer.Values.Count;
            retry.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
            Expect((int?)Property(state, "QueuedValue") == 72,
                "Retry must queue the retained failed target after a preserved snapshot");
            PumpUntil(delegate
            {
                return Convert.ToString(Property(state, "Feedback")) == "Confirmed";
            }, 4000, "brightness retry confirmation");
            Expect(writer.Values.Count == retryCount + 1 &&
                writer.Values[writer.Values.Count - 1] == 72 &&
                (int)Property(state, "ConfirmedValue") == 72 &&
                HasVisibleAncestors(error) &&
                error.Text == Localizer.Get("device_synced"),
                "Retry must submit failed target once and confirm it on success");

            writer.FailValue = 75;
            writer.Block(75);
            FindPreset(buttons, 75).RaiseEvent(
                new RoutedEventArgs(Button.ClickEvent));
            Expect(writer.Entered.WaitOne(2000),
                "pending snapshot fixture must begin the controlled write");
            PumpUntil(delegate
            {
                return error.Visibility == Visibility.Visible;
            }, 1000, "pending brightness status");
            Expect(HasVisibleAncestors(error) &&
                error.Text == Localizer.Get("writing_device"),
                "pending brightness status must be effectively visible through its parent panel");
            feed.Enqueue(Snapshot(Monitor(
                "DISPLAY-RECOVERY",
                "Recovery Panel",
                68)));
            Refresh(page);
            Expect(slider.Value == 75 && input.Text == "75" &&
                Convert.ToString(FindPreset(buttons, 75).Tag) == "Selected" &&
                HasVisibleAncestors(error) &&
                error.Text == Localizer.Get("writing_device"),
                "rejected pending snapshot must preserve local value, preset selection, and pending feedback");
            writer.Release();
            writer.FailValue = 75;
            PumpUntil(delegate
            {
                return Convert.ToString(Property(state, "Feedback")) == "Failed";
            }, 4000, "restore setup failure");
            var restoreCount = writer.Values.Count;
            restore.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
            Expect(slider.Value == 72 && input.Text == "72" &&
                writer.Values.Count == restoreCount &&
                Convert.ToString(Property(state, "Feedback")) == "Idle",
                "Restore must return confirmation without another hardware write");

            writer.FailValue = 70;
            writer.Block(70);
            slider.Value = 70;
            Expect(writer.Entered.WaitOne(2000),
                "rapid generation fixture must begin the first write");
            var firstGeneration = (long)Property(state, "Generation");
            slider.Value = 71;
            var secondGeneration = (long)Property(state, "Generation");
            slider.Value = 72;
            InvokePrivate(
                control,
                "ApplyBrightnessWriteResult",
                firstGeneration,
                70,
                new InvalidOperationException("first stale failure"));
            InvokePrivate(
                control,
                "ApplyBrightnessWriteResult",
                secondGeneration,
                71,
                new InvalidOperationException("second stale failure"));
            writer.Release();
            PumpUntil(delegate
            {
                return Convert.ToString(Property(state, "Feedback")) == "Confirmed" &&
                    (int)Property(state, "ConfirmedValue") == 72;
            }, 4000, "rapid latest generation confirmation");
            Expect(slider.Value == 72 && input.Text == "72" &&
                error.Text == Localizer.Get("device_synced"),
                "stale failure and supersession must not revert the latest target");

            page.Dispose();
            scheduler.Dispose();
        }

        private static Button FindPreset(IList buttons, int value)
        {
            foreach (Button button in buttons)
            {
                if (button.DataContext is int && (int)button.DataContext == value)
                {
                    return button;
                }
            }

            throw new InvalidOperationException(
                "Missing quick brightness preset " + value + ".");
        }

        private static bool HasVisibleAncestors(FrameworkElement element)
        {
            for (var current = element;
                current != null;
                current = VisualTreeHelper.GetParent(current) as FrameworkElement)
            {
                if (current.Visibility != Visibility.Visible)
                {
                    return false;
                }
            }

            return true;
        }

        private static void VerifyLazyAdvancedDisclosureAndStaleReplacement()
        {
            var feed = new SnapshotFeed();
            var monitor = Monitor(
                "DISPLAY-LAZY-ADVANCED",
                "Lazy Advanced Panel",
                46);
            feed.Enqueue(Snapshot(monitor));
            var entered = new ManualResetEvent(false);
            var release = new ManualResetEvent(false);
            var readCount = 0;
            var advanced = new MonitorAdvancedCapabilitiesService(
                delegate(MonitorInfo target)
                {
                    var call = Interlocked.Increment(ref readCount);
                    if (call == 1)
                    {
                        entered.Set();
                        release.WaitOne();
                    }
                    return AdvancedState(57, 0x11);
                });
            var scheduler = new MonitorCommandScheduler();
            var page = new DisplaysPage(
                AppSettings.CreateDefault(),
                new MonitorSnapshotService(
                    feed.Next,
                    TimeSpan.FromSeconds(2)),
                scheduler,
                new ControlledMonitorWriter(),
                new ControlledInteractionState(),
                NullTrayWriteStateSink.Instance,
                advanced);

            Refresh(page);
            var row = FindRow(page, monitor.Id);
            Expect(
                row != null && readCount == 0,
                "primary Displays rows must mount without initiating an advanced read");
            var expander = (Expander)Field(row, "moreControls");
            var advancedPanel = (Panel)Field(row, "advancedPanel");
            Expect(
                !expander.IsExpanded &&
                advancedPanel.MinHeight > 0,
                "More controls must mount stable disclosure geometry while collapsed");

            expander.IsExpanded = true;
            Expect(
                entered.WaitOne(2000) &&
                object.ReferenceEquals(row, FindRow(page, monitor.Id)) &&
                Field(row, "contrastControl") == null &&
                Field(row, "inputSourceControl") == null &&
                ((TextBlock)Field(row, "advancedLoadingText")).Visibility ==
                    Visibility.Visible,
                "first disclosure must start the lazy read while the mounted brightness row remains usable with compact placeholders");
            var trayProbeRow = new BrightnessRow(
                monitor,
                WinTheme.Current(),
                scheduler,
                BrightnessRow.CreateDeviceKey(monitor),
                AppSettings.DefaultQuickBrightnessPresets,
                new ControlledMonitorWriter());
            Expect(
                trayProbeRow.Element != null && readCount == 1,
                "tray brightness rows must mount while a slow advanced read is in flight without initiating another advanced read");
            trayProbeRow.Dispose();
            expander.IsExpanded = false;
            expander.IsExpanded = true;
            Expect(
                readCount == 1,
                "a second disclosure generation must share the existing in-flight advanced read");
            release.Set();
            PumpUntil(
                delegate
                {
                    return Field(row, "contrastControl") != null &&
                        Field(row, "inputSourceControl") != null;
                },
                4000,
                "lazy advanced disclosure completion");
            var mountedMonitor = (MonitorInfo)Field(row, "monitor");
            Expect(
                mountedMonitor.Contrast == 57 &&
                mountedMonitor.InputSource == 0x11 &&
                mountedMonitor.SupportedInputSources.SequenceEqual(
                    new[] { 0x11, 0x12, 0x0F, 0x10 }),
                "matching advanced completion must apply immutable MCCS state to the mounted row");
            ExpectReadOnly(
                mountedMonitor.SupportedInputSources,
                "mounted advanced source values must be read-only");

            expander.IsExpanded = false;
            expander.IsExpanded = true;
            PumpDispatcherUntilIdle(2000, "cached disclosure");
            Expect(
                readCount == 1,
                "two disclosures without invalidation must perform one advanced native read");
            feed.Enqueue(Snapshot(monitor));
            Refresh(page);
            PumpUntil(
                delegate { return readCount == 2; },
                2000,
                "refresh-invalidated disclosure read");
            Expect(
                object.ReferenceEquals(row, FindRow(page, monitor.Id)),
                "explicit Displays refresh must invalidate advanced cache without replacing a stable row");
            Console.WriteLine(
                "METRIC advanced-disclosure native-reads=" + readCount);
            page.Dispose();
            scheduler.Dispose();

            var staleFeed = new SnapshotFeed();
            var ambiguousA = Monitor(
                "DISPLAY-STALE-ADVANCED",
                "Ambiguous Advanced Panel",
                40);
            var ambiguousB = Monitor(
                "DISPLAY-STALE-ADVANCED",
                "Ambiguous Advanced Panel",
                55);
            staleFeed.Enqueue(Snapshot(ambiguousA, ambiguousB));
            var staleEntered = new ManualResetEvent(false);
            var staleRelease = new ManualResetEvent(false);
            var staleAdvanced = new MonitorAdvancedCapabilitiesService(
                delegate(MonitorInfo target)
                {
                    staleEntered.Set();
                    staleRelease.WaitOne();
                    return AdvancedState(73, 0x12);
                });
            var staleScheduler = new MonitorCommandScheduler();
            var stalePage = new DisplaysPage(
                AppSettings.CreateDefault(),
                new MonitorSnapshotService(
                    staleFeed.Next,
                    TimeSpan.FromSeconds(2)),
                staleScheduler,
                new ControlledMonitorWriter(),
                new ControlledInteractionState(),
                NullTrayWriteStateSink.Instance,
                staleAdvanced);
            Refresh(stalePage);
            var staleRow = FindRow(stalePage, ambiguousA.Id);
            ((Expander)Field(staleRow, "moreControls")).IsExpanded = true;
            Expect(
                staleEntered.WaitOne(2000),
                "stale replacement advanced read did not enter");
            staleFeed.Enqueue(Snapshot(Monitor(
                ambiguousA.Id,
                ambiguousA.Name,
                61)));
            Refresh(stalePage);
            var replacement = FindRow(stalePage, ambiguousA.Id);
            Expect(
                !object.ReferenceEquals(staleRow, replacement) &&
                (bool)Field(staleRow, "disposed"),
                "a new reconciliation namespace must replace ambiguous rows before stale advanced completion");
            staleRelease.Set();
            PumpDispatcherUntilIdle(
                4000,
                "stale advanced completion barrier");
            var replacementMonitor = (MonitorInfo)Field(
                replacement,
                "monitor");
            Expect(
                replacementMonitor.Contrast == null &&
                replacementMonitor.InputSource == null &&
                Field(replacement, "contrastControl") == null &&
                Field(replacement, "inputSourceControl") == null,
                "stale advanced completion must not mutate a replacement row");
            stalePage.Dispose();
            staleScheduler.Dispose();
        }

        private static void VerifyLocalFirstAndDelayedPendingFeedback()
        {
            var feed = new SnapshotFeed();
            feed.Enqueue(Snapshot(Monitor(
                "DISPLAY-PENDING",
                "Pending Panel",
                40)));
            var writer = new ControlledMonitorWriter();
            var trayState = new ControlledTrayWriteState();
            var scheduler = new MonitorCommandScheduler();
            var page = new DisplaysPage(
                AppSettings.CreateDefault(),
                new MonitorSnapshotService(
                    feed.Next,
                    TimeSpan.FromSeconds(2)),
                scheduler,
                writer,
                new ControlledInteractionState(),
                trayState,
                new MonitorAdvancedCapabilitiesService(
                    delegate(MonitorInfo target)
                    {
                        return AdvancedState(50, 0x11);
                    }));
            Refresh(page);
            var row = FindRow(page, "DISPLAY-PENDING");
            var control = Field(row, "brightnessControl");
            var slider = (Slider)Field(control, "slider");
            var input = (TextBox)Field(control, "valueInput");
            var status = (TextBlock)Field(control, "errorText");
            var pendingTimer = (DispatcherTimer)Field(
                control,
                "pendingTimer");
            var buttons = (IList)Field(row, "quickBrightnessButtons");

            writer.Block(51);
            slider.Value = 51;
            Expect(
                ((MonitorInfo)Field(row, "monitor")).Brightness == 51 &&
                input.Text == "51" &&
                writer.Entered.WaitOne(2000),
                "slider input must update local value synchronously before hardware completion");
            var wheelArgs = new MouseWheelEventArgs(
                Mouse.PrimaryDevice,
                Environment.TickCount,
                120)
            {
                RoutedEvent = UIElement.PreviewMouseWheelEvent
            };
            InvokePrivate(
                control,
                "OnSliderMouseWheel",
                slider,
                wheelArgs);
            Expect(
                slider.Value == 52 &&
                input.Text == "52" &&
                ((MonitorInfo)Field(row, "monitor")).Brightness == 52,
                "wheel input must update local slider and value synchronously");
            input.Text = "63";
            InvokePrivate(control, "CommitInput");
            Expect(
                slider.Value == 63 &&
                ((MonitorInfo)Field(row, "monitor")).Brightness == 63,
                "numeric input must update local slider and model synchronously");
            ((Button)Field(control, "increase")).RaiseEvent(
                new RoutedEventArgs(Button.ClickEvent));
            Expect(
                slider.Value == 64 && input.Text == "64",
                "step input must update local slider and value synchronously");
            Button preset = null;
            foreach (Button button in buttons)
            {
                if (button.DataContext is int &&
                    (int)button.DataContext == 75)
                {
                    preset = button;
                }
            }
            preset.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
            Expect(
                slider.Value == 75 &&
                input.Text == "75" &&
                ((MonitorInfo)Field(row, "monitor")).Brightness == 75 &&
                Convert.ToString(preset.Tag) == "Selected",
                "preset input must update local slider, value, model, and selected state synchronously");
            writer.Release();
            PumpUntil(
                delegate
                {
                    return !(bool)Property(
                        control,
                        "HasPendingWrite");
                },
                4000,
                "local-first latest write");
            Expect(
                writer.Values.SequenceEqual(new[] { 51, 75 }),
                "local-first input paths must retain latest-value scheduler delivery");

            var pendingTrueBaseline = trayState.PendingTrueCount;
            writer.Block(90);
            var stopwatch = Stopwatch.StartNew();
            slider.Value = 90;
            Expect(
                pendingTimer.Interval == TimeSpan.FromMilliseconds(250) &&
                pendingTimer.IsEnabled &&
                status.Visibility != Visibility.Visible &&
                slider.IsEnabled &&
                input.IsEnabled &&
                ((MonitorInfo)Field(row, "monitor")).Brightness == 90 &&
                writer.Entered.WaitOne(2000),
                "slow write must stay locally interactive and visually idle before the exact 250ms pending timer");
            PumpFor(180);
            Expect(
                trayState.PendingTrueCount == pendingTrueBaseline &&
                status.Visibility != Visibility.Visible,
                "pending feedback must remain hidden before 250ms");
            PumpUntil(
                delegate
                {
                    return trayState.PendingTrueCount >
                        pendingTrueBaseline;
                },
                1000,
                "250ms delayed pending feedback");
            Expect(
                stopwatch.ElapsedMilliseconds >= 250 &&
                status.Visibility == Visibility.Visible &&
                slider.IsEnabled && input.IsEnabled,
                "slow write must reveal calm inline pending near 250ms without disabling input");
            Console.WriteLine(
                "METRIC pending interval-ms=" +
                pendingTimer.Interval.TotalMilliseconds.ToString(
                    CultureInfo.InvariantCulture) +
                " observed-ms=" + stopwatch.ElapsedMilliseconds);
            writer.Release();
            PumpUntil(
                delegate
                {
                    return !(bool)Property(
                        control,
                        "HasPendingWrite");
                },
                4000,
                "slow write completion");
            Expect(
                !pendingTimer.IsEnabled &&
                !trayState.IsPending,
                "write completion must cancel the pending timer and clear shared pending state");

            pendingTrueBaseline = trayState.PendingTrueCount;
            slider.Value = 89;
            PumpUntil(
                delegate
                {
                    return !(bool)Property(
                        control,
                        "HasPendingWrite");
                },
                4000,
                "fast write completion");
            PumpFor(320);
            Expect(
                trayState.PendingTrueCount == pendingTrueBaseline &&
                !pendingTimer.IsEnabled,
                "fast writes must cancel the 250ms timer without flashing pending state");

            pendingTrueBaseline = trayState.PendingTrueCount;
            writer.Block(86);
            slider.Value = 86;
            Expect(
                writer.Entered.WaitOne(2000) && pendingTimer.IsEnabled,
                "supersession timer fixture did not enter");
            PumpFor(90);
            slider.Value = 85;
            slider.Value = 84;
            PumpFor(170);
            Expect(
                trayState.PendingTrueCount == pendingTrueBaseline &&
                pendingTimer.IsEnabled &&
                ((MonitorInfo)Field(row, "monitor")).Brightness == 84,
                "newer local input must supersede and restart the pending timer from the latest value");
            writer.Release();
            PumpUntil(
                delegate
                {
                    return !(bool)Property(
                        control,
                        "HasPendingWrite");
                },
                4000,
                "superseded fast write completion");
            Expect(
                trayState.PendingTrueCount == pendingTrueBaseline &&
                !pendingTimer.IsEnabled &&
                writer.Values[writer.Values.Count - 1] == 84,
                "supersession completion must cancel pending feedback and preserve latest-value delivery");

            writer.Block(88);
            slider.Value = 88;
            Expect(
                pendingTimer.IsEnabled && writer.Entered.WaitOne(2000),
                "reconciliation cancellation write did not enter");
            feed.Enqueue(Snapshot(Monitor(
                "DISPLAY-PENDING",
                "Pending Panel",
                33)));
            Refresh(page);
            Expect(
                pendingTimer.IsEnabled && slider.Value == 88,
                "rejected pending snapshot must preserve an unelapsed timer and local brightness");
            writer.Release();
            PumpUntil(
                delegate
                {
                    return !(bool)Property(
                        control,
                        "HasPendingWrite");
                },
                4000,
                "reconciled write completion");

            writer.Block(87);
            slider.Value = 87;
            Expect(
                pendingTimer.IsEnabled && writer.Entered.WaitOne(2000),
                "disposal cancellation write did not enter");
            page.Dispose();
            Expect(
                !pendingTimer.IsEnabled,
                "row disposal must cancel the pending timer");
            writer.Release();
            scheduler.Dispose();
        }

        private static void VerifyTrayRowReconciliation()
        {
            var writer = new ControlledMonitorWriter();
            var trayState = new ControlledTrayWriteState();
            var scheduler = new MonitorCommandScheduler();
            var commands = new AppCommandRegistry();
            commands.Register(
                AppCommandId.OpenPanel,
                "open_full_panel",
                delegate { });
            commands.Register(
                AppCommandId.RefreshDisplays,
                "refresh",
                delegate { });
            commands.Register(
                AppCommandId.OpenSettings,
                "settings",
                delegate { });
            commands.Register(
                AppCommandId.OpenAbout,
                "about",
                delegate { });
            commands.Register(
                AppCommandId.Exit,
                "exit",
                delegate { });
            var flyout = new TrayFlyoutWindow(
                commands,
                AppSettings.CreateDefault(),
                new MonitorSnapshotService(
                    delegate { return Snapshot(); },
                    TimeSpan.FromSeconds(2)),
                scheduler,
                writer,
                trayState,
                null,
                null);
            var initialA =
                Monitor("TRAY-A", "Zulu Tray A", 40);
            InvokeTrayReconcile(
                flyout,
                new List<MonitorInfo>
                {
                    initialA,
                    Monitor("TRAY-B", "Middle Tray B", 55)
                },
                Inventory("TRAY-A"),
                101);
            var firstA = FindTrayRow(flyout, "TRAY-A");
            var firstB = FindTrayRow(flyout, "TRAY-B");
            Expect(
                firstA != null &&
                firstB != null &&
                HasTrayRowOrder(flyout, firstA, firstB),
                "tray must initially expose A,B visual and UIA order");

            var sliderA = (Slider)Field(firstA, "slider");
            var trayPendingTimer = (DispatcherTimer)Field(
                firstA,
                "pendingTimer");
            var trayPendingText = (TextBlock)Field(
                firstA,
                "writeStateText");
            writer.Block(60);
            sliderA.Value = 60;
            Expect(
                writer.Entered.WaitOne(2000) &&
                (bool)Property(firstA, "HasPendingWrite") &&
                trayPendingTimer.Interval ==
                    TimeSpan.FromMilliseconds(250) &&
                trayPendingText.Visibility != Visibility.Visible &&
                sliderA.IsEnabled,
                "tray must update locally while delaying visible pending for exactly 250ms");
            PumpUntil(
                delegate { return trayState.PendingTrueCount == 1; },
                1000,
                "tray delayed pending feedback");
            Expect(
                trayPendingText.Visibility == Visibility.Visible &&
                sliderA.IsEnabled,
                "tray slow write must reveal pending without disabling input");
            Expect(
                object.ReferenceEquals(initialA, writer.LastTarget),
                "tray pending write must retain its immutable initial target");

            InvokeTrayReconcile(
                flyout,
                new List<MonitorInfo>
                {
                    Monitor("TRAY-B", "Middle Tray B", 58),
                    Monitor("TRAY-A", "Zulu Tray A", 30)
                },
                Inventory("TRAY-B"),
                102);
            Expect(
                object.ReferenceEquals(
                    firstA,
                    FindTrayRow(flyout, "TRAY-A")) &&
                object.ReferenceEquals(
                    firstB,
                    FindTrayRow(flyout, "TRAY-B")) &&
                HasTrayRowOrder(flyout, firstB, firstA),
                "tray must move retained rows into B,A visual and UIA order");
            Expect(
                (bool)Property(firstA, "HasPendingWrite") &&
                Math.Abs(sliderA.Value - 60) < 0.1 &&
                object.ReferenceEquals(initialA, writer.LastTarget),
                "tray pending state, value, and immutable target must survive B,A reorder");

            InvokeTrayReconcile(
                flyout,
                new List<MonitorInfo>
                {
                    Monitor("TRAY-B", "Middle Tray B", 59),
                    Monitor("TRAY-C", "Alpha Tray C", 48),
                    Monitor("TRAY-A", "Zulu Tray A", 31)
                },
                Inventory("TRAY-B"),
                103);
            var firstC = FindTrayRow(flyout, "TRAY-C");
            Expect(
                firstC != null &&
                object.ReferenceEquals(
                    firstA,
                    FindTrayRow(flyout, "TRAY-A")) &&
                object.ReferenceEquals(
                    firstB,
                    FindTrayRow(flyout, "TRAY-B")) &&
                HasTrayRowOrder(
                    flyout,
                    firstB,
                    firstC,
                    firstA),
                "tray must retain rows and move them around inserted C into B,C,A visual and UIA order");

            sliderA.Value = 70;
            sliderA.Value = 80;
            PumpOnce();
            writer.Release();
            PumpUntil(
                delegate
                {
                    return !(bool)Property(
                        firstA,
                        "HasPendingWrite");
                },
                4000,
                "tray queued write after reorder");
            Expect(
                writer.Values.Count == 2 &&
                writer.Values[0] == 60 &&
                writer.Values[1] == 80,
                "tray queued latest-value write must survive row reorder");

            typeof(TrayFlyoutWindow).GetMethod(
                "OnClosed",
                System.Reflection.BindingFlags.Instance |
                System.Reflection.BindingFlags.NonPublic,
                null,
                new[] { typeof(object), typeof(EventArgs) },
                null).Invoke(
                    flyout,
                    new object[] { flyout, EventArgs.Empty });
            scheduler.Dispose();
        }

        private static void VerifyDisposedPageIgnoresSnapshotCompletion()
        {
            var feed = new SnapshotFeed();
            feed.Enqueue(Snapshot(Monitor("DISPLAY-C", "Panel C", 45)));
            feed.DelayAfterReleaseMilliseconds = 700;
            feed.BlockNext();
            var scheduler = new MonitorCommandScheduler();
            var page = new DisplaysPage(
                AppSettings.CreateDefault(),
                new MonitorSnapshotService(feed.Next, TimeSpan.FromSeconds(2)),
                scheduler,
                new ControlledMonitorWriter(),
                new ControlledInteractionState());
            var settled = 0;
            page.MonitorRefreshSettled += delegate { settled += 1; };
            page.RefreshDisplays();
            var refreshTask = page.LastRefreshTask;
            Expect(feed.Entered.WaitOne(2000), "blocked snapshot did not enter");
            page.Dispose();
            feed.Release();
            PumpUntil(
                delegate
                {
                    return feed.Returned.WaitOne(0) &&
                        refreshTask.IsCompleted;
                },
                4000,
                "disposed snapshot and page continuation");
            PumpDispatcherUntilIdle(
                4000, "disposed snapshot dispatcher barrier");
            Expect(
                settled == 0 && RowCount(page) == 0,
                "disposed page must ignore snapshot completion and callbacks");
            scheduler.Dispose();
        }

        private static void VerifyInputSourceControl()
        {
            var feed = new SnapshotFeed();
            var initialMonitor = Monitor(
                "DISPLAY-INPUT",
                "Input Panel",
                50);
            initialMonitor.InputSource = 0x11;
            initialMonitor.InputSourceSupported = true;
            initialMonitor.SupportedInputSources =
                new List<int>
                {
                    0x11,
                    0x12,
                    0x0F,
                    0x10,
                    0x1B
                }.AsReadOnly();
            feed.Enqueue(Snapshot(initialMonitor));
            var writer = new ControlledMonitorWriter();
            var scheduler = new MonitorCommandScheduler();
            var page = new DisplaysPage(
                AppSettings.CreateDefault(),
                new MonitorSnapshotService(
                    feed.Next,
                    TimeSpan.FromSeconds(2)),
                scheduler,
                writer,
                new ControlledInteractionState(),
                NullTrayWriteStateSink.Instance,
                new MonitorAdvancedCapabilitiesService(
                    delegate(MonitorInfo target)
                    {
                        return new MonitorAdvancedState
                        {
                            Contrast = target.Contrast,
                            MinContrast = target.MinContrast,
                            MaxContrast = target.MaxContrast,
                            InputSource = initialMonitor.InputSource,
                            InputSourceSupported = true,
                            SupportedInputSources =
                                initialMonitor.SupportedInputSources
                        };
                    }));
            Refresh(page);
            var row = FindRow(page, "DISPLAY-INPUT");
            ((Expander)Field(row, "moreControls")).IsExpanded = true;
            var inputField = row.GetType().GetField(
                "inputSourceControl",
                System.Reflection.BindingFlags.Instance |
                System.Reflection.BindingFlags.NonPublic);
            Expect(
                inputField != null,
                "advanced display controls must mount an input-source selector");
            if (inputField == null)
            {
                page.Dispose();
                scheduler.Dispose();
                return;
            }

            PumpUntil(
                delegate { return inputField.GetValue(row) != null; },
                4000,
                "lazy input-source control");

            var inputControl = inputField.GetValue(row);
            var selector = (ComboBox)Field(inputControl, "selector");
            var status = (TextBlock)Field(inputControl, "statusText");
            Expect(
                selector.IsEnabled &&
                selector.Focusable &&
                KeyboardNavigation.GetTabIndex(selector) == 10 &&
                !string.IsNullOrWhiteSpace(
                    AutomationProperties.GetName(selector)),
                "input-source selector must be keyboard reachable and expose a UIA name");
            Expect(
                selector.Items.Count == 5 &&
                InputSourceValues(selector).SequenceEqual(
                    new[] { 0x11, 0x12, 0x0F, 0x10, 0x1B }) &&
                InputSourceLabel(selector, 0x1B) == "Input 0x1B" &&
                Convert.ToInt32(
                    ((ComboBoxItem)selector.SelectedItem).Tag,
                    CultureInfo.InvariantCulture) == 0x11,
                "input-source selector must expose only reported MCCS values, unknown labels, and current selection");

            var originalTarget = (MonitorInfo)Field(row, "monitor");
            writer.Block(0x0F);
            writer.BlockSecond(0x1B);
            SelectInputSource(selector, 0x0F);
            Expect(
                writer.Entered.WaitOne(2000),
                "controlled input-source write did not enter");
            Expect(
                (bool)Property(inputControl, "HasPendingWrite") &&
                status.Visibility != Visibility.Visible &&
                selector.IsEnabled,
                "input-source write must update locally before delayed pending feedback");
            PumpUntil(
                delegate
                {
                    return status.Visibility == Visibility.Visible;
                },
                1000,
                "input-source delayed pending feedback");
            Expect(
                AutomationProperties.GetLiveSetting(status) ==
                    AutomationLiveSetting.Polite &&
                selector.IsEnabled,
                "input-source slow write must expose polite pending after 250ms without disabling selection");

            SelectInputSource(selector, 0x10);
            SelectInputSource(selector, 0x1B);
            var refreshedMonitor = Monitor(
                "DISPLAY-INPUT",
                "Input Panel",
                55);
            refreshedMonitor.InputSource = 0x11;
            refreshedMonitor.InputSourceSupported = true;
            refreshedMonitor.SupportedInputSources =
                new List<int>
                {
                    0x11,
                    0x12,
                    0x0F,
                    0x10,
                    0x1B
                }.AsReadOnly();
            feed.Enqueue(Snapshot(refreshedMonitor));
            Refresh(page);
            Expect(
                object.ReferenceEquals(row, FindRow(page, "DISPLAY-INPUT")) &&
                Convert.ToInt32(
                    ((ComboBoxItem)selector.SelectedItem).Tag,
                    CultureInfo.InvariantCulture) == 0x1B &&
                (bool)Property(inputControl, "HasPendingWrite") &&
                !((DispatcherTimer)Field(
                    inputControl,
                    "pendingTimer")).IsEnabled,
                "snapshot refresh must preserve the newest local input source while cancelling its pending timer");
            Expect(
                object.ReferenceEquals(
                    originalTarget,
                    writer.LastInputSourceTarget),
                "input-source command must capture its immutable monitor target when queued");

            writer.Release();
            Expect(
                writer.SecondEntered.WaitOne(2000),
                "latest input-source write did not reach the second barrier");
            PumpDispatcherUntilIdle(
                4000,
                "stale input-source completion barrier");
            Expect(
                (bool)Property(
                    inputControl,
                    "HasPendingWrite") &&
                (int)Field(
                    inputControl,
                    "latestValue") == 0x1B &&
                Convert.ToInt32(
                    ((ComboBoxItem)selector.SelectedItem).Tag,
                    CultureInfo.InvariantCulture) == 0x1B,
                "stale input-source completion must not clear pending or roll back the latest local value");
            writer.ReleaseSecond();
            PumpUntil(
                delegate
                {
                    return !(bool)Property(
                        inputControl,
                        "HasPendingWrite");
                },
                4000,
                "latest input-source completion");
            Expect(
                writer.InputSourceValues.SequenceEqual(
                    new[] { 0x0F, 0x1B }),
                "input-source scheduler must execute the blocked value and latest queued value only");
            Expect(
                ((MonitorInfo)Field(row, "monitor")).InputSource == 0x1B,
                "successful latest input-source completion must update the mounted row model");

            writer.FailValue = 0x12;
            SelectInputSource(selector, 0x12);
            PumpUntil(
                delegate
                {
                    return !(bool)Property(
                        inputControl,
                        "HasPendingWrite");
                },
                4000,
                "input-source failure");
            Expect(
                status.Visibility == Visibility.Visible &&
                status.Text == Localizer.Get("input_write_failed") &&
                AutomationProperties.GetLiveSetting(status) ==
                    AutomationLiveSetting.Assertive,
                "input-source failure must remain visible with assertive UIA feedback");

            writer.FailValue = -1;
            writer.Block(0x10);
            SelectInputSource(selector, 0x10);
            Expect(
                writer.Entered.WaitOne(2000),
                "input-source disposal write did not enter");
            page.Dispose();
            var statusAfterDispose = status.Text;
            writer.Release();
            PumpUntil(
                delegate { return writer.Returned.WaitOne(0); },
                4000,
                "disposed input-source write");
            PumpDispatcherUntilIdle(
                4000,
                "disposed input-source dispatcher barrier");
            Expect(
                (bool)Field(inputControl, "disposed") &&
                status.Text == statusAfterDispose,
                "disposed input-source control must ignore delayed completion mutation");
            scheduler.Dispose();
        }

        private static void VerifyMotionConsumers()
        {
            MotionPolicy.RefreshSystemPolicy(true, false);
            var scheduler = new MonitorCommandScheduler();
            var shell = new ProductShellWindow(
                AppSettings.CreateDefault(),
                new MonitorSnapshotService(
                    delegate
                    {
                        return Snapshot(
                            Monitor("MOTION", "Motion Panel", 50));
                    },
                    TimeSpan.FromSeconds(2)),
                scheduler,
                new AppCommandRegistry());
            shell.TryShowPage(ProductPage.Settings);
            var page = (FrameworkElement)shell.ActivePageContent;
            var pageTranslate = page.RenderTransform as TranslateTransform;
            Expect(
                ((ContentControl)Field(
                    shell,
                    "pageHost")).ClipToBounds,
                "page host must clip the transient 2-DIP page correction");
            Expect(
                page.HasAnimatedProperties &&
                pageTranslate != null &&
                Math.Abs(pageTranslate.Y - 2) < 0.01 &&
                pageTranslate.HasAnimatedProperties,
                "mounted page navigation must consume 140ms opacity and 2-DIP vertical motion");

            var pageAdapter = typeof(MotionPolicy).Assembly.GetType(
                "LumaDeckApp.WpfPageTransitionAdapter",
                false);
            var pageApply = pageAdapter == null
                ? null
                : pageAdapter.GetMethod(
                    "Apply",
                    System.Reflection.BindingFlags.Static |
                    System.Reflection.BindingFlags.NonPublic);
            Expect(
                pageApply != null,
                "page transition must expose the shared reduced-motion adapter");
            if (pageApply != null)
            {
                var reducedPage = new Border
                {
                    Opacity = 0,
                    RenderTransform = new TranslateTransform(0, 2)
                };
                pageApply.Invoke(
                    null,
                    new object[] { reducedPage, false });
                Expect(
                    reducedPage.Opacity == 1 &&
                    object.ReferenceEquals(
                        reducedPage.RenderTransform,
                        Transform.Identity) &&
                    !reducedPage.HasAnimatedProperties,
                    "reduced-motion page transition must be immediate");
            }

            var flyoutElement = new Border();
            WpfFlyoutEntranceAdapter.Apply(
                flyoutElement,
                true);
            var flyoutTranslate =
                flyoutElement.RenderTransform as TranslateTransform;
            Expect(
                flyoutElement.HasAnimatedProperties &&
                flyoutTranslate != null &&
                Math.Abs(flyoutTranslate.Y - 4) < 0.01 &&
                flyoutTranslate.HasAnimatedProperties,
                "flyout entrance must consume 120ms opacity and 4-DIP vertical correction without scale");
            var reducedFlyout = new Border
            {
                Opacity = 0,
                RenderTransform = new TranslateTransform(0, 4)
            };
            WpfFlyoutEntranceAdapter.Apply(
                reducedFlyout,
                false);
            Expect(
                reducedFlyout.Opacity == 1 &&
                object.ReferenceEquals(
                    reducedFlyout.RenderTransform,
                    Transform.Identity) &&
                !reducedFlyout.HasAnimatedProperties,
                "reduced-motion flyout entrance must be immediate");

            var hoverAdapter = typeof(MotionPolicy).Assembly.GetType(
                "LumaDeckApp.WpfHoverFillAdapter",
                false);
            var createHoverAnimation = hoverAdapter == null
                ? null
                : hoverAdapter.GetMethod(
                    "CreateAnimation",
                    System.Reflection.BindingFlags.Static |
                    System.Reflection.BindingFlags.NonPublic);
            Expect(
                createHoverAnimation != null,
                "button hover must use the shared fill-motion adapter");
            if (createHoverAnimation != null)
            {
                var hoverAnimation = (ColorAnimation)
                    createHoverAnimation.Invoke(
                        null,
                        new object[]
                        {
                            Colors.Transparent,
                            Colors.Black
                        });
                Expect(
                    hoverAnimation.Duration.HasTimeSpan &&
                    Math.Abs(
                        hoverAnimation.Duration.TimeSpan.TotalMilliseconds -
                        MotionPolicy.HoverMilliseconds) < 0.01,
                    "hover fill animation must run for exactly 80ms");
            }

            var button = Theme.ActionButton("Hover", false);
            button.Measure(new Size(120, 34));
            button.Arrange(new Rect(0, 0, 120, 34));
            button.ApplyTemplate();
            button.RaiseEvent(new MouseEventArgs(
                Mouse.PrimaryDevice,
                0)
            {
                RoutedEvent = Mouse.MouseEnterEvent
            });
            var hoverBrush = button.Background as SolidColorBrush;
            Expect(
                hoverBrush != null &&
                hoverBrush.HasAnimatedProperties,
                "mounted action button must animate hover fill");

            MotionPolicy.RefreshSystemPolicy(false, false);
            var reducedButton = Theme.ActionButton(
                "Reduced hover",
                false);
            reducedButton.RaiseEvent(new MouseEventArgs(
                Mouse.PrimaryDevice,
                0)
            {
                RoutedEvent = Mouse.MouseEnterEvent
            });
            var reducedBrush =
                reducedButton.Background as SolidColorBrush;
            Expect(
                reducedBrush != null &&
                !reducedBrush.HasAnimatedProperties,
                "reduced-motion hover fill must be immediate");
            MotionPolicy.RefreshSystemPolicy(true, false);

            shell.AllowClose();
            shell.Close();
            scheduler.Dispose();
        }

        private static void VerifyHoverFillRoles()
        {
            VerifyHoverFillRolesForPalette(false, "light");
            VerifyHoverFillRolesForPalette(true, "dark");
            SystemTheme.SetVisualModeOverride(false);
            Theme.NotifyThemeChanged();
        }

        private static void VerifyHoverFillRolesForPalette(
            bool isDark,
            string palette)
        {
            SystemTheme.SetVisualModeOverride(isDark);
            Theme.NotifyThemeChanged();
            MotionPolicy.RefreshSystemPolicy(true, false);
            var scheduler = new MonitorCommandScheduler();
            TrayFlyoutWindow flyout = null;
            try
            {
                var secondary = Theme.ActionButton("Secondary", false);
                var primary = Theme.ActionButton("Primary", true);
                var owner = new Window();
                var titleBar = (Grid)Theme.BuildTitleBar("Probe", owner);
                var captionActions = titleBar.Children
                    .OfType<StackPanel>()
                    .First();
                var captionClose = captionActions.Children
                    .OfType<Button>()
                    .Last();

                flyout = new TrayFlyoutWindow(
                    CreateTrayCommands(),
                    AppSettings.CreateDefault(),
                    new MonitorSnapshotService(
                        delegate { return Snapshot(); },
                        TimeSpan.FromSeconds(2)),
                    scheduler,
                    new ControlledMonitorWriter());
                MountOffscreen(flyout);
                var outer = (Border)flyout.Content;
                var root = (Grid)outer.Child;
                var header = (Grid)root.Children[0];
                var overflow = (Button)header.Children[1];
                var trayClose = (Button)header.Children[2];

                AssertHoverFillRole(
                    palette + " secondary",
                    secondary,
                    Theme.HoverBrush(),
                    false);
                AssertHoverFillRole(
                    palette + " primary",
                    primary,
                    null,
                    true);
                AssertHoverFillRole(
                    palette + " caption close",
                    captionClose,
                    Theme.CloseHoverBrush(),
                    false);
                AssertHoverFillRole(
                    palette + " tray overflow",
                    overflow,
                    Theme.HoverBrush(),
                    false);
                AssertHoverFillRole(
                    palette + " tray close",
                    trayClose,
                    Theme.CloseHoverBrush(),
                    false);
                AssertHoveredPrimaryThemeUpdate(
                    palette + " primary",
                    primary,
                    !isDark,
                    isDark
                        ? Color.FromRgb(255, 217, 0)
                        : Color.FromRgb(17, 42, 122));
                AssertHoveredCloseThemeUpdate(
                    palette + " tray close",
                    trayClose);
            }
            finally
            {
                MotionPolicy.RefreshSystemPolicy(true, false);
                if (flyout != null)
                {
                    flyout.Close();
                }
                scheduler.Dispose();
            }
        }

        private static void AssertHoverFillRole(
            string role,
            Button button,
            Brush expectedRoleBrush,
            bool requiresDistinctPrimaryTarget)
        {
            MountOffscreen(button);
            ActivateHoverBinding(button);
            var normal = BrushColor(button.Background);
            var target = ResolveHoverTarget(button);
            var targetColor = BrushColor(target);
            Expect(
                target != null &&
                (expectedRoleBrush == null ||
                    object.ReferenceEquals(target, expectedRoleBrush)),
                role + " must resolve its shared hover role");
            Expect(
                !requiresDistinctPrimaryTarget || targetColor != normal,
                role + " hover normal/hover colors must differ");
            if (requiresDistinctPrimaryTarget)
            {
                ExpectContrast(
                    Theme.PrimaryTextBrush(),
                    target,
                    role + " text against the hover fill");
            }

            var hoverAnimation = CreateHoverAnimation(normal, targetColor);
            Expect(
                hoverAnimation != null &&
                hoverAnimation.Duration.HasTimeSpan &&
                Math.Abs(
                        hoverAnimation.Duration.TimeSpan.TotalMilliseconds - 80) <
                    0.01,
                role + " hover fill must run for exactly 80ms");

            button.RaiseEvent(new MouseEventArgs(
                Mouse.PrimaryDevice,
                0)
            {
                RoutedEvent = Mouse.MouseEnterEvent
            });
            var animatedHover = button.Background as SolidColorBrush;
            Expect(
                animatedHover != null && animatedHover.HasAnimatedProperties,
                role + " MouseEnter must animate the hover fill");

            Expect(
                MotionPolicy.PressMilliseconds == 60,
                role + " press motion must remain 60ms");
            button.RaiseEvent(new MouseButtonEventArgs(
                Mouse.PrimaryDevice,
                0,
                MouseButton.Left)
            {
                RoutedEvent = UIElement.PreviewMouseLeftButtonDownEvent
            });
            Expect(
                object.ReferenceEquals(button.Background, animatedHover) &&
                animatedHover.HasAnimatedProperties,
                role + " press must not replace its hover fill");

            MotionPolicy.RefreshSystemPolicy(false, false);
            button.Background = new SolidColorBrush(normal);
            button.RaiseEvent(new MouseEventArgs(
                Mouse.PrimaryDevice,
                0)
            {
                RoutedEvent = Mouse.MouseEnterEvent
            });
            var immediateHover = button.Background as SolidColorBrush;
            Expect(
                immediateHover != null &&
                immediateHover.Color == targetColor &&
                immediateHover.Color != normal &&
                !immediateHover.HasAnimatedProperties,
                role + " reduced-motion MouseEnter must apply a distinct final color immediately");
            button.RaiseEvent(new MouseEventArgs(
                Mouse.PrimaryDevice,
                0)
            {
                RoutedEvent = Mouse.MouseLeaveEvent
            });
            var immediateRestore = button.Background as SolidColorBrush;
            Expect(
                immediateRestore != null &&
                immediateRestore.Color == normal &&
                !immediateRestore.HasAnimatedProperties,
                role + " reduced-motion MouseLeave must restore normal immediately");
            MotionPolicy.RefreshSystemPolicy(true, false);
            AssertInterruptedHoverRestore(role, button, normal);
        }

        private static void VerifyHoverFillBindingLifecycle()
        {
            var baselineSubscribers = ThemeSubscriberCount();
            var neverLoaded = Theme.ActionButton("Never loaded", true);
            WpfHoverFillAdapter.Bind(neverLoaded);
            Expect(
                ThemeSubscriberCount() == baselineSubscribers,
                "duplicate Bind on a never-loaded button must not subscribe to ThemeChanged");

            var button = Theme.ActionButton("Lifecycle", true);
            WpfHoverFillAdapter.Bind(button);
            MountOffscreen(button);
            ActivateHoverBinding(button);
            Expect(
                ThemeSubscriberCount() == baselineSubscribers + 1,
                "duplicate Bind must create exactly one loaded ThemeChanged subscription");

            var highlight = Color.FromRgb(13, 117, 211);
            try
            {
                button.RaiseEvent(new MouseEventArgs(
                    Mouse.PrimaryDevice,
                    0)
                {
                    RoutedEvent = Mouse.MouseEnterEvent
                });
                Theme.RefreshPaletteForVerification(
                    true,
                    highlight,
                    Colors.White);
                Expect(
                    object.ReferenceEquals(
                        button.Background,
                        ResolveHoverTarget(button)),
                    "loaded hover binding must adopt its refreshed theme role");

                button.RaiseEvent(new RoutedEventArgs(
                    FrameworkElement.UnloadedEvent));
                Expect(
                    ThemeSubscriberCount() == baselineSubscribers,
                    "Unloaded must remove the hover adapter ThemeChanged subscription");

                Theme.ClearPaletteVerificationOverride();
                button.RaiseEvent(new RoutedEventArgs(
                    FrameworkElement.LoadedEvent));
                Expect(
                    ThemeSubscriberCount() == baselineSubscribers + 1,
                    "reloaded button must restore exactly one ThemeChanged subscription");
                button.RaiseEvent(new MouseEventArgs(
                    Mouse.PrimaryDevice,
                    0)
                {
                    RoutedEvent = Mouse.MouseLeaveEvent
                });
                button.RaiseEvent(new MouseEventArgs(
                    Mouse.PrimaryDevice,
                    0)
                {
                    RoutedEvent = Mouse.MouseEnterEvent
                });
                Theme.RefreshPaletteForVerification(
                    true,
                    highlight,
                    Colors.White);
                Expect(
                    object.ReferenceEquals(
                        button.Background,
                        ResolveHoverTarget(button)),
                    "reloaded hovered button must adopt its refreshed theme role");
            }
            finally
            {
                button.RaiseEvent(new RoutedEventArgs(
                    FrameworkElement.UnloadedEvent));
                Theme.ClearPaletteVerificationOverride();
                Expect(
                    ThemeSubscriberCount() == baselineSubscribers,
                    "hover binding lifecycle must leave no ThemeChanged subscription behind");
            }
        }

        private static void AssertInterruptedHoverRestore(
            string role,
            Button button,
            Color canonicalNormalColor)
        {
            var canonicalNormal = button.Background;
            button.RaiseEvent(new MouseEventArgs(
                Mouse.PrimaryDevice,
                0)
            {
                RoutedEvent = Mouse.MouseEnterEvent
            });
            button.RaiseEvent(new MouseEventArgs(
                Mouse.PrimaryDevice,
                0)
            {
                RoutedEvent = Mouse.MouseLeaveEvent
            });
            var restoringBrush = button.Background as SolidColorBrush;
            Expect(
                restoringBrush != null && restoringBrush.HasAnimatedProperties,
                role + " rapid MouseLeave must begin a restoration animation");
            button.RaiseEvent(new MouseEventArgs(
                Mouse.PrimaryDevice,
                0)
            {
                RoutedEvent = Mouse.MouseEnterEvent
            });
            button.RaiseEvent(new MouseEventArgs(
                Mouse.PrimaryDevice,
                0)
            {
                RoutedEvent = Mouse.MouseLeaveEvent
            });
            PumpUntil(
                delegate
                {
                    var brush = button.Background as SolidColorBrush;
                    return brush != null && !brush.HasAnimatedProperties;
                },
                1000,
                role + " rapid hover restoration");
            Expect(
                object.ReferenceEquals(button.Background, canonicalNormal) &&
                BrushColor(button.Background) == canonicalNormalColor,
                role + " rapid enter-leave-re-enter-leave must restore canonical normal");
        }

        private static void AssertHoveredPrimaryThemeUpdate(
            string role,
            Button button,
            bool targetDark,
            Color targetAccent)
        {
            var control = button;
            button.RaiseEvent(new MouseEventArgs(
                Mouse.PrimaryDevice,
                0)
            {
                RoutedEvent = Mouse.MouseEnterEvent
            });
            var before = BrushColor(ResolveHoverTarget(button));
            SystemTheme.RefreshPreference(
                AppThemePreference.System,
                delegate
                {
                    return new SystemThemeValues
                    {
                        IsDarkMode = targetDark,
                        AccentColor = targetAccent,
                        TransparencyEffectsEnabled = true
                    };
                });
            var target = ResolveHoverTarget(button);
            Expect(
                object.ReferenceEquals(button, control) &&
                object.ReferenceEquals(button.Background, target) &&
                BrushColor(target) != before,
                role + " hovered primary must adopt the new theme hover role");
            MotionPolicy.RefreshSystemPolicy(false, false);
            button.RaiseEvent(new MouseEventArgs(
                Mouse.PrimaryDevice,
                0)
            {
                RoutedEvent = Mouse.MouseLeaveEvent
            });
            MotionPolicy.RefreshSystemPolicy(true, false);
        }

        private static void AssertHoveredCloseThemeUpdate(
            string role,
            Button button)
        {
            var control = button;
            button.RaiseEvent(new MouseEventArgs(
                Mouse.PrimaryDevice,
                0)
            {
                RoutedEvent = Mouse.MouseEnterEvent
            });
            var before = BrushColor(ResolveHoverTarget(button));
            var highlight = Color.FromRgb(13, 117, 211);
            try
            {
                Theme.RefreshPaletteForVerification(
                    true,
                    highlight,
                    Colors.White);
                var target = ResolveHoverTarget(button);
                Expect(
                    object.ReferenceEquals(button, control) &&
                    object.ReferenceEquals(button.Background, target) &&
                    BrushColor(target) == highlight &&
                    BrushColor(target) != before,
                    role + " hovered close must adopt the new theme hover role");
                MotionPolicy.RefreshSystemPolicy(false, false);
                button.RaiseEvent(new MouseEventArgs(
                    Mouse.PrimaryDevice,
                    0)
                {
                    RoutedEvent = Mouse.MouseLeaveEvent
                });
            }
            finally
            {
                MotionPolicy.RefreshSystemPolicy(true, false);
                Theme.ClearPaletteVerificationOverride();
            }
        }

        private static ColorAnimation CreateHoverAnimation(Color from, Color to)
        {
            var adapter = typeof(MotionPolicy).Assembly.GetType(
                "LumaDeckApp.WpfHoverFillAdapter",
                false);
            var create = adapter == null
                ? null
                : adapter.GetMethod(
                    "CreateAnimation",
                    System.Reflection.BindingFlags.Static |
                    System.Reflection.BindingFlags.NonPublic);
            return create == null
                ? null
                : (ColorAnimation)create.Invoke(
                    null,
                    new object[] { from, to });
        }

        private static Brush ResolveHoverTarget(Button button)
        {
            var adapter = typeof(MotionPolicy).Assembly.GetType(
                "LumaDeckApp.WpfHoverFillAdapter",
                false);
            var resolve = adapter == null
                ? null
                : adapter.GetMethod(
                    "ResolveHoverBrush",
                    System.Reflection.BindingFlags.Static |
                    System.Reflection.BindingFlags.NonPublic);
            return resolve == null
                ? null
                : (Brush)resolve.Invoke(null, new object[] { button });
        }

        private static void MountOffscreen(FrameworkElement element)
        {
            element.Measure(new Size(480, 360));
            element.Arrange(new Rect(0, 0, 480, 360));
            element.ApplyTemplate();
        }

        private static void ActivateHoverBinding(Button button)
        {
            button.RaiseEvent(new RoutedEventArgs(
                FrameworkElement.LoadedEvent));
        }

        private static int ThemeSubscriberCount()
        {
            var eventField = typeof(Theme).GetField(
                "ThemeChanged",
                System.Reflection.BindingFlags.Static |
                System.Reflection.BindingFlags.NonPublic);
            var handlers = eventField == null
                ? null
                : eventField.GetValue(null) as Delegate;
            return handlers == null ? 0 : handlers.GetInvocationList().Length;
        }

        private static AppCommandRegistry CreateTrayCommands()
        {
            var commands = new AppCommandRegistry();
            commands.Register(AppCommandId.OpenPanel, "open_full_panel", delegate { });
            commands.Register(AppCommandId.RefreshDisplays, "refresh", delegate { });
            commands.Register(AppCommandId.OpenSettings, "settings", delegate { });
            commands.Register(AppCommandId.OpenAbout, "about", delegate { });
            commands.Register(AppCommandId.Exit, "exit", delegate { });
            return commands;
        }

        private static TrayFlyoutWindow CreateOffscreenFlyout(
            MonitorCommandScheduler scheduler,
            RoundedWindowController chrome,
            ITrayFlyoutWindowAdapter windowAdapter)
        {
            return new TrayFlyoutWindow(
                CreateTrayCommands(),
                AppSettings.CreateDefault(),
                new MonitorSnapshotService(
                    delegate { return Snapshot(); },
                    TimeSpan.FromSeconds(2)),
                scheduler,
                new ControlledMonitorWriter(),
                NullTrayWriteStateSink.Instance,
                new ControlledWindowBackdropController(),
                new ControlledFlyoutEntranceAdapter(),
                chrome,
                windowAdapter);
        }

        private static void VerifyMonitorSkeletonGeometry()
        {
            foreach (var compact in new[] { true, false })
            {
                var root = Theme.BuildMonitorSkeleton(compact) as Grid;
                Expect(root != null, "monitor skeleton must expose a stable grid root");
                if (root == null)
                {
                    continue;
                }

                root.Measure(new Size(compact ? 344 : 720, double.PositiveInfinity));
                var identity = root.Children[0] as Grid;
                var controls = root.Children[1] as Grid;
                var presets = root.Children[2] as Grid;
                if (compact)
                {
                    Expect(
                        root.RowDefinitions.Count == 4 &&
                        root.DesiredSize.Height >= 154 &&
                        identity != null && identity.ColumnDefinitions.Count == 2 &&
                        controls != null && controls.ColumnDefinitions.Count == 3 &&
                        controls.Children.Count == 3,
                        "compact loading skeleton must preserve tray row geometry");
                }
                else
                {
                    Expect(
                        root.RowDefinitions.Count == 4 &&
                        root.RowDefinitions[0].Height.Value == 34 &&
                        root.RowDefinitions[1].Height.Value == 44 &&
                        root.RowDefinitions[2].Height.Value == 38 &&
                        root.RowDefinitions[3].Height.Value == 42 &&
                        Math.Abs(root.DesiredSize.Height - 158) < 0.1,
                        "Displays loading skeleton must match ready identity, control, preset, disclosure, and total heights");
                    Expect(
                        identity != null && identity.ColumnDefinitions.Count == 1 &&
                        controls != null && controls.ColumnDefinitions.Count == 5 &&
                        controls.ColumnDefinitions[0].Width.Value == 74 &&
                        controls.ColumnDefinitions[1].Width.Value == 30 &&
                        controls.ColumnDefinitions[2].Width.IsStar &&
                        controls.ColumnDefinitions[3].Width.Value == 30 &&
                        controls.ColumnDefinitions[4].Width.Value == 68 &&
                        controls.Children.Count == 5,
                        "Displays skeleton must share the production label, minus, slider, plus, and value columns");
                }
                Expect(
                    presets != null && presets.ColumnDefinitions.Count == 7 &&
                    presets.Children.Count == 4,
                    "loading skeleton must preserve four separated preset tracks");
            }
        }

        private static void VerifyAccentTextContrast()
        {
            var accentTextMethod = typeof(Theme).GetMethod(
                "AccentTextBrush",
                System.Reflection.BindingFlags.Static |
                System.Reflection.BindingFlags.NonPublic);
            Expect(
                accentTextMethod != null,
                "normal accent-derived text must have a dedicated contrast-safe role");

            var accents = new[]
            {
                Color.FromRgb(8, 10, 12),
                Color.FromRgb(255, 217, 0),
                Color.FromRgb(0, 160, 0),
                Color.FromRgb(17, 42, 122)
            };
            foreach (var isDark in new[] { false, true })
            {
                foreach (var rawAccent in accents)
                {
                    SystemTheme.RefreshPreference(
                        AppThemePreference.System,
                        delegate
                        {
                            return new SystemThemeValues
                            {
                                IsDarkMode = isDark,
                                AccentColor = rawAccent,
                                TransparencyEffectsEnabled = true
                            };
                        });
                    var accentText = accentTextMethod == null
                        ? Theme.AccentBrush()
                        : (Brush)accentTextMethod.Invoke(null, null);
                    Expect(
                        SystemTheme.AccentColor == rawAccent,
                        "raw system accent must remain unchanged for non-text indicators");
                    var interactionAccent = BrushColor(Theme.AccentBrush());
                    Expect(
                        rawAccent != Color.FromRgb(8, 10, 12) ||
                        interactionAccent != rawAccent,
                        "near-black system accents must be calibrated before production slider rendering");
                    if (rawAccent == Color.FromRgb(8, 10, 12))
                    {
                        VerifyRenderedSliderAccent(false, interactionAccent);
                        VerifyRenderedSliderAccent(true, interactionAccent);
                    }
                    Expect(
                        ContrastRatio(
                            interactionAccent,
                            BrushColor(Theme.SurfaceBrush())) >= 3.0 &&
                        ContrastRatio(
                            interactionAccent,
                            BrushColor(Theme.CardBrush())) >= 3.0,
                        "production slider accent must keep 3:1 non-text contrast against surface and card roles");
                    ExpectContrast(
                        accentText,
                        Theme.BgBrush(),
                        "accent text against canvas");
                    ExpectContrast(
                        accentText,
                        Theme.SurfaceBrush(),
                        "accent text against surface");
                    ExpectContrast(
                        accentText,
                        Theme.CardBrush(),
                        "accent text against card");
                    ExpectContrast(
                        Theme.PrimaryTextBrush(),
                        Theme.CommandAccentBrush(),
                        "primary text against calibrated command accent");
                }
            }

            var unsafeAccent = Color.FromRgb(0, 160, 0);
            SystemTheme.RefreshPreference(
                AppThemePreference.System,
                delegate
                {
                    return new SystemThemeValues
                    {
                        IsDarkMode = false,
                        AccentColor = unsafeAccent,
                        TransparencyEffectsEnabled = true
                    };
                });
            Expect(
                ContrastRatio(
                    unsafeAccent,
                    BrushColor(Theme.SurfaceBrush())) < 4.5,
                "contrast mutation control must be unsafe for saturated green in light mode");

            if (accentTextMethod != null)
            {
                var accentText =
                    (Brush)accentTextMethod.Invoke(null, null);
                var value = new TextBox();
                var state = new TextBlock();
                var signal = new OpticalSignal(
                    value,
                    state,
                    MotionPolicy.Current);
                signal.Set(ControlWriteState.Succeeded, null);
                Expect(
                    object.ReferenceEquals(value.Foreground, accentText) &&
                    object.ReferenceEquals(state.Foreground, accentText),
                    "optical pending/success normal text must consume the contrast-safe accent role");
                signal.Dispose();

                var segmentButtons = new List<Button>();
                var rail = new SegmentedBrightnessRail(
                    segmentButtons,
                    new[] { 25, 50, 75, 100 },
                    true,
                    delegate { });
                rail.SetSelectedValue(50);
                Expect(
                    object.ReferenceEquals(
                        segmentButtons[1].Foreground,
                        accentText),
                    "selected quick-value text must consume the contrast-safe accent role");
                rail.Dispose();

                Expect(
                    object.ReferenceEquals(
                        Theme.BuildInlineStatus(
                            "Ready",
                            ThemeStatusKind.Success).Foreground,
                        accentText),
                    "success status text must consume the contrast-safe accent role");
                Expect(
                    object.ReferenceEquals(
                        Theme.BuildProfileButton(
                            new TextBlock { Text = "Profile" },
                            true).Foreground,
                        accentText),
                    "selected profile text must consume the contrast-safe accent role");
            }

            SystemTheme.SetVisualModeOverride(false);
            Theme.NotifyThemeChanged();
        }

        private static void VerifyRenderedSliderAccent(
            bool compact,
            Color expectedAccent)
        {
            Color trackSample;
            Color thumbSample;
            Color surfaceSample;
            var pixels = RenderSliderPixels(
                compact,
                compact
                    ? Theme.BuildCompactSliderStyle()
                    : WinTheme.BuildSliderStyle(WinTheme.Current()));
            var found = SampleSliderPixels(
                pixels,
                expectedAccent,
                out trackSample,
                out thumbSample,
                out surfaceSample);
            Expect(
                found,
                (compact ? "Displays" : "tray") +
                " production slider must render calibrated accent pixels on both active track and thumb");
            Expect(
                ContrastRatio(trackSample, surfaceSample) >= 3.0,
                "sampled active-track pixel must keep 3:1 contrast against the sampled rendered surface");
            Expect(
                ContrastRatio(thumbSample, surfaceSample) >= 3.0,
                "sampled thumb pixel must keep 3:1 contrast against the sampled rendered surface");

            if (SystemTheme.IsDarkMode)
            {
                var raw = Color.FromRgb(8, 10, 12);
                var template = compact
                    ? Theme.BuildCompactSliderTemplate(null, null, null)
                    : Theme.BuildSliderTemplate(null, null, null);
                template.Resources["LumaDeck.Theme.Accent"] =
                    new SolidColorBrush(raw);
                var mutationStyle = new Style(typeof(Slider));
                mutationStyle.Setters.Add(new Setter(
                    Control.TemplateProperty, template));
                mutationStyle.Setters.Add(new Setter(
                    Control.ForegroundProperty,
                    new SolidColorBrush(raw)));
                mutationStyle.Setters.Add(new Setter(
                    Control.BackgroundProperty,
                    Theme.SliderTrackBrush()));
                var mutationPixels = RenderSliderPixels(
                    compact, mutationStyle);
                Color mutationTrack;
                Color mutationThumb;
                Color mutationSurface;
                var mutationFound = SampleSliderPixels(
                    mutationPixels,
                    raw,
                    out mutationTrack,
                    out mutationThumb,
                    out mutationSurface);
                Expect(
                    mutationFound &&
                    (ContrastRatio(mutationTrack, mutationSurface) < 3.0 ||
                        ContrastRatio(mutationThumb, mutationSurface) < 3.0),
                    "uncalibrated near-black rendered slider mutation must fail sampled 3:1 contrast");
            }
        }

        private static byte[] RenderSliderPixels(
            bool compact,
            Style style)
        {
            var slider = new Slider
            {
                Minimum = 0,
                Maximum = 100,
                Value = 62,
                Width = 300,
                Height = compact ? 28 : 32,
                Style = style
            };
            var surface = new Border
            {
                Width = 320,
                Height = 48,
                Padding = new Thickness(10, 0, 10, 0),
                Background = Theme.CardBrush(),
                Child = slider
            };
            surface.Measure(new Size(320, 48));
            surface.Arrange(new Rect(0, 0, 320, 48));
            surface.UpdateLayout();

            var bitmap = new System.Windows.Media.Imaging.RenderTargetBitmap(
                320,
                48,
                96,
                96,
                System.Windows.Media.PixelFormats.Pbgra32);
            bitmap.Render(surface);
            var pixels = new byte[320 * 48 * 4];
            bitmap.CopyPixels(pixels, 320 * 4, 0);
            return pixels;
        }

        private static bool SampleSliderPixels(
            byte[] pixels,
            Color expectedAccent,
            out Color trackSample,
            out Color thumbSample,
            out Color surfaceSample)
        {
            trackSample = Colors.Transparent;
            thumbSample = Colors.Transparent;
            surfaceSample = ReadPixel(pixels, 320, 2, 2);
            var foundTrack = false;
            var foundThumb = false;
            for (var y = 0; y < 48; y += 1)
            {
                for (var x = 0; x < 320; x += 1)
                {
                    var offset = (y * 320 + x) * 4;
                    var matches =
                        Math.Abs(pixels[offset] - expectedAccent.B) <= 4 &&
                        Math.Abs(pixels[offset + 1] - expectedAccent.G) <= 4 &&
                        Math.Abs(pixels[offset + 2] - expectedAccent.R) <= 4 &&
                        pixels[offset + 3] >= 240;
                    if (!matches)
                    {
                        continue;
                    }

                    if (Math.Abs(y - 24) <= 2)
                    {
                        trackSample = ReadPixel(pixels, 320, x, y);
                        foundTrack = true;
                    }
                    if (Math.Abs(y - 24) >= 6)
                    {
                        thumbSample = ReadPixel(pixels, 320, x, y);
                        foundThumb = true;
                    }
                }
            }
            return foundTrack && foundThumb;
        }

        private static Color ReadPixel(
            byte[] pixels,
            int width,
            int x,
            int y)
        {
            var offset = (y * width + x) * 4;
            return Color.FromArgb(
                pixels[offset + 3],
                pixels[offset + 2],
                pixels[offset + 1],
                pixels[offset]);
        }

        private static void ExpectContrast(
            Brush foreground,
            Brush background,
            string name)
        {
            var ratio = ContrastRatio(
                BrushColor(foreground),
                BrushColor(background));
            Expect(
                ratio >= 4.5,
                name + " must reach 4.5:1, actual " +
                ratio.ToString("0.000", CultureInfo.InvariantCulture));
        }

        private static Color BrushColor(Brush brush)
        {
            var solid = brush as SolidColorBrush;
            if (solid == null)
            {
                throw new InvalidOperationException(
                    "Contrast probe requires a solid brush.");
            }

            return solid.Color;
        }

        private static double ContrastRatio(
            Color first,
            Color second)
        {
            var firstLuminance = RelativeLuminance(first);
            var secondLuminance = RelativeLuminance(second);
            return (Math.Max(firstLuminance, secondLuminance) + 0.05) /
                (Math.Min(firstLuminance, secondLuminance) + 0.05);
        }

        private static double RelativeLuminance(Color color)
        {
            return
                (0.2126 * LinearChannel(color.R)) +
                (0.7152 * LinearChannel(color.G)) +
                (0.0722 * LinearChannel(color.B));
        }

        private static double LinearChannel(byte value)
        {
            var channel = value / 255.0;
            return channel <= 0.04045
                ? channel / 12.92
                : Math.Pow((channel + 0.055) / 1.055, 2.4);
        }

        private static void SelectInputSource(
            ComboBox selector,
            int value)
        {
            foreach (ComboBoxItem item in selector.Items)
            {
                if (Convert.ToInt32(
                    item.Tag,
                    CultureInfo.InvariantCulture) == value)
                {
                    selector.SelectedItem = item;
                    return;
                }
            }

            throw new InvalidOperationException(
                "Input source value was not available: " + value);
        }

        private static IList<int> InputSourceValues(
            ComboBox selector)
        {
            var values = new List<int>();
            foreach (ComboBoxItem item in selector.Items)
            {
                values.Add(Convert.ToInt32(
                    item.Tag,
                    CultureInfo.InvariantCulture));
            }

            return values.AsReadOnly();
        }

        private static string InputSourceLabel(
            ComboBox selector,
            int value)
        {
            foreach (ComboBoxItem item in selector.Items)
            {
                if (Convert.ToInt32(
                    item.Tag,
                    CultureInfo.InvariantCulture) == value)
                {
                    return Convert.ToString(
                        item.Content,
                        CultureInfo.InvariantCulture);
                }
            }

            return null;
        }

        private static MonitorAdvancedState AdvancedState(
            int contrast,
            int inputSource)
        {
            return new MonitorAdvancedState
            {
                Contrast = contrast,
                MinContrast = 0,
                MaxContrast = 100,
                InputSource = inputSource,
                InputSourceSupported = true,
                SupportedInputSources = new List<int>
                {
                    0x11,
                    0x12,
                    0x0F,
                    0x10
                }
            };
        }

        private static MonitorInfo Monitor(
            string id, string name, int brightness)
        {
            return new MonitorInfo
            {
                Id = id,
                Name = name,
                Source = MonitorSource.External,
                Controller = "DDC/CI",
                CanControl = true,
                Brightness = brightness,
                MinBrightness = 0,
                MaxBrightness = 100
            };
        }

        private static MonitorSnapshot Snapshot(params MonitorInfo[] monitors)
        {
            return new MonitorSnapshot(
                new List<MonitorInfo>(monitors),
                new List<MonitorInterop.DisplayInventoryItem>(),
                DateTime.UtcNow);
        }

        private static MonitorSnapshot SnapshotWithPrimary(
            string primaryId,
            params MonitorInfo[] monitors)
        {
            return new MonitorSnapshot(
                new List<MonitorInfo>(monitors),
                Inventory(primaryId),
                DateTime.UtcNow);
        }

        private static List<MonitorInterop.DisplayInventoryItem> Inventory(
            string primaryId)
        {
            return new List<MonitorInterop.DisplayInventoryItem>
            {
                new MonitorInterop.DisplayInventoryItem
                {
                    DeviceName = primaryId,
                    Description = primaryId,
                    IsPrimary = true
                }
            };
        }

        private static void Refresh(DisplaysPage page)
        {
            var settled = false;
            EventHandler handler = delegate { settled = true; };
            page.MonitorRefreshSettled += handler;
            page.RefreshDisplays();
            PumpUntil(
                delegate { return settled; },
                4000,
                "display refresh");
            page.MonitorRefreshSettled -= handler;
        }

        private static object FindRow(DisplaysPage page, string monitorId)
        {
            var rows = (IDictionary)Field(page, "monitorRows");
            foreach (DictionaryEntry pair in rows)
            {
                var monitor = (MonitorInfo)Field(pair.Value, "monitor");
                if (string.Equals(
                    monitor.Id, monitorId, StringComparison.OrdinalIgnoreCase))
                {
                    return pair.Value;
                }
            }

            return null;
        }

        private static int RowCount(DisplaysPage page)
        {
            return ((IDictionary)Field(page, "monitorRows")).Count;
        }

        private static bool HasDisplayRowOrder(
            DisplaysPage page,
            params object[] orderedRows)
        {
            var panel = (Panel)Field(page, "monitorListPanel");
            if (panel.Children.Count != orderedRows.Length)
            {
                return false;
            }

            for (var index = 0; index < orderedRows.Length; index += 1)
            {
                var element =
                    (FrameworkElement)Property(
                        orderedRows[index],
                        "Element");
                var monitor =
                    (MonitorInfo)Field(
                        orderedRows[index],
                        "monitor");
                if (!object.ReferenceEquals(
                    panel.Children[index],
                    element) ||
                    !AutomationProperties.GetName(element).Contains(
                        monitor.Name))
                {
                    return false;
                }
            }

            return true;
        }

        private static void InvokeTrayReconcile(
            TrayFlyoutWindow flyout,
            List<MonitorInfo> monitors,
            List<MonitorInterop.DisplayInventoryItem> inventory,
            long reconciliationNamespace)
        {
            typeof(TrayFlyoutWindow).GetMethod(
                "ReconcileMonitorRows",
                System.Reflection.BindingFlags.Instance |
                System.Reflection.BindingFlags.NonPublic).Invoke(
                    flyout,
                    new object[]
                    {
                        monitors,
                        inventory,
                        reconciliationNamespace
                    });
        }

        private static object FindTrayRow(
            TrayFlyoutWindow flyout,
            string monitorId)
        {
            var rows = (IDictionary)Field(flyout, "rows");
            foreach (DictionaryEntry pair in rows)
            {
                var monitor =
                    (MonitorInfo)Field(pair.Value, "monitor");
                if (string.Equals(
                    monitor.Id,
                    monitorId,
                    StringComparison.OrdinalIgnoreCase))
                {
                    return pair.Value;
                }
            }

            return null;
        }

        private static bool HasTrayRowOrder(
            TrayFlyoutWindow flyout,
            params object[] orderedRows)
        {
            var panel = (Panel)Field(flyout, "listPanel");
            if (panel.Children.Count != orderedRows.Length)
            {
                return false;
            }

            for (var index = 0; index < orderedRows.Length; index += 1)
            {
                var element =
                    (FrameworkElement)Property(
                        orderedRows[index],
                        "Element");
                var identity =
                    (FrameworkElement)Property(
                        orderedRows[index],
                        "IdentityElement");
                var monitor =
                    (MonitorInfo)Field(
                        orderedRows[index],
                        "monitor");
                if (!object.ReferenceEquals(
                    panel.Children[index],
                    element) ||
                    !AutomationProperties.GetName(identity).Contains(
                        monitor.Name))
                {
                    return false;
                }
            }

            return true;
        }

        private static double NavigationWidth(ProductShellWindow shell)
        {
            return ((ColumnDefinition)Field(
                shell, "navigationColumn")).Width.Value;
        }

        private static Button NavigationButton(
            ProductShellWindow shell, ProductPage page)
        {
            return ((IDictionary)Field(
                shell, "navigationButtons"))[page] as Button;
        }

        private static TextBlock NavigationLabel(
            ProductShellWindow shell, ProductPage page)
        {
            return ((IDictionary)Field(
                shell, "navigationLabels"))[page] as TextBlock;
        }

        private static object Field(object target, string name)
        {
            return target.GetType().GetField(
                name,
                System.Reflection.BindingFlags.Instance |
                System.Reflection.BindingFlags.NonPublic |
                System.Reflection.BindingFlags.Public).GetValue(target);
        }

        private static object Property(object target, string name)
        {
            return target.GetType().GetProperty(
                name,
                System.Reflection.BindingFlags.Instance |
                System.Reflection.BindingFlags.NonPublic |
                System.Reflection.BindingFlags.Public).GetValue(target, null);
        }

        private static object InvokePrivate(
            object target,
            string name,
            params object[] arguments)
        {
            var method = target.GetType().GetMethods(
                System.Reflection.BindingFlags.Instance |
                System.Reflection.BindingFlags.NonPublic |
                System.Reflection.BindingFlags.DeclaredOnly)
                .First(delegate(System.Reflection.MethodInfo candidate)
                {
                    return candidate.Name == name &&
                        candidate.GetParameters().Length == arguments.Length;
                });
            return method.Invoke(target, arguments);
        }

        private static void PumpUntil(
            Func<bool> condition, int timeoutMilliseconds, string name)
        {
            var deadline = DateTime.UtcNow.AddMilliseconds(timeoutMilliseconds);
            while (!condition() && DateTime.UtcNow < deadline)
            {
                PumpOnce();
                Thread.Sleep(1);
            }

            Expect(condition(), "timed out waiting for " + name);
        }

        private static void PumpDispatcherUntilIdle(
            int timeoutMilliseconds, string name)
        {
            var drained = false;
            Dispatcher.CurrentDispatcher.BeginInvoke(
                new Action(delegate { drained = true; }),
                DispatcherPriority.Background);
            PumpUntil(
                delegate { return drained; },
                timeoutMilliseconds,
                name);
        }

        private static Rect BoundsRelativeTo(
            FrameworkElement element,
            FrameworkElement root)
        {
            return element.TransformToAncestor(root).TransformBounds(
                new Rect(0, 0, element.ActualWidth, element.ActualHeight));
        }

        private static Rect ColumnBoundsRelativeTo(
            Grid grid,
            int columnIndex,
            FrameworkElement root)
        {
            var left = 0.0;
            for (var index = 0; index < columnIndex; index += 1)
            {
                left += grid.ColumnDefinitions[index].ActualWidth;
            }
            var right = left +
                grid.ColumnDefinitions[columnIndex].ActualWidth;
            var topLeft = grid.TranslatePoint(new Point(left, 0), root);
            var bottomRight = grid.TranslatePoint(
                new Point(right, grid.ActualHeight), root);
            return new Rect(topLeft, bottomRight);
        }

        private static void LayoutAndRenderScaledRow(
            Border host,
            FrameworkElement row,
            double scale)
        {
            row.LayoutTransform = new ScaleTransform(scale, scale);
            host.Width = 720 * scale;
            host.Measure(new Size(host.Width, double.PositiveInfinity));
            host.Arrange(new Rect(
                0, 0, host.Width, host.DesiredSize.Height));
            host.UpdateLayout();
            var bitmap = new System.Windows.Media.Imaging.RenderTargetBitmap(
                Math.Max(1, (int)Math.Ceiling(host.ActualWidth)),
                Math.Max(1, (int)Math.Ceiling(host.ActualHeight)),
                96,
                96,
                PixelFormats.Pbgra32);
            bitmap.Render(host);
        }

        private static void ExpectSamePixelBounds(
            Rect ready,
            Rect loading,
            string name,
            string scaleName)
        {
            var readyPixels = new[]
            {
                Math.Round(ready.X),
                Math.Round(ready.Y),
                Math.Round(ready.Width),
                Math.Round(ready.Height)
            };
            var loadingPixels = new[]
            {
                Math.Round(loading.X),
                Math.Round(loading.Y),
                Math.Round(loading.Width),
                Math.Round(loading.Height)
            };
            Expect(
                readyPixels.SequenceEqual(loadingPixels),
                name + " bounds must match loading to ready at " +
                scaleName + ": ready=" +
                string.Join(",", readyPixels) + " loading=" +
                string.Join(",", loadingPixels));
        }

        private static void PumpFor(int milliseconds)
        {
            var deadline = DateTime.UtcNow.AddMilliseconds(milliseconds);
            while (DateTime.UtcNow < deadline)
            {
                PumpOnce();
                Thread.Sleep(1);
            }
        }

        private static void PumpOnce()
        {
            var frame = new DispatcherFrame();
            Dispatcher.CurrentDispatcher.BeginInvoke(
                new Action(delegate { frame.Continue = false; }),
                DispatcherPriority.Background);
            Dispatcher.PushFrame(frame);
        }

        private static void Expect(bool condition, string message)
        {
            if (condition)
            {
                return;
            }

            failures += 1;
            Console.WriteLine("FAIL " + message + ".");
        }

        private sealed class SnapshotFeed
        {
            private readonly Queue<MonitorSnapshot> snapshots =
                new Queue<MonitorSnapshot>();
            private readonly ManualResetEvent release =
                new ManualResetEvent(true);
            private bool blockNext;

            internal readonly ManualResetEvent Entered =
                new ManualResetEvent(false);
            internal readonly ManualResetEvent Returned =
                new ManualResetEvent(false);
            internal int DelayAfterReleaseMilliseconds;

            internal void Enqueue(MonitorSnapshot snapshot)
            {
                lock (snapshots)
                {
                    snapshots.Enqueue(snapshot);
                }
            }

            internal void BlockNext()
            {
                blockNext = true;
                Entered.Reset();
                Returned.Reset();
                release.Reset();
            }

            internal void Release()
            {
                release.Set();
            }

            internal MonitorSnapshot Next()
            {
                if (blockNext)
                {
                    blockNext = false;
                    Entered.Set();
                    release.WaitOne();
                    if (DelayAfterReleaseMilliseconds > 0)
                    {
                        Thread.Sleep(DelayAfterReleaseMilliseconds);
                    }
                }

                lock (snapshots)
                {
                    var snapshot = snapshots.Dequeue();
                    Returned.Set();
                    return snapshot;
                }
            }
        }

        private sealed class ControlledTrayWriteState :
            ITrayWriteStateSink
        {
            private readonly HashSet<string> pending =
                new HashSet<string>(StringComparer.OrdinalIgnoreCase);

            internal int PendingTrueCount;

            internal bool IsPending
            {
                get { return pending.Count != 0; }
            }

            public void SetPending(string deviceKey, bool value)
            {
                if (value)
                {
                    PendingTrueCount += 1;
                    pending.Add(deviceKey);
                }
                else
                {
                    pending.Remove(deviceKey);
                }
            }

            public void SetControllableCount(int count) { }
        }

        private sealed class ControlledInteractionState :
            IDisplayControlInteractionState
        {
            internal bool Active;

            public bool IsInteracting(Slider slider, TextBox input)
            {
                return Active;
            }
        }

        private sealed class ControlledMonitorWriter : IMonitorControlWriter
        {
            private readonly object gate = new object();
            private readonly ManualResetEvent release =
                new ManualResetEvent(true);
            private readonly ManualResetEvent secondRelease =
                new ManualResetEvent(true);
            private int blockValue = -1;
            private int secondBlockValue = -1;

            internal readonly ManualResetEvent Entered =
                new ManualResetEvent(false);
            internal readonly ManualResetEvent Returned =
                new ManualResetEvent(false);
            internal readonly ManualResetEvent SecondEntered =
                new ManualResetEvent(false);
            internal readonly ManualResetEvent SecondReturned =
                new ManualResetEvent(false);
            internal readonly List<int> Values = new List<int>();
            internal readonly List<int> InputSourceValues =
                new List<int>();
            internal MonitorInfo LastTarget;
            internal MonitorInfo LastInputSourceTarget;
            internal int FailValue = -1;
            internal int DelayAfterReleaseMilliseconds;

            internal void Block(int value)
            {
                blockValue = value;
                Entered.Reset();
                Returned.Reset();
                release.Reset();
            }

            internal void Release()
            {
                release.Set();
                blockValue = -1;
            }

            internal void BlockSecond(int value)
            {
                secondBlockValue = value;
                SecondEntered.Reset();
                SecondReturned.Reset();
                secondRelease.Reset();
            }

            internal void ReleaseSecond()
            {
                secondRelease.Set();
                secondBlockValue = -1;
            }

            public void SetBrightness(MonitorInfo monitor, int value)
            {
                lock (gate)
                {
                    LastTarget = monitor;
                    Values.Add(value);
                }

                if (value == blockValue)
                {
                    Entered.Set();
                    release.WaitOne();
                    if (DelayAfterReleaseMilliseconds > 0)
                    {
                        Thread.Sleep(DelayAfterReleaseMilliseconds);
                    }

                    Returned.Set();
                }

                if (value == FailValue)
                {
                    throw new InvalidOperationException(
                        "Controlled brightness failure.");
                }
            }

            public void SetContrast(MonitorInfo monitor, int value)
            {
                if (value == FailValue)
                {
                    throw new InvalidOperationException(
                        "Controlled contrast failure.");
                }
            }

            public void SetInputSource(MonitorInfo monitor, int value)
            {
                lock (gate)
                {
                    LastInputSourceTarget = monitor;
                    InputSourceValues.Add(value);
                }

                if (value == blockValue)
                {
                    Entered.Set();
                    release.WaitOne();
                    if (DelayAfterReleaseMilliseconds > 0)
                    {
                        Thread.Sleep(DelayAfterReleaseMilliseconds);
                    }

                    Returned.Set();
                }

                if (value == secondBlockValue)
                {
                    SecondEntered.Set();
                    secondRelease.WaitOne();
                    SecondReturned.Set();
                }

                if (value == FailValue)
                {
                    throw new InvalidOperationException(
                        "Controlled input-source failure.");
                }
            }
        }

        private sealed class ControlledCapabilitiesReader :
            MonitorInterop.IMonitorCapabilitiesReader
        {
            private readonly uint length;
            private readonly string reply;

            internal ControlledCapabilitiesReader(
                uint length,
                string reply)
            {
                this.length = length;
                this.reply = reply;
            }

            internal int RequestCount;
            internal int LastCapacity;
            internal uint LastRequestedLength;
            internal IntPtr LastHandle;

            public bool GetLength(
                IntPtr handle,
                out uint reportedLength)
            {
                LastHandle = handle;
                reportedLength = length;
                return true;
            }

            public bool Request(
                IntPtr handle,
                StringBuilder capabilities,
                uint requestedLength)
            {
                RequestCount += 1;
                LastHandle = handle;
                LastCapacity = capabilities.Capacity;
                LastRequestedLength = requestedLength;
                capabilities.Append(reply);
                return true;
            }
        }

        private sealed class ControlledPhysicalMonitorReader :
            MonitorInterop.IPhysicalMonitorReader
        {
            private readonly uint length;
            private readonly string reply;
            private readonly Func<bool> isDestroyed;

            internal ControlledPhysicalMonitorReader(
                uint length,
                string reply,
                Func<bool> isDestroyed)
            {
                this.length = length;
                this.reply = reply;
                this.isDestroyed = isDestroyed;
            }

            internal readonly List<IntPtr> CapabilityHandles =
                new List<IntPtr>();
            internal readonly List<IntPtr> BrightnessHandles =
                new List<IntPtr>();
            internal readonly List<IntPtr> VcpHandles =
                new List<IntPtr>();
            internal readonly List<byte> VcpCodes =
                new List<byte>();
            internal int RequestAfterDestroyCount;
            internal bool ThrowOnBrightness;
            internal bool ThrowOnVcp;

            public bool GetBrightness(
                IntPtr handle,
                out uint minimum,
                out uint current,
                out uint maximum)
            {
                BrightnessHandles.Add(handle);
                if (ThrowOnBrightness)
                {
                    throw new InvalidOperationException(
                        "Injected physical-monitor failure.");
                }

                minimum = 5;
                current = 44;
                maximum = 95;
                return true;
            }

            public bool GetVcpFeature(
                IntPtr handle,
                byte code,
                out uint current,
                out uint maximum)
            {
                VcpHandles.Add(handle);
                VcpCodes.Add(code);
                if (ThrowOnVcp)
                {
                    throw new InvalidOperationException(
                        "Injected advanced VCP failure.");
                }

                current = code == 0x12
                    ? 52u
                    : 0x11u;
                maximum = code == 0x12
                    ? 88u
                    : 0xFFu;
                return true;
            }

            public bool GetLength(
                IntPtr handle,
                out uint reportedLength)
            {
                reportedLength = length;
                return true;
            }

            public bool Request(
                IntPtr handle,
                StringBuilder capabilities,
                uint requestedLength)
            {
                CapabilityHandles.Add(handle);
                if (isDestroyed())
                {
                    RequestAfterDestroyCount += 1;
                }

                capabilities.Append(reply);
                return true;
            }
        }

        private sealed class ControlledPhysicalMonitorWriter :
            MonitorInterop.IPhysicalMonitorWriter
        {
            internal readonly List<IntPtr> Handles =
                new List<IntPtr>();
            internal readonly List<byte> Codes = new List<byte>();
            internal readonly List<uint> Values = new List<uint>();
            internal bool ThrowOnSet;

            public bool SetVcpFeature(
                IntPtr handle,
                byte code,
                uint value)
            {
                Handles.Add(handle);
                Codes.Add(code);
                Values.Add(value);
                if (ThrowOnSet)
                {
                    throw new InvalidOperationException(
                        "Injected physical-monitor write failure.");
                }

                return true;
            }
        }

        private sealed class CornerFixture
        {
            internal CornerFixture(
                Size dipSize,
                Matrix toDevice,
                double radiusDip,
                System.Drawing.Color desktop,
                System.Drawing.Color surface,
                bool backdrop)
            {
                DipSize = dipSize;
                ToDevice = toDevice;
                RadiusDip = radiusDip;
                Desktop = desktop;
                Surface = surface;
                Backdrop = backdrop;
            }

            internal readonly Size DipSize;
            internal readonly Matrix ToDevice;
            internal readonly double RadiusDip;
            internal readonly System.Drawing.Color Desktop;
            internal readonly System.Drawing.Color Surface;
            internal readonly bool Backdrop;
        }

        private sealed class ControlledDwmCornerAdapter : IDwmCornerAdapter
        {
            internal readonly List<int> Preferences = new List<int>();
            internal bool Result = true;
            internal bool LastResult;

            public bool SetCornerPreference(IntPtr handle, int preference)
            {
                Preferences.Add(preference);
                LastResult = Result;
                return LastResult;
            }
        }

        private sealed class ControlledWindowRegionAdapter :
            IWindowRegionAdapter
        {
            internal sealed class CreateCall
            {
                internal int Width;
                internal int Height;
                internal int EllipseWidth;
                internal int EllipseHeight;
            }

            internal readonly List<CreateCall> Created =
                new List<CreateCall>();
            internal readonly List<IntPtr> SetHandles =
                new List<IntPtr>();
            internal readonly List<IntPtr> Deleted =
                new List<IntPtr>();
            internal bool NextSetSucceeds = true;
            internal CreateCall AppliedRegion;

            public IntPtr CreateRoundRectRegion(
                int width,
                int height,
                int ellipseWidth,
                int ellipseHeight)
            {
                Created.Add(new CreateCall
                {
                    Width = width,
                    Height = height,
                    EllipseWidth = ellipseWidth,
                    EllipseHeight = ellipseHeight
                });
                return new IntPtr(0x5100 + Created.Count - 1);
            }

            public bool SetWindowRegion(
                IntPtr handle,
                IntPtr region,
                bool redraw)
            {
                SetHandles.Add(region);
                if (NextSetSucceeds)
                {
                    if (region == IntPtr.Zero)
                    {
                        AppliedRegion = null;
                        return true;
                    }

                    var index = region.ToInt64() - 0x5100;
                    if (index >= 0 && index < Created.Count)
                    {
                        AppliedRegion = Created[(int)index];
                    }
                }
                return NextSetSucceeds;
            }

            public bool DeleteRegion(IntPtr region)
            {
                Deleted.Add(region);
                return true;
            }

            internal System.Drawing.Bitmap RenderAppliedFixture(
                CornerFixture fixture)
            {
                if (fixture == null)
                {
                    throw new ArgumentNullException("fixture");
                }

                var expectedWidth = Math.Max(
                    1,
                    (int)Math.Ceiling(
                        fixture.DipSize.Width * fixture.ToDevice.M11));
                var expectedHeight = Math.Max(
                    1,
                    (int)Math.Ceiling(
                        fixture.DipSize.Height * fixture.ToDevice.M22));
                var expectedEllipseWidth = Math.Max(
                    1,
                    (int)Math.Round(
                        fixture.RadiusDip * 2 * fixture.ToDevice.M11,
                        MidpointRounding.AwayFromZero));
                var expectedEllipseHeight = Math.Max(
                    1,
                    (int)Math.Round(
                        fixture.RadiusDip * 2 * fixture.ToDevice.M22,
                        MidpointRounding.AwayFromZero));
                var created = Created.Count == 0
                    ? null
                    : Created[Created.Count - 1];
                Expect(
                    created != null &&
                    created.Width == expectedWidth &&
                    created.Height == expectedHeight &&
                    created.EllipseWidth == expectedEllipseWidth &&
                    created.EllipseHeight == expectedEllipseHeight,
                    "the injected HWND seam must render the immutable fixture from the exact production-created region geometry");

                var bitmap = new System.Drawing.Bitmap(
                    expectedWidth,
                    expectedHeight,
                    System.Drawing.Imaging.PixelFormat.Format32bppArgb);
                for (var y = 0; y < bitmap.Height; y += 1)
                {
                    for (var x = 0; x < bitmap.Width; x += 1)
                    {
                        var inside = AppliedRegion == null ||
                            IsInsideAppliedRegion(x, y, AppliedRegion);
                        var pixel = inside
                            ? (fixture.Backdrop
                                ? Blend(
                                    fixture.Surface,
                                    fixture.Desktop,
                                    218)
                                : fixture.Surface)
                            : fixture.Desktop;
                        bitmap.SetPixel(x, y, pixel);
                    }
                }

                return bitmap;
            }

            private static bool IsInsideAppliedRegion(
                int x,
                int y,
                CreateCall region)
            {
                var radiusX = region.EllipseWidth / 2.0;
                var radiusY = region.EllipseHeight / 2.0;
                var centerX = x < radiusX
                    ? radiusX
                    : (x >= region.Width - radiusX
                        ? region.Width - radiusX
                        : x);
                var centerY = y < radiusY
                    ? radiusY
                    : (y >= region.Height - radiusY
                        ? region.Height - radiusY
                        : y);
                if (centerX == x || centerY == y)
                {
                    return true;
                }

                var dx = (x + 0.5 - centerX) / radiusX;
                var dy = (y + 0.5 - centerY) / radiusY;
                return (dx * dx) + (dy * dy) <= 1;
            }

            private static System.Drawing.Color Blend(
                System.Drawing.Color foreground,
                System.Drawing.Color background,
                int alpha)
            {
                return System.Drawing.Color.FromArgb(
                    255,
                    ((foreground.R * alpha) +
                        (background.R * (255 - alpha))) / 255,
                    ((foreground.G * alpha) +
                        (background.G * (255 - alpha))) / 255,
                    ((foreground.B * alpha) +
                        (background.B * (255 - alpha))) / 255);
            }
        }

        private sealed class ControlledWindowBackdropController :
            IWindowBackdropController
        {
            public bool Apply(
                Window window,
                BackdropKind kind,
                bool effectsEnabled)
            {
                return false;
            }
        }

        private sealed class ControlledFlyoutEntranceAdapter :
            IFlyoutEntranceAdapter
        {
            public void Begin(
                FrameworkElement element,
                bool animationsEnabled)
            {
            }
        }

        private sealed class ControlledFlyoutWindowAdapter :
            ITrayFlyoutWindowAdapter
        {
            private HwndSourceHook hook;

            internal IntPtr Handle { get; set; }
            internal Matrix ToDevice { get; set; }
            internal Rect WorkArea { get; set; }
            internal readonly List<RenderPlacementInputs> Placements =
                new List<RenderPlacementInputs>();
            internal readonly List<string> Calls = new List<string>();
            internal int AddHookCount;
            internal int RemoveHookCount;
            internal int CallbackCount;

            IntPtr ITrayFlyoutWindowAdapter.Handle
            {
                get { return Handle; }
            }

            Matrix ITrayFlyoutWindowAdapter.TransformToDevice
            {
                get { return ToDevice; }
            }

            Rect ITrayFlyoutWindowAdapter.WorkArea
            {
                get { return WorkArea; }
            }

            public bool IsVisible(Window window)
            {
                return false;
            }

            public void Attach(Window window)
            {
            }

            public void AddHook(HwndSourceHook value)
            {
                AddHookCount += 1;
                hook = value;
            }

            public void RemoveHook(HwndSourceHook value)
            {
                RemoveHookCount += 1;
                if (hook == value)
                {
                    hook = null;
                }
            }

            public void ApplyToolWindowStyle()
            {
            }

            public void Show(Window window)
            {
                Calls.Add("Show");
            }

            public void Activate(Window window)
            {
                Calls.Add("Activate");
            }

            public void Focus(Window window)
            {
            }

            public void Place(
                Window window,
                Rect workArea,
                Size dipSize)
            {
                Calls.Add("Place");
                Placements.Add(new RenderPlacementInputs(
                    Handle,
                    dipSize,
                    ToDevice,
                    workArea));
            }

            internal void Dispatch(int message)
            {
                var current = hook;
                if (current == null)
                {
                    return;
                }

                var handled = false;
                CallbackCount += 1;
                current(
                    Handle,
                    message,
                    IntPtr.Zero,
                    IntPtr.Zero,
                    ref handled);
            }
        }
    }
}

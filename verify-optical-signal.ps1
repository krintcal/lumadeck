param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$requiredFiles = @(
    "OpticalSignal.cs",
    "SegmentedBrightnessRail.cs",
    "TrayIconStateController.cs",
    "assets\lumen-tray.ico",
    "assets\lumen-tray-writing.ico",
    "assets\lumen-tray-unavailable.ico"
)
$missing = @($requiredFiles | Where-Object {
    -not (Test-Path -LiteralPath (Join-Path $root $_) -PathType Leaf)
})
if ($missing.Count -gt 0) {
    Write-Host "FAIL Task 7 runtime prerequisites are missing: $($missing -join ', ')."
    exit 1
}

$states = @(
    @{ Name = "idle"; File = "lumen-tray.ico"; Prefix = "lumen-tray" },
    @{ Name = "writing"; File = "lumen-tray-writing.ico"; Prefix = "lumen-tray-writing" },
    @{ Name = "unavailable"; File = "lumen-tray-unavailable.ico"; Prefix = "lumen-tray-unavailable" }
)
$requiredSizes = @(16, 20, 24, 32, 48, 64, 128, 256)
$stateHashes = @{}
Add-Type -AssemblyName System.Drawing

foreach ($state in $states) {
    $iconPath = Join-Path $root ("assets\" + $state.File)
    $bytes = [IO.File]::ReadAllBytes($iconPath)
    if ($bytes.Length -lt 6 -or
        [BitConverter]::ToUInt16($bytes, 0) -ne 0 -or
        [BitConverter]::ToUInt16($bytes, 2) -ne 1) {
        Write-Host "FAIL $($state.File) has an invalid ICO header."
        exit 1
    }

    $count = [BitConverter]::ToUInt16($bytes, 4)
    if ($count -ne 8) {
        Write-Host "FAIL $($state.File) must contain exactly 8 frames, found $count."
        exit 1
    }

    $sizes = @()
    for ($index = 0; $index -lt $count; $index += 1) {
        $offset = 6 + ($index * 16)
        $width = if ($bytes[$offset] -eq 0) { 256 } else { [int]$bytes[$offset] }
        $height = if ($bytes[$offset + 1] -eq 0) { 256 } else { [int]$bytes[$offset + 1] }
        if ($width -ne $height) {
            Write-Host "FAIL $($state.File) frame $index is not square."
            exit 1
        }
        $sizes += $width
    }

    if (@(Compare-Object $requiredSizes ($sizes | Sort-Object)).Count -ne 0) {
        Write-Host "FAIL $($state.File) frame dimensions are $($sizes -join ', ')."
        exit 1
    }

    $smallFrameHashes = @()
    foreach ($size in $requiredSizes) {
        $pngPath = Join-Path $root ("assets\generated\{0}-{1}.png" -f $state.Prefix, $size)
        if (-not (Test-Path -LiteralPath $pngPath -PathType Leaf)) {
            Write-Host "FAIL missing generated source frame $pngPath."
            exit 1
        }

        $bitmap = New-Object Drawing.Bitmap($pngPath)
        try {
            if ($bitmap.Width -ne $size -or $bitmap.Height -ne $size) {
                Write-Host "FAIL $pngPath has incorrect dimensions."
                exit 1
            }

            $opaque = 0
            $partial = 0
            for ($y = 0; $y -lt $size; $y += 1) {
                for ($x = 0; $x -lt $size; $x += 1) {
                    $alpha = $bitmap.GetPixel($x, $y).A
                    if ($alpha -gt 0) { $opaque += 1 }
                    if ($alpha -gt 0 -and $alpha -lt 255) { $partial += 1 }
                }
            }

            if ($opaque -lt [Math]::Max(12, [int]($size * $size * 0.08))) {
                Write-Host "FAIL $pngPath is blank or too sparse."
                exit 1
            }
            if ($opaque -gt [int]($size * $size * 0.82)) {
                Write-Host "FAIL $pngPath reads as a filled square instead of an optical mark."
                exit 1
            }
            if ($partial -eq 0) {
                Write-Host "FAIL $pngPath has no antialiased alpha pixels."
                exit 1
            }
            if ($bitmap.GetPixel(0, 0).A -ne 0 -or
                $bitmap.GetPixel($size - 1, 0).A -ne 0 -or
                $bitmap.GetPixel(0, $size - 1).A -ne 0 -or
                $bitmap.GetPixel($size - 1, $size - 1).A -ne 0) {
                Write-Host "FAIL $pngPath must keep transparent corners."
                exit 1
            }

            if ($size -le 24) {
                $smallFrameHashes += (Get-FileHash -LiteralPath $pngPath -Algorithm SHA256).Hash
            }
        }
        finally {
            $bitmap.Dispose()
        }
    }
    $stateHashes[$state.Name] = $smallFrameHashes -join "|"
}

if ($stateHashes.idle -eq $stateHashes.writing -or
    $stateHashes.idle -eq $stateHashes.unavailable -or
    $stateHashes.writing -eq $stateHashes.unavailable) {
    Write-Host "FAIL tray states must be visually distinct at 16, 20, and 24px."
    exit 1
}

$idle16Path = Join-Path $root "assets\generated\lumen-tray-16.png"
$writing16Path = Join-Path $root "assets\generated\lumen-tray-writing-16.png"
$idle16 = New-Object Drawing.Bitmap($idle16Path)
$writing16 = New-Object Drawing.Bitmap($writing16Path)
try {
    $different = 0
    $minX = 16
    $minY = 16
    $maxX = -1
    $maxY = -1
    for ($y = 0; $y -lt 16; $y += 1) {
        for ($x = 0; $x -lt 16; $x += 1) {
            if ($idle16.GetPixel($x, $y).ToArgb() -ne
                $writing16.GetPixel($x, $y).ToArgb()) {
                $different += 1
                $minX = [Math]::Min($minX, $x)
                $minY = [Math]::Min($minY, $y)
                $maxX = [Math]::Max($maxX, $x)
                $maxY = [Math]::Max($maxY, $y)
            }
        }
    }

    if ($different -lt 24 -or
        ($maxX - $minX + 1) -lt 5 -or
        ($maxY - $minY + 1) -lt 5) {
        Write-Host "FAIL 16px Writing needs at least 24 changed pixels across a 5x5 bbox; found $different in $(($maxX - $minX + 1))x$(($maxY - $minY + 1))."
        exit 1
    }
}
finally {
    $idle16.Dispose()
    $writing16.Dispose()
}

$diagnostics = Join-Path $root "runtime\diagnostics"
New-Item -ItemType Directory -Path $diagnostics -Force | Out-Null
$probeSource = Join-Path $diagnostics "task-7-optical-signal-probe.cs"
$probeExe = Join-Path $diagnostics "task-7-optical-signal-probe.exe"
$probePdb = [IO.Path]::ChangeExtension($probeExe, ".pdb")
$probeConfig = $probeExe + ".config"

$source = @'
using System;
using System.Collections;
using System.Collections.Generic;
using System.Drawing;
using System.Globalization;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;

namespace LumaDeckApp
{
    internal static class Task7OpticalSignalProbe
    {
        private static int failures;

        [STAThread]
        private static int Main()
        {
            Thread.CurrentThread.CurrentCulture = CultureInfo.GetCultureInfo("en-US");
            Thread.CurrentThread.CurrentUICulture = CultureInfo.GetCultureInfo("en-US");
            Localizer.CurrentLanguage = AppLanguage.English;
            SystemTheme.SetVisualModeOverride(false);

            Run("optical states and success timer", VerifyOpticalStatesAndTimer);
            Run("optical recovery failure copy", VerifyOpticalRecoveryFailureCopy);
            Run("optical pending clock seam", VerifyOpticalPendingClock);
            Run("scheduler generations and row disposal", VerifyTrayRowGenerationsAndDisposal);
            Run("display row signal and local-first quick click", VerifyDisplayRowSignalAndQuickClick);
            Run("segmented rail layout and identity", VerifySegmentedRail);
            Run("tray aggregation, rate limit, and disposal", VerifyTrayIconAggregation);
            Run("tray source and sink exception containment", VerifyTrayIconExceptionContainment);
            Run("manifest icon loading from another cwd", VerifyManifestIcons);
            Run("backdrop and entrance adapters", VerifyBackdropAndEntrance);
            Run("live reduced motion policy", VerifyLiveReducedMotion);
            Run("shared snapshot reconciliation identity", VerifySharedSnapshotIdentity);
            Run("ambiguous snapshot row isolation", VerifyAmbiguousSnapshotRowIsolation);

            if (failures != 0)
            {
                Console.WriteLine("FAIL Task 7 runtime probe found " + failures + " issue(s).");
                return 1;
            }

            Console.WriteLine("PASS Task 7 optical feedback, tray states, segmented rails, icons, and flyout effects.");
            return 0;
        }

        private static void VerifyOpticalStatesAndTimer()
        {
            var value = new TextBox();
            var state = new TextBlock();
            using (var signal = new OpticalSignal(
                value, state, MotionPolicy.For(AppSettings.CreateDefault())))
            {
                signal.Set(ControlWriteState.Pending, null);
                Expect(signal.State == ControlWriteState.Pending, "Pending must apply synchronously");
                Expect(state.Text == Localizer.Get("writing_device"), "Pending must expose Writing text");
                Expect(state.Visibility == Visibility.Visible,
                    "Pending must expose explicit status text without a progress-like line");
                PumpFor(MotionPolicy.TransitionMilliseconds + 80);
                Expect(signal.State == ControlWriteState.Pending, "pending decay must remain Pending");
                Expect(signal.PendingIsCalm,
                    "pending emphasis must decay after the shared transition interval");

                signal.Set(ControlWriteState.Succeeded, null);
                Expect(signal.State == ControlWriteState.Succeeded, "success must be explicit");
                PumpFor(250);
                signal.Set(ControlWriteState.Pending, null);
                PumpFor(MotionPolicy.SuccessHoldMilliseconds + 100);
                Expect(signal.State == ControlWriteState.Pending, "an old success timer must not clear Pending");

                var error = new InvalidOperationException("DEVICE-SECRET-42 controlled write error");
                signal.Set(ControlWriteState.Failed, error);
                PumpFor(MotionPolicy.SuccessHoldMilliseconds + 100);
                Expect(signal.State == ControlWriteState.Failed, "the timer must not clear errors");
                Expect(!VisibleTextContains(state, "DEVICE-SECRET-42"),
                    "optical feedback must not expose raw exception text");

                signal.Set(ControlWriteState.Succeeded, null);
                PumpUntil(delegate { return signal.State == ControlWriteState.Idle; },
                    MotionPolicy.SuccessHoldMilliseconds + 800, "success hold must clear to Idle");
            }
        }

        private static void VerifyOpticalRecoveryFailureCopy()
        {
            var value = new TextBox();
            var state = new TextBlock();
            var message = Localizer.Format(
                "brightness_write_failed_value", 72, 68);
            using (var signal = new OpticalSignal(
                value, state, MotionPolicy.For(AppSettings.CreateDefault())))
            {
                signal.Set(ControlWriteState.Failed, null, message);
                Expect(signal.State == ControlWriteState.Failed &&
                    state.Visibility == Visibility.Visible &&
                    state.Text == message &&
                    Convert.ToString(state.ToolTip) == message,
                    "contextual brightness failure must remain the visible and accessible optical status");
            }
        }

        private static void VerifyOpticalPendingClock()
        {
            var value = new TextBox();
            var state = new TextBlock();
            var pendingClock = new ManualOpticalSignalTimer();
            var successClock = new ManualOpticalSignalTimer();
            var effectsEnabled = true;
            var signal = new OpticalSignal(
                value,
                state,
                delegate { return effectsEnabled; },
                pendingClock,
                successClock);

            signal.Set(ControlWriteState.Pending, null);
            Expect(pendingClock.IsRunning && !signal.PendingIsCalm,
                "new pending must start the independent transition timer");
            pendingClock.Fire();
            Expect(signal.State == ControlWriteState.Pending && signal.PendingIsCalm,
                "pending timer must decay emphasis without creating success");

            signal.Set(ControlWriteState.Pending, null);
            Expect(pendingClock.IsRunning && !signal.PendingIsCalm,
                "a new write must restart strong pending emphasis");
            signal.Set(ControlWriteState.Succeeded, null);
            Expect(!pendingClock.IsRunning && successClock.IsRunning,
                "completion must cancel pending decay and start only the success timer");
            successClock.Fire();
            Expect(signal.State == ControlWriteState.Idle,
                "success timer may clear only a success state");

            signal.Set(ControlWriteState.Succeeded, null);
            signal.Set(ControlWriteState.Failed, new InvalidOperationException("secret"));
            Expect(!successClock.IsRunning && !pendingClock.IsRunning,
                "error must cancel both timers");
            successClock.Fire();
            Expect(signal.State == ControlWriteState.Failed,
                "a canceled success timer must not clear an error");

            effectsEnabled = false;
            signal.Set(ControlWriteState.Pending, null);
            Expect(signal.State == ControlWriteState.Pending &&
                signal.PendingIsCalm &&
                !pendingClock.IsRunning,
                "effects off must enter calm Pending immediately");

            signal.Dispose();
            pendingClock.FireCaptured();
            successClock.FireCaptured();
            Expect(signal.IsDisposed && signal.State == ControlWriteState.Pending,
                "late timer callbacks after dispose must no-op");
        }

        private static void VerifyTrayRowGenerationsAndDisposal()
        {
            var monitor = Monitor("TRAY-A");
            var writer = new ControlledWriter();
            var pending = new RecordingWriteStateSink();
            using (var scheduler = new MonitorCommandScheduler())
            {
                var row = new BrightnessRow(
                    monitor,
                    WinTheme.Current(),
                    scheduler,
                    BrightnessRow.CreateDeviceKey(monitor),
                    new[] { 25, 50, 75, 100 },
                    writer,
                    pending);
                var slider = Field<Slider>(row, "slider");
                var signal = Field<OpticalSignal>(row, "opticalSignal");

                writer.BlockNext();
                slider.Value = 60;
                Expect(row.HasPendingWrite &&
                    signal.State != ControlWriteState.Pending,
                    "row must become logically pending while delaying visible Pending");
                Expect(pending.PendingCount == 0,
                    "row must not aggregate pending before 250ms");
                Expect(writer.WaitForBlockedWrite(1500), "first controlled write must start");
                PumpUntil(delegate { return signal.State == ControlWriteState.Pending; },
                    1000, "row must reveal Pending after 250ms");
                Expect(pending.PendingCount == 1,
                    "row must aggregate pending after the delay");

                slider.Value = 70;
                slider.Value = 80;
                PumpFor(100);
                Expect(row.HasPendingWrite &&
                    signal.State != ControlWriteState.Pending,
                    "superseding input must restart delayed Pending for the newer generation");
                Expect(pending.PendingCount == 0,
                    "superseding input must clear old visible tray Writing during the new delay");

                writer.Release();
                PumpUntil(delegate { return signal.State == ControlWriteState.Succeeded; },
                    2000, "matching scheduler completion must produce success");
                Expect(pending.PendingCount == 0, "matching completion must clear tray Writing");

                writer.BlockNext();
                slider.Value = 61;
                Expect(writer.WaitForBlockedWrite(1500), "cross-surface fixture write must start");
                slider.Value = 62;
                scheduler.Queue(
                    row.DeviceKey,
                    MonitorControlKind.Brightness,
                    63,
                    delegate(int value) { },
                    delegate(int value, Exception error) { });
                PumpUntil(delegate { return signal.State == ControlWriteState.Idle; },
                    1000, "a matching superseded generation with no local successor must return to Idle");
                Expect(pending.PendingCount == 0, "matching superseded generation must release this row pending key");
                writer.Release();
                PumpFor(100);

                writer.ThrowNext = true;
                slider.Value = 45;
                PumpUntil(delegate { return signal.State == ControlWriteState.Failed; },
                    2000, "matching scheduler error must produce failure");
                Expect(pending.PendingCount == 0, "matching error must clear pending aggregation");
                Expect(!VisibleTextContains(row.Element, ControlledWriter.Secret),
                    "tray row visual tree must not expose a hardware identifier");

                writer.BlockNext();
                slider.Value = 55;
                Expect(writer.WaitForBlockedWrite(1500), "dispose fixture write must start");
                PumpUntil(delegate { return pending.PendingCount == 1; },
                    1000, "dispose fixture must reveal delayed pending");
                row.Dispose();
                Expect(pending.PendingCount == 0, "row disposal must remove its pending device");
                writer.Release();
                PumpFor(150);
                Expect(signal.IsDisposed, "row disposal must dispose its signal");
            }
        }

        private static void VerifyDisplayRowSignalAndQuickClick()
        {
            var monitor = Monitor("DISPLAY-A");
            var writer = new ControlledWriter();
            var pending = new RecordingWriteStateSink();
            using (var scheduler = new MonitorCommandScheduler())
            {
                var page = new DisplaysPage(
                    AppSettings.CreateDefault(),
                    new MonitorSnapshotService(delegate
                    {
                        return new MonitorSnapshot(
                            new List<MonitorInfo>(), null, DateTime.UtcNow);
                    }, TimeSpan.FromSeconds(1)),
                    scheduler,
                    writer,
                    new NeverInteractingState(),
                    pending);
                Invoke(page, "ApplySnapshot", new MonitorSnapshot(
                    new List<MonitorInfo> { monitor }, null, DateTime.UtcNow), 1L);

                var rows = Field<IDictionary>(page, "monitorRows");
                Expect(rows.Count == 1, "display snapshot must create one offscreen row");
                object displayRow = null;
                foreach (DictionaryEntry entry in rows) { displayRow = entry.Value; }
                var buttons = Field<List<Button>>(displayRow, "quickBrightnessButtons");
                var brightnessControl = Field<object>(displayRow, "brightnessControl");
                var slider = Field<Slider>(brightnessControl, "slider");
                var signal = Field<OpticalSignal>(brightnessControl, "opticalSignal");

                var target = buttons.Find(delegate(Button item)
                {
                    return item.DataContext is int && (int)item.DataContext == 75;
                });
                Expect(target != null, "display segmented rail must contain the 75 preset");
                target.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
                Expect((int)Math.Round(slider.Value) == 75, "quick click must update the local brightness immediately");
                Expect(Property<bool>(brightnessControl, "HasPendingWrite") &&
                    signal.State != ControlWriteState.Pending,
                    "display quick click must become logically pending without immediate visible Pending");
                PumpUntil(delegate { return signal.State == ControlWriteState.Succeeded; },
                    2000, "display row must accept matching scheduler success");

                writer.ThrowNext = true;
                var failingTarget = buttons.Find(delegate(Button item)
                {
                    return item.DataContext is int && (int)item.DataContext == 50;
                });
                failingTarget.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
                PumpUntil(delegate { return signal.State == ControlWriteState.Failed; },
                    2000, "display row must expose a generic failure state");
                Expect(!VisibleTextContains(page, ControlledWriter.Secret),
                    "display visual tree must not expose a hardware identifier");
                page.Dispose();
                Expect(signal.IsDisposed, "page disposal must dispose display-row signals");
                Expect(pending.PendingCount == 0, "page disposal must leave no tray pending keys");
            }
        }

        private static void VerifySegmentedRail()
        {
            var buttons = new List<Button>();
            var clicked = -1;
            using (var rail = new SegmentedBrightnessRail(
                buttons,
                new[] { 20, 40, 60, 80 },
                true,
                delegate(int value) { clicked = value; }))
            {
                Expect(rail.Element.CornerRadius.TopLeft == 6, "segmented rail must use 6px corners");
                Expect(buttons.Count == 4, "segmented rail must preserve four concrete buttons");
                var identities = buttons.ToArray();
                var grid = rail.Element.Child as Grid;
                var gapColumns = 0;
                for (var column = 1; column < grid.ColumnDefinitions.Count; column += 2)
                {
                    if (Math.Abs(grid.ColumnDefinitions[column].Width.Value - 6) < 0.01)
                    {
                        gapColumns += 1;
                    }
                }
                Expect(gapColumns == 3, "preset actions must have three visible 6-DIP gaps");
                Expect(rail.Element.BorderThickness == new Thickness(0),
                    "preset group must not own a connected outer border");

                rail.UpdateValues(new[] { 10, 30, 70, 90 });
                for (var index = 0; index < identities.Length; index += 1)
                {
                    Expect(object.ReferenceEquals(identities[index], buttons[index]),
                        "preset updates must preserve button identity");
                }

                rail.SetSelectedValue(30);
                Expect(buttons[1].BorderThickness == new Thickness(1),
                    "selected preset must retain its individual 1px boundary");
                Expect(object.ReferenceEquals(buttons[1].Background, Theme.SelectedSurfaceBrush()),
                    "selected preset must use the shared tonal selected surface");
                Expect(AutomationProperties.GetItemStatus(buttons[1]).Contains("Selected"),
                    "English automation must expose the selected segment");
                Expect(string.IsNullOrEmpty(AutomationProperties.GetItemStatus(buttons[0])),
                    "only the selected segment may expose selected status");
                for (var index = 0; index < buttons.Count; index += 1)
                {
                    Expect(KeyboardNavigation.GetTabIndex(buttons[index]) == index,
                        "segmented rail keyboard order must match visual order");
                }

                Localizer.CurrentLanguage = AppLanguage.Chinese;
                rail.UpdateValues(new[] { 10, 30, 70, 90 });
                rail.SetSelectedValue(70);
                Expect(
                    AutomationProperties.GetItemStatus(buttons[2]) ==
                        Localizer.Format("selected_brightness", 70),
                    "Chinese automation must expose the localized selected segment; actual=" +
                        AutomationProperties.GetItemStatus(buttons[2]));
                Localizer.CurrentLanguage = AppLanguage.English;
                rail.UpdateValues(new[] { 10, 30, 70, 90 });
                buttons[2].RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
                Expect(clicked == 70, "segment click must report its concrete brightness");
            }
        }

        private static void VerifyTrayIconAggregation()
        {
            var sink = new RecordingIconSink();
            var source = new TrackingIconSource();
            var clock = new ManualIconSwapScheduler();
            var controller = new TrayIconStateController(sink, source, clock);
            Expect(controller.State == TrayIconState.Unavailable, "count zero must start Unavailable");
            Expect(sink.SwapCount == 1, "initial Unavailable icon must be applied once");

            controller.SetControllableCount(2);
            Expect(sink.SwapCount == 1, "state swap inside 80ms must be rate limited");
            clock.Advance(79);
            Expect(sink.SwapCount == 1, "rate limit must not fire at 79ms");
            clock.Advance(1);
            Expect(controller.State == TrayIconState.Idle && sink.SwapCount == 2,
                "rate limit must apply the latest state at 80ms");
            Expect(source.DisposedCount == 1, "replaced owned icon must be disposed promptly");

            controller.SetPending("DISPLAY-A", true);
            controller.SetPending("display-a", true);
            controller.SetPending("DISPLAY-B", true);
            Expect(controller.PendingCount == 2, "pending aggregation must be a case-insensitive HashSet");
            clock.Advance(80);
            Expect(controller.State == TrayIconState.Writing, "any pending device must select Writing");

            controller.SetPending("DISPLAY-A", false);
            clock.Advance(80);
            Expect(controller.State == TrayIconState.Writing, "one remaining device must keep Writing");
            controller.SetPending("DISPLAY-B", false);
            controller.SetControllableCount(0);
            clock.Advance(MotionPolicy.HoverMilliseconds);
            Expect(controller.State == TrayIconState.Unavailable, "no pending and count zero must select Unavailable");

            var swapsBeforeDispose = sink.SwapCount;
            controller.Dispose();
            Expect(source.DisposedCount == source.CreatedCount, "controller disposal must dispose its current icon");
            controller.SetPending("LATE", true);
            clock.Advance(500);
            Expect(sink.SwapCount == swapsBeforeDispose, "late callbacks after dispose must not swap icons");
        }

        private static void VerifyTrayIconExceptionContainment()
        {
            var sink = new RecordingIconSink();
            var source = new TrackingIconSource();
            var clock = new ManualIconSwapScheduler();
            var controller = new TrayIconStateController(sink, source, clock);
            controller.SetControllableCount(1);
            clock.Advance(MotionPolicy.HoverMilliseconds);
            var applied = controller.State;
            var retained = source.LastResource;

            source.ThrowNext = true;
            Exception escaped = null;
            try { controller.SetPending("SOURCE-THROW", true); clock.Advance(MotionPolicy.HoverMilliseconds); }
            catch (Exception error) { escaped = error; }
            Expect(escaped == null, "tray icon source exceptions must not escape");
            Expect(controller.State == applied && !retained.IsDisposed,
                "source failure must retain the previous applied icon and state");

            controller.SetPending("SOURCE-THROW", true);
            clock.Advance(MotionPolicy.HoverMilliseconds);
            Expect(controller.State == TrayIconState.Writing,
                "an unchanged pending request must retry after source failure");
            var retainedWriting = source.LastResource;

            sink.ThrowNext = true;
            escaped = null;
            try { controller.SetPending("SOURCE-THROW", false); clock.Advance(MotionPolicy.HoverMilliseconds); }
            catch (Exception error) { escaped = error; }
            Expect(escaped == null, "tray icon sink exceptions must not escape");
            Expect(controller.State == TrayIconState.Writing,
                "sink failure must retain the previous applied state");
            Expect(!retainedWriting.IsDisposed,
                "sink failure must retain the previous owned icon");
            Expect(source.LastResource.IsDisposed,
                "a rejected replacement icon must be disposed");

            controller.SetControllableCount(1);
            clock.Advance(MotionPolicy.HoverMilliseconds);
            Expect(controller.State == TrayIconState.Idle,
                "a later request must recover after sink failure");

            controller.SetPending("LATE", true);
            var swaps = sink.SwapCount;
            controller.Dispose();
            clock.InvokeCapturedAfterDispose();
            Expect(sink.SwapCount == swaps,
                "a scheduled callback retained by the dispatcher must no-op after dispose");

            var immediateSink = new RecordingIconSink();
            var immediateSource = new TrackingIconSource();
            var immediateClock = new ManualIconSwapScheduler();
            var immediate = new TrayIconStateController(
                immediateSink, immediateSource, immediateClock);
            immediateClock.Advance(MotionPolicy.HoverMilliseconds);
            immediateSource.ThrowNext = true;
            escaped = null;
            try { immediate.SetControllableCount(1); }
            catch (Exception error) { escaped = error; }
            Expect(escaped == null && immediate.State == TrayIconState.Unavailable,
                "an immediate source failure must be contained and retain applied state");
            immediate.SetControllableCount(1);
            Expect(immediate.State == TrayIconState.Idle,
                "the same logical request must retry after an immediate failure");
            immediate.Dispose();

            using (var dispatcherScheduler =
                new DispatcherTrayIconSwapScheduler(Dispatcher.CurrentDispatcher))
            {
                dispatcherScheduler.Schedule(
                    TimeSpan.FromMilliseconds(1),
                    delegate { throw new InvalidOperationException("dispatcher failure"); });
                PumpFor(30);
            }
        }

        private static void VerifyManifestIcons()
        {
            var previous = Directory.GetCurrentDirectory();
            var otherDirectory = Path.GetTempPath();
            try
            {
                Directory.SetCurrentDirectory(otherDirectory);
                var hashes = new HashSet<string>();
                var resources = new Dictionary<TrayIconState, string>
                {
                    { TrayIconState.Idle, "LumaDeckApp.assets.lumen-tray.ico" },
                    { TrayIconState.Writing, "LumaDeckApp.assets.lumen-tray-writing.ico" },
                    { TrayIconState.Unavailable, "LumaDeckApp.assets.lumen-tray-unavailable.ico" }
                };
                foreach (TrayIconState state in Enum.GetValues(typeof(TrayIconState)))
                {
                    foreach (var size in new[] { 16, 20, 24, 32, 48, 64, 128, 256 })
                    {
                        using (var stream = typeof(AppIcons).Assembly.GetManifestResourceStream(resources[state]))
                        {
                            Expect(stream != null, "named resource must exist for " + state);
                            Icon clone;
                            using (var original = new Icon(stream, size, size))
                            {
                                Expect(original.Handle != IntPtr.Zero,
                                    "manifest icon Handle must load " + state + " at " + size);
                                clone = (Icon)original.Clone();
                            }
                            using (clone)
                            using (var bitmap = clone.ToBitmap())
                            {
                                var frameworkSelection = size == 256 ? 128 : size;
                                Expect(bitmap.Width == frameworkSelection &&
                                    bitmap.Height == frameworkSelection,
                                    "raw multi-frame selection must be deterministic for " +
                                    state + " " + size);
                                Expect(CountVisiblePixels(bitmap) > 0,
                                    "ToBitmap must remain nonblank for " + state + " " + size);
                                Expect(DrawIconOffscreen(clone, frameworkSelection),
                                    "DrawIconEx must draw a clone after original disposal for " + state + " " + size);
                                if (size == 16) { hashes.Add(BitmapHash(bitmap)); }
                            }
                        }

                        using (var icon = AppIcons.LoadTrayIcon(state, size))
                        {
                            Expect(icon.Handle != IntPtr.Zero,
                                "production selected icon Handle must load " + state + " " + size);
                            Icon clone;
                            using (var original = (Icon)icon.Clone())
                            {
                                clone = (Icon)original.Clone();
                            }
                            using (clone)
                            using (var bitmap = clone.ToBitmap())
                            {
                                Expect(bitmap.Width == size && bitmap.Height == size,
                                    "production selected frame must preserve " + state + " " + size);
                                Expect(CountVisiblePixels(bitmap) > 0 &&
                                    DrawIconOffscreen(clone, size),
                                    "production selected frame must draw nonblank " + state + " " + size);
                            }
                        }
                    }
                }
                var windowIcon = AppIcons.LoadWindowIcon() as System.Windows.Media.Imaging.BitmapSource;
                if (windowIcon != null)
                {
                    Expect(windowIcon.PixelWidth == 256 && windowIcon.PixelHeight == 256,
                        "WPF window icon must select the maximum quality frame");
                }
                Expect(hashes.Count == 3, "manifest-loaded tray states must remain visually different");
            }
            finally
            {
                Directory.SetCurrentDirectory(previous);
            }
        }

        private static bool DrawIconOffscreen(Icon icon, int size)
        {
            using (var bitmap = new Bitmap(size, size, System.Drawing.Imaging.PixelFormat.Format32bppArgb))
            using (var graphics = Graphics.FromImage(bitmap))
            {
                var hdc = graphics.GetHdc();
                bool drawn;
                try
                {
                    drawn = DrawIconEx(hdc, 0, 0, icon.Handle, size, size, 0, IntPtr.Zero, 3);
                }
                finally
                {
                    graphics.ReleaseHdc(hdc);
                }
                return drawn && CountVisiblePixels(bitmap) > 0;
            }
        }

        [DllImport("user32.dll", SetLastError = true)]
        private static extern bool DrawIconEx(
            IntPtr hdc,
            int x,
            int y,
            IntPtr icon,
            int width,
            int height,
            uint step,
            IntPtr flickerFreeBrush,
            uint flags);

        private static int CountVisiblePixels(Bitmap bitmap)
        {
            var count = 0;
            for (var y = 0; y < bitmap.Height; y += 1)
            {
                for (var x = 0; x < bitmap.Width; x += 1)
                {
                    if (bitmap.GetPixel(x, y).A > 0) { count += 1; }
                }
            }
            return count;
        }

        private static bool VisibleTextContains(DependencyObject root, string text)
        {
            if (root == null || string.IsNullOrEmpty(text)) { return false; }
            var textBlock = root as TextBlock;
            if (textBlock != null && textBlock.Text != null &&
                textBlock.Text.IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0) { return true; }
            var content = root as ContentControl;
            if (content != null &&
                Convert.ToString(content.Content).IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0) { return true; }
            var framework = root as FrameworkElement;
            if (framework != null &&
                Convert.ToString(framework.ToolTip).IndexOf(text, StringComparison.OrdinalIgnoreCase) >= 0) { return true; }
            for (var index = 0; index < VisualTreeHelper.GetChildrenCount(root); index += 1)
            {
                if (VisibleTextContains(VisualTreeHelper.GetChild(root, index), text)) { return true; }
            }
            return false;
        }

        private static void VerifyLiveReducedMotion()
        {
            var settings = AppSettings.CreateDefault();
            settings.EnableMotion = true;
            MotionPolicy.ApplySettings(settings);
            var refresh = typeof(MotionPolicy).GetMethod(
                "RefreshSystemPolicy",
                BindingFlags.Static | BindingFlags.NonPublic | BindingFlags.Public);
            Expect(refresh != null, "MotionPolicy must expose RefreshSystemPolicy");
            refresh.Invoke(null, new object[] { false, false });
            Expect(!MotionPolicy.Current.AnimationsEnabled,
                "client-area animations off must disable motion live");
            refresh.Invoke(null, new object[] { true, false });
            Expect(MotionPolicy.Current.AnimationsEnabled,
                "client-area animations on must restore a saved enabled preference");
            refresh.Invoke(null, new object[] { true, true });
            Expect(!MotionPolicy.Current.AnimationsEnabled,
                "high contrast must disable motion live");
            refresh.Invoke(null, new object[] { true, false });
            Expect(MotionPolicy.Current.AnimationsEnabled,
                "leaving high contrast must restore motion live");
            settings.EnableMotion = false;
            MotionPolicy.ApplySettings(settings);
            refresh.Invoke(null, new object[] { false, false });
            refresh.Invoke(null, new object[] { true, false });
            Expect(!MotionPolicy.Current.AnimationsEnabled &&
                !MotionPolicy.Current.UserEffectsEnabled,
                "system policy refresh must preserve a disabled user preference");
            settings.EnableMotion = true;
            MotionPolicy.ApplySettings(settings);
            refresh.Invoke(null, new object[] { true, false });
            Expect(MotionPolicy.ContinuousInputMilliseconds == 0,
                "continuous brightness response must remain immediate");
        }

        private static void VerifySharedSnapshotIdentity()
        {
            var first = Monitor("AMBIGUOUS");
            var second = Monitor("AMBIGUOUS");
            var snapshot = new MonitorSnapshot(
                new List<MonitorInfo> { first, second },
                null,
                new DateTime(2026, 7, 26, 12, 0, 0, DateTimeKind.Utc));
            var trayKeys = BrightnessRow.CreateReconciliationDeviceKeys(
                snapshot.Monitors,
                snapshot.ReconciliationNamespace);
            var panelKeys = BrightnessRow.CreateReconciliationDeviceKeys(
                snapshot.Monitors,
                snapshot.ReconciliationNamespace);
            Expect(trayKeys.Count == 2 &&
                trayKeys[0] == panelKeys[0] &&
                trayKeys[1] == panelKeys[1],
                "tray and panel must derive ambiguous keys from shared snapshot identity");
        }

        private static void VerifyAmbiguousSnapshotRowIsolation()
        {
            var writer = new ControlledWriter();
            var pending = new RecordingWriteStateSink();
            var capturedAt = new DateTime(
                2026, 7, 26, 12, 0, 0, DateTimeKind.Utc);
            using (var scheduler = new MonitorCommandScheduler())
            {
                var page = new DisplaysPage(
                    AppSettings.CreateDefault(),
                    new MonitorSnapshotService(delegate
                    {
                        return new MonitorSnapshot(
                            new List<MonitorInfo>(), null, capturedAt);
                    }, TimeSpan.FromSeconds(1)),
                    scheduler,
                    writer,
                    new NeverInteractingState(),
                    pending);

                var firstSnapshot = new MonitorSnapshot(
                    new List<MonitorInfo>
                    {
                        Monitor("AMBIGUOUS"),
                        Monitor("AMBIGUOUS")
                    },
                    null,
                    capturedAt);
                Invoke(page, "ApplySnapshot", firstSnapshot, 1L);
                var firstRows = Field<IDictionary>(page, "monitorRows");
                Expect(firstRows.Count == 2,
                    "the first ambiguous snapshot must create two rows");
                var firstKeys = new HashSet<string>(
                    StringComparer.OrdinalIgnoreCase);
                var oldRows = new List<object>();
                foreach (DictionaryEntry entry in firstRows)
                {
                    firstKeys.Add(Convert.ToString(entry.Key));
                    oldRows.Add(entry.Value);
                }

                var oldControl = Field<object>(oldRows[0], "brightnessControl");
                var oldSlider = Field<Slider>(oldControl, "slider");
                writer.BlockNext();
                oldSlider.Value = Math.Abs(oldSlider.Value - 61) < 0.01
                    ? 62
                    : 61;
                Expect(Property<bool>(oldControl, "HasPendingWrite") &&
                    pending.PendingCount == 0,
                    "the old ambiguous row change must enter the scheduler before delayed visual pending");
                PumpUntil(
                    delegate { return writer.HasBlockedWriteStarted; },
                    5000,
                    "the old ambiguous row write must start");
                PumpUntil(delegate { return pending.PendingCount == 1; },
                    1000,
                    "the old ambiguous row must reveal pending before reconciliation");
                var oldTarget = writer.LastTarget;

                var secondSnapshot = new MonitorSnapshot(
                    new List<MonitorInfo>
                    {
                        Monitor("AMBIGUOUS"),
                        Monitor("AMBIGUOUS")
                    },
                    null,
                    capturedAt);
                Expect(firstSnapshot.ReconciliationNamespace !=
                    secondSnapshot.ReconciliationNamespace,
                    "new snapshots with equal metadata must have different identities");
                Invoke(page, "ApplySnapshot", secondSnapshot, 2L);

                var secondRows = Field<IDictionary>(page, "monitorRows");
                Expect(secondRows.Count == 2,
                    "the new ambiguous snapshot must still create two rows");
                foreach (DictionaryEntry entry in secondRows)
                {
                    Expect(!firstKeys.Contains(Convert.ToString(entry.Key)),
                        "a new ambiguous snapshot must not reuse an old row key");
                    Expect(!oldRows.Contains(entry.Value),
                        "a new ambiguous snapshot must not reuse an old row object");
                    var newTarget = Field<MonitorInfo>(entry.Value, "monitor");
                    Expect(!object.ReferenceEquals(oldTarget, newTarget),
                        "a new ambiguous row must not reuse the old captured write target");
                }
                Expect(pending.PendingCount == 0,
                    "disposing old ambiguous rows must release their pending aggregation");

                writer.Release();
                PumpFor(150);
                page.Dispose();
            }
        }

        private static void VerifyBackdropAndEntrance()
        {
            var commands = new AppCommandRegistry();
            commands.Register(AppCommandId.OpenPanel, "open_full_panel", delegate { });
            commands.Register(AppCommandId.RefreshDisplays, "refresh", delegate { });
            commands.Register(AppCommandId.OpenSettings, "settings", delegate { });
            commands.Register(AppCommandId.OpenAbout, "about", delegate { });
            commands.Register(AppCommandId.Exit, "exit", delegate { });
            var backdrop = new RecordingBackdropController();
            var entrance = new RecordingEntranceAdapter();
            var settings = AppSettings.CreateDefault();
            using (var scheduler = new MonitorCommandScheduler())
            {
                var flyout = new TrayFlyoutWindow(
                    commands,
                    settings,
                    new MonitorSnapshotService(delegate
                    {
                        return new MonitorSnapshot(new List<MonitorInfo>(), null, DateTime.UtcNow);
                    }, TimeSpan.FromSeconds(1)),
                    scheduler,
                    new ControlledWriter(),
                    NullTrayWriteStateSink.Instance,
                    backdrop,
                    entrance);
                Expect(!flyout.AllowsTransparency, "flyout must keep AllowsTransparency disabled");
                Expect(flyout.Opacity == 0,
                    "an unshown flyout must keep its entire HWND invisible until Loaded starts the entrance");
                var outer = Field<Border>(flyout, "outerBorder");
                Expect(
                    outer.CornerRadius.TopLeft == 0 &&
                    outer.BorderThickness == new Thickness(0),
                    "flyout content must not draw a second rounded outline beneath the DWM or fallback HWND shape");
                Expect(outer.Margin == new Thickness(0),
                    "flyout must not clip a software shadow inside an 8px margin");

                backdrop.Result = true;
                flyout.ApplyVisualEffects(true);
                var hostBrush = flyout.Background as SolidColorBrush;
                var surfaceBrush = outer.Background as SolidColorBrush;
                Expect(backdrop.LastKind == BackdropKind.TransientWindow && backdrop.LastEnabled,
                    "enabled effects must request the transient backdrop");
                Expect(hostBrush != null && hostBrush.Color.A == 0,
                    "successful backdrop must leave the host transparent");
                Expect(surfaceBrush != null && surfaceBrush.Color.A > 0 && surfaceBrush.Color.A < 255,
                    "successful backdrop must use a moderately translucent inner surface");
                Expect(outer.Effect == null,
                    "successful backdrop must rely on the DWM shadow");

                backdrop.Result = false;
                flyout.ApplyVisualEffects(true);
                hostBrush = flyout.Background as SolidColorBrush;
                surfaceBrush = outer.Background as SolidColorBrush;
                Expect(hostBrush != null && hostBrush.Color.A == 255 &&
                    surfaceBrush != null && surfaceBrush.Color.A == 255,
                    "failed backdrop must immediately restore a solid fallback");

                settings.EnableTransparency = false;
                flyout.UpdateSettings(settings);
                flyout.ApplyVisualEffects();
                Expect(!backdrop.LastEnabled, "disabled effects must clear the live backdrop");
                hostBrush = flyout.Background as SolidColorBrush;
                Expect(hostBrush != null && hostBrush.Color.A == 255,
                    "disabled backdrop must keep a solid fallback");

                backdrop.Result = true;
                flyout.ApplyVisualEffects(true);
                Expect(((SolidColorBrush)flyout.Background).Color.A == 0,
                    "backdrop must be re-applicable after clear");

                var element = new Border();
                WpfFlyoutEntranceAdapter.Apply(element, false);
                Expect(element.Opacity == 1 && object.ReferenceEquals(element.RenderTransform, Transform.Identity),
                    "motion-off entrance must start at final values");
                WpfFlyoutEntranceAdapter.Apply(element, true);
                var translate =
                    element.RenderTransform as TranslateTransform;
                Expect(
                    element.HasAnimatedProperties &&
                    translate != null &&
                    Math.Abs(translate.Y - 4) < 0.01 &&
                    translate.HasAnimatedProperties,
                    "motion-on entrance must animate opacity and 4-DIP correction without scale");
                Expect(entrance.Calls == 0, "constructing an invisible flyout must not run entrance motion");
                flyout.RaiseEvent(
                    new RoutedEventArgs(FrameworkElement.LoadedEvent));
                Expect(
                    entrance.Calls == 1 &&
                    object.ReferenceEquals(entrance.LastElement, flyout),
                    "Loaded must reveal the complete window instead of hiding content and exposing a blank host surface");
                flyout.Close();
            }
        }

        private static MonitorInfo Monitor(string id)
        {
            return new MonitorInfo
            {
                Id = id,
                Name = id,
                Controller = "fixture",
                Source = MonitorSource.External,
                CanControl = true,
                Brightness = 50,
                MinBrightness = 0,
                MaxBrightness = 100,
                Contrast = 50,
                MinContrast = 0,
                MaxContrast = 100
            };
        }

        private static string BitmapHash(Bitmap bitmap)
        {
            var hash = 17;
            for (var y = 0; y < bitmap.Height; y += 1)
            {
                for (var x = 0; x < bitmap.Width; x += 1)
                {
                    hash = unchecked((hash * 31) + bitmap.GetPixel(x, y).ToArgb());
                }
            }
            return hash.ToString(CultureInfo.InvariantCulture);
        }

        private static void Run(string name, Action test)
        {
            try { test(); }
            catch (Exception error)
            {
                failures += 1;
                Console.WriteLine("FAIL " + name + ": " + error.GetType().Name + ": " + error.Message);
            }
        }

        private static void Expect(bool condition, string message)
        {
            if (!condition) { throw new InvalidOperationException(message); }
        }

        private static T Field<T>(object target, string name)
        {
            var field = target.GetType().GetField(
                name, BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public);
            if (field == null) { throw new MissingFieldException(target.GetType().FullName, name); }
            return (T)field.GetValue(target);
        }

        private static T Property<T>(object target, string name)
        {
            var property = target.GetType().GetProperty(
                name, BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public);
            if (property == null) { throw new MissingMemberException(target.GetType().FullName, name); }
            return (T)property.GetValue(target, null);
        }

        private static void Invoke(object target, string name, params object[] arguments)
        {
            var method = target.GetType().GetMethod(
                name, BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public);
            if (method == null) { throw new MissingMethodException(target.GetType().FullName, name); }
            method.Invoke(target, arguments);
        }

        private static void PumpFor(int milliseconds)
        {
            var until = DateTime.UtcNow.AddMilliseconds(milliseconds);
            while (DateTime.UtcNow < until)
            {
                var frame = new DispatcherFrame();
                var timer = new DispatcherTimer(
                    TimeSpan.FromMilliseconds(10),
                    DispatcherPriority.Background,
                    delegate { frame.Continue = false; },
                    Dispatcher.CurrentDispatcher);
                Dispatcher.PushFrame(frame);
                timer.Stop();
            }
        }

        private static void PumpUntil(Func<bool> predicate, int timeoutMilliseconds, string message)
        {
            var until = DateTime.UtcNow.AddMilliseconds(timeoutMilliseconds);
            while (!predicate() && DateTime.UtcNow < until) { PumpFor(15); }
            Expect(predicate(), message);
        }

        private sealed class NeverInteractingState : IDisplayControlInteractionState
        {
            public bool IsInteracting(Slider slider, TextBox input) { return false; }
        }

        private sealed class ManualOpticalSignalTimer : IOpticalSignalTimer
        {
            private EventHandler tick;
            private EventHandler captured;
            internal bool IsRunning;

            public event EventHandler Tick
            {
                add { tick += value; captured += value; }
                remove { tick -= value; }
            }

            public void Start() { IsRunning = true; }
            public void Stop() { IsRunning = false; }
            public void Dispose() { IsRunning = false; tick = null; }
            internal void Fire()
            {
                if (!IsRunning) { return; }
                IsRunning = false;
                var handler = tick;
                if (handler != null) { handler(this, EventArgs.Empty); }
            }
            internal void FireCaptured()
            {
                var handler = captured;
                if (handler != null) { handler(this, EventArgs.Empty); }
            }
        }

        private sealed class RecordingWriteStateSink : ITrayWriteStateSink
        {
            private readonly HashSet<string> keys =
                new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            internal int PendingCount { get { return keys.Count; } }
            public void SetPending(string deviceKey, bool pending)
            {
                if (pending) { keys.Add(deviceKey); } else { keys.Remove(deviceKey); }
            }
            public void SetControllableCount(int count) { }
        }

        private sealed class ControlledWriter : IMonitorControlWriter
        {
            internal const string Secret = "DEVICE-SECRET-42";
            private ManualResetEventSlim started;
            private ManualResetEventSlim lastStarted;
            private ManualResetEventSlim release;
            internal bool ThrowNext;
            internal MonitorInfo LastTarget;

            internal void BlockNext()
            {
                started = new ManualResetEventSlim(false);
                lastStarted = started;
                release = new ManualResetEventSlim(false);
            }

            internal bool WaitForBlockedWrite(int milliseconds)
            {
                return lastStarted != null && lastStarted.Wait(milliseconds);
            }

            internal bool HasBlockedWriteStarted
            {
                get { return lastStarted != null && lastStarted.IsSet; }
            }

            internal void Release()
            {
                if (release != null) { release.Set(); }
            }

            public void SetBrightness(MonitorInfo monitor, int value)
            {
                LastTarget = monitor;
                var localStarted = started;
                var localRelease = release;
                started = null;
                release = null;
                if (localStarted != null)
                {
                    localStarted.Set();
                    if (!localRelease.Wait(2000)) { throw new TimeoutException("controlled write release"); }
                }
                if (ThrowNext)
                {
                    ThrowNext = false;
                    throw new InvalidOperationException(Secret + " controlled hardware failure");
                }
            }

            public void SetContrast(MonitorInfo monitor, int value) { }
            public void SetInputSource(MonitorInfo monitor, int value) { }
        }

        private sealed class RecordingIconSink : ITrayIconSink
        {
            internal int SwapCount;
            internal bool ThrowNext;
            public void SetIcon(Icon icon)
            {
                Expect(icon != null, "icon sink must never receive null");
                if (ThrowNext)
                {
                    ThrowNext = false;
                    throw new InvalidOperationException("sink failure");
                }
                SwapCount += 1;
            }
        }

        private sealed class TrackingIconSource : ITrayIconSource
        {
            internal int CreatedCount;
            internal int DisposedCount;
            internal bool ThrowNext;
            internal TrackingIconResource LastResource;
            public ITrayIconResource Create(TrayIconState state)
            {
                if (ThrowNext)
                {
                    ThrowNext = false;
                    throw new InvalidOperationException("source failure");
                }
                CreatedCount += 1;
                LastResource = new TrackingIconResource(this);
                return LastResource;
            }

            internal sealed class TrackingIconResource : ITrayIconResource
            {
                private readonly TrackingIconSource owner;
                private readonly Icon icon = (Icon)SystemIcons.Application.Clone();
                private bool disposed;
                internal TrackingIconResource(TrackingIconSource owner) { this.owner = owner; }
                internal bool IsDisposed { get { return disposed; } }
                public Icon Icon { get { return icon; } }
                public void Dispose()
                {
                    if (disposed) { return; }
                    disposed = true;
                    icon.Dispose();
                    owner.DisposedCount += 1;
                }
            }
        }

        private sealed class ManualIconSwapScheduler : ITrayIconSwapScheduler
        {
            private Action callback;
            private Action captured;
            private DateTime due;
            internal ManualIconSwapScheduler() { UtcNow = new DateTime(2026, 1, 1); }
            public DateTime UtcNow { get; private set; }
            public void Schedule(TimeSpan delay, Action action)
            {
                callback = action;
                captured = action;
                due = UtcNow.Add(delay);
            }
            public void Cancel() { callback = null; }
            public void Dispose() { callback = null; }
            internal void InvokeCapturedAfterDispose()
            {
                if (captured != null) { captured(); }
            }
            internal void Advance(int milliseconds)
            {
                UtcNow = UtcNow.AddMilliseconds(milliseconds);
                if (callback != null && UtcNow >= due)
                {
                    var action = callback;
                    callback = null;
                    action();
                }
            }
        }

        private sealed class RecordingBackdropController : IWindowBackdropController
        {
            internal BackdropKind LastKind;
            internal bool LastEnabled;
            internal bool Result;
            public bool Apply(Window window, BackdropKind kind, bool effectsEnabled)
            {
                LastKind = kind;
                LastEnabled = effectsEnabled;
                return Result;
            }
        }

        private sealed class RecordingEntranceAdapter : IFlyoutEntranceAdapter
        {
            internal int Calls;
            internal FrameworkElement LastElement;
            public void Begin(FrameworkElement element, bool animationsEnabled)
            {
                Calls += 1;
                LastElement = element;
            }
        }
    }
}
'@

try {
Set-Content -LiteralPath $probeSource -Value $source -Encoding UTF8
Remove-Item -LiteralPath @($probeExe, $probePdb, $probeConfig) -Force -ErrorAction SilentlyContinue

$csc = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (-not (Test-Path -LiteralPath $csc)) {
    $csc = "C:\Windows\Microsoft.NET\Framework\v4.0.30319\csc.exe"
}
$wpf = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\WPF"
if (-not (Test-Path -LiteralPath (Join-Path $wpf "PresentationCore.dll"))) {
    $wpf = "C:\Windows\Microsoft.NET\Framework\v4.0.30319\WPF"
}

& $csc /nologo /codepage:65001 /target:exe /platform:x64 `
    /main:LumaDeckApp.Task7OpticalSignalProbe /out:$probeExe `
    /resource:"$(Join-Path $root 'assets\lumen-tray.ico')",LumaDeckApp.assets.lumen-tray.ico `
    /resource:"$(Join-Path $root 'assets\lumen-tray-writing.ico')",LumaDeckApp.assets.lumen-tray-writing.ico `
    /resource:"$(Join-Path $root 'assets\lumen-tray-unavailable.ico')",LumaDeckApp.assets.lumen-tray-unavailable.ico `
    /reference:"$wpf\PresentationCore.dll" `
    /reference:"$wpf\PresentationFramework.dll" `
    /reference:"$wpf\WindowsBase.dll" `
    /reference:"C:\Windows\Microsoft.NET\Framework64\v4.0.30319\System.Xaml.dll" `
    /reference:"System.dll" `
    /reference:"System.Core.dll" `
    /reference:"System.Xml.dll" `
    /reference:"System.Management.dll" `
    /reference:"System.Windows.Forms.dll" `
    /reference:"System.Drawing.dll" `
    (Join-Path $root "AppCommands.cs") `
    (Join-Path $root "ProductShellWindow.cs") `
    (Join-Path $root "SettingsPage.cs") `
    (Join-Path $root "AboutPage.cs") `
    (Join-Path $root "BrightnessControlState.cs") `
    (Join-Path $root "DisplaysPage.cs") `
    (Join-Path $root "QuickBrightnessPage.cs") `
    (Join-Path $root "QuickValueEditor.cs") `
    (Join-Path $root "TrayController.cs") `
    (Join-Path $root "TrayFlyout.cs") `
    (Join-Path $root "WindowChromeService.cs") `
    (Join-Path $root "TrayFlyoutRows.cs") `
    (Join-Path $root "OpticalSignal.cs") `
    (Join-Path $root "SegmentedBrightnessRail.cs") `
    (Join-Path $root "TrayIconStateController.cs") `
    (Join-Path $root "MccsCapabilitiesParser.cs") `
    (Join-Path $root "Models.cs") `
    (Join-Path $root "MonitorServices.cs") `
    (Join-Path $root "MonitorCommandScheduler.cs") `
    (Join-Path $root "MonitorDiscoveryCoordinator.cs") `
    (Join-Path $root "MonitorSnapshotService.cs") `
    (Join-Path $root "MonitorAdvancedCapabilitiesService.cs") `
    (Join-Path $root "Theme.cs") `
    (Join-Path $root "UiMotion.cs") `
    (Join-Path $root "BackdropService.cs") `
    (Join-Path $root "Services.cs") `
    (Join-Path $root "Icons.cs") `
    $probeSource

if ($LASTEXITCODE -ne 0) {
    Write-Host "FAIL Task 7 runtime probe did not compile."
    exit $LASTEXITCODE
}

& $probeExe
$exitCode = $LASTEXITCODE
exit $exitCode
}
finally {
    Remove-Item -LiteralPath @(
        $probeSource,
        $probeExe,
        $probePdb,
        $probeConfig
    ) -Force -ErrorAction SilentlyContinue
}

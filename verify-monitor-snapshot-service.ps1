param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$diagnostics = Join-Path $root "runtime\diagnostics"
New-Item -ItemType Directory -Path $diagnostics -Force | Out-Null

$csc = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (-not (Test-Path -LiteralPath $csc)) {
    $csc = "C:\Windows\Microsoft.NET\Framework\v4.0.30319\csc.exe"
}

$serviceSource = Join-Path $root "MonitorSnapshotService.cs"
$probeSource = Join-Path $diagnostics "monitor-snapshot-service-probe.cs"
$probeExe = Join-Path $diagnostics "monitor-snapshot-service-probe.exe"
$probePdb = [IO.Path]::ChangeExtension($probeExe, ".pdb")
$probeConfig = $probeExe + ".config"

try {
@'
using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;

namespace LumaDeckApp
{
    internal sealed class MonitorInfo
    {
        internal string Id { get; set; }
        internal string Name { get; set; }
        internal MonitorSource Source { get; set; }
        internal string Controller { get; set; }
        internal int PhysicalMonitorOrdinal { get; set; }
        internal bool CanControl { get; set; }
        internal int? Brightness { get; set; }
        internal int? MinBrightness { get; set; }
        internal int? MaxBrightness { get; set; }
        internal int? Contrast { get; set; }
        internal int? MinContrast { get; set; }
        internal int? MaxContrast { get; set; }
        internal int? InputSource { get; set; }
        internal bool InputSourceSupported { get; set; }
        internal IList<int> SupportedInputSources { get; set; }
    }

    internal enum MonitorSource
    {
        External,
        Internal
    }

    internal static class MonitorService
    {
        internal static IEnumerable<MonitorInfo> GetMonitors()
        {
            return new List<MonitorInfo>();
        }

        internal static IList<MonitorInfo> GetPrimaryExternalMonitors()
        {
            return new List<MonitorInfo>();
        }

        internal static IList<MonitorInfo> GetPrimaryInternalMonitors()
        {
            return new List<MonitorInfo>();
        }

        internal static bool IsUnsupportedWmi(Exception error)
        {
            return error is NotSupportedException;
        }
    }

    internal static class MonitorInterop
    {
        internal sealed class DisplayInventoryItem
        {
            internal string DeviceName { get; set; }
            internal string Description { get; set; }
            internal bool IsPrimary { get; set; }
        }

        internal static List<DisplayInventoryItem> GetDisplayInventory()
        {
            return new List<DisplayInventoryItem>();
        }
    }

    internal static class MonitorSnapshotServiceProbe
    {
        private static int Main()
        {
            try
            {
                VerifySnapshotIdentity();
                Console.WriteLine("PASS snapshot identity");
                VerifyFirstUsefulOrderingAndNegativeCache();
                Console.WriteLine("PASS first-useful and WMI cache");
                VerifyExternalEmptyWaitsForInternal();
                Console.WriteLine("PASS external-empty internal-only");
                VerifyTimeoutReplacementAndBoundedWorkers();
                Console.WriteLine("PASS timeout replacement and worker bound");
                VerifyLateMergeAndGenerationProtection();
                Console.WriteLine("PASS late merge and generation protection");
                VerifyFastCompletionStress();
                Console.WriteLine("PASS fast completion stress");

                Console.WriteLine("PASS monitor snapshot service probe.");
                return 0;
            }
            catch (Exception ex)
            {
                Console.Error.WriteLine(
                    "FAIL unhandled " + ex.GetType().FullName + ": " + ex.Message);
                Console.Error.WriteLine(ex.StackTrace ?? string.Empty);
                return 1;
            }
        }

        private static void VerifyFirstUsefulOrderingAndNegativeCache()
        {
            var internalCalls = 0;
            var coordinator = new MonitorDiscoveryCoordinator(
                delegate { return new List<MonitorInterop.DisplayInventoryItem>(); },
                delegate { return Monitors("EXTERNAL", MonitorSource.External); },
                delegate
                {
                    Interlocked.Increment(ref internalCalls);
                    Thread.Sleep(3000);
                    throw new NotSupportedException("controlled unsupported WMI");
                },
                MonitorService.IsUnsupportedWmi);

            var started = DateTime.UtcNow;
            var session = coordinator.BeginPrimary(41);
            var result = session.FirstUsefulAsync(TimeSpan.FromSeconds(4)).Result;
            var elapsed = DateTime.UtcNow - started;
            Assert(result.Snapshot != null && result.Snapshot.Monitors.Count == 1 &&
                result.Snapshot.Monitors[0].Id == "EXTERNAL" && result.Generation == 41,
                "a useful external primary lane must publish its generation before unsupported internal discovery");
            Assert(elapsed < TimeSpan.FromSeconds(1),
                "external primary discovery must not wait for the injected three-second internal lane");
            Console.WriteLine(
                "METRIC first-useful-ms=" +
                ((int)elapsed.TotalMilliseconds));
            Assert(session.Internal.Wait(TimeSpan.FromSeconds(5)),
                "the unsupported internal lane must finish for negative-cache verification");

            var cached = coordinator.BeginPrimary(42);
            Assert(cached.Internal.Wait(TimeSpan.FromSeconds(1)) && internalCalls == 1,
                "recognized unsupported WMI must be negatively cached for the coordinator lifetime");

            var transientCalls = 0;
            var transient = new MonitorDiscoveryCoordinator(
                delegate { return new List<MonitorInterop.DisplayInventoryItem>(); },
                delegate { return new List<MonitorInfo>(); },
                delegate
                {
                    if (Interlocked.Increment(ref transientCalls) == 1)
                    {
                        throw new TimeoutException("controlled transient WMI error");
                    }
                    return Monitors("INTERNAL-RETRY", MonitorSource.Internal);
                },
                MonitorService.IsUnsupportedWmi);
            transient.BeginPrimary(43).FirstUsefulAsync(TimeSpan.FromSeconds(1)).Wait();
            var retried = transient.BeginPrimary(44).FirstUsefulAsync(TimeSpan.FromSeconds(1)).Result;
            Assert(transientCalls == 2 && retried.Snapshot != null &&
                retried.Snapshot.Monitors.Any(delegate(MonitorInfo item) { return item.Id == "INTERNAL-RETRY"; }),
                "transient internal errors must be retried rather than negatively cached");
        }

        private static void VerifyExternalEmptyWaitsForInternal()
        {
            var releaseInternal = new ManualResetEventSlim(false);
            var coordinator = new MonitorDiscoveryCoordinator(
                delegate { return new List<MonitorInterop.DisplayInventoryItem>(); },
                delegate { return new List<MonitorInfo>(); },
                delegate
                {
                    Assert(releaseInternal.Wait(TimeSpan.FromSeconds(5)),
                        "the internal-only lane must be released by the probe");
                    return Monitors("INTERNAL-ONLY", MonitorSource.Internal);
                },
                MonitorService.IsUnsupportedWmi);
            var firstUseful = coordinator.BeginPrimary(45)
                .FirstUsefulAsync(TimeSpan.FromSeconds(2));
            Thread.Sleep(100);
            Assert(!firstUseful.IsCompleted,
                "an external-empty result must not publish a false empty snapshot while internal discovery is useful");
            releaseInternal.Set();
            Assert(firstUseful.Wait(TimeSpan.FromSeconds(2)) &&
                firstUseful.Result.Snapshot.Monitors.Single().Id == "INTERNAL-ONLY",
                "an internal-only primary lane must become the first useful snapshot");
        }

        private static void VerifyTimeoutReplacementAndBoundedWorkers()
        {
            var releaseOld = new ManualResetEventSlim(false);
            var active = 0;
            var maximum = 0;
            var calls = 0;
            var coordinator = new MonitorDiscoveryCoordinator(
                delegate { return new List<MonitorInterop.DisplayInventoryItem>(); },
                delegate
                {
                    var running = Interlocked.Increment(ref active);
                    UpdateMaximum(ref maximum, running);
                    try
                    {
                        var call = Interlocked.Increment(ref calls);
                        if (call == 1)
                        {
                            Assert(releaseOld.Wait(TimeSpan.FromSeconds(5)),
                                "the old generation must be released by the probe");
                            return Monitors("OLD", MonitorSource.External);
                        }
                        return Monitors("FAST", MonitorSource.External);
                    }
                    finally
                    {
                        Interlocked.Decrement(ref active);
                    }
                },
                delegate { return new List<MonitorInfo>(); },
                MonitorService.IsUnsupportedWmi);
            var service = new MonitorSnapshotService(coordinator, TimeSpan.FromMilliseconds(150));
            var timedOut = service.RefreshAsync().Result;
            Assert(timedOut.TimedOut, "the blocked first generation must time out");
            var fast = service.RefreshAsync().Result;
            Assert(!fast.TimedOut && fast.Generation > timedOut.Generation &&
                fast.Snapshot.Monitors.Single().Id == "FAST",
                "a timed-out shared generation must be replaceable by a later fast generation " +
                "(old=" + timedOut.Generation + ", new=" + fast.Generation +
                ", timedOut=" + fast.TimedOut + ")");
            Assert(maximum <= 2,
                "outstanding external workers must remain bounded to at most two per lane");
            Console.WriteLine(
                "METRIC replacement-max-external-workers=" + maximum);
            releaseOld.Set();

            var releaseBounded = new ManualResetEventSlim(false);
            var boundedActive = 0;
            var boundedMaximum = 0;
            var bounded = new MonitorDiscoveryCoordinator(
                delegate { return new List<MonitorInterop.DisplayInventoryItem>(); },
                delegate
                {
                    var running = Interlocked.Increment(ref boundedActive);
                    UpdateMaximum(ref boundedMaximum, running);
                    try
                    {
                        releaseBounded.Wait(TimeSpan.FromSeconds(5));
                        return new List<MonitorInfo>();
                    }
                    finally { Interlocked.Decrement(ref boundedActive); }
                },
                delegate { return new List<MonitorInfo>(); },
                MonitorService.IsUnsupportedWmi);
            var boundedService = new MonitorSnapshotService(bounded, TimeSpan.FromMilliseconds(80));
            var emptyImprovements = 0;
            boundedService.SnapshotImproved += delegate
            {
                Interlocked.Increment(ref emptyImprovements);
            };
            for (var index = 0; index < 4; index += 1)
            {
                Assert(boundedService.RefreshAsync().Result.TimedOut,
                    "each blocked generation must time out independently");
            }
            Assert(boundedMaximum > 0 && boundedMaximum <= 2,
                "repeated timed-out generations must run no more than two external workers concurrently " +
                "(observed=" + boundedMaximum + ")");
            Console.WriteLine(
                "METRIC repeated-timeout-max-external-workers=" + boundedMaximum);
            releaseBounded.Set();
            Assert(SpinWait.SpinUntil(
                delegate { return Interlocked.CompareExchange(ref boundedActive, 0, 0) == 0; },
                TimeSpan.FromSeconds(2)),
                "released bounded workers must finish during cleanup");
            Thread.Sleep(100);
            Assert(emptyImprovements == 0,
                "a late empty completion must not publish SnapshotImproved");
        }

        private static void VerifyLateMergeAndGenerationProtection()
        {
            var releaseInternal = new ManualResetEventSlim(false);
            var coordinator = new MonitorDiscoveryCoordinator(
                delegate { return new List<MonitorInterop.DisplayInventoryItem>(); },
                delegate { return Monitors("EXTERNAL-MERGE", MonitorSource.External, 1); },
                delegate
                {
                    releaseInternal.Wait(TimeSpan.FromSeconds(5));
                    return Monitors("INTERNAL-MERGE", MonitorSource.Internal);
                },
                MonitorService.IsUnsupportedWmi);
            var service = new MonitorSnapshotService(coordinator, TimeSpan.FromSeconds(1));
            MonitorSnapshotAvailableEventArgs improved = null;
            service.SnapshotImproved += delegate(object sender, MonitorSnapshotAvailableEventArgs args)
            {
                improved = args;
            };
            var first = service.RefreshAsync().Result;
            releaseInternal.Set();
            Assert(SpinWait.SpinUntil(delegate { return improved != null; }, TimeSpan.FromSeconds(2)),
                "late same-generation data must raise SnapshotImproved");
            Assert(improved.Generation == first.Generation && improved.Snapshot.Monitors.Count == 2 &&
                improved.Snapshot.ReconciliationNamespace ==
                    first.Snapshot.ReconciliationNamespace &&
                improved.Snapshot.Monitors.Single(
                    delegate(MonitorInfo monitor)
                    {
                        return monitor.Id == "EXTERNAL-MERGE";
                    }).PhysicalMonitorOrdinal == 1 &&
                service.LastSuccessfulSnapshot.Monitors.Count == 2,
                "late same-generation data must preserve physical ordinal, publish an immutable merged snapshot with the first namespace, and update last-good state");

            var releaseOldInternal = new ManualResetEventSlim(false);
            var externalCalls = 0;
            var internalCalls = 0;
            var newerCoordinator = new MonitorDiscoveryCoordinator(
                delegate { return new List<MonitorInterop.DisplayInventoryItem>(); },
                delegate
                {
                    return Monitors(
                        Interlocked.Increment(ref externalCalls) == 1 ? "OLD-EXTERNAL" : "NEW-EXTERNAL",
                        MonitorSource.External);
                },
                delegate
                {
                    if (Interlocked.Increment(ref internalCalls) == 1)
                    {
                        releaseOldInternal.Wait(TimeSpan.FromSeconds(5));
                        return Monitors("OLD-INTERNAL", MonitorSource.Internal);
                    }
                    return new List<MonitorInfo>();
                },
                MonitorService.IsUnsupportedWmi);
            var newerService = new MonitorSnapshotService(newerCoordinator, TimeSpan.FromSeconds(1));
            var staleEvents = 0;
            newerService.SnapshotImproved += delegate { Interlocked.Increment(ref staleEvents); };
            var old = newerService.RefreshAsync().Result;
            var newer = newerService.RefreshAsync().Result;
            Assert(newer.Generation > old.Generation &&
                newer.Snapshot.ReconciliationNamespace !=
                    old.Snapshot.ReconciliationNamespace &&
                newer.Snapshot.Monitors.Single().Id == "NEW-EXTERNAL",
                "the later generation must use a new namespace and mount before an older internal lane completes");
            releaseOldInternal.Set();
            Thread.Sleep(200);
            Assert(staleEvents == 0 &&
                newerService.LastSuccessfulSnapshot.Monitors.Single().Id == "NEW-EXTERNAL",
                "late old-generation data must not overwrite or notify past a newer mounted generation");
        }

        private static IList<MonitorInfo> Monitors(
            string id,
            MonitorSource source,
            int physicalMonitorOrdinal = 0)
        {
            return new List<MonitorInfo>
            {
                new MonitorInfo
                {
                    Id = id,
                    Name = id,
                    Source = source,
                    PhysicalMonitorOrdinal = physicalMonitorOrdinal,
                    CanControl = true,
                    Brightness = 50,
                    MinBrightness = 0,
                    MaxBrightness = 100,
                    SupportedInputSources = new List<int>().AsReadOnly()
                }
            };
        }

        private static void UpdateMaximum(ref int maximum, int candidate)
        {
            int observed;
            do
            {
                observed = maximum;
                if (candidate <= observed) { return; }
            }
            while (Interlocked.CompareExchange(ref maximum, candidate, observed) != observed);
        }

        private static void VerifySnapshotIdentity()
        {
            var capturedAt = new DateTime(
                2026, 7, 26, 12, 0, 0, DateTimeKind.Utc);
            var sourceInputSources =
                new List<int> { 0x11, 0x12, 0x1B };
            var first = new MonitorSnapshot(
                new List<MonitorInfo>
                {
                    new MonitorInfo
                    {
                        Id = "DISPLAY-1",
                        Name = "cached monitor",
                        Source = MonitorSource.External,
                        PhysicalMonitorOrdinal = 1,
                        CanControl = true,
                        SupportedInputSources = sourceInputSources
                    }
                },
                new List<MonitorInterop.DisplayInventoryItem>(),
                capturedAt);
            sourceInputSources[0] = 0x01;
            sourceInputSources.Add(0x02);
            var second = CreateSnapshot(capturedAt);
            Assert(first.ReconciliationNamespace !=
                second.ReconciliationNamespace,
                "different snapshots with identical CapturedAt metadata need unique identities");

            var firstIdentity = first.ReconciliationNamespace;
            var firstMonitors = first.Monitors;
            var secondRead = first.Monitors;
            Assert(first.ReconciliationNamespace == firstIdentity,
                "reading copied monitor collections must not allocate a new snapshot identity");
            Assert(!object.ReferenceEquals(firstMonitors, secondRead) &&
                !object.ReferenceEquals(firstMonitors[0], secondRead[0]) &&
                !object.ReferenceEquals(
                    firstMonitors[0].SupportedInputSources,
                    secondRead[0].SupportedInputSources),
                "successive snapshot reads must return distinct collections, monitors, and nested lists");
            Assert(firstMonitors[0].SupportedInputSources != null &&
                firstMonitors[0].SupportedInputSources.SequenceEqual(
                    new[] { 0x11, 0x12, 0x1B }) &&
                secondRead[0].SupportedInputSources.SequenceEqual(
                    firstMonitors[0].SupportedInputSources) &&
                firstMonitors[0].PhysicalMonitorOrdinal == 1 &&
                secondRead[0].PhysicalMonitorOrdinal == 1,
                "snapshot copies must preserve physical ordinal and equal supported input-source values after source mutation");
            Assert(IsReadOnly(firstMonitors[0].SupportedInputSources),
                "snapshot copies must expose supported input-source values as read-only");

            var identities = new HashSet<long>();
            var duplicates = 0;
            lock (identities)
            {
                identities.Add(first.ReconciliationNamespace);
                identities.Add(second.ReconciliationNamespace);
            }

            Parallel.For(0, 10000, delegate(int index)
            {
                var snapshot = CreateSnapshot(capturedAt);
                lock (identities)
                {
                    if (!identities.Add(snapshot.ReconciliationNamespace))
                    {
                        Interlocked.Increment(ref duplicates);
                    }
                }
            });

            for (var index = 0; index < 10000; index += 1)
            {
                var snapshot = CreateSnapshot(capturedAt);
                if (!identities.Add(snapshot.ReconciliationNamespace))
                {
                    duplicates += 1;
                }
            }

            Assert(duplicates == 0 && identities.Count == 20002,
                "concurrent and sequential snapshot creation must keep at least 20,000 identities unique");
        }

        private static void VerifyFastCompletionStress()
        {
            var fastEnumerationCount = 0;
            var fastCapturedAt = new DateTime(2026, 7, 14, 12, 1, 0, DateTimeKind.Utc);
            var service = new MonitorSnapshotService(delegate
            {
                Interlocked.Increment(ref fastEnumerationCount);
                return CreateSnapshot(fastCapturedAt);
            }, TimeSpan.FromSeconds(1));

            for (var i = 0; i < 200; i++)
            {
                var refresh = service.RefreshAsync();
                Assert(((IAsyncResult)refresh).AsyncWaitHandle.WaitOne(TimeSpan.FromSeconds(5)),
                    "an immediate enumeration refresh must complete");
                Assert(!refresh.IsFaulted,
                    "an immediate enumeration refresh must not fault because its active task was cleared early");

                var result = refresh.Result;
                Assert(result != null && !result.TimedOut && result.Error == null && result.Snapshot != null &&
                    result.Snapshot.CapturedAt == fastCapturedAt,
                    "an immediate enumeration refresh must return a valid snapshot");
            }

            Assert(fastEnumerationCount > 0, "the immediate enumerator must execute during the stress probe");
        }

        private static MonitorSnapshot CreateSnapshot(DateTime capturedAt)
        {
            return new MonitorSnapshot(
                new List<MonitorInfo>
                {
                    new MonitorInfo
                    {
                        Id = "DISPLAY-1",
                        Name = "cached monitor",
                        Source = MonitorSource.External,
                        CanControl = true,
                        SupportedInputSources =
                            new List<int> { 0x11, 0x12, 0x1B }
                    }
                },
                new List<MonitorInterop.DisplayInventoryItem>
                {
                    new MonitorInterop.DisplayInventoryItem { DeviceName = "DISPLAY-1", Description = "cached inventory", IsPrimary = true }
                },
                capturedAt);
        }

        private static bool IsReadOnly(IList<int> values)
        {
            if (values == null)
            {
                return false;
            }

            try
            {
                values.Add(0x7F);
                return false;
            }
            catch (NotSupportedException)
            {
                return true;
            }
        }

        private static void Assert(bool condition, string message)
        {
            if (!condition)
            {
                Console.Error.WriteLine("FAIL " + message);
                Environment.Exit(1);
            }
        }
    }
}
'@ | Set-Content -LiteralPath $probeSource -Encoding UTF8

if (-not (Test-Path -LiteralPath $serviceSource -PathType Leaf)) {
    Write-Host "FAIL MonitorSnapshotService.cs does not exist."
    exit 1
}

Remove-Item -LiteralPath $probeExe -Force -ErrorAction SilentlyContinue
& $csc /nologo /codepage:65001 /target:exe /platform:x64 /main:LumaDeckApp.MonitorSnapshotServiceProbe /out:$probeExe `
    /reference:"System.dll" `
    /reference:"System.Core.dll" `
    (Join-Path $root "MonitorDiscoveryCoordinator.cs") `
    $serviceSource `
    $probeSource

if ($LASTEXITCODE -ne 0) {
    Write-Host "FAIL monitor snapshot service probe did not compile."
    exit $LASTEXITCODE
}

& $probeExe
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

}
finally {
    Remove-Item -LiteralPath @(
        $probeSource,
        $probeExe,
        $probePdb,
        $probeConfig
    ) -Force -ErrorAction SilentlyContinue
}

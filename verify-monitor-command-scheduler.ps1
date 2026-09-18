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

$schedulerSource = Join-Path $root "MonitorCommandScheduler.cs"
$probeSource = Join-Path $diagnostics "monitor-command-scheduler-probe.cs"
$probeExe = Join-Path $diagnostics "monitor-command-scheduler-probe.exe"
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
    internal static class MonitorCommandSchedulerProbe
    {
        private static readonly object Sync = new object();
        private static readonly List<string> Applied = new List<string>();
        private static int activeForDisplayA;
        private static int activeForDisplayB;
        private static int activeAcrossDevices;
        private static int maxConcurrentForDevice;
        private static int maxConcurrentAcrossDevices;

        private static int Main()
        {
            try
            {
                VerifyCoalescingAndConcurrency();
                VerifyDisposeSuppressesCompletionAfterReturn();
                VerifyDisposeSkipsUnstartedWrite();
                VerifyThrowingCompletionDoesNotStopLaterWork();

                Console.WriteLine("PASS monitor command scheduler probe.");
                return 0;
            }
            catch (Exception error)
            {
                Console.Error.WriteLine("FAIL monitor command scheduler probe: " + error.Message);
                return 1;
            }
        }

        private static void VerifyCoalescingAndConcurrency()
        {
            var firstBrightnessStarted = new ManualResetEventSlim(false);
            var secondDeviceStarted = new ManualResetEventSlim(false);
            var releaseDisplayA = new ManualResetEventSlim(false);
            var releaseDisplayB = new ManualResetEventSlim(false);
            var allDisplayACommandsCompleted = new ManualResetEventSlim(false);
            var displayACompletions = 0;
            var supersededDisplayACompletions = 0;
            Action<int, Exception> displayACompleted = delegate(int value, Exception error)
            {
                if (error != null && error.GetType().Name == "MonitorCommandSupersededException")
                {
                    Interlocked.Increment(ref supersededDisplayACompletions);
                    return;
                }

                Assert(error == null, "DISPLAY-A completion must not receive an error");
                if (Interlocked.Increment(ref displayACompletions) == 3)
                {
                    allDisplayACommandsCompleted.Set();
                }
            };

            using (var scheduler = new MonitorCommandScheduler())
            {
                scheduler.Queue("DISPLAY-A", MonitorControlKind.Brightness, 10, delegate(int value)
                {
                    BeginWrite(ref activeForDisplayA);
                    try
                    {
                        AddApplied("Brightness:" + value);
                        firstBrightnessStarted.Set();
                        if (!releaseDisplayA.Wait(TimeSpan.FromSeconds(5)))
                        {
                            throw new TimeoutException("DISPLAY-A brightness write was not released.");
                        }
                    }
                    finally
                    {
                        EndWrite(ref activeForDisplayA);
                    }
                }, displayACompleted);

                Assert(firstBrightnessStarted.Wait(TimeSpan.FromSeconds(5)), "first brightness write must begin");

                scheduler.Queue("DISPLAY-A", MonitorControlKind.Brightness, 20, RecordDisplayAWrite, displayACompleted);
                scheduler.Queue("DISPLAY-A", MonitorControlKind.Brightness, 30, RecordDisplayAWrite, displayACompleted);
                scheduler.Queue("DISPLAY-A", MonitorControlKind.Contrast, 50, RecordDisplayAWrite, displayACompleted);

                scheduler.Queue("DISPLAY-B", MonitorControlKind.Brightness, 60, delegate(int value)
                {
                    BeginWrite(ref activeForDisplayB);
                    try
                    {
                        secondDeviceStarted.Set();
                        if (!releaseDisplayB.Wait(TimeSpan.FromSeconds(5)))
                        {
                            throw new TimeoutException("DISPLAY-B brightness write was not released.");
                        }
                    }
                    finally
                    {
                        EndWrite(ref activeForDisplayB);
                    }
                }, AssertNoError);

                Assert(secondDeviceStarted.Wait(TimeSpan.FromSeconds(5)), "second device write must begin");
                Assert(maxConcurrentAcrossDevices >= 2, "commands for unrelated displays must run concurrently");

                releaseDisplayB.Set();
                releaseDisplayA.Set();

                Assert(allDisplayACommandsCompleted.Wait(TimeSpan.FromSeconds(5)), "DISPLAY-A commands must complete");

                Assert(maxConcurrentForDevice == 1, "commands for one display must be serialized");
                Assert(supersededDisplayACompletions == 1,
                    "a coalesced command must notify its originating control that it was superseded");
                lock (Sync)
                {
                    Assert(Applied.SequenceEqual(new[] { "Brightness:10", "Brightness:30", "Contrast:50" }),
                        "pending brightness must coalesce to the latest value without dropping contrast");
                }
                Assert(!scheduler.IsPending("DISPLAY-A", MonitorControlKind.Brightness),
                    "brightness must leave pending state after the final callback");
            }
        }

        private static void VerifyDisposeSuppressesCompletionAfterReturn()
        {
            var writeStarted = new ManualResetEventSlim(false);
            var releaseWrite = new ManualResetEventSlim(false);
            var writeFinished = new ManualResetEventSlim(false);
            var completionStarted = new ManualResetEventSlim(false);

            var scheduler = new MonitorCommandScheduler();
            scheduler.Queue("DISPOSE-CALLBACK", MonitorControlKind.Brightness, 1, delegate(int value)
            {
                writeStarted.Set();
                Assert(releaseWrite.Wait(TimeSpan.FromSeconds(5)), "disposed write must be released");
                writeFinished.Set();
            }, delegate(int value, Exception error)
            {
                completionStarted.Set();
            });

            Assert(writeStarted.Wait(TimeSpan.FromSeconds(5)), "dispose callback boundary write must begin");
            var disposeTask = Task.Factory.StartNew(scheduler.Dispose);
            Assert(!disposeTask.Wait(TimeSpan.FromMilliseconds(300)),
                "Dispose must wait for an admitted native write before returning");
            releaseWrite.Set();

            Assert(writeFinished.Wait(TimeSpan.FromSeconds(5)), "in-flight write must finish after disposal");
            Assert(disposeTask.Wait(TimeSpan.FromSeconds(5)), "Dispose must return after the admitted write finishes");
            Assert(!completionStarted.Wait(TimeSpan.FromMilliseconds(300)),
                "no completion callback may begin after Dispose returns");
        }

        private static void VerifyDisposeSkipsUnstartedWrite()
        {
            var firstWriteStarted = new ManualResetEventSlim(false);
            var releaseFirstWrite = new ManualResetEventSlim(false);
            var firstWriteFinished = new ManualResetEventSlim(false);
            var secondWriteStarted = new ManualResetEventSlim(false);

            var scheduler = new MonitorCommandScheduler();
            scheduler.Queue("DISPOSE-WRITE", MonitorControlKind.Brightness, 10, delegate(int value)
            {
                firstWriteStarted.Set();
                Assert(releaseFirstWrite.Wait(TimeSpan.FromSeconds(5)), "first disposed write must be released");
                firstWriteFinished.Set();
            }, AssertNoError);
            Assert(firstWriteStarted.Wait(TimeSpan.FromSeconds(5)), "first dispose-write boundary command must begin");

            scheduler.Queue("DISPOSE-WRITE", MonitorControlKind.Contrast, 20, delegate(int value)
            {
                secondWriteStarted.Set();
            }, AssertNoError);

            var disposeTask = Task.Factory.StartNew(scheduler.Dispose);
            Assert(!disposeTask.Wait(TimeSpan.FromMilliseconds(300)),
                "Dispose must wait for the first admitted write before returning");
            releaseFirstWrite.Set();

            Assert(firstWriteFinished.Wait(TimeSpan.FromSeconds(5)), "in-flight native write must finish after disposal");
            Assert(disposeTask.Wait(TimeSpan.FromSeconds(5)), "Dispose must return after the first admitted write finishes");
            Assert(!secondWriteStarted.Wait(TimeSpan.FromMilliseconds(300)),
                "a write that has not begun must be skipped after disposal");
        }

        private static void VerifyThrowingCompletionDoesNotStopLaterWork()
        {
            var laterCompletion = new ManualResetEventSlim(false);
            var applied = new List<string>();

            using (var scheduler = new MonitorCommandScheduler())
            {
                scheduler.Queue("THROWING-COMPLETION", MonitorControlKind.Brightness, 1, delegate(int value)
                {
                    lock (applied)
                    {
                        applied.Add("Brightness:" + value);
                    }
                }, delegate(int value, Exception error)
                {
                    throw new InvalidOperationException("completion failure");
                });

                scheduler.Queue("THROWING-COMPLETION", MonitorControlKind.Contrast, 2, delegate(int value)
                {
                    lock (applied)
                    {
                        applied.Add("Contrast:" + value);
                    }
                }, delegate(int value, Exception error)
                {
                    Assert(error == null, "later write must not receive an error");
                    laterCompletion.Set();
                });

                Assert(laterCompletion.Wait(TimeSpan.FromSeconds(5)),
                    "a throwing completion delegate must not stop later work");
                lock (applied)
                {
                    Assert(applied.SequenceEqual(new[] { "Brightness:1", "Contrast:2" }),
                        "later work must run after a completion delegate throws");
                }
            }
        }

        private static void RecordDisplayAWrite(int value)
        {
            BeginWrite(ref activeForDisplayA);
            try
            {
                AddApplied(value == 50 ? "Contrast:" + value : "Brightness:" + value);
            }
            finally
            {
                EndWrite(ref activeForDisplayA);
            }
        }

        private static void AssertNoError(int value, Exception error)
        {
            Assert(error == null, "completion must not receive an error");
        }

        private static void AddApplied(string command)
        {
            lock (Sync)
            {
                Applied.Add(command);
            }
        }

        private static void BeginWrite(ref int activeForDevice)
        {
            var deviceCount = Interlocked.Increment(ref activeForDevice);
            var allDevicesCount = Interlocked.Increment(ref activeAcrossDevices);
            UpdateMaximum(ref maxConcurrentForDevice, deviceCount);
            UpdateMaximum(ref maxConcurrentAcrossDevices, allDevicesCount);
        }

        private static void EndWrite(ref int activeForDevice)
        {
            Interlocked.Decrement(ref activeAcrossDevices);
            Interlocked.Decrement(ref activeForDevice);
        }

        private static void UpdateMaximum(ref int maximum, int value)
        {
            while (true)
            {
                var observed = maximum;
                if (observed >= value || Interlocked.CompareExchange(ref maximum, value, observed) == observed)
                {
                    return;
                }
            }
        }

        private static void Assert(bool condition, string message)
        {
            if (!condition)
            {
                throw new InvalidOperationException(message);
            }
        }
    }
}
'@ | Set-Content -LiteralPath $probeSource -Encoding UTF8

if (-not (Test-Path -LiteralPath $schedulerSource -PathType Leaf)) {
    Write-Host "FAIL MonitorCommandScheduler.cs does not exist."
    exit 1
}

Remove-Item -LiteralPath $probeExe -Force -ErrorAction SilentlyContinue
& $csc /nologo /codepage:65001 /target:exe /platform:x64 /main:LumaDeckApp.MonitorCommandSchedulerProbe /out:$probeExe `
    /reference:"System.dll" `
    /reference:"System.Core.dll" `
    $schedulerSource `
    $probeSource

if ($LASTEXITCODE -ne 0) {
    Write-Host "FAIL monitor command scheduler probe did not compile."
    exit $LASTEXITCODE
}

& $probeExe
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}

$schedulerImplementation = Get-Content -LiteralPath $schedulerSource -Raw
$requiredImplementationPatterns = @(
    @{
        Pattern = 'private\s+readonly\s+object\s+callbackGate\s*='
        Failure = 'scheduler must serialize completion dispatch against Dispose with callbackGate.'
    },
    @{
        Pattern = 'lock\s*\(\s*callbackGate\s*\)'
        Failure = 'scheduler must enter callbackGate before starting a completion delegate.'
    },
    @{
        Pattern = 'internal\s+readonly\s+object\s+ExecutionGate\s*='
        Failure = 'each device queue must define an execution admission gate.'
    },
    @{
        Pattern = 'lock\s*\(\s*deviceQueue\.ExecutionGate\s*\)'
        Failure = 'worker and disposal paths must synchronize through the device execution gate.'
    },
    @{
        Pattern = 'MonitorCommandSupersededException'
        Failure = 'scheduler must notify a replaced pending command with a dedicated superseded completion.'
    },
    @{
        Pattern = 'NextReconciliationNamespace\s*\('
        Failure = 'scheduler must own the process-wide reconciliation namespace allocator.'
    }
)

$failures = New-Object System.Collections.Generic.List[string]
foreach ($check in $requiredImplementationPatterns) {
    if ($schedulerImplementation -notmatch $check.Pattern) {
        $failures.Add($check.Failure)
    }
}

if ($failures.Count -gt 0) {
    Write-Host 'FAIL monitor command scheduler disposal guards are missing:'
    foreach ($failure in $failures) {
        Write-Host " - $failure"
    }
    exit 1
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

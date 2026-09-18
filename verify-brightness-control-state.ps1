param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$source = Join-Path $root "BrightnessControlState.cs"
$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ("LumaDeck-BrightnessState-" + [Guid]::NewGuid().ToString("N"))
$probeSource = Join-Path $tempRoot "BrightnessControlStateProbe.cs"
$probeExe = Join-Path $tempRoot "BrightnessControlStateProbe.exe"
$probePdb = [IO.Path]::ChangeExtension($probeExe, ".pdb")

$csc = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (-not (Test-Path -LiteralPath $csc)) {
    $csc = "C:\Windows\Microsoft.NET\Framework\v4.0.30319\csc.exe"
}

New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null
try {
@'
using System;

namespace LumaDeckApp
{
    internal static class BrightnessControlStateProbe
    {
        private static int Main()
        {
            try
            {
                VerifyRequestAndFailure();
                VerifyClampingAndSuccess();
                VerifyStaleCompletionAndCancellation();
                VerifyRetryRestoreAndSnapshots();
                VerifyRangeAwareSnapshots();
                Console.WriteLine("PASS brightness control state probe.");
                return 0;
            }
            catch (Exception error)
            {
                Console.Error.WriteLine("FAIL brightness control state probe: " + error.Message);
                return 1;
            }
        }

        private static void VerifyRequestAndFailure()
        {
            var state = new BrightnessControlState(68, 0, 100);
            var generation = state.Request(72);
            Assert(state.TargetValue == 72, "target updates immediately");
            Assert(state.ConfirmedValue == 68, "request is not confirmation");
            Assert(state.QueuedValue == 72, "request is queued immediately");
            Assert(state.FailedValue == null, "request clears prior failure");
            Assert(state.MarkPending(generation), "current generation can become pending");
            Assert(state.Feedback == BrightnessFeedbackState.Pending, "pending feedback is visible");

            var failed = state.Complete(
                generation, 72, new InvalidOperationException("device rejected"));
            Assert(failed.Accepted, "latest completion is accepted");
            Assert(failed.VisibleValue == 68, "failure restores confirmed value");
            Assert(failed.Feedback == BrightnessFeedbackState.Failed, "failure feedback is visible");
            Assert(failed.CanRetry, "failure exposes retry");
            Assert(state.FailedValue == 72, "failed target is retained");
            Assert(state.QueuedValue == null, "failed write is no longer queued");
        }

        private static void VerifyClampingAndSuccess()
        {
            var state = new BrightnessControlState(200, 10, 90);
            Assert(state.ConfirmedValue == 90, "constructor clamps confirmed value");
            var high = state.Request(120);
            Assert(state.TargetValue == 90 && state.QueuedValue == 90, "request clamps high value");
            Assert(state.MarkPending(high), "clamped request can become pending");
            var completed = state.Complete(high, -20, null);
            Assert(completed.Accepted, "successful latest completion is accepted");
            Assert(completed.VisibleValue == 10, "success clamps completed value");
            Assert(completed.Feedback == BrightnessFeedbackState.Confirmed, "success confirms feedback");
            Assert(state.ConfirmedValue == 10 && state.TargetValue == 10, "success promotes confirmed value");
            Assert(state.QueuedValue == null && state.FailedValue == null, "success clears transient values");
        }

        private static void VerifyStaleCompletionAndCancellation()
        {
            var state = new BrightnessControlState(50, 0, 100);
            var stale = state.Request(60);
            var latest = state.Request(70);
            var staleResult = state.Complete(stale, 60, new InvalidOperationException("stale"));
            Assert(!staleResult.Accepted, "stale completion is rejected");
            Assert(staleResult.Feedback == BrightnessFeedbackState.Idle, "stale completion is neutral");
            Assert(state.TargetValue == 70 && state.ConfirmedValue == 50, "stale completion cannot alter state");

            Assert(state.MarkPending(latest), "latest generation can become pending");
            var canceled = state.Complete(latest, 70, new OperationCanceledException("superseded"));
            Assert(canceled.Accepted, "latest cancellation is handled");
            Assert(!canceled.CanRetry, "cancellation does not expose retry");
            Assert(canceled.Feedback == BrightnessFeedbackState.Idle, "cancellation is neutral");
            Assert(state.FailedValue == null && state.ConfirmedValue == 50, "cancellation does not become failure");
        }

        private static void VerifyRetryRestoreAndSnapshots()
        {
            var state = new BrightnessControlState(40, 0, 100);
            var failedGeneration = state.Request(55);
            state.MarkPending(failedGeneration);
            state.Complete(failedGeneration, 55, new InvalidOperationException("rejected"));
            Assert(!state.AcceptSnapshot(77, false),
                "snapshot is rejected while a failed target is recoverable");
            Assert(state.ConfirmedValue == 40 && state.FailedValue == 55 &&
                state.Feedback == BrightnessFeedbackState.Failed,
                "rejected failed-state snapshot preserves recovery state");
            var retry = state.Retry();
            Assert(retry.Value == 55 && retry.Generation > failedGeneration, "retry creates a new generation");
            Assert(state.QueuedValue == 55 && state.FailedValue == null, "retry requeues failed value");
            Assert(state.Restore() == 40, "restore returns confirmed value");
            Assert(state.QueuedValue == null && state.FailedValue == null, "restore clears transient state");
            Assert(state.AcceptSnapshot(77, false), "snapshot is accepted when idle");
            Assert(state.ConfirmedValue == 77 && state.TargetValue == 77, "accepted snapshot updates values");

            Assert(!state.AcceptSnapshot(88, true), "snapshot is rejected while interacting");
            Assert(state.ConfirmedValue == 77, "interacting snapshot cannot alter state");
            var pending = state.Request(66);
            Assert(!state.AcceptSnapshot(99, false), "snapshot is rejected while queued");
            Assert(state.ConfirmedValue == 77 && state.Generation == pending, "queued snapshot cannot alter state");

            var noFailure = new BrightnessControlState(10, 0, 100);
            ExpectInvalidOperation(delegate { noFailure.Retry(); }, "retry without failure throws");
        }

        private static void VerifyRangeAwareSnapshots()
        {
            var state = new BrightnessControlState(50, 20, 80);
            Assert(state.AcceptSnapshot(90, 0, 100, false),
                "idle snapshot accepts an expanded brightness range");
            Assert(state.Minimum == 0 && state.Maximum == 100 &&
                state.ConfirmedValue == 90 && state.TargetValue == 90,
                "accepted snapshot updates range before clamping its confirmed value");

            var pending = state.Request(95);
            Assert(!state.AcceptSnapshot(40, 20, 80, false),
                "queued snapshot rejects a range change");
            Assert(state.Minimum == 0 && state.Maximum == 100 &&
                state.TargetValue == 95 && state.Generation == pending,
                "rejected queued snapshot preserves the current range and target");

            state.Complete(pending, 95,
                new InvalidOperationException("controlled failure"));
            Assert(!state.AcceptSnapshot(40, 20, 80, false),
                "failed snapshot rejects a range change");
            Assert(state.Minimum == 0 && state.Maximum == 100 &&
                state.ConfirmedValue == 90 && state.FailedValue == 95,
                "rejected failed snapshot preserves range and recovery truth");
        }

        private static void ExpectInvalidOperation(Action action, string message)
        {
            try
            {
                action();
            }
            catch (InvalidOperationException)
            {
                return;
            }
            throw new InvalidOperationException(message);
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

if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
    Write-Host "FAIL BrightnessControlState.cs is missing."
    exit 1
}
if (-not (Test-Path -LiteralPath $csc -PathType Leaf)) {
    Write-Host "FAIL .NET Framework 4.0 csc.exe was not found."
    exit 1
}

& $csc /nologo /codepage:65001 /target:exe /platform:x64 `
    /main:LumaDeckApp.BrightnessControlStateProbe /out:$probeExe `
    /reference:"System.dll" $source $probeSource
if ($LASTEXITCODE -ne 0) {
    Write-Host "FAIL brightness control state probe did not compile."
    exit $LASTEXITCODE
}

& $probeExe
exit $LASTEXITCODE
}
finally {
    if (Test-Path -LiteralPath $tempRoot) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

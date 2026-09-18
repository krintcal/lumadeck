param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$exe = Join-Path $root "LumaDeck.exe"
$mutex = $null
$signal = $null
$delayedProcess = $null
$timeoutProcess = $null

function Wait-ProbeProcess {
    param(
        [System.Diagnostics.Process]$Process,
        [string]$Name
    )

    if (-not $Process.WaitForExit(10000)) {
        throw "$Name did not exit within the bounded readiness test window."
    }
    $Process.Refresh()
}

try {
    if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) {
        throw "LumaDeck.exe is missing. Build the product before the readiness probe."
    }
    if (@(Get-Process LumaDeck -ErrorAction SilentlyContinue).Count -ne 0) {
        throw "The readiness probe requires no running LumaDeck process."
    }

    $created = $false
    $mutex = New-Object System.Threading.Mutex(
        $true,
        "LumaDeckApp.SingleInstance",
        [ref]$created)
    if (-not $created) {
        throw "The readiness probe could not own the single-instance mutex."
    }

    $delayedProcess = Start-Process -FilePath $exe -ArgumentList "--exit" `
        -WindowStyle Hidden -PassThru
    Start-Sleep -Milliseconds 100
    $signal = New-Object System.Threading.EventWaitHandle(
        $false,
        [System.Threading.EventResetMode]::AutoReset,
        "LumaDeckApp.ExitSignal")
    Wait-ProbeProcess $delayedProcess "Delayed readiness --exit"
    if ($delayedProcess.ExitCode -ne 0 -or -not $signal.WaitOne(0)) {
        throw "Delayed readiness --exit must deliver exactly one signal and exit with code 0."
    }

    $signal.Dispose()
    $signal = $null
    [GC]::Collect()
    [GC]::WaitForPendingFinalizers()

    $logPath = Join-Path $root "runtime\logs\LumaDeck.log"
    $logLengthBeforeTimeout = if (Test-Path -LiteralPath $logPath) {
        (Get-Item -LiteralPath $logPath).Length
    }
    else {
        0
    }
    $timeoutProcess = Start-Process -FilePath $exe -ArgumentList "--exit" `
        -WindowStyle Hidden -PassThru
    Wait-ProbeProcess $timeoutProcess "Timed-out readiness --exit"
    if ($timeoutProcess.ExitCode -eq 0) {
        throw "Timed-out readiness --exit must return a nonzero process code."
    }

    $timeoutLog = if (Test-Path -LiteralPath $logPath) {
        [IO.File]::ReadAllText($logPath)
    }
    else {
        [string]::Empty
    }
    $timeoutTail = if ($timeoutLog.Length -gt $logLengthBeforeTimeout) {
        $timeoutLog.Substring($logLengthBeforeTimeout)
    }
    else {
        [string]::Empty
    }
    if ($timeoutTail -match 'Exit signal sent to running LumaDeck instance\.') {
        throw "Timed-out readiness --exit must not record a successful signal delivery."
    }

    Write-Host "PASS delayed exit readiness signals once; bounded timeout returns failure without success logging."
}
finally {
    foreach ($process in @($delayedProcess, $timeoutProcess)) {
        if ($null -ne $process) {
            if (-not $process.HasExited) {
                Stop-Process -Id $process.Id -Force
            }
            $process.Dispose()
        }
    }
    if ($null -ne $signal) {
        $signal.Dispose()
    }
    if ($null -ne $mutex) {
        $mutex.Dispose()
    }
}

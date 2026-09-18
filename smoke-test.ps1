param(
    [switch]$AllowCloseExisting,
    [switch]$InteractiveGui
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$exe = Join-Path $root "LumaDeck.exe"
if ([string]::IsNullOrWhiteSpace($env:LUMADECK_SETTINGS_ROOT)) {
    $env:LUMADECK_SETTINGS_ROOT = Join-Path (
        Join-Path $root "runtime\diagnostics\isolated-settings") "smoke"
    New-Item -ItemType Directory `
        -Path $env:LUMADECK_SETTINGS_ROOT `
        -Force | Out-Null
}

function Wait-LumaDeckExit {
    param(
        [int]$Milliseconds = 6000
    )

    $attempts = [Math]::Max(1, [Math]::Ceiling($Milliseconds / 250))
    for ($i = 0; $i -lt $attempts; $i++) {
        Start-Sleep -Milliseconds 250
        $remaining = @(Get-Process LumaDeck -ErrorAction SilentlyContinue)
        if ($remaining.Count -eq 0) {
            return $true
        }
    }

    return $false
}

function Stop-TestProcess {
    param(
        [System.Diagnostics.Process]$Process
    )

    if ($null -ne $Process) {
        Stop-Process -Id $Process.Id -Force -ErrorAction SilentlyContinue
    }
}

if (-not (Test-Path -LiteralPath $exe)) {
    throw "LumaDeck.exe was not found. Run build-exe.cmd first."
}

$existing = @(Get-Process LumaDeck -ErrorAction SilentlyContinue)
if ($existing.Count -gt 0) {
    if (-not $AllowCloseExisting) {
        Write-Host "FAIL existing LumaDeck process found. Re-run with -AllowCloseExisting to close it during the smoke test."
        exit 2
    }

    & $exe --exit
    if (-not (Wait-LumaDeckExit)) {
        Write-Host "FAIL existing LumaDeck process did not exit."
        exit 3
    }
}

if (-not $InteractiveGui) {
    & $exe --exit
    if (-not (Wait-LumaDeckExit -Milliseconds 1500)) {
        $afterNoGuiExit = @(Get-Process LumaDeck -ErrorAction SilentlyContinue)
        Write-Host "FAIL non-GUI --exit check left $($afterNoGuiExit.Count) LumaDeck process(es) running."
        exit 9
    }

    Write-Host "PASS non-GUI smoke test passed. Skipping GUI startup checks; re-run with -InteractiveGui to preview the tray UI."
    exit 0
}

if ($InteractiveGui) {
    $startedProcess = Start-Process -FilePath $exe -PassThru
    Start-Sleep -Seconds 2

    $started = @(Get-Process LumaDeck -ErrorAction SilentlyContinue)
    if ($started.Count -ne 1) {
        Write-Host "FAIL expected one running LumaDeck process after startup, found $($started.Count)."
        exit 4
    }

    if (-not $started[0].Responding) {
        Write-Host "FAIL LumaDeck process started but is not responding."
        & $exe --exit
        Stop-TestProcess -Process $startedProcess
        exit 5
    }

    if ($started[0].Id -ne $startedProcess.Id) {
        Write-Host "FAIL started process id $($startedProcess.Id), but active LumaDeck process id is $($started[0].Id)."
        & $exe --exit
        Stop-TestProcess -Process $startedProcess
        exit 8
    }

    Start-Sleep -Seconds 6
    $steady = @(Get-Process LumaDeck -ErrorAction SilentlyContinue)
    if ($steady.Count -ne 1) {
        Write-Host "FAIL expected one running LumaDeck process after wait, found $($steady.Count)."
        Stop-TestProcess -Process $startedProcess
        exit 6
    }

    & $exe --exit
    if (-not (Wait-LumaDeckExit)) {
        Write-Host "FAIL LumaDeck process remained after --exit."
        Stop-TestProcess -Process $startedProcess
        exit 7
    }

    Write-Host "PASS GUI startup, single-instance, responsiveness, and --exit smoke test passed."
}

$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path

function Invoke-Probe {
    param([string]$Name)

    $path = Join-Path $root $Name
    $output = & powershell -NoProfile -ExecutionPolicy Bypass -File $path 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "$Name failed:`n$($output -join [Environment]::NewLine)"
    }

    return [string]($output -join [Environment]::NewLine)
}

function Read-Metric {
    param(
        [string]$Output,
        [string]$Name
    )

    $match = [regex]::Match(
        $Output,
        '(?m)\b' + [regex]::Escape($Name) + '=(?<value>\d+)\b')
    if (-not $match.Success) {
        throw "Missing required performance metric '$Name'."
    }

    return [int]$match.Groups['value'].Value
}

$snapshot = Invoke-Probe "verify-monitor-snapshot-service.ps1"
$shell = Invoke-Probe "verify-product-shell-runtime.ps1"

$firstUseful = Read-Metric $snapshot "first-useful-ms"
$replacementWorkers = Read-Metric `
    $snapshot "replacement-max-external-workers"
$timeoutWorkers = Read-Metric `
    $snapshot "repeated-timeout-max-external-workers"
$firstFrame = Read-Metric $shell "shell-first-frame-ms"

if ($firstUseful -gt 250) {
    throw "Slow WMI blocked external first useful output for ${firstUseful}ms."
}
if ($replacementWorkers -gt 2 -or $timeoutWorkers -gt 2) {
    throw "Discovery exceeded two outstanding workers per lane."
}
if ($firstFrame -gt 100) {
    throw "Product shell first frame scheduling took ${firstFrame}ms."
}
if ($shell -notmatch '(?m)^METRIC flyout-placement .*?first-turn=1\b') {
    throw "Flyout placement did not coalesce to one placement per render turn."
}
if ($shell -notmatch '(?m)^METRIC advanced-disclosure native-reads=2\b') {
    throw "Advanced capabilities are not disclosure-gated in the runtime probe."
}
if ($shell -notmatch 'local model must update before a blocked scheduler write') {
    $runtimeSource = Get-Content -Raw `
        (Join-Path $root "verify-product-shell-runtime.cs")
    if ($runtimeSource -notmatch [regex]::Escape(
        'local model must update before a blocked scheduler write')) {
        throw "The blocked-writer local-first assertion is missing."
    }
}
if ($snapshot.IndexOf(
        'PASS timeout replacement and worker bound',
        [StringComparison]::Ordinal) -lt 0 -or
    $snapshot.IndexOf(
        'PASS late merge and generation protection',
        [StringComparison]::Ordinal) -lt 0) {
    throw "Timed-out generation replacement and late-mount protection did not pass."
}

Write-Output ((
    "METRIC aperture-performance shell-first-frame-ms={0} " +
    "first-useful-ms={1} replacement-workers={2} timeout-workers={3}") -f `
    $firstFrame, $firstUseful, $replacementWorkers, $timeoutWorkers)
Write-Output "PASS Luma Aperture performance budgets."

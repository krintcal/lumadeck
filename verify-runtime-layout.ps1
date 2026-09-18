param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$runtimeRoot = Join-Path $root "runtime"
$logsDir = Join-Path $runtimeRoot "logs"
$diagnosticsDir = Join-Path $runtimeRoot "diagnostics"

$failures = New-Object System.Collections.Generic.List[string]

if (-not (Test-Path -LiteralPath $logsDir -PathType Container)) {
    $failures.Add("Missing runtime logs directory: runtime\logs")
}

if (-not (Test-Path -LiteralPath $diagnosticsDir -PathType Container)) {
    $failures.Add("Missing runtime diagnostics directory: runtime\diagnostics")
}

$diagnosticsPath = Join-Path $diagnosticsDir "lumadeck-diagnostics.json"
if (-not (Test-Path -LiteralPath $diagnosticsPath -PathType Leaf)) {
    $failures.Add("Missing diagnostics output: runtime\diagnostics\lumadeck-diagnostics.json")
}

$rootLog = Join-Path $root "LumaDeck.log"
if (Test-Path -LiteralPath $rootLog -PathType Leaf) {
    $failures.Add("Runtime log should not be stored in the source root.")
}

$rootPreviousLog = Join-Path $root "LumaDeck.previous.log"
if (Test-Path -LiteralPath $rootPreviousLog -PathType Leaf) {
    $failures.Add("Rotated runtime log should not be stored in the source root.")
}

$rootDiagnostics = Join-Path $root "lumadeck-diagnostics.json"
if (Test-Path -LiteralPath $rootDiagnostics -PathType Leaf) {
    $failures.Add("Diagnostics JSON should not be stored in the source root.")
}

if ($failures.Count -gt 0) {
    Write-Host "FAIL runtime layout verification failed:"
    foreach ($failure in $failures) {
        Write-Host " - $failure"
    }
    exit 1
}

Write-Host "PASS runtime logs and diagnostics are isolated under runtime\."

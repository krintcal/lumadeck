param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$programPath = Join-Path $root "Program.cs"
$exe = Join-Path $root "LumaDeck.exe"
$output = Join-Path $root "runtime\diagnostics\lumadeck-self-check.json"
$program = Get-Content -LiteralPath $programPath -Raw

if ($program -notmatch '--self-check') {
    Write-Host "FAIL Program.cs does not handle --self-check; refusing to run the executable because an unknown argument could start the tray UI."
    exit 1
}

if (Test-Path -LiteralPath $output -PathType Leaf) {
    Remove-Item -LiteralPath $output -Force
}

& $exe --self-check
Start-Sleep -Seconds 1

if (-not (Test-Path -LiteralPath $output -PathType Leaf)) {
    Write-Host "FAIL self-check output was not created: runtime\diagnostics\lumadeck-self-check.json"
    exit 2
}

$json = Get-Content -LiteralPath $output -Raw | ConvertFrom-Json
$failures = New-Object System.Collections.Generic.List[string]

if (-not $json.ExecutableExists) {
    $failures.Add("ExecutableExists was false.")
}

if (-not $json.TrayIconAssetExists) {
    $failures.Add("TrayIconAssetExists was false.")
}

if (-not $json.RuntimeLogsDirectoryExists) {
    $failures.Add("RuntimeLogsDirectoryExists was false.")
}

if (-not $json.RuntimeDiagnosticsDirectoryExists) {
    $failures.Add("RuntimeDiagnosticsDirectoryExists was false.")
}

if ($json.WouldLaunchGui) {
    $failures.Add("Self-check must not launch GUI.")
}

if ($failures.Count -gt 0) {
    Write-Host "FAIL self-check verification failed:"
    foreach ($failure in $failures) {
        Write-Host " - $failure"
    }
    exit 3
}

Write-Host "PASS self-check runs without launching GUI and reports required runtime state."

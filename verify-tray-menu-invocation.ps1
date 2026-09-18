param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$exe = Join-Path $root "LumaDeck.exe"
$program = Get-Content -LiteralPath (Join-Path $root "Program.cs") -Raw
$tray = Get-Content -LiteralPath (Join-Path $root "TrayController.cs") -Raw
$failures = New-Object System.Collections.Generic.List[string]
$commandsPath = Join-Path $root "AppCommands.cs"
$previousSettingsRoot = $env:LUMADECK_SETTINGS_ROOT
$verificationSettingsRoot = Join-Path (
    [IO.Path]::GetTempPath()
) ("LumaDeck-TrayInvocation-" + [Guid]::NewGuid().ToString("N"))
$realSettingsRoot = Join-Path $root "runtime\settings"

function Get-SettingsFingerprint {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        return "<missing>"
    }
    $entries = foreach ($file in @(
        Get-ChildItem -LiteralPath $Path -File -Recurse -Force |
            Sort-Object FullName
    )) {
        $relative = $file.FullName.Substring($Path.Length).TrimStart('\')
        $hash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
        "$relative|$($file.Length)|$hash"
    }
    $bytes = [Text.Encoding]::UTF8.GetBytes(
        [string]::Join("`n", @($entries)))
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        return [BitConverter]::ToString(
            $sha.ComputeHash($bytes)).Replace("-", "")
    }
    finally {
        $sha.Dispose()
    }
}

$realSettingsFingerprint = Get-SettingsFingerprint $realSettingsRoot
New-Item -ItemType Directory -Path $verificationSettingsRoot -Force | Out-Null
$env:LUMADECK_SETTINGS_ROOT = [IO.Path]::GetFullPath($verificationSettingsRoot)

try {
$commands = if (Test-Path -LiteralPath $commandsPath -PathType Leaf) {
    Get-Content -LiteralPath $commandsPath -Raw
}
else {
    $failures.Add("AppCommands.cs is missing.")
    ""
}

foreach ($argument in @(
    "--verify-tray-commands",
    "--verify-tray-menu",
    "--verify-tray-fail-startup",
    "--verify-tray-fail-dispatcher",
    "--verify-tray-fail-appdomain"
)) {
    if ($program -notmatch [regex]::Escape($argument)) {
        $failures.Add("Program is missing controlled verification argument $argument.")
    }
}

if ($program -notmatch 'private\s+static\s+bool\s+verificationMode' -or
    $program -notmatch 'new\s+TrayController\s*\(\s*app\s*,\s*!verificationMode\s*\)') {
    $failures.Add("Every command verification mode must suppress the NotifyIcon.")
}

if ($program -notmatch '(?s)catch\s*\(\s*Exception\s+ex\s*\).*?if\s*\(\s*verificationMode\s*\).*?Environment\.ExitCode.*?return\s*;.*?DialogService\.ShowError') {
    $failures.Add("Startup failures must return nonzero without DialogService in verification mode.")
}

if ($program -notmatch '(?s)OnUnhandledException\s*\(.*?if\s*\(\s*verificationMode\s*\).*?ShutdownVerificationApplication.*?return\s*;.*?DialogService\.ShowError') {
    $failures.Add("AppDomain failures must bypass DialogService and request verification shutdown.")
}

if ($program -notmatch '(?s)OnDispatcherUnhandledException\s*\(.*?if\s*\(\s*verificationMode\s*\).*?args\.Handled\s*=\s*true.*?ShutdownVerificationApplication.*?return\s*;.*?DialogService\.ShowError') {
    $failures.Add("Dispatcher failures must bypass DialogService, set nonzero status, and shut down verification.")
}

if ($tray -notmatch 'VerifyTrayCommandInvocation' -or
    $tray -notmatch 'commands\.Execute\s*\(\s*AppCommandId\.Exit\s*\)') {
    $failures.Add("The process lifecycle probe must invoke Exit through AppCommandRegistry.")
}

if ($tray -notmatch 'Visible\s*=\s*showNotifyIcon') {
    $failures.Add("TrayController must keep NotifyIcon hidden during command verification.")
}

if ($tray -match 'OpenTrayMenuForVerification|InvokeTrayExitForVerification|PerformClick') {
    $failures.Add("Command verification must not open or click a visible UI menu.")
}

if ($commands -notmatch 'internal\s+bool\s+TryExecute\s*\(' -or
    $commands -notmatch 'out\s+Exception\s+error' -or
    $commands -notmatch '(?s)catch\s*\(\s*Exception\s+ex\s*\).*?error\s*=\s*ex\s*;.*?return\s+false\s*;') {
    $failures.Add("AppCommandRegistry must expose availability-aware command execution.")
}

if ($failures.Count -gt 0) {
    Write-Host "FAIL tray command invocation verification failed:"
    foreach ($failure in $failures) {
        Write-Host " - $failure"
    }
    exit 1
}

if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) {
    Write-Host "FAIL LumaDeck.exe was not found. Run build-exe.cmd first."
    exit 2
}

$existing = @(Get-Process LumaDeck -ErrorAction SilentlyContinue)
if ($existing.Count -gt 0) {
    Write-Host "FAIL LumaDeck is already running; the noninteractive command probe will not disturb it."
    exit 3
}

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class VerificationWindowAudit
{
    private delegate bool EnumWindowsProc(IntPtr hwnd, IntPtr parameter);

    [DllImport("user32.dll")]
    private static extern bool EnumWindows(EnumWindowsProc callback, IntPtr parameter);

    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint processId);

    [DllImport("user32.dll")]
    private static extern bool IsWindowVisible(IntPtr hwnd);

    public static bool HasVisibleTopLevelWindow(int targetProcessId)
    {
        var found = false;
        EnumWindows(delegate(IntPtr hwnd, IntPtr parameter)
        {
            uint processId;
            GetWindowThreadProcessId(hwnd, out processId);
            if (processId == (uint)targetProcessId && IsWindowVisible(hwnd))
            {
                found = true;
                return false;
            }
            return true;
        }, IntPtr.Zero);
        return found;
    }
}
'@

function Invoke-HiddenProbe {
    param(
        [string]$Argument,
        [bool]$ExpectSuccess
    )

    $process = Start-Process -FilePath $exe -ArgumentList $Argument -WindowStyle Hidden -PassThru
    $visibleWindowObserved = $false
    try {
        $deadline = [DateTime]::UtcNow.AddSeconds(15)
        while (-not $process.HasExited -and [DateTime]::UtcNow -lt $deadline) {
            if ([VerificationWindowAudit]::HasVisibleTopLevelWindow($process.Id)) {
                $visibleWindowObserved = $true
                break
            }
            Start-Sleep -Milliseconds 5
            $process.Refresh()
        }

        if ($visibleWindowObserved) {
            $process.Kill()
            Write-Host "FAIL $Argument exposed a visible top-level window."
            exit 4
        }

        if (-not $process.HasExited) {
            $process.Kill()
            Write-Host "FAIL $Argument did not exit within 15 seconds."
            exit 5
        }

        $process.Refresh()
        if ($ExpectSuccess -and $process.ExitCode -ne 0) {
            Write-Host "FAIL $Argument exited with code $($process.ExitCode), expected 0."
            exit 6
        }
        if (-not $ExpectSuccess -and $process.ExitCode -eq 0) {
            Write-Host "FAIL $Argument exited with 0, expected a controlled failure code."
            exit 7
        }
    }
    finally {
        if (-not $process.HasExited) {
            $process.Kill()
        }
        $process.Dispose()
    }
}

Invoke-HiddenProbe -Argument "--verify-tray-commands" -ExpectSuccess $true
Invoke-HiddenProbe -Argument "--verify-tray-menu" -ExpectSuccess $true
Invoke-HiddenProbe -Argument "--verify-tray-fail-startup" -ExpectSuccess $false
Invoke-HiddenProbe -Argument "--verify-tray-fail-dispatcher" -ExpectSuccess $false
Invoke-HiddenProbe -Argument "--verify-tray-fail-appdomain" -ExpectSuccess $false

$remaining = @()
for ($attempt = 0; $attempt -lt 40; $attempt++) {
    $remaining = @(Get-Process LumaDeck -ErrorAction SilentlyContinue)
    if ($remaining.Count -eq 0) {
        break
    }
    Start-Sleep -Milliseconds 50
}
if ($remaining.Count -gt 0) {
    Write-Host "FAIL tray command verification left $($remaining.Count) LumaDeck process(es) running."
    exit 8
}

Write-Host "PASS command success and three controlled failure routes exited without visible UI."
}
finally {
    $realSettingsFingerprintAfter =
        Get-SettingsFingerprint $realSettingsRoot
    if ($null -eq $previousSettingsRoot) {
        Remove-Item Env:LUMADECK_SETTINGS_ROOT -ErrorAction SilentlyContinue
    }
    else {
        $env:LUMADECK_SETTINGS_ROOT = $previousSettingsRoot
    }
    $resolvedFixture = [IO.Path]::GetFullPath($verificationSettingsRoot)
    $resolvedTemp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
    if (-not $resolvedFixture.StartsWith(
        $resolvedTemp,
        [StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing to remove a tray fixture outside the temp directory."
    }
    if (Test-Path -LiteralPath $resolvedFixture) {
        Remove-Item -LiteralPath $resolvedFixture -Recurse -Force
    }
    if (Test-Path -LiteralPath $resolvedFixture) {
        throw "Tray settings fixture was not deleted."
    }
    if ($realSettingsFingerprintAfter -ne $realSettingsFingerprint) {
        throw "Real runtime/settings fingerprint changed during tray verification."
    }
}

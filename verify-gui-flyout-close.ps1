param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$exe = Join-Path $root "LumaDeck.exe"
if ([string]::IsNullOrWhiteSpace($env:LUMADECK_SETTINGS_ROOT)) {
    $env:LUMADECK_SETTINGS_ROOT = Join-Path (
        Join-Path $root "runtime\diagnostics\isolated-settings") "gui-flyout-close"
    New-Item -ItemType Directory `
        -Path $env:LUMADECK_SETTINGS_ROOT `
        -Force | Out-Null
}

function Stop-TestProcess {
    param(
        [System.Diagnostics.Process]$Process
    )

    if ($null -eq $Process) {
        return
    }

    & $exe --exit
    for ($i = 0; $i -lt 24; $i++) {
        Start-Sleep -Milliseconds 250
        $remaining = @(Get-Process -Id $Process.Id -ErrorAction SilentlyContinue)
        if ($remaining.Count -eq 0) {
            return
        }
    }

    Stop-Process -Id $Process.Id -Force -ErrorAction SilentlyContinue
}

$nativeCode = @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public static class FlyoutCloseProbe
{
    private delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

    [DllImport("user32.dll")]
    private static extern bool EnumWindows(EnumWindowsProc enumProc, IntPtr lParam);

    [DllImport("user32.dll")]
    private static extern bool IsWindowVisible(IntPtr hWnd);

    [DllImport("user32.dll")]
    private static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);

    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint processId);

    [DllImport("user32.dll")]
    public static extern bool SetForegroundWindow(IntPtr hWnd);

    [DllImport("user32.dll")]
    public static extern bool PostMessage(IntPtr hWnd, int msg, IntPtr wParam, IntPtr lParam);

    [StructLayout(LayoutKind.Sequential)]
    private struct RECT
    {
        public int Left;
        public int Top;
        public int Right;
        public int Bottom;
    }

    public sealed class WindowInfo
    {
        public IntPtr Handle;
        public int Left;
        public int Top;
        public int Right;
        public int Bottom;
        public int Width { get { return Right - Left; } }
        public int Height { get { return Bottom - Top; } }
    }

    public static WindowInfo[] GetVisibleWindows(int processId)
    {
        List<WindowInfo> windows = new List<WindowInfo>();
        EnumWindows(delegate(IntPtr hWnd, IntPtr lParam)
        {
            uint windowProcessId;
            GetWindowThreadProcessId(hWnd, out windowProcessId);
            if (windowProcessId != (uint)processId || !IsWindowVisible(hWnd))
            {
                return true;
            }

            RECT rect;
            if (!GetWindowRect(hWnd, out rect))
            {
                return true;
            }

            int width = rect.Right - rect.Left;
            int height = rect.Bottom - rect.Top;
            if (width < 80 || height < 80)
            {
                return true;
            }

            windows.Add(new WindowInfo { Handle = hWnd, Left = rect.Left, Top = rect.Top, Right = rect.Right, Bottom = rect.Bottom });
            return true;
        }, IntPtr.Zero);

        return windows.ToArray();
    }
}
"@

Add-Type -TypeDefinition $nativeCode
Add-Type -AssemblyName System.Windows.Forms

$existing = @(Get-Process LumaDeck -ErrorAction SilentlyContinue)
if ($existing.Count -gt 0) {
    Write-Host "FAIL LumaDeck is already running. Close it first or run LumaDeck.exe --exit."
    exit 2
}

$process = Start-Process -FilePath $exe -PassThru
try {
    $windows = @()
    for ($i = 0; $i -lt 30; $i++) {
        Start-Sleep -Milliseconds 200
        $windows = @([FlyoutCloseProbe]::GetVisibleWindows($process.Id))
        if ($windows.Count -gt 0) {
            break
        }
    }

    if ($windows.Count -eq 0) {
        Write-Host "FAIL no visible LumaDeck flyout was found before close verification."
        exit 1
    }

$target = $windows | Sort-Object Right,Bottom -Descending | Select-Object -First 1
[FlyoutCloseProbe]::SetForegroundWindow($target.Handle) | Out-Null
Start-Sleep -Milliseconds 200
[FlyoutCloseProbe]::PostMessage($target.Handle, 0x0100, [IntPtr]0x1B, [IntPtr]::Zero) | Out-Null

    for ($i = 0; $i -lt 20; $i++) {
        Start-Sleep -Milliseconds 200
        $afterClose = @([FlyoutCloseProbe]::GetVisibleWindows($process.Id))
        if ($afterClose.Count -eq 0) {
            $stillRunning = @(Get-Process -Id $process.Id -ErrorAction SilentlyContinue)
            if ($stillRunning.Count -eq 1) {
                Write-Host "PASS flyout closes directly with Escape while the tray process remains available."
                exit 0
            }

            Write-Host "FAIL Escape closed the process instead of just the flyout."
            exit 3
        }
    }

    Write-Host "FAIL flyout remained visible after Escape."
    exit 4
}
finally {
    Stop-TestProcess -Process $process
}

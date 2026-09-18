param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$exe = Join-Path $root "LumaDeck.exe"
if ([string]::IsNullOrWhiteSpace($env:LUMADECK_SETTINGS_ROOT)) {
    $env:LUMADECK_SETTINGS_ROOT = Join-Path (
        Join-Path $root "runtime\diagnostics\isolated-settings") "gui-window-placement"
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

public static class WindowPlacementProbe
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

    [DllImport("user32.dll", CharSet = CharSet.Auto)]
    private static extern IntPtr FindWindow(string className, string windowName);

    [StructLayout(LayoutKind.Sequential)]
    private struct RECT
    {
        public int Left;
        public int Top;
        public int Right;
        public int Bottom;
    }

    public sealed class WindowRect
    {
        public int Left;
        public int Top;
        public int Right;
        public int Bottom;
        public int Width { get { return Right - Left; } }
        public int Height { get { return Bottom - Top; } }
    }

    public static WindowRect[] GetVisibleWindowRects(int processId)
    {
        List<WindowRect> windows = new List<WindowRect>();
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

            windows.Add(new WindowRect { Left = rect.Left, Top = rect.Top, Right = rect.Right, Bottom = rect.Bottom });
            return true;
        }, IntPtr.Zero);

        return windows.ToArray();
    }

    public static WindowRect GetTaskbarRect()
    {
        IntPtr handle = FindWindow("Shell_TrayWnd", null);
        if (handle == IntPtr.Zero)
        {
            return null;
        }

        RECT rect;
        if (!GetWindowRect(handle, out rect))
        {
            return null;
        }

        return new WindowRect { Left = rect.Left, Top = rect.Top, Right = rect.Right, Bottom = rect.Bottom };
    }
}
"@

Add-Type -TypeDefinition $nativeCode
Add-Type -AssemblyName System.Windows.Forms

$existing = @(Get-Process LumaDeck -ErrorAction SilentlyContinue)
if ($existing.Count -gt 0) {
    throw "LumaDeck is already running. Close it first or run LumaDeck.exe --exit."
}

$process = Start-Process -FilePath $exe -PassThru
try {
    Start-Sleep -Seconds 4
    $windows = @([WindowPlacementProbe]::GetVisibleWindowRects($process.Id))
    if ($windows.Count -lt 1) {
        Write-Host "FAIL no visible LumaDeck window was found."
        exit 1
    }

    $screenBounds = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $work = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $taskbar = [WindowPlacementProbe]::GetTaskbarRect()
    $maxWindowRight = ($windows | Measure-Object -Property Right -Maximum).Maximum
    $xScale = 1
    if ($work.Right -gt 0 -and $maxWindowRight -gt ($work.Right + 80)) {
        $xScale = [Math]::Max(1, [Math]::Ceiling($maxWindowRight / $work.Right))
    }
    $comparisonRight = $work.Right * $xScale
    $comparisonScreenRight = $screenBounds.Right * $xScale
    $screenWindows = @($windows | Where-Object {
        $_.Right -gt $screenBounds.Left -and
        $_.Left -lt $comparisonScreenRight -and
        $_.Bottom -gt $screenBounds.Top -and
        $_.Top -lt $screenBounds.Bottom
    })
    if ($screenWindows.Count -lt 1) {
        $rects = ($windows | ForEach-Object { "$($_.Left),$($_.Top),$($_.Right),$($_.Bottom)" }) -join "; "
        Write-Host "FAIL no visible LumaDeck window intersects the primary screen. Found: $rects"
        exit 6
    }

    $candidate = $screenWindows | Sort-Object Right,Bottom -Descending | Select-Object -First 1
    $rightGap = [Math]::Abs($comparisonRight - $candidate.Right)
    $bottomGap = [Math]::Abs($work.Bottom - $candidate.Bottom)

    if ($candidate.Width -lt 360 -or $candidate.Width -gt 560) {
        Write-Host "FAIL flyout width $($candidate.Width) is outside expected range."
        exit 2
    }

    if ($candidate.Height -lt 120 -or $candidate.Height -gt 520) {
        Write-Host "FAIL flyout height $($candidate.Height) is outside expected range."
        exit 3
    }

    if ($rightGap -gt 80 -or $bottomGap -gt 80) {
        Write-Host "FAIL flyout is not anchored near bottom-right. Rect=$($candidate.Left),$($candidate.Top),$($candidate.Right),$($candidate.Bottom); work=$($work.Left),$($work.Top),$($work.Right),$($work.Bottom); comparisonRight=$comparisonRight; right gap: $rightGap, bottom gap: $bottomGap."
        exit 4
    }

    if ($taskbar -ne $null -and $taskbar.Bottom -ge $screenBounds.Bottom -and $candidate.Bottom -gt ($taskbar.Top - 4)) {
        Write-Host "FAIL flyout covers the bottom taskbar. Rect=$($candidate.Left),$($candidate.Top),$($candidate.Right),$($candidate.Bottom); taskbar=$($taskbar.Left),$($taskbar.Top),$($taskbar.Right),$($taskbar.Bottom)."
        exit 5
    }

    Write-Host "PASS visible LumaDeck flyout is sized and anchored near bottom-right. Rect=$($candidate.Left),$($candidate.Top),$($candidate.Right),$($candidate.Bottom)"
}
finally {
    Stop-TestProcess -Process $process
}

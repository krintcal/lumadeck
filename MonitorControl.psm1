Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Initialize-MonitorInterop {
    if ("MonitorInterop" -as [type]) {
        return
    }

    Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public static class MonitorInterop
{
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Auto)]
    public struct MONITORINFOEX
    {
        public int cbSize;
        public RECT rcMonitor;
        public RECT rcWork;
        public uint dwFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string szDevice;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct RECT
    {
        public int left;
        public int top;
        public int right;
        public int bottom;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Auto)]
    public struct PHYSICAL_MONITOR
    {
        public IntPtr hPhysicalMonitor;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)]
        public string szPhysicalMonitorDescription;
    }

    [DllImport("user32.dll")]
    private static extern bool EnumDisplayMonitors(
        IntPtr hdc,
        IntPtr lprcClip,
        MonitorEnumProc lpfnEnum,
        IntPtr dwData
    );

    private delegate bool MonitorEnumProc(
        IntPtr hMonitor,
        IntPtr hdcMonitor,
        IntPtr lprcMonitor,
        IntPtr dwData
    );

    [DllImport("user32.dll", CharSet = CharSet.Auto)]
    private static extern bool GetMonitorInfo(IntPtr hMonitor, ref MONITORINFOEX lpmi);

    [DllImport("dxva2.dll", SetLastError = true)]
    private static extern bool GetNumberOfPhysicalMonitorsFromHMONITOR(
        IntPtr hMonitor,
        out uint pdwNumberOfPhysicalMonitors
    );

    [DllImport("dxva2.dll", SetLastError = true)]
    private static extern bool GetPhysicalMonitorsFromHMONITOR(
        IntPtr hMonitor,
        uint dwPhysicalMonitorArraySize,
        [Out] PHYSICAL_MONITOR[] pPhysicalMonitorArray
    );

    [DllImport("dxva2.dll", SetLastError = true)]
    private static extern bool DestroyPhysicalMonitors(
        uint dwPhysicalMonitorArraySize,
        PHYSICAL_MONITOR[] pPhysicalMonitorArray
    );

    [DllImport("dxva2.dll", SetLastError = true)]
    private static extern bool GetMonitorBrightness(
        IntPtr handle,
        out uint minimumBrightness,
        out uint currentBrightness,
        out uint maximumBrightness
    );

    [DllImport("dxva2.dll", SetLastError = true)]
    private static extern bool SetMonitorBrightness(
        IntPtr handle,
        uint newBrightness
    );

    public class ExternalMonitor
    {
        public string DeviceName { get; set; }
        public string Description { get; set; }
        public IntPtr Handle { get; set; }
        public int? MinimumBrightness { get; set; }
        public int? MaximumBrightness { get; set; }
        public int? CurrentBrightness { get; set; }
        public bool BrightnessSupported { get; set; }
    }

    public static List<ExternalMonitor> GetExternalMonitors()
    {
        var monitors = new List<ExternalMonitor>();

        EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, (hMonitor, hdcMonitor, rect, data) =>
        {
            var info = new MONITORINFOEX();
            info.cbSize = Marshal.SizeOf(typeof(MONITORINFOEX));

            if (!GetMonitorInfo(hMonitor, ref info))
            {
                return true;
            }

            uint count;
            if (!GetNumberOfPhysicalMonitorsFromHMONITOR(hMonitor, out count) || count == 0)
            {
                return true;
            }

            var physicals = new PHYSICAL_MONITOR[count];
            if (!GetPhysicalMonitorsFromHMONITOR(hMonitor, count, physicals))
            {
                return true;
            }

            try
            {
                foreach (var physical in physicals)
                {
                    uint min;
                    uint current;
                    uint max;
                    bool supported = GetMonitorBrightness(physical.hPhysicalMonitor, out min, out current, out max);

                    monitors.Add(new ExternalMonitor
                    {
                        DeviceName = info.szDevice,
                        Description = physical.szPhysicalMonitorDescription,
                        Handle = physical.hPhysicalMonitor,
                        MinimumBrightness = supported ? (int?)min : null,
                        MaximumBrightness = supported ? (int?)max : null,
                        CurrentBrightness = supported ? (int?)current : null,
                        BrightnessSupported = supported
                    });
                }
            }
            finally
            {
                DestroyPhysicalMonitors(count, physicals);
            }

            return true;
        }, IntPtr.Zero);

        return monitors;
    }

    public static bool SetExternalBrightness(string deviceName, int brightness)
    {
        bool updated = false;

        EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, (hMonitor, hdcMonitor, rect, data) =>
        {
            var info = new MONITORINFOEX();
            info.cbSize = Marshal.SizeOf(typeof(MONITORINFOEX));

            if (!GetMonitorInfo(hMonitor, ref info) || !string.Equals(info.szDevice, deviceName, StringComparison.OrdinalIgnoreCase))
            {
                return true;
            }

            uint count;
            if (!GetNumberOfPhysicalMonitorsFromHMONITOR(hMonitor, out count) || count == 0)
            {
                return true;
            }

            var physicals = new PHYSICAL_MONITOR[count];
            if (!GetPhysicalMonitorsFromHMONITOR(hMonitor, count, physicals))
            {
                return true;
            }

            try
            {
                foreach (var physical in physicals)
                {
                    if (SetMonitorBrightness(physical.hPhysicalMonitor, (uint)brightness))
                    {
                        updated = true;
                    }
                }
            }
            finally
            {
                DestroyPhysicalMonitors(count, physicals);
            }

            return !updated;
        }, IntPtr.Zero);

        return updated;
    }
}
"@
}

function Get-InternalMonitors {
    $brightnessItems = Get-CimInstance -Namespace root/WMI -ClassName WmiMonitorBrightness -ErrorAction SilentlyContinue
    $methods = Get-CimInstance -Namespace root/WMI -ClassName WmiMonitorBrightnessMethods -ErrorAction SilentlyContinue

    foreach ($item in $brightnessItems) {
        $method = $methods | Where-Object InstanceName -eq $item.InstanceName | Select-Object -First 1
        [pscustomobject]@{
            Id = $item.InstanceName
            Name = "Internal Display"
            Source = "Internal"
            Controller = "WMI"
            Brightness = [int]$item.CurrentBrightness
            MinBrightness = 0
            MaxBrightness = 100
            CanControl = $null -ne $method
        }
    }
}

function Get-ExternalMonitors {
    Initialize-MonitorInterop

    foreach ($item in [MonitorInterop]::GetExternalMonitors()) {
        [pscustomobject]@{
            Id = $item.DeviceName
            Name = $item.Description
            Source = "External"
            Controller = "DDC/CI"
            Brightness = if ($item.CurrentBrightness -ne $null) { [int]$item.CurrentBrightness } else { $null }
            MinBrightness = if ($item.MinimumBrightness -ne $null) { [int]$item.MinimumBrightness } else { $null }
            MaxBrightness = if ($item.MaximumBrightness -ne $null) { [int]$item.MaximumBrightness } else { $null }
            CanControl = [bool]$item.BrightnessSupported
        }
    }
}

function Get-MonitorSnapshot {
    $combined = @()
    $combined += Get-ExternalMonitors
    $combined += Get-InternalMonitors
    $combined
}

function Set-MonitorBrightnessValue {
    param(
        [Parameter(Mandatory = $true)]
        [string]$MonitorId,

        [Parameter(Mandatory = $true)]
        [ValidateRange(0, 100)]
        [int]$Brightness
    )

    $monitors = Get-MonitorSnapshot
    $target = $monitors | Where-Object Id -eq $MonitorId | Select-Object -First 1

    if (-not $target) {
        throw "Monitor '$MonitorId' was not found."
    }

    if (-not $target.CanControl) {
        throw "Monitor '$MonitorId' does not expose brightness control."
    }

    $minimum = if ($null -ne $target.MinBrightness) { [int]$target.MinBrightness } else { 0 }
    $maximum = if ($null -ne $target.MaxBrightness) { [int]$target.MaxBrightness } else { 100 }
    if ($maximum -lt $minimum) {
        $minimum = 0
        $maximum = 100
    }

    $targetBrightness = [Math]::Max($minimum, [Math]::Min($maximum, $Brightness))

    if ($target.Source -eq "Internal") {
        $method = Get-CimInstance -Namespace root/WMI -ClassName WmiMonitorBrightnessMethods |
            Where-Object InstanceName -eq $MonitorId |
            Select-Object -First 1

        if (-not $method) {
            throw "Brightness method is unavailable for '$MonitorId'."
        }

        Invoke-CimMethod -InputObject $method -MethodName WmiSetBrightness -Arguments @{ Brightness = [byte]$targetBrightness; Timeout = 0 } | Out-Null
        return $targetBrightness
    }

    Initialize-MonitorInterop
    $updated = [MonitorInterop]::SetExternalBrightness($MonitorId, $targetBrightness)

    if (-not $updated) {
        throw "Brightness update failed for '$MonitorId'."
    }

    return $targetBrightness
}

Export-ModuleMember -Function Get-MonitorSnapshot, Set-MonitorBrightnessValue

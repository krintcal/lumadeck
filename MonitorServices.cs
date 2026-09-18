using System;
using System.Collections.Generic;
using System.Linq;
using System.Management;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

namespace LumaDeckApp
{
    internal static class MonitorService
    {
        private static string lastExternalEnumerationError;
        private static string lastInternalEnumerationError;
        private static int primaryInternalUnsupported;

        public static IEnumerable<MonitorInfo> GetMonitors()
        {
            var monitors = new List<MonitorInfo>();

            try
            {
                monitors.AddRange(GetExternalMonitors());
            }
            catch (Exception ex)
            {
                LogEnumerationFailure("External monitor enumeration failed: ", ex, ref lastExternalEnumerationError);
            }

            try
            {
                monitors.AddRange(GetInternalMonitors());
            }
            catch (Exception ex)
            {
                LogEnumerationFailure("Internal monitor enumeration failed: ", ex, ref lastInternalEnumerationError);
                monitors.Add(CreateUnavailableInternalMonitor());
            }

            if (monitors.Count == 0)
            {
                monitors.AddRange(MonitorInterop.GetDisplayInventory().Select(item => new MonitorInfo
                {
                    Id = item.DeviceName,
                    Name = item.Description,
                    Source = MonitorSource.External,
                    Controller = Localizer.Get("detected_only"),
                    Brightness = null,
                    MinBrightness = null,
                    MaxBrightness = null,
                    CanControl = false
                }));
            }

            return monitors;
        }

        internal static IList<MonitorInfo> GetPrimaryExternalMonitors()
        {
            return MonitorInterop.GetPrimaryExternalMonitors()
                .Select(CreateExternalMonitorInfo)
                .ToList();
        }

        internal static IList<MonitorInfo> GetPrimaryInternalMonitors()
        {
            return GetPrimaryInternalMonitors(delegate
            {
                return GetInternalMonitors().ToList();
            });
        }

        internal static IList<MonitorInfo> GetPrimaryInternalMonitors(
            Func<IList<MonitorInfo>> read)
        {
            if (read == null)
            {
                throw new ArgumentNullException("read");
            }
            if (Interlocked.CompareExchange(
                ref primaryInternalUnsupported, 0, 0) != 0)
            {
                return new List<MonitorInfo>();
            }

            try
            {
                return read() ?? new List<MonitorInfo>();
            }
            catch (Exception ex)
            {
                if (!IsUnsupportedWmi(ex))
                {
                    throw;
                }

                Interlocked.Exchange(ref primaryInternalUnsupported, 1);
                return new List<MonitorInfo>();
            }
        }

        internal static bool IsUnsupportedWmi(Exception error)
        {
            if (error == null)
            {
                return false;
            }

            var management = error as ManagementException;
            if (management != null)
            {
                var status = unchecked((int)management.ErrorCode);
                if (status == unchecked((int)0x8004100C) ||
                    status == unchecked((int)0x80041010))
                {
                    return true;
                }
            }

            var interop = error as COMException;
            if (interop != null &&
                (interop.ErrorCode == unchecked((int)0x8004100C) ||
                    interop.ErrorCode == unchecked((int)0x80041010)))
            {
                return true;
            }

            var aggregate = error as AggregateException;
            if (aggregate != null)
            {
                return aggregate.Flatten().InnerExceptions.Any(
                    IsUnsupportedWmi);
            }

            return error.InnerException != null &&
                IsUnsupportedWmi(error.InnerException);
        }

        internal static MonitorAdvancedState ReadAdvancedControls(
            MonitorInfo target)
        {
            if (target == null)
            {
                throw new ArgumentNullException("target");
            }

            if (target.Source != MonitorSource.External)
            {
                return new MonitorAdvancedState
                {
                    SupportedInputSources =
                        new List<int>().AsReadOnly()
                };
            }

            return MonitorInterop.ReadAdvancedControls(target);
        }

        public static void SetContrast(MonitorInfo monitor, int contrast)
        {
            if (monitor.Source == MonitorSource.External)
            {
                var target = ClampValue(contrast, monitor.MinContrast ?? 0, monitor.MaxContrast ?? 100);
                if (!MonitorInterop.SetExternalContrast(monitor, target))
                {
                    throw new InvalidOperationException(Localizer.Get("contrast_write_failed"));
                }
            }
        }

        public static void SetInputSource(MonitorInfo monitor, int inputSource)
        {
            if (monitor.Source == MonitorSource.External)
            {
                if (!MonitorInterop.SetExternalInputSource(monitor, inputSource))
                {
                    throw new InvalidOperationException(Localizer.Get("input_write_failed"));
                }
            }
        }

        public static void SetBrightness(MonitorInfo monitor, int brightness)
        {
            var target = ClampBrightness(monitor, brightness);
            if (monitor.Source == MonitorSource.Internal)
            {
                SetInternalBrightness(monitor.Id, target);
                return;
            }

            if (!MonitorInterop.SetExternalBrightness(monitor, target))
            {
                throw new InvalidOperationException(Localizer.Get("brightness_write_failed"));
            }
        }

        private static int ClampBrightness(MonitorInfo monitor, int brightness)
        {
            var minimum = monitor.MinBrightness ?? 0;
            var maximum = monitor.MaxBrightness ?? 100;
            if (maximum < minimum)
            {
                minimum = 0;
                maximum = 100;
            }

            return Math.Max(minimum, Math.Min(maximum, brightness));
        }

        private static int ClampValue(int value, int minimum, int maximum)
        {
            if (maximum < minimum)
            {
                minimum = 0;
                maximum = 100;
            }

            return Math.Max(minimum, Math.Min(maximum, value));
        }

        private static void LogEnumerationFailure(string prefix, Exception ex, ref string cache)
        {
            var message = prefix + ex;
            if (string.Equals(cache, message, StringComparison.Ordinal))
            {
                return;
            }

            cache = message;
            Logger.Log(message);
        }

        private static IEnumerable<MonitorInfo> GetInternalMonitors()
        {
            var scope = new ManagementScope(@"\\.\root\WMI");
            scope.Connect();

            using (var brightnessSearcher = new ManagementObjectSearcher(scope, new ObjectQuery("SELECT * FROM WmiMonitorBrightness")))
            using (var methodSearcher = new ManagementObjectSearcher(scope, new ObjectQuery("SELECT * FROM WmiMonitorBrightnessMethods")))
            {
                var methods = methodSearcher.Get().Cast<ManagementObject>().ToDictionary(item => Convert.ToString(item["InstanceName"]), item => item);

                foreach (ManagementObject item in brightnessSearcher.Get())
                {
                    var instanceName = Convert.ToString(item["InstanceName"]);
                    yield return new MonitorInfo
                    {
                        Id = instanceName,
                        Name = Localizer.Get("internal_display"),
                        Source = MonitorSource.Internal,
                        Controller = "WMI",
                        Brightness = Convert.ToInt32(item["CurrentBrightness"]),
                        MinBrightness = 0,
                        MaxBrightness = 100,
                        CanControl = methods.ContainsKey(instanceName)
                    };
                }
            }
        }

        private static MonitorInfo CreateUnavailableInternalMonitor()
        {
            return new MonitorInfo
            {
                Id = "WMI_UNAVAILABLE",
                Name = Localizer.Get("internal_display"),
                Source = MonitorSource.Internal,
                Controller = Localizer.Get("wmi_unavailable"),
                Brightness = null,
                MinBrightness = null,
                MaxBrightness = null,
                CanControl = false
            };
        }

        private static void SetInternalBrightness(string id, int brightness)
        {
            var scope = new ManagementScope(@"\\.\root\WMI");
            scope.Connect();

            using (var methodSearcher = new ManagementObjectSearcher(scope, new ObjectQuery("SELECT * FROM WmiMonitorBrightnessMethods")))
            {
                foreach (ManagementObject item in methodSearcher.Get())
                {
                    if (!string.Equals(Convert.ToString(item["InstanceName"]), id, StringComparison.OrdinalIgnoreCase))
                    {
                        continue;
                    }

                    item.InvokeMethod("WmiSetBrightness", new object[] { uint.MinValue, brightness });
                    return;
                }
            }

            throw new InvalidOperationException(Localizer.Get("wmi_unavailable"));
        }

        private static IEnumerable<MonitorInfo> GetExternalMonitors()
        {
            foreach (var item in MonitorInterop.GetExternalMonitors())
            {
                yield return CreateExternalMonitorInfo(item);
            }
        }

        internal static MonitorInfo CreateExternalMonitorInfo(
            MonitorInterop.ExternalMonitor item)
        {
            if (item == null)
            {
                throw new ArgumentNullException("item");
            }

            return new MonitorInfo
            {
                Id = item.DeviceName,
                Name = string.IsNullOrWhiteSpace(item.Description)
                    ? Localizer.Get("external_display")
                    : item.Description,
                Source = MonitorSource.External,
                Controller = "DDC/CI",
                PhysicalMonitorOrdinal = item.PhysicalMonitorOrdinal,
                Brightness = item.CurrentBrightness,
                MinBrightness = item.MinimumBrightness,
                MaxBrightness = item.MaximumBrightness,
                CanControl = item.BrightnessSupported,
                Contrast = item.Contrast,
                MinContrast = 0,
                MaxContrast = item.MaxContrast,
                InputSource = item.InputSource,
                InputSourceSupported = item.InputSourceSupported,
                SupportedInputSources =
                    CopyInputSources(item.InputSources)
            };
        }

        private static IList<int> CopyInputSources(
            IEnumerable<int> values)
        {
            var copy = values == null
                ? new List<int>()
                : new List<int>(values);
            return copy.AsReadOnly();
        }
    }

    internal sealed class LatestValueWriter : IDisposable
    {
        private readonly object gate = new object();
        private readonly Action<int> writeValue;
        private readonly Action<int, Exception> writeCompleted;
        private int pendingValue;
        private bool hasPendingValue;
        private bool workerRunning;
        private bool disposed;

        internal LatestValueWriter(Action<int> writeValue, Action<int, Exception> writeCompleted)
        {
            if (writeValue == null)
            {
                throw new ArgumentNullException("writeValue");
            }

            this.writeValue = writeValue;
            this.writeCompleted = writeCompleted;
        }

        internal void Queue(int value)
        {
            var startWorker = false;
            lock (gate)
            {
                if (disposed)
                {
                    return;
                }

                pendingValue = value;
                hasPendingValue = true;
                if (!workerRunning)
                {
                    workerRunning = true;
                    startWorker = true;
                }
            }

            if (startWorker)
            {
                Task.Factory.StartNew(ProcessPendingValues, CancellationToken.None, TaskCreationOptions.DenyChildAttach, TaskScheduler.Default);
            }
        }

        public void Dispose()
        {
            lock (gate)
            {
                disposed = true;
                hasPendingValue = false;
            }
        }

        private void ProcessPendingValues()
        {
            while (true)
            {
                int value;
                lock (gate)
                {
                    if (disposed || !hasPendingValue)
                    {
                        workerRunning = false;
                        return;
                    }

                    value = pendingValue;
                    hasPendingValue = false;
                }

                Exception error = null;
                try
                {
                    writeValue(value);
                }
                catch (Exception ex)
                {
                    error = ex;
                }

                var notify = false;
                lock (gate)
                {
                    notify = !disposed;
                }

                if (notify && writeCompleted != null)
                {
                    try
                    {
                        writeCompleted(value, error);
                    }
                    catch
                    {
                    }
                }
            }
        }
    }

    internal static class MonitorInterop
    {
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Auto)]
        private struct MonitorInfoEx
        {
            public int cbSize;
            public Rect rcMonitor;
            public Rect rcWork;
            public uint dwFlags;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
            public string szDevice;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct Rect
        {
            public int left;
            public int top;
            public int right;
            public int bottom;
        }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Auto)]
        internal struct PhysicalMonitor
        {
            public IntPtr hPhysicalMonitor;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)]
            public string szPhysicalMonitorDescription;
        }

        private delegate bool MonitorEnumProc(IntPtr hMonitor, IntPtr hdcMonitor, IntPtr lprcMonitor, IntPtr dwData);

        [DllImport("user32.dll")]
        private static extern bool EnumDisplayMonitors(IntPtr hdc, IntPtr lprcClip, MonitorEnumProc callback, IntPtr data);

        [DllImport("user32.dll", CharSet = CharSet.Auto)]
        private static extern bool GetMonitorInfo(IntPtr hMonitor, ref MonitorInfoEx info);

        [DllImport("dxva2.dll", SetLastError = true)]
        private static extern bool GetNumberOfPhysicalMonitorsFromHMONITOR(IntPtr hMonitor, out uint count);

        [DllImport("dxva2.dll", SetLastError = true)]
        private static extern bool GetPhysicalMonitorsFromHMONITOR(IntPtr hMonitor, uint size, [Out] PhysicalMonitor[] monitors);

        [DllImport("dxva2.dll", SetLastError = true)]
        private static extern bool DestroyPhysicalMonitors(uint size, PhysicalMonitor[] monitors);

        [DllImport("dxva2.dll", SetLastError = true)]
        private static extern bool GetMonitorBrightness(IntPtr handle, out uint min, out uint current, out uint max);

        [DllImport("dxva2.dll", SetLastError = true)]
        private static extern bool SetMonitorBrightness(IntPtr handle, uint brightness);

        [DllImport("dxva2.dll", SetLastError = true)]
        private static extern bool GetVCPFeatureAndVCPFeatureReply(IntPtr hMonitor, byte code, out uint vcpType, out uint current, out uint max);

        [DllImport("dxva2.dll", SetLastError = true)]
        private static extern bool SetVCPFeature(IntPtr hMonitor, byte code, uint value);

        [DllImport("dxva2.dll", SetLastError = true)]
        private static extern bool GetCapabilitiesStringLength(
            IntPtr handle,
            out uint length);

        [DllImport("dxva2.dll", CharSet = CharSet.Ansi, SetLastError = true)]
        private static extern bool CapabilitiesRequestAndCapabilitiesReply(
            IntPtr handle,
            StringBuilder capabilities,
            uint length);

        private const uint MaxCapabilitiesStringLength = 65536;

        internal interface IMonitorCapabilitiesReader
        {
            bool GetLength(
                IntPtr handle,
                out uint length);

            bool Request(
                IntPtr handle,
                StringBuilder capabilities,
                uint length);
        }

        internal interface IPhysicalMonitorReader :
            IMonitorCapabilitiesReader
        {
            bool GetBrightness(
                IntPtr handle,
                out uint minimum,
                out uint current,
                out uint maximum);

            bool GetVcpFeature(
                IntPtr handle,
                byte code,
                out uint current,
                out uint maximum);
        }

        internal interface IPhysicalMonitorWriter
        {
            bool SetVcpFeature(
                IntPtr handle,
                byte code,
                uint value);
        }

        private sealed class NativePhysicalMonitorReader :
            IPhysicalMonitorReader
        {
            public bool GetBrightness(
                IntPtr handle,
                out uint minimum,
                out uint current,
                out uint maximum)
            {
                return GetMonitorBrightness(
                    handle,
                    out minimum,
                    out current,
                    out maximum);
            }

            public bool GetVcpFeature(
                IntPtr handle,
                byte code,
                out uint current,
                out uint maximum)
            {
                uint type;
                return GetVCPFeatureAndVCPFeatureReply(
                    handle,
                    code,
                    out type,
                    out current,
                    out maximum);
            }

            public bool GetLength(
                IntPtr handle,
                out uint length)
            {
                return GetCapabilitiesStringLength(
                    handle,
                    out length);
            }

            public bool Request(
                IntPtr handle,
                StringBuilder capabilities,
                uint length)
            {
                return CapabilitiesRequestAndCapabilitiesReply(
                    handle,
                    capabilities,
                    length);
            }
        }

        private sealed class NativePhysicalMonitorWriter :
            IPhysicalMonitorWriter
        {
            public bool SetVcpFeature(
                IntPtr handle,
                byte code,
                uint value)
            {
                return SetVCPFeature(handle, code, value);
            }
        }

        private static readonly IPhysicalMonitorReader
            nativePhysicalMonitorReader =
                new NativePhysicalMonitorReader();
        private static readonly IPhysicalMonitorWriter
            nativePhysicalMonitorWriter =
                new NativePhysicalMonitorWriter();

        internal sealed class ExternalMonitor
        {
            public string DeviceName { get; set; }
            public string Description { get; set; }
            public int PhysicalMonitorOrdinal { get; set; }
            public int? MinimumBrightness { get; set; }
            public int? MaximumBrightness { get; set; }
            public int? CurrentBrightness { get; set; }
            public bool BrightnessSupported { get; set; }
            public int? Contrast { get; set; }
            public int? MaxContrast { get; set; }
            public int? InputSource { get; set; }
            public bool InputSourceSupported { get; set; }
            public IList<int> InputSources { get; set; }
        }

        internal sealed class DisplayInventoryItem
        {
            public string DeviceName { get; set; }
            public string Description { get; set; }
            public bool IsPrimary { get; set; }
        }

        internal static List<DisplayInventoryItem> GetDisplayInventory()
        {
            var list = new List<DisplayInventoryItem>();
            EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, delegate(IntPtr hMonitor, IntPtr hdcMonitor, IntPtr rect, IntPtr data)
            {
                var info = new MonitorInfoEx();
                info.cbSize = Marshal.SizeOf(typeof(MonitorInfoEx));
                if (!GetMonitorInfo(hMonitor, ref info))
                {
                    return true;
                }

                list.Add(new DisplayInventoryItem
                {
                    DeviceName = info.szDevice,
                    Description = string.IsNullOrWhiteSpace(info.szDevice) ? Localizer.Get("display_fallback") : info.szDevice,
                    IsPrimary = (info.dwFlags & 1) != 0
                });
                return true;
            }, IntPtr.Zero);

            return list.GroupBy(item => item.DeviceName, StringComparer.OrdinalIgnoreCase).Select(group => group.First()).ToList();
        }

        internal static List<ExternalMonitor> GetExternalMonitors()
        {
            var list = new List<ExternalMonitor>();
            EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, delegate(IntPtr hMonitor, IntPtr hdcMonitor, IntPtr rect, IntPtr data)
            {
                var info = new MonitorInfoEx();
                info.cbSize = Marshal.SizeOf(typeof(MonitorInfoEx));
                if (!GetMonitorInfo(hMonitor, ref info))
                {
                    return true;
                }

                uint count;
                if (!GetNumberOfPhysicalMonitorsFromHMONITOR(hMonitor, out count) || count == 0)
                {
                    return true;
                }

                var physicals = new PhysicalMonitor[count];
                if (!GetPhysicalMonitorsFromHMONITOR(hMonitor, count, physicals))
                {
                    return true;
                }

                list.AddRange(
                    OwnPhysicalMonitors(
                        info.szDevice,
                        physicals,
                        nativePhysicalMonitorReader,
                        delegate
                        {
                            DestroyPhysicalMonitors(
                                count,
                                physicals);
                        }));

                return true;
            }, IntPtr.Zero);

            return list;
        }

        internal static List<ExternalMonitor> GetPrimaryExternalMonitors()
        {
            var list = new List<ExternalMonitor>();
            EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero,
                delegate(IntPtr hMonitor, IntPtr hdcMonitor, IntPtr rect, IntPtr data)
                {
                    var info = new MonitorInfoEx();
                    info.cbSize = Marshal.SizeOf(typeof(MonitorInfoEx));
                    if (!GetMonitorInfo(hMonitor, ref info))
                    {
                        return true;
                    }

                    uint count;
                    if (!GetNumberOfPhysicalMonitorsFromHMONITOR(
                        hMonitor, out count) || count == 0)
                    {
                        return true;
                    }

                    var physicals = new PhysicalMonitor[count];
                    if (!GetPhysicalMonitorsFromHMONITOR(
                        hMonitor, count, physicals))
                    {
                        return true;
                    }

                    list.AddRange(OwnPrimaryPhysicalMonitors(
                        info.szDevice,
                        physicals,
                        nativePhysicalMonitorReader,
                        delegate
                        {
                            DestroyPhysicalMonitors(count, physicals);
                        }));
                    return true;
                }, IntPtr.Zero);
            return list;
        }

        internal static MonitorAdvancedState ReadAdvancedControls(
            MonitorInfo target)
        {
            MonitorAdvancedState result = null;
            EnumDisplayMonitors(
                IntPtr.Zero,
                IntPtr.Zero,
                delegate(
                    IntPtr hMonitor,
                    IntPtr hdcMonitor,
                    IntPtr rect,
                    IntPtr data)
                {
                    var info = new MonitorInfoEx();
                    info.cbSize = Marshal.SizeOf(typeof(MonitorInfoEx));
                    if (!GetMonitorInfo(hMonitor, ref info) ||
                        !string.Equals(
                            info.szDevice,
                            target.Id,
                            StringComparison.OrdinalIgnoreCase))
                    {
                        return true;
                    }

                    uint count;
                    if (!GetNumberOfPhysicalMonitorsFromHMONITOR(
                        hMonitor,
                        out count) || count == 0)
                    {
                        return true;
                    }

                    var physicals = new PhysicalMonitor[count];
                    if (!GetPhysicalMonitorsFromHMONITOR(
                        hMonitor,
                        count,
                        physicals))
                    {
                        return true;
                    }

                    result = OwnAdvancedPhysicalMonitor(
                        target,
                        info.szDevice,
                        physicals,
                        nativePhysicalMonitorReader,
                        delegate
                        {
                            DestroyPhysicalMonitors(count, physicals);
                        });
                    return result == null;
                },
                IntPtr.Zero);

            if (result == null)
            {
                throw new InvalidOperationException(
                    "The requested physical monitor is no longer available.");
            }

            return result;
        }

        internal static MonitorAdvancedState OwnAdvancedPhysicalMonitor(
            MonitorInfo target,
            string deviceName,
            PhysicalMonitor[] physicals,
            IPhysicalMonitorReader reader,
            Action destroy)
        {
            if (target == null)
            {
                throw new ArgumentNullException("target");
            }
            if (physicals == null)
            {
                throw new ArgumentNullException("physicals");
            }
            if (reader == null)
            {
                throw new ArgumentNullException("reader");
            }
            if (destroy == null)
            {
                throw new ArgumentNullException("destroy");
            }

            try
            {
                if (target.Source != MonitorSource.External ||
                    !string.Equals(
                        target.Id,
                        deviceName,
                        StringComparison.OrdinalIgnoreCase))
                {
                    return null;
                }

                var ordinal = target.PhysicalMonitorOrdinal;
                if (ordinal < 0 || ordinal >= physicals.Length)
                {
                    return null;
                }

                var physical = physicals[ordinal];
                if (!PhysicalDescriptionMatches(
                    target.Name,
                    physical.szPhysicalMonitorDescription))
                {
                    return null;
                }

                uint contrast;
                uint maximumContrast;
                var contrastSupported = reader.GetVcpFeature(
                    physical.hPhysicalMonitor,
                    0x12,
                    out contrast,
                    out maximumContrast);

                uint inputSource;
                uint maximumInputSource;
                var inputSourceSupported = reader.GetVcpFeature(
                    physical.hPhysicalMonitor,
                    0x60,
                    out inputSource,
                    out maximumInputSource);

                IList<int> sources;
                try
                {
                    sources = ReadInputSources(
                        physical.hPhysicalMonitor,
                        reader);
                }
                catch
                {
                    sources = new List<int>().AsReadOnly();
                }

                return new MonitorAdvancedState
                {
                    Contrast = contrastSupported
                        ? (int?)contrast
                        : null,
                    MinContrast = contrastSupported
                        ? (int?)0
                        : null,
                    MaxContrast = contrastSupported
                        ? (int?)maximumContrast
                        : null,
                    InputSource = inputSourceSupported
                        ? (int?)inputSource
                        : null,
                    InputSourceSupported = inputSourceSupported,
                    SupportedInputSources = CopyInputSources(sources)
                };
            }
            finally
            {
                destroy();
            }
        }

        private static bool PhysicalDescriptionMatches(
            string targetName,
            string physicalDescription)
        {
            var normalizedPhysical = string.IsNullOrWhiteSpace(
                physicalDescription)
                ? Localizer.Get("external_display")
                : physicalDescription.Trim();
            var normalizedTarget = string.IsNullOrWhiteSpace(targetName)
                ? Localizer.Get("external_display")
                : targetName.Trim();
            return string.Equals(
                normalizedTarget,
                normalizedPhysical,
                StringComparison.OrdinalIgnoreCase);
        }

        internal static List<ExternalMonitor> OwnPrimaryPhysicalMonitors(
            string deviceName,
            PhysicalMonitor[] physicals,
            IPhysicalMonitorReader reader,
            Action destroy)
        {
            if (physicals == null)
            {
                throw new ArgumentNullException("physicals");
            }
            if (reader == null)
            {
                throw new ArgumentNullException("reader");
            }
            if (destroy == null)
            {
                throw new ArgumentNullException("destroy");
            }

            try
            {
                var discovered = new List<ExternalMonitor>();
                for (var ordinal = 0; ordinal < physicals.Length; ordinal += 1)
                {
                    var physical = physicals[ordinal];
                    uint minimum;
                    uint current;
                    uint maximum;
                    var brightnessSupported = reader.GetBrightness(
                        physical.hPhysicalMonitor,
                        out minimum,
                        out current,
                        out maximum);
                    discovered.Add(new ExternalMonitor
                    {
                        DeviceName = deviceName,
                        Description = physical.szPhysicalMonitorDescription,
                        PhysicalMonitorOrdinal = ordinal,
                        MinimumBrightness = brightnessSupported
                            ? (int?)minimum
                            : null,
                        MaximumBrightness = brightnessSupported
                            ? (int?)maximum
                            : null,
                        CurrentBrightness = brightnessSupported
                            ? (int?)current
                            : null,
                        BrightnessSupported = brightnessSupported,
                        Contrast = null,
                        MaxContrast = null,
                        InputSource = null,
                        InputSourceSupported = false,
                        InputSources = new List<int>().AsReadOnly()
                    });
                }

                return discovered;
            }
            finally
            {
                destroy();
            }
        }

        internal static List<ExternalMonitor> OwnPhysicalMonitors(
            string deviceName,
            PhysicalMonitor[] physicals,
            IPhysicalMonitorReader reader,
            Action destroy)
        {
            if (destroy == null)
            {
                throw new ArgumentNullException("destroy");
            }

            try
            {
                if (physicals == null)
                {
                    throw new ArgumentNullException("physicals");
                }

                if (reader == null)
                {
                    throw new ArgumentNullException("reader");
                }

                var discovered =
                    new List<ExternalMonitor>();
                for (var ordinal = 0; ordinal < physicals.Length; ordinal += 1)
                {
                    var physical = physicals[ordinal];
                    uint minimum;
                    uint current;
                    uint maximum;
                    bool brightnessSupported =
                        reader.GetBrightness(
                            physical.hPhysicalMonitor,
                            out minimum,
                            out current,
                            out maximum);

                    uint contrast;
                    uint maximumContrast;
                    bool contrastSupported =
                        reader.GetVcpFeature(
                            physical.hPhysicalMonitor,
                            0x12,
                            out contrast,
                            out maximumContrast);

                    uint inputSource;
                    uint maximumInputSource;
                    bool inputSourceSupported =
                        reader.GetVcpFeature(
                            physical.hPhysicalMonitor,
                            0x60,
                            out inputSource,
                            out maximumInputSource);

                    discovered.Add(
                        CreateExternalMonitor(
                            deviceName,
                            physical
                                .szPhysicalMonitorDescription,
                            ordinal,
                            brightnessSupported,
                            minimum,
                            maximum,
                            current,
                            contrastSupported,
                            contrast,
                            maximumContrast,
                            inputSourceSupported,
                            inputSource,
                            delegate
                            {
                                return ReadInputSources(
                                    physical.hPhysicalMonitor,
                                    reader);
                            }));
                }

                return discovered;
            }
            finally
            {
                destroy();
            }
        }

        internal static IList<int> ReadInputSources(
            IntPtr handle,
            IMonitorCapabilitiesReader reader)
        {
            if (reader == null)
            {
                throw new ArgumentNullException("reader");
            }

            uint length;
            if (!reader.GetLength(handle, out length) ||
                length == 0 ||
                length > MaxCapabilitiesStringLength)
            {
                return CopyInputSources(null);
            }

            var capabilities =
                new StringBuilder((int)length);
            if (!reader.Request(
                handle,
                capabilities,
                length))
            {
                return CopyInputSources(null);
            }

            return MccsCapabilitiesParser
                .ParseInputSourceValues(
                    capabilities.ToString());
        }

        internal static ExternalMonitor CreateExternalMonitor(
            string deviceName,
            string description,
            bool brightnessSupported,
            uint minimumBrightness,
            uint maximumBrightness,
            uint currentBrightness,
            bool contrastSupported,
            uint contrast,
            uint maximumContrast,
            bool inputSourceSupported,
            uint inputSource,
            Func<IList<int>> readInputSources)
        {
            return CreateExternalMonitor(
                deviceName,
                description,
                0,
                brightnessSupported,
                minimumBrightness,
                maximumBrightness,
                currentBrightness,
                contrastSupported,
                contrast,
                maximumContrast,
                inputSourceSupported,
                inputSource,
                readInputSources);
        }

        internal static ExternalMonitor CreateExternalMonitor(
            string deviceName,
            string description,
            int physicalMonitorOrdinal,
            bool brightnessSupported,
            uint minimumBrightness,
            uint maximumBrightness,
            uint currentBrightness,
            bool contrastSupported,
            uint contrast,
            uint maximumContrast,
            bool inputSourceSupported,
            uint inputSource,
            Func<IList<int>> readInputSources)
        {
            IList<int> inputSources;
            try
            {
                inputSources = readInputSources == null
                    ? null
                    : readInputSources();
            }
            catch
            {
                inputSources = null;
            }

            return new ExternalMonitor
            {
                DeviceName = deviceName,
                Description = description,
                PhysicalMonitorOrdinal = physicalMonitorOrdinal,
                MinimumBrightness = brightnessSupported
                    ? (int?)minimumBrightness
                    : null,
                MaximumBrightness = brightnessSupported
                    ? (int?)maximumBrightness
                    : null,
                CurrentBrightness = brightnessSupported
                    ? (int?)currentBrightness
                    : null,
                BrightnessSupported = brightnessSupported,
                Contrast = contrastSupported
                    ? (int?)contrast
                    : null,
                MaxContrast = contrastSupported
                    ? (int?)maximumContrast
                    : null,
                InputSource = inputSourceSupported
                    ? (int?)inputSource
                    : null,
                InputSourceSupported = inputSourceSupported,
                InputSources =
                    CopyInputSources(inputSources)
            };
        }

        private static IList<int> CopyInputSources(
            IEnumerable<int> values)
        {
            var copy = values == null
                ? new List<int>()
                : new List<int>(values);
            return copy.AsReadOnly();
        }

        internal static bool SetExternalBrightness(
            MonitorInfo target,
            int brightness)
        {
            return SetExternalVcpFeature(target, 0x10, (uint)brightness);
        }

        internal static bool SetExternalContrast(
            MonitorInfo target,
            int contrast)
        {
            return SetExternalVcpFeature(target, 0x12, (uint)contrast);
        }

        internal static bool SetExternalInputSource(
            MonitorInfo target,
            int inputSource)
        {
            return SetExternalVcpFeature(target, 0x60, (uint)inputSource);
        }

        internal static bool SetExternalVcpFeature(
            MonitorInfo target,
            byte vcpCode,
            uint value)
        {
            if (target == null)
            {
                throw new ArgumentNullException("target");
            }

            bool updated = false;
            EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, delegate(IntPtr hMonitor, IntPtr hdcMonitor, IntPtr rect, IntPtr data)
            {
                var info = new MonitorInfoEx();
                info.cbSize = Marshal.SizeOf(typeof(MonitorInfoEx));
                if (!GetMonitorInfo(hMonitor, ref info) || !string.Equals(info.szDevice, target.Id, StringComparison.OrdinalIgnoreCase))
                {
                    return true;
                }

                uint count;
                if (!GetNumberOfPhysicalMonitorsFromHMONITOR(hMonitor, out count) || count == 0)
                {
                    return false;
                }

                var physicals = new PhysicalMonitor[count];
                if (!GetPhysicalMonitorsFromHMONITOR(hMonitor, count, physicals))
                {
                    return false;
                }

                updated = OwnSetExternalVcpFeature(
                    target,
                    info.szDevice,
                    physicals,
                    nativePhysicalMonitorWriter,
                    delegate
                    {
                        DestroyPhysicalMonitors(count, physicals);
                    },
                    vcpCode,
                    value);
                return false;
            }, IntPtr.Zero);

            return updated;
        }

        internal static bool OwnSetExternalVcpFeature(
            MonitorInfo target,
            string deviceName,
            PhysicalMonitor[] physicals,
            IPhysicalMonitorWriter writer,
            Action destroy,
            byte vcpCode,
            uint value)
        {
            if (target == null)
            {
                throw new ArgumentNullException("target");
            }
            if (physicals == null)
            {
                throw new ArgumentNullException("physicals");
            }
            if (writer == null)
            {
                throw new ArgumentNullException("writer");
            }
            if (destroy == null)
            {
                throw new ArgumentNullException("destroy");
            }

            try
            {
                if (target.Source != MonitorSource.External ||
                    !string.Equals(
                        target.Id,
                        deviceName,
                        StringComparison.OrdinalIgnoreCase))
                {
                    return false;
                }

                var ordinal = target.PhysicalMonitorOrdinal;
                if (ordinal < 0)
                {
                    if (physicals.Length != 1)
                    {
                        return false;
                    }

                    ordinal = 0;
                }

                if (ordinal >= physicals.Length)
                {
                    return false;
                }

                var physical = physicals[ordinal];
                if (!PhysicalDescriptionMatches(
                    target.Name,
                    physical.szPhysicalMonitorDescription))
                {
                    return false;
                }

                return writer.SetVcpFeature(
                    physical.hPhysicalMonitor,
                    vcpCode,
                    value);
            }
            finally
            {
                destroy();
            }
        }
    }
}


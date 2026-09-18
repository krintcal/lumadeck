using System;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;

namespace LumaDeckApp
{
    internal enum BackdropKind
    {
        None = 1,
        MainWindow = 2,
        TransientWindow = 3
    }

    internal interface IDwmBackdropAdapter
    {
        bool SetBackdrop(IntPtr handle, BackdropKind kind);
    }

    internal interface IWindowBackdropController
    {
        bool Apply(Window window, BackdropKind kind, bool effectsEnabled);
    }

    internal sealed class WindowBackdropController : IWindowBackdropController
    {
        public bool Apply(
            Window window,
            BackdropKind kind,
            bool effectsEnabled)
        {
            return BackdropService.Apply(window, kind, effectsEnabled);
        }
    }

    internal sealed class NativeDwmBackdropAdapter : IDwmBackdropAdapter
    {
        private const int DwmSystemBackdropType = 38;

        [DllImport("dwmapi.dll")]
        private static extern int DwmSetWindowAttribute(
            IntPtr hwnd,
            int attribute,
            ref int value,
            int valueSize);

        public bool SetBackdrop(IntPtr handle, BackdropKind kind)
        {
            try
            {
                var value = (int)kind;
                return DwmSetWindowAttribute(
                    handle,
                    DwmSystemBackdropType,
                    ref value,
                    Marshal.SizeOf(typeof(int))) == 0;
            }
            catch (DllNotFoundException)
            {
                return false;
            }
            catch (EntryPointNotFoundException)
            {
                return false;
            }
        }
    }

    internal static class BackdropService
    {
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct OsVersionInfo
        {
            internal int Size;
            internal int Major;
            internal int Minor;
            internal int Build;
            internal int Platform;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)]
            internal string ServicePack;
        }

        [DllImport("ntdll.dll", CharSet = CharSet.Unicode)]
        private static extern int RtlGetVersion(ref OsVersionInfo version);

        internal static bool Apply(
            Window window,
            BackdropKind kind,
            bool effectsEnabled)
        {
            if (window == null)
            {
                return false;
            }

            var handle = new WindowInteropHelper(window).Handle;
            return Apply(
                handle,
                kind,
                effectsEnabled,
                SystemParameters.HighContrast,
                SupportsSystemBackdrops(),
                new NativeDwmBackdropAdapter());
        }

        internal static bool Apply(
            IntPtr handle,
            BackdropKind kind,
            bool effectsEnabled,
            bool highContrast,
            bool supportsSystemBackdrops,
            IDwmBackdropAdapter adapter)
        {
            if (handle == IntPtr.Zero ||
                adapter == null ||
                !supportsSystemBackdrops)
            {
                return false;
            }

            var requested = effectsEnabled && !highContrast
                ? kind
                : BackdropKind.None;
            return adapter.SetBackdrop(handle, requested);
        }

        internal static bool SupportsSystemBackdrops()
        {
            try
            {
                var version = new OsVersionInfo();
                version.Size = Marshal.SizeOf(typeof(OsVersionInfo));
                return RtlGetVersion(ref version) == 0 &&
                    version.Major >= 10 &&
                    version.Build >= 22000;
            }
            catch (DllNotFoundException)
            {
                return false;
            }
            catch (EntryPointNotFoundException)
            {
                return false;
            }
        }
    }
}

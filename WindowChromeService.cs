using System;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Threading;

namespace LumaDeckApp
{
    internal interface ITrayFlyoutWindowAdapter
    {
        IntPtr Handle { get; }
        Matrix TransformToDevice { get; }
        Rect WorkArea { get; }
        bool IsVisible(Window window);
        void Attach(Window window);
        void AddHook(HwndSourceHook hook);
        void RemoveHook(HwndSourceHook hook);
        void ApplyToolWindowStyle();
        void Show(Window window);
        void Activate(Window window);
        void Focus(Window window);
        void Place(Window window, Rect workArea, Size dipSize);
    }

    internal sealed class WpfTrayFlyoutWindowAdapter :
        ITrayFlyoutWindowAdapter
    {
        private HwndSource source;

        public IntPtr Handle
        {
            get { return source == null ? IntPtr.Zero : source.Handle; }
        }

        public Matrix TransformToDevice
        {
            get
            {
                return source == null || source.CompositionTarget == null
                    ? Matrix.Identity
                    : source.CompositionTarget.TransformToDevice;
            }
        }

        public Rect WorkArea
        {
            get { return SystemParameters.WorkArea; }
        }

        public bool IsVisible(Window window)
        {
            return window.IsVisible;
        }

        public void Attach(Window window)
        {
            source = PresentationSource.FromVisual(window) as HwndSource;
        }

        public void AddHook(HwndSourceHook hook)
        {
            if (source != null)
            {
                source.AddHook(hook);
            }
        }

        public void RemoveHook(HwndSourceHook hook)
        {
            if (source != null)
            {
                source.RemoveHook(hook);
            }
        }

        public void ApplyToolWindowStyle()
        {
            if (source == null)
            {
                return;
            }

            var style = NativeMethods.GetWindowLongPtr(
                source.Handle,
                NativeMethods.GWL_EXSTYLE).ToInt64();
            style |= NativeMethods.WS_EX_TOOLWINDOW;
            style &= ~NativeMethods.WS_EX_APPWINDOW;
            NativeMethods.SetWindowLongPtr(
                source.Handle,
                NativeMethods.GWL_EXSTYLE,
                new IntPtr(style));
        }

        public void Show(Window window)
        {
            window.Show();
        }

        public void Activate(Window window)
        {
            window.Activate();
        }

        public void Focus(Window window)
        {
            window.Focus();
        }

        public void Place(Window window, Rect workArea, Size dipSize)
        {
            TrayPlacement.PlaceNearPrimaryWorkAreaCorner(
                window,
                workArea,
                dipSize);
        }
    }

    internal interface IDwmCornerAdapter
    {
        bool SetCornerPreference(IntPtr handle, int preference);
    }

    internal interface IWindowRegionAdapter
    {
        IntPtr CreateRoundRectRegion(
            int width,
            int height,
            int ellipseWidth,
            int ellipseHeight);

        bool SetWindowRegion(
            IntPtr handle,
            IntPtr region,
            bool redraw);

        bool DeleteRegion(IntPtr region);
    }

    internal sealed class NativeDwmCornerAdapter : IDwmCornerAdapter
    {
        internal const int DwmWindowCornerPreference = 33;
        internal const int DwmWindowCornerRound = 2;

        [DllImport("dwmapi.dll")]
        private static extern int DwmSetWindowAttribute(
            IntPtr hwnd,
            int attribute,
            ref int value,
            int valueSize);

        public bool SetCornerPreference(IntPtr handle, int preference)
        {
            try
            {
                var value = preference;
                return DwmSetWindowAttribute(
                    handle,
                    DwmWindowCornerPreference,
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

    internal sealed class NativeWindowRegionAdapter : IWindowRegionAdapter
    {
        [DllImport("gdi32.dll")]
        private static extern IntPtr CreateRoundRectRgn(
            int left,
            int top,
            int right,
            int bottom,
            int ellipseWidth,
            int ellipseHeight);

        [DllImport("user32.dll", SetLastError = true)]
        private static extern int SetWindowRgn(
            IntPtr handle,
            IntPtr region,
            bool redraw);

        [DllImport("gdi32.dll")]
        private static extern bool DeleteObject(IntPtr value);

        public IntPtr CreateRoundRectRegion(
            int width,
            int height,
            int ellipseWidth,
            int ellipseHeight)
        {
            return CreateRoundRectRgn(
                0,
                0,
                width,
                height,
                ellipseWidth,
                ellipseHeight);
        }

        public bool SetWindowRegion(
            IntPtr handle,
            IntPtr region,
            bool redraw)
        {
            return SetWindowRgn(handle, region, redraw) != 0;
        }

        public bool DeleteRegion(IntPtr region)
        {
            return DeleteObject(region);
        }
    }

    internal sealed class RoundedWindowController : IDisposable
    {
        private const int DwmWindowCornerRound = 2;
        private readonly IWindowRegionAdapter regionAdapter;
        private readonly IDwmCornerAdapter cornerAdapter;
        private IntPtr ownedRegion;
        private IntPtr fallbackRegionHandle;
        private bool disposed;

        internal RoundedWindowController()
            : this(
                new NativeWindowRegionAdapter(),
                new NativeDwmCornerAdapter())
        {
        }

        internal RoundedWindowController(
            IWindowRegionAdapter regionAdapter,
            IDwmCornerAdapter cornerAdapter)
        {
            if (regionAdapter == null)
            {
                throw new ArgumentNullException("regionAdapter");
            }

            if (cornerAdapter == null)
            {
                throw new ArgumentNullException("cornerAdapter");
            }

            this.regionAdapter = regionAdapter;
            this.cornerAdapter = cornerAdapter;
        }

        internal void Apply(
            IntPtr handle,
            Size dipSize,
            Matrix toDevice,
            double radiusDip)
        {
            if (disposed)
            {
                throw new ObjectDisposedException(
                    typeof(RoundedWindowController).FullName);
            }

            if (handle == IntPtr.Zero ||
                dipSize.Width <= 0 ||
                dipSize.Height <= 0 ||
                radiusDip <= 0)
            {
                return;
            }

            if (cornerAdapter.SetCornerPreference(
                handle,
                DwmWindowCornerRound))
            {
                ClearFallbackRegion(handle);
                return;
            }

            ReleaseOwnedRegion();
            var width = ScaleDimension(dipSize.Width, toDevice.M11);
            var height = ScaleDimension(dipSize.Height, toDevice.M22);
            var ellipseWidth = ScaleRadius(radiusDip, toDevice.M11);
            var ellipseHeight = ScaleRadius(radiusDip, toDevice.M22);
            ownedRegion = regionAdapter.CreateRoundRectRegion(
                width,
                height,
                ellipseWidth,
                ellipseHeight);
            if (ownedRegion == IntPtr.Zero)
            {
                return;
            }

            if (regionAdapter.SetWindowRegion(
                handle,
                ownedRegion,
                true))
            {
                // SetWindowRgn transfers successful region ownership to USER32.
                ownedRegion = IntPtr.Zero;
                fallbackRegionHandle = handle;
                return;
            }

            ReleaseOwnedRegion();
        }

        internal void Clear(IntPtr handle)
        {
            if (disposed)
            {
                throw new ObjectDisposedException(
                    typeof(RoundedWindowController).FullName);
            }

            ReleaseOwnedRegion();
            if (handle != IntPtr.Zero)
            {
                regionAdapter.SetWindowRegion(
                    handle,
                    IntPtr.Zero,
                    true);
                if (fallbackRegionHandle == handle)
                {
                    fallbackRegionHandle = IntPtr.Zero;
                }
            }
        }

        public void Dispose()
        {
            if (disposed)
            {
                return;
            }

            disposed = true;
            ReleaseOwnedRegion();
            fallbackRegionHandle = IntPtr.Zero;
        }

        private void ClearFallbackRegion(IntPtr handle)
        {
            if (fallbackRegionHandle == IntPtr.Zero)
            {
                return;
            }

            regionAdapter.SetWindowRegion(
                fallbackRegionHandle,
                IntPtr.Zero,
                true);
            fallbackRegionHandle = IntPtr.Zero;
        }

        private void ReleaseOwnedRegion()
        {
            if (ownedRegion == IntPtr.Zero)
            {
                return;
            }

            regionAdapter.DeleteRegion(ownedRegion);
            ownedRegion = IntPtr.Zero;
        }

        private static int ScaleDimension(double dip, double scale)
        {
            return Math.Max(
                1,
                (int)Math.Ceiling(dip * NormalizeScale(scale)));
        }

        private static int ScaleRadius(double radiusDip, double scale)
        {
            return Math.Max(
                1,
                (int)Math.Round(
                    radiusDip * 2 * NormalizeScale(scale),
                    MidpointRounding.AwayFromZero));
        }

        private static double NormalizeScale(double scale)
        {
            return double.IsNaN(scale) ||
                double.IsInfinity(scale) ||
                scale <= 0
                ? 1
                : scale;
        }
    }

    internal struct RenderPlacementInputs
    {
        internal RenderPlacementInputs(
            IntPtr handle,
            Size dipSize,
            Matrix toDevice,
            Rect workArea)
            : this()
        {
            Handle = handle;
            DipSize = dipSize;
            ToDevice = toDevice;
            WorkArea = workArea;
        }

        internal IntPtr Handle { get; private set; }
        internal Size DipSize { get; private set; }
        internal Matrix ToDevice { get; private set; }
        internal Rect WorkArea { get; private set; }

        internal bool HasSamePlacementAs(RenderPlacementInputs other)
        {
            return Handle == other.Handle &&
                Pixel(DipSize.Width, ToDevice.M11) ==
                    Pixel(other.DipSize.Width, other.ToDevice.M11) &&
                Pixel(DipSize.Height, ToDevice.M22) ==
                    Pixel(other.DipSize.Height, other.ToDevice.M22) &&
                Pixel(WorkArea.Left, ToDevice.M11) ==
                    Pixel(other.WorkArea.Left, other.ToDevice.M11) &&
                Pixel(WorkArea.Top, ToDevice.M22) ==
                    Pixel(other.WorkArea.Top, other.ToDevice.M22) &&
                Pixel(WorkArea.Width, ToDevice.M11) ==
                    Pixel(other.WorkArea.Width, other.ToDevice.M11) &&
                Pixel(WorkArea.Height, ToDevice.M22) ==
                    Pixel(other.WorkArea.Height, other.ToDevice.M22);
        }

        private static int Pixel(double value, double scale)
        {
            if (double.IsNaN(value) || double.IsInfinity(value))
            {
                return 0;
            }

            if (double.IsNaN(scale) ||
                double.IsInfinity(scale) ||
                scale <= 0)
            {
                scale = 1;
            }

            return (int)Math.Round(
                value * scale,
                MidpointRounding.AwayFromZero);
        }
    }

    internal sealed class RenderPlacementScheduler : IDisposable
    {
        private readonly Dispatcher dispatcher;
        private readonly Func<RenderPlacementInputs> captureInputs;
        private readonly Action<RenderPlacementInputs> place;
        private DispatcherOperation queuedOperation;
        private RenderPlacementInputs lastInputs;
        private bool hasLastInputs;
        private bool disposed;

        internal RenderPlacementScheduler(
            Dispatcher dispatcher,
            Func<RenderPlacementInputs> captureInputs,
            Action<RenderPlacementInputs> place)
        {
            if (dispatcher == null)
            {
                throw new ArgumentNullException("dispatcher");
            }

            if (captureInputs == null)
            {
                throw new ArgumentNullException("captureInputs");
            }

            if (place == null)
            {
                throw new ArgumentNullException("place");
            }

            this.dispatcher = dispatcher;
            this.captureInputs = captureInputs;
            this.place = place;
        }

        internal void Request()
        {
            if (disposed || queuedOperation != null)
            {
                return;
            }

            queuedOperation = dispatcher.BeginInvoke(
                new Action(Execute),
                DispatcherPriority.Render);
        }

        public void Dispose()
        {
            if (disposed)
            {
                return;
            }

            disposed = true;
            if (queuedOperation != null &&
                queuedOperation.Status == DispatcherOperationStatus.Pending)
            {
                queuedOperation.Abort();
            }

            queuedOperation = null;
        }

        private void Execute()
        {
            queuedOperation = null;
            if (disposed)
            {
                return;
            }

            var inputs = captureInputs();
            if (hasLastInputs && inputs.HasSamePlacementAs(lastInputs))
            {
                return;
            }

            place(inputs);
            lastInputs = inputs;
            hasLastInputs = true;
        }
    }
}

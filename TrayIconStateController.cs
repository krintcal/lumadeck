using System;
using System.Collections.Generic;
using System.Windows.Threading;
using Drawing = System.Drawing;
using Forms = System.Windows.Forms;

namespace LumaDeckApp
{
    internal enum TrayIconState
    {
        Idle,
        Writing,
        Unavailable
    }

    internal interface ITrayWriteStateSink
    {
        void SetPending(string deviceKey, bool pending);
        void SetControllableCount(int count);
    }

    internal sealed class NullTrayWriteStateSink : ITrayWriteStateSink
    {
        internal static readonly NullTrayWriteStateSink Instance =
            new NullTrayWriteStateSink();

        private NullTrayWriteStateSink() { }

        public void SetPending(string deviceKey, bool pending) { }
        public void SetControllableCount(int count) { }
    }

    internal interface ITrayIconSink
    {
        void SetIcon(Drawing.Icon icon);
    }

    internal interface ITrayIconResource : IDisposable
    {
        Drawing.Icon Icon { get; }
    }

    internal interface ITrayIconSource
    {
        ITrayIconResource Create(TrayIconState state);
    }

    internal interface ITrayIconSwapScheduler : IDisposable
    {
        DateTime UtcNow { get; }
        void Schedule(TimeSpan delay, Action action);
        void Cancel();
    }

    internal sealed class DispatcherTrayIconSwapScheduler :
        ITrayIconSwapScheduler
    {
        private readonly DispatcherTimer timer;
        private Action callback;
        private bool disposed;

        internal DispatcherTrayIconSwapScheduler(Dispatcher dispatcher)
        {
            timer = new DispatcherTimer(
                DispatcherPriority.Background,
                dispatcher ?? Dispatcher.CurrentDispatcher);
            timer.Tick += OnTick;
        }

        public DateTime UtcNow
        {
            get { return DateTime.UtcNow; }
        }

        public void Schedule(TimeSpan delay, Action action)
        {
            if (disposed)
            {
                return;
            }

            callback = action;
            timer.Stop();
            timer.Interval = delay <= TimeSpan.Zero
                ? TimeSpan.FromMilliseconds(1)
                : delay;
            timer.Start();
        }

        public void Cancel()
        {
            timer.Stop();
            callback = null;
        }

        public void Dispose()
        {
            if (disposed)
            {
                return;
            }

            disposed = true;
            Cancel();
            timer.Tick -= OnTick;
        }

        private void OnTick(object sender, EventArgs args)
        {
            timer.Stop();
            var action = callback;
            callback = null;
            if (!disposed && action != null)
            {
                try
                {
                    action();
                }
                catch (Exception error)
                {
                    Logger.Log(
                        "Tray icon dispatcher callback failed: " +
                        error);
                }
            }
        }
    }

    internal sealed class DrawingIconResource : ITrayIconResource
    {
        internal DrawingIconResource(Drawing.Icon icon)
        {
            if (icon == null)
            {
                throw new ArgumentNullException("icon");
            }

            Icon = icon;
        }

        public Drawing.Icon Icon { get; private set; }

        public void Dispose()
        {
            if (Icon == null)
            {
                return;
            }

            Icon.Dispose();
            Icon = null;
        }
    }

    internal sealed class AppTrayIconSource : ITrayIconSource
    {
        public ITrayIconResource Create(TrayIconState state)
        {
            var size = Forms.SystemInformation.SmallIconSize.Width;
            return new DrawingIconResource(
                AppIcons.LoadTrayIcon(state, size));
        }
    }

    internal sealed class TrayIconStateController :
        ITrayWriteStateSink,
        IDisposable
    {
        private static readonly TimeSpan SwapInterval =
            TimeSpan.FromMilliseconds(MotionPolicy.HoverMilliseconds);

        private readonly HashSet<string> pendingDeviceKeys =
            new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        private readonly ITrayIconSink sink;
        private readonly ITrayIconSource source;
        private readonly ITrayIconSwapScheduler scheduler;
        private ITrayIconResource currentIcon;
        private TrayIconState requestedState;
        private DateTime lastSwapUtc;
        private int controllableCount;
        private bool disposed;

        internal TrayIconStateController(ITrayIconSink sink)
            : this(
                sink,
                new AppTrayIconSource(),
                new DispatcherTrayIconSwapScheduler(
                    Dispatcher.CurrentDispatcher))
        {
        }

        internal TrayIconStateController(
            ITrayIconSink sink,
            ITrayIconSource source,
            ITrayIconSwapScheduler scheduler)
        {
            if (sink == null)
            {
                throw new ArgumentNullException("sink");
            }
            if (source == null)
            {
                throw new ArgumentNullException("source");
            }
            if (scheduler == null)
            {
                throw new ArgumentNullException("scheduler");
            }

            this.sink = sink;
            this.source = source;
            this.scheduler = scheduler;
            State = TrayIconState.Unavailable;
            requestedState = State;
            ApplyRequestedState();
        }

        internal TrayIconState State { get; private set; }

        internal int PendingCount
        {
            get { return pendingDeviceKeys.Count; }
        }

        public void SetPending(string deviceKey, bool pending)
        {
            if (disposed || string.IsNullOrWhiteSpace(deviceKey))
            {
                return;
            }

            var changed = pending
                ? pendingDeviceKeys.Add(deviceKey)
                : pendingDeviceKeys.Remove(deviceKey);
            if (changed ||
                requestedState != State ||
                currentIcon == null)
            {
                RequestState();
            }
        }

        public void SetControllableCount(int count)
        {
            if (disposed)
            {
                return;
            }

            count = Math.Max(0, count);
            if (controllableCount == count &&
                requestedState == State &&
                currentIcon != null)
            {
                return;
            }

            controllableCount = count;
            RequestState();
        }

        public void Dispose()
        {
            if (disposed)
            {
                return;
            }

            disposed = true;
            pendingDeviceKeys.Clear();
            scheduler.Cancel();
            scheduler.Dispose();
            if (currentIcon != null)
            {
                try
                {
                    currentIcon.Dispose();
                }
                catch (Exception error)
                {
                    Logger.Log(
                        "Tray icon disposal failed: " + error);
                }
                currentIcon = null;
            }
        }

        private void RequestState()
        {
            requestedState = pendingDeviceKeys.Count > 0
                ? TrayIconState.Writing
                : controllableCount == 0
                    ? TrayIconState.Unavailable
                    : TrayIconState.Idle;
            if (requestedState == State && currentIcon != null)
            {
                scheduler.Cancel();
                return;
            }

            var elapsed = scheduler.UtcNow - lastSwapUtc;
            if (elapsed >= SwapInterval)
            {
                ApplyRequestedState();
                return;
            }

            scheduler.Schedule(SwapInterval - elapsed, ApplyRequestedState);
        }

        private void ApplyRequestedState()
        {
            if (disposed)
            {
                return;
            }

            scheduler.Cancel();
            ITrayIconResource replacement = null;
            try
            {
                replacement = source.Create(requestedState);
                if (replacement == null || replacement.Icon == null)
                {
                    throw new InvalidOperationException(
                        "Tray icon source returned no icon.");
                }
                sink.SetIcon(replacement.Icon);
            }
            catch (Exception error)
            {
                if (replacement != null)
                {
                    try
                    {
                        replacement.Dispose();
                    }
                    catch (Exception disposeError)
                    {
                        Logger.Log(
                            "Rejected tray icon disposal failed: " +
                            disposeError);
                    }
                }
                Logger.Log("Tray icon swap failed: " + error);
                return;
            }

            var previous = currentIcon;
            currentIcon = replacement;
            State = requestedState;
            lastSwapUtc = scheduler.UtcNow;
            if (previous != null)
            {
                try
                {
                    previous.Dispose();
                }
                catch (Exception error)
                {
                    Logger.Log(
                        "Replaced tray icon disposal failed: " +
                        error);
                }
            }
        }
    }

    internal interface ITrayIconHost : ITrayIconSink, IDisposable
    {
        event Forms.MouseEventHandler MouseDown;
        event Forms.MouseEventHandler MouseClick;
        string Text { set; }
        bool Visible { get; set; }
    }

    internal sealed class NotifyIconHost : ITrayIconHost
    {
        private readonly Forms.NotifyIcon notifyIcon =
            new Forms.NotifyIcon();

        public event Forms.MouseEventHandler MouseDown
        {
            add { notifyIcon.MouseDown += value; }
            remove { notifyIcon.MouseDown -= value; }
        }

        public event Forms.MouseEventHandler MouseClick
        {
            add { notifyIcon.MouseClick += value; }
            remove { notifyIcon.MouseClick -= value; }
        }

        public string Text
        {
            set { notifyIcon.Text = value; }
        }

        public bool Visible
        {
            get { return notifyIcon.Visible; }
            set { notifyIcon.Visible = value; }
        }

        public void SetIcon(Drawing.Icon icon)
        {
            notifyIcon.Icon = icon;
        }

        public void Dispose()
        {
            notifyIcon.Dispose();
        }
    }

    internal sealed class HeadlessTrayIconHost : ITrayIconHost
    {
        public event Forms.MouseEventHandler MouseDown
        {
            add { }
            remove { }
        }
        public event Forms.MouseEventHandler MouseClick
        {
            add { }
            remove { }
        }
        public string Text { private get; set; }
        public bool Visible { get; set; }
        public void SetIcon(Drawing.Icon icon) { }
        public void Dispose() { }
    }
}

using System;
using System.Diagnostics;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Threading;

namespace LumaDeckApp
{
    internal enum ControlWriteState
    {
        Idle,
        Pending,
        Succeeded,
        Failed
    }

    internal static class PendingFeedbackTiming
    {
        internal static readonly TimeSpan Delay =
            TimeSpan.FromMilliseconds(250);

        internal static long CreateDeadline()
        {
            return Stopwatch.GetTimestamp() +
                (long)Math.Ceiling(
                    Stopwatch.Frequency * Delay.TotalSeconds);
        }

        internal static bool RestartIfEarly(
            DispatcherTimer timer,
            long deadline)
        {
            var remaining = deadline - Stopwatch.GetTimestamp();
            if (remaining <= 0)
            {
                timer.Interval = Delay;
                return false;
            }

            var remainingMilliseconds = Math.Max(
                1,
                Math.Ceiling(
                    remaining * 1000d / Stopwatch.Frequency));
            timer.Interval = TimeSpan.FromMilliseconds(
                remainingMilliseconds);
            timer.Start();
            return true;
        }
    }

    internal interface IOpticalSignalTimer : IDisposable
    {
        event EventHandler Tick;
        void Start();
        void Stop();
    }

    internal sealed class DispatcherOpticalSignalTimer :
        IOpticalSignalTimer
    {
        private readonly DispatcherTimer timer;

        internal DispatcherOpticalSignalTimer(
            Dispatcher dispatcher,
            TimeSpan interval)
        {
            timer = new DispatcherTimer(
                DispatcherPriority.Background,
                dispatcher ?? Dispatcher.CurrentDispatcher)
            {
                Interval = interval
            };
        }

        public event EventHandler Tick
        {
            add { timer.Tick += value; }
            remove { timer.Tick -= value; }
        }

        public void Start() { timer.Start(); }
        public void Stop() { timer.Stop(); }
        public void Dispose() { timer.Stop(); }
    }

    internal sealed class OpticalSignal : IDisposable
    {
        private readonly Control valueControl;
        private readonly TextBlock stateText;
        private readonly Func<bool> animationsEnabled;
        private readonly IOpticalSignalTimer pendingTimer;
        private readonly IOpticalSignalTimer successTimer;
        private bool pendingIsCalm;
        private bool disposed;

        internal OpticalSignal(
            Control valueControl,
            TextBlock stateText,
            MotionPolicy motion)
            : this(
                valueControl,
                stateText,
                delegate { return MotionPolicy.Current.AnimationsEnabled; },
                new DispatcherOpticalSignalTimer(
                    valueControl == null ? null : valueControl.Dispatcher,
                    TimeSpan.FromMilliseconds(
                        MotionPolicy.TransitionMilliseconds)),
                new DispatcherOpticalSignalTimer(
                    valueControl == null ? null : valueControl.Dispatcher,
                    TimeSpan.FromMilliseconds(
                        MotionPolicy.SuccessHoldMilliseconds)))
        {
        }

        internal OpticalSignal(
            Control valueControl,
            TextBlock stateText,
            Func<bool> animationsEnabled,
            IOpticalSignalTimer pendingTimer,
            IOpticalSignalTimer successTimer)
        {
            if (valueControl == null)
            {
                throw new ArgumentNullException("valueControl");
            }
            if (stateText == null)
            {
                throw new ArgumentNullException("stateText");
            }
            if (pendingTimer == null)
            {
                throw new ArgumentNullException("pendingTimer");
            }
            if (successTimer == null)
            {
                throw new ArgumentNullException("successTimer");
            }

            this.valueControl = valueControl;
            this.stateText = stateText;
            this.animationsEnabled =
                animationsEnabled ?? delegate { return false; };
            this.pendingTimer = pendingTimer;
            this.successTimer = successTimer;
            pendingTimer.Tick += OnPendingTimerTick;
            successTimer.Tick += OnSuccessTimerTick;
            ApplyIdle();
        }

        internal ControlWriteState State { get; private set; }

        internal bool IsDisposed
        {
            get { return disposed; }
        }

        internal bool PendingIsCalm
        {
            get { return pendingIsCalm; }
        }

        internal void Set(ControlWriteState state, Exception error)
        {
            Set(state, error, null);
        }

        internal void Set(
            ControlWriteState state,
            Exception error,
            string failureMessage)
        {
            if (disposed)
            {
                return;
            }

            pendingTimer.Stop();
            successTimer.Stop();
            pendingIsCalm = false;
            State = state;
            if (state == ControlWriteState.Idle)
            {
                ApplyIdle();
                return;
            }

            stateText.Visibility = Visibility.Visible;
            valueControl.FontWeight = FontWeights.SemiBold;

            if (state == ControlWriteState.Pending)
            {
                valueControl.Foreground = Theme.AccentTextBrush();
                stateText.Foreground = Theme.AccentTextBrush();
                stateText.Text = Localizer.Get("writing_device");
                stateText.ToolTip = null;
                if (animationsEnabled())
                {
                    pendingTimer.Start();
                }
                else
                {
                    ApplyCalmPending();
                }
                return;
            }

            if (state == ControlWriteState.Failed)
            {
                var message = string.IsNullOrWhiteSpace(failureMessage)
                    ? Localizer.Get("control_update_failed")
                    : failureMessage;
                valueControl.Foreground = Theme.ErrorBrush();
                stateText.Foreground = Theme.ErrorBrush();
                stateText.Text = message;
                stateText.ToolTip = message;
                return;
            }

            if (state == ControlWriteState.Succeeded)
            {
                valueControl.Foreground = Theme.AccentTextBrush();
                stateText.Foreground = Theme.AccentTextBrush();
                stateText.Text = Localizer.Get("device_synced");
                stateText.ToolTip = null;
                successTimer.Start();
            }
        }

        internal void ApplyTheme()
        {
            if (disposed)
            {
                return;
            }

            var state = State;
            if (state == ControlWriteState.Idle)
            {
                ApplyIdle();
            }
            else if (state == ControlWriteState.Failed)
            {
                valueControl.Foreground = Theme.ErrorBrush();
                stateText.Foreground = Theme.ErrorBrush();
            }
            else
            {
                if (state == ControlWriteState.Pending && pendingIsCalm)
                {
                    valueControl.Foreground = Theme.TextBrush();
                    stateText.Foreground = Theme.MutedBrush();
                }
                else
                {
                    valueControl.Foreground = Theme.AccentTextBrush();
                    stateText.Foreground = Theme.AccentTextBrush();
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
            pendingTimer.Stop();
            pendingTimer.Tick -= OnPendingTimerTick;
            pendingTimer.Dispose();
            successTimer.Stop();
            successTimer.Tick -= OnSuccessTimerTick;
            successTimer.Dispose();
        }

        private void OnPendingTimerTick(object sender, EventArgs args)
        {
            pendingTimer.Stop();
            if (disposed || State != ControlWriteState.Pending)
            {
                return;
            }

            ApplyCalmPending();
        }

        private void OnSuccessTimerTick(object sender, EventArgs args)
        {
            successTimer.Stop();
            if (disposed || State != ControlWriteState.Succeeded)
            {
                return;
            }

            State = ControlWriteState.Idle;
            ApplyIdle();
        }

        private void ApplyIdle()
        {
            State = ControlWriteState.Idle;
            valueControl.Foreground = Theme.TextBrush();
            valueControl.FontWeight = FontWeights.SemiBold;
            stateText.Text = string.Empty;
            stateText.ToolTip = null;
            stateText.Foreground = Theme.MutedBrush();
            stateText.Visibility = Visibility.Hidden;
        }

        private void ApplyCalmPending()
        {
            pendingIsCalm = true;
            valueControl.Foreground = Theme.TextBrush();
            stateText.Foreground = Theme.MutedBrush();
        }
    }
}

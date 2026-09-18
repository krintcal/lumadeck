using System;

namespace LumaDeckApp
{
    internal enum BrightnessFeedbackState
    {
        Idle,
        Pending,
        Confirmed,
        Failed
    }

    internal sealed class BrightnessRetryRequest
    {
        internal long Generation { get; set; }
        internal int Value { get; set; }
    }

    internal sealed class BrightnessWriteResult
    {
        internal bool Accepted { get; set; }
        internal int VisibleValue { get; set; }
        internal BrightnessFeedbackState Feedback { get; set; }
        internal bool CanRetry { get; set; }
    }

    internal sealed class BrightnessControlState
    {
        private int minimum;
        private int maximum;

        internal BrightnessControlState(int confirmedValue, int minimum, int maximum)
        {
            if (minimum > maximum)
            {
                throw new ArgumentException("Brightness minimum cannot exceed maximum.");
            }

            this.minimum = minimum;
            this.maximum = maximum;
            ConfirmedValue = Clamp(confirmedValue);
            TargetValue = ConfirmedValue;
            Feedback = BrightnessFeedbackState.Idle;
        }

        internal int TargetValue { get; private set; }
        internal int ConfirmedValue { get; private set; }
        internal int Minimum { get { return minimum; } }
        internal int Maximum { get { return maximum; } }
        internal int? QueuedValue { get; private set; }
        internal int? FailedValue { get; private set; }
        internal long Generation { get; private set; }
        internal BrightnessFeedbackState Feedback { get; private set; }

        internal long Request(int value)
        {
            TargetValue = Clamp(value);
            QueuedValue = TargetValue;
            FailedValue = null;
            Generation++;
            Feedback = BrightnessFeedbackState.Idle;
            return Generation;
        }

        internal bool MarkPending(long generation)
        {
            if (generation != Generation || !QueuedValue.HasValue)
            {
                return false;
            }

            Feedback = BrightnessFeedbackState.Pending;
            return true;
        }

        internal BrightnessWriteResult Complete(long generation, int value, Exception error)
        {
            if (generation != Generation || !QueuedValue.HasValue)
            {
                return CreateResult(false, ConfirmedValue, BrightnessFeedbackState.Idle, false);
            }

            var completedValue = Clamp(value);
            QueuedValue = null;

            if (error is OperationCanceledException)
            {
                TargetValue = ConfirmedValue;
                FailedValue = null;
                Feedback = BrightnessFeedbackState.Idle;
                return CreateResult(true, ConfirmedValue, Feedback, false);
            }

            if (error != null)
            {
                TargetValue = ConfirmedValue;
                FailedValue = completedValue;
                Feedback = BrightnessFeedbackState.Failed;
                return CreateResult(true, ConfirmedValue, Feedback, true);
            }

            ConfirmedValue = completedValue;
            TargetValue = completedValue;
            FailedValue = null;
            Feedback = BrightnessFeedbackState.Confirmed;
            return CreateResult(true, completedValue, Feedback, false);
        }

        internal bool AcceptSnapshot(int confirmedValue, bool isInteracting)
        {
            return AcceptSnapshot(
                confirmedValue,
                minimum,
                maximum,
                isInteracting);
        }

        internal bool AcceptSnapshot(
            int confirmedValue,
            int snapshotMinimum,
            int snapshotMaximum,
            bool isInteracting)
        {
            if (isInteracting || QueuedValue.HasValue || FailedValue.HasValue)
            {
                return false;
            }

            NormalizeRange(ref snapshotMinimum, ref snapshotMaximum);
            minimum = snapshotMinimum;
            maximum = snapshotMaximum;
            ConfirmedValue = Clamp(confirmedValue);
            TargetValue = ConfirmedValue;
            FailedValue = null;
            Feedback = BrightnessFeedbackState.Confirmed;
            return true;
        }

        internal BrightnessRetryRequest Retry()
        {
            if (!FailedValue.HasValue)
            {
                throw new InvalidOperationException("There is no failed brightness value to retry.");
            }

            var value = FailedValue.Value;
            var generation = Request(value);
            return new BrightnessRetryRequest
            {
                Generation = generation,
                Value = value
            };
        }

        internal int Restore()
        {
            Generation++;
            TargetValue = ConfirmedValue;
            QueuedValue = null;
            FailedValue = null;
            Feedback = BrightnessFeedbackState.Idle;
            return ConfirmedValue;
        }

        private int Clamp(int value)
        {
            if (value < minimum)
            {
                return minimum;
            }
            if (value > maximum)
            {
                return maximum;
            }
            return value;
        }

        private static void NormalizeRange(ref int minimum, ref int maximum)
        {
            if (maximum < minimum)
            {
                minimum = 0;
                maximum = 100;
            }
        }

        private static BrightnessWriteResult CreateResult(
            bool accepted,
            int visibleValue,
            BrightnessFeedbackState feedback,
            bool canRetry)
        {
            return new BrightnessWriteResult
            {
                Accepted = accepted,
                VisibleValue = visibleValue,
                Feedback = feedback,
                CanRetry = canRetry
            };
        }
    }
}

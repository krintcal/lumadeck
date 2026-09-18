using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;

namespace LumaDeckApp
{
    internal static class MonitorSnapshotIdentity
    {
        private static long lastAssigned;
        private static int exhausted;

        internal static long Next()
        {
            if (Interlocked.CompareExchange(
                ref exhausted, 0, 0) != 0)
            {
                throw new InvalidOperationException(
                    "Monitor snapshot identity space is exhausted.");
            }

            var identity = Interlocked.Increment(ref lastAssigned);
            if (identity <= 0)
            {
                Interlocked.Exchange(ref exhausted, 1);
                throw new InvalidOperationException(
                    "Monitor snapshot identity space is exhausted.");
            }

            if (Interlocked.CompareExchange(
                ref exhausted, 0, 0) != 0)
            {
                throw new InvalidOperationException(
                    "Monitor snapshot identity space is exhausted.");
            }

            return identity;
        }
    }

    internal sealed class MonitorSnapshot
    {
        private readonly List<MonitorInfo> monitors;
        private readonly List<MonitorInterop.DisplayInventoryItem> inventory;

        internal MonitorSnapshot(
            List<MonitorInfo> monitors,
            List<MonitorInterop.DisplayInventoryItem> inventory,
            DateTime capturedAt)
            : this(
                monitors,
                inventory,
                capturedAt,
                MonitorSnapshotIdentity.Next())
        {
        }

        internal MonitorSnapshot(
            List<MonitorInfo> monitors,
            List<MonitorInterop.DisplayInventoryItem> inventory,
            DateTime capturedAt,
            long reconciliationNamespace)
        {
            if (reconciliationNamespace <= 0)
            {
                throw new ArgumentOutOfRangeException(
                    "reconciliationNamespace");
            }

            this.monitors = CopyMonitors(monitors);
            this.inventory = CopyInventory(inventory);
            CapturedAt = capturedAt;
            ReconciliationNamespace = reconciliationNamespace;
        }

        internal List<MonitorInfo> Monitors
        {
            get { return CopyMonitors(monitors); }
        }

        internal List<MonitorInterop.DisplayInventoryItem> Inventory
        {
            get { return CopyInventory(inventory); }
        }

        internal DateTime CapturedAt { get; private set; }

        internal long ReconciliationNamespace
        {
            get;
            private set;
        }

        private static List<MonitorInfo> CopyMonitors(IEnumerable<MonitorInfo> source)
        {
            var copies = new List<MonitorInfo>();
            if (source == null)
            {
                return copies;
            }

            foreach (var monitor in source)
            {
                copies.Add(CopyMonitor(monitor));
            }

            return copies;
        }

        private static MonitorInfo CopyMonitor(MonitorInfo monitor)
        {
            if (monitor == null)
            {
                return null;
            }

            return new MonitorInfo
            {
                Id = monitor.Id,
                Name = monitor.Name,
                Source = monitor.Source,
                Controller = monitor.Controller,
                PhysicalMonitorOrdinal = monitor.PhysicalMonitorOrdinal,
                CanControl = monitor.CanControl,
                Brightness = monitor.Brightness,
                MinBrightness = monitor.MinBrightness,
                MaxBrightness = monitor.MaxBrightness,
                Contrast = monitor.Contrast,
                MinContrast = monitor.MinContrast,
                MaxContrast = monitor.MaxContrast,
                InputSource = monitor.InputSource,
                InputSourceSupported = monitor.InputSourceSupported,
                SupportedInputSources =
                    CopyInputSources(
                        monitor.SupportedInputSources)
            };
        }

        private static IList<int> CopyInputSources(
            IEnumerable<int> source)
        {
            var copy = source == null
                ? new List<int>()
                : new List<int>(source);
            return copy.AsReadOnly();
        }

        private static List<MonitorInterop.DisplayInventoryItem> CopyInventory(
            IEnumerable<MonitorInterop.DisplayInventoryItem> source)
        {
            var copies = new List<MonitorInterop.DisplayInventoryItem>();
            if (source == null)
            {
                return copies;
            }

            foreach (var item in source)
            {
                copies.Add(CopyInventoryItem(item));
            }

            return copies;
        }

        private static MonitorInterop.DisplayInventoryItem CopyInventoryItem(MonitorInterop.DisplayInventoryItem item)
        {
            if (item == null)
            {
                return null;
            }

            return new MonitorInterop.DisplayInventoryItem
            {
                DeviceName = item.DeviceName,
                Description = item.Description,
                IsPrimary = item.IsPrimary
            };
        }
    }

    internal sealed class MonitorSnapshotResult
    {
        private MonitorSnapshotResult(MonitorSnapshot snapshot, bool timedOut, Exception error, bool hasCachedSnapshot, long generation)
        {
            Snapshot = snapshot;
            TimedOut = timedOut;
            Error = error;
            HasCachedSnapshot = hasCachedSnapshot;
            Generation = generation;
        }

        internal MonitorSnapshot Snapshot { get; private set; }
        internal bool TimedOut { get; private set; }
        internal Exception Error { get; private set; }
        internal bool HasCachedSnapshot { get; private set; }
        internal long Generation { get; private set; }

        internal static MonitorSnapshotResult Succeeded(MonitorSnapshot snapshot)
        {
            return Succeeded(snapshot, 0);
        }

        internal static MonitorSnapshotResult Succeeded(
            MonitorSnapshot snapshot,
            long generation)
        {
            return new MonitorSnapshotResult(
                snapshot, false, null, false, generation);
        }

        internal static MonitorSnapshotResult TimedOutWith(MonitorSnapshot cachedSnapshot)
        {
            return TimedOutWith(cachedSnapshot, 0);
        }

        internal static MonitorSnapshotResult TimedOutWith(
            MonitorSnapshot cachedSnapshot,
            long generation)
        {
            return new MonitorSnapshotResult(
                cachedSnapshot, true, null,
                cachedSnapshot != null, generation);
        }

        internal static MonitorSnapshotResult Failed(Exception error, MonitorSnapshot cachedSnapshot)
        {
            return Failed(error, cachedSnapshot, 0);
        }

        internal static MonitorSnapshotResult Failed(
            Exception error,
            MonitorSnapshot cachedSnapshot,
            long generation)
        {
            return new MonitorSnapshotResult(
                cachedSnapshot, false, error,
                cachedSnapshot != null, generation);
        }
    }

    internal sealed class MonitorSnapshotAvailableEventArgs : EventArgs
    {
        internal MonitorSnapshotAvailableEventArgs(
            long generation,
            MonitorSnapshot snapshot)
        {
            if (snapshot == null)
            {
                throw new ArgumentNullException("snapshot");
            }

            Generation = generation;
            Snapshot = snapshot;
        }

        internal long Generation { get; private set; }
        internal MonitorSnapshot Snapshot { get; private set; }
    }

    internal sealed class MonitorSnapshotService
    {
        private readonly object gate = new object();
        private readonly Func<MonitorSnapshot> enumerate;
        private readonly MonitorDiscoveryCoordinator coordinator;
        private readonly SemaphoreSlim legacySlots = new SemaphoreSlim(2, 2);
        private readonly TimeSpan timeout;
        private Task<MonitorSnapshotResult> activeRefresh;
        private MonitorSnapshot lastSuccessfulSnapshot;
        private long lastSuccessfulGeneration;
        private long latestGeneration;

        internal MonitorSnapshotService()
            : this(new MonitorDiscoveryCoordinator(), TimeSpan.FromSeconds(4))
        {
        }

        internal MonitorSnapshotService(Func<MonitorSnapshot> enumerate, TimeSpan timeout)
        {
            if (enumerate == null)
            {
                throw new ArgumentNullException("enumerate");
            }

            if (timeout <= TimeSpan.Zero)
            {
                throw new ArgumentOutOfRangeException("timeout");
            }

            this.enumerate = enumerate;
            this.timeout = timeout;
        }

        internal MonitorSnapshotService(
            MonitorDiscoveryCoordinator coordinator,
            TimeSpan timeout)
        {
            if (coordinator == null)
            {
                throw new ArgumentNullException("coordinator");
            }
            if (timeout <= TimeSpan.Zero)
            {
                throw new ArgumentOutOfRangeException("timeout");
            }

            this.coordinator = coordinator;
            this.timeout = timeout;
        }

        internal event EventHandler<MonitorSnapshotAvailableEventArgs>
            SnapshotImproved;

        internal MonitorSnapshot LastSuccessfulSnapshot
        {
            get
            {
                lock (gate)
                {
                    return lastSuccessfulSnapshot;
                }
            }
        }

        internal long LastSuccessfulGeneration
        {
            get
            {
                lock (gate)
                {
                    return lastSuccessfulGeneration;
                }
            }
        }

        internal Task<MonitorSnapshotResult> RefreshAsync()
        {
            lock (gate)
            {
                if (activeRefresh != null && activeRefresh.IsCompleted)
                {
                    activeRefresh = null;
                }

                if (activeRefresh == null)
                {
                    var generation = ++latestGeneration;
                    var started = coordinator == null
                        ? RefreshLegacyAsync(generation)
                        : RefreshPrimaryAsync(generation);
                    activeRefresh = started;
                    started.ContinueWith(delegate(Task<MonitorSnapshotResult> completed)
                    {
                        CompleteRefresh(generation, completed);
                    }, CancellationToken.None,
                        TaskContinuationOptions.ExecuteSynchronously, TaskScheduler.Default);
                    return started;
                }

                return activeRefresh;
            }
        }

        private async Task<MonitorSnapshotResult> RefreshPrimaryAsync(
            long generation)
        {
            var session = coordinator.BeginPrimary(generation);
            var first = await session.FirstUsefulAsync(timeout)
                .ConfigureAwait(false);
            if (first.TimedOut)
            {
                ObserveLateCompletion(session, null);
                return MonitorSnapshotResult.TimedOutWith(
                    LastSuccessfulSnapshot,
                    generation);
            }
            if (first.Error != null)
            {
                return MonitorSnapshotResult.Failed(
                    first.Error,
                    LastSuccessfulSnapshot,
                    generation);
            }

            ObserveLateCompletion(session, first.Snapshot);
            return first;
        }

        private async Task<MonitorSnapshotResult> RefreshLegacyAsync(
            long generation)
        {
            var enumeration = legacySlots.WaitAsync().ContinueWith(
                delegate(Task acquired)
                {
                    try
                    {
                        return enumerate();
                    }
                    finally
                    {
                        legacySlots.Release();
                    }
                },
                CancellationToken.None,
                TaskContinuationOptions.None,
                TaskScheduler.Default);
            ObserveLegacyCompletion(generation, enumeration);
            var completed = await Task.WhenAny(
                enumeration,
                Task.Delay(timeout)).ConfigureAwait(false);
            if (!object.ReferenceEquals(completed, enumeration))
            {
                return MonitorSnapshotResult.TimedOutWith(
                    LastSuccessfulSnapshot,
                    generation);
            }

            try
            {
                return MonitorSnapshotResult.Succeeded(
                    await enumeration.ConfigureAwait(false),
                    generation);
            }
            catch (Exception ex)
            {
                return MonitorSnapshotResult.Failed(
                    ex,
                    LastSuccessfulSnapshot,
                    generation);
            }
        }

        private void CompleteRefresh(
            long generation,
            Task<MonitorSnapshotResult> completed)
        {
            lock (gate)
            {
                if (completed.IsFaulted)
                {
                    GC.KeepAlive(completed.Exception);
                }
                else if (completed.Status == TaskStatus.RanToCompletion &&
                    completed.Result != null &&
                    !completed.Result.TimedOut &&
                    completed.Result.Error == null &&
                    completed.Result.Snapshot != null &&
                    generation >= lastSuccessfulGeneration)
                {
                    lastSuccessfulSnapshot = completed.Result.Snapshot;
                    lastSuccessfulGeneration = generation;
                }

                if (object.ReferenceEquals(activeRefresh, completed))
                {
                    activeRefresh = null;
                }
            }
        }

        private void ObserveLateCompletion(
            PrimaryDiscoverySession session,
            MonitorSnapshot firstSnapshot)
        {
            session.CompleteSnapshotAsync().ContinueWith(
                delegate(Task<MonitorSnapshot> completed)
                {
                    if (completed.IsFaulted)
                    {
                        GC.KeepAlive(completed.Exception);
                        return;
                    }
                    if (completed.Status != TaskStatus.RanToCompletion ||
                        completed.Result == null ||
                        completed.Result.Monitors.Count == 0 ||
                        (firstSnapshot != null &&
                            completed.Result.Monitors.Count <=
                            firstSnapshot.Monitors.Count))
                    {
                        return;
                    }

                    PublishImprovement(
                        session.Generation,
                        completed.Result);
                },
                CancellationToken.None,
                TaskContinuationOptions.ExecuteSynchronously,
                TaskScheduler.Default);
        }

        private void ObserveLegacyCompletion(
            long generation,
            Task<MonitorSnapshot> enumeration)
        {
            enumeration.ContinueWith(delegate(Task<MonitorSnapshot> completed)
            {
                if (completed.IsFaulted)
                {
                    GC.KeepAlive(completed.Exception);
                    return;
                }
                if (completed.Status != TaskStatus.RanToCompletion ||
                    completed.Result == null)
                {
                    return;
                }

                lock (gate)
                {
                    if (generation != latestGeneration ||
                        generation < lastSuccessfulGeneration)
                    {
                        return;
                    }

                    lastSuccessfulSnapshot = completed.Result;
                    lastSuccessfulGeneration = generation;
                }
            }, CancellationToken.None,
                TaskContinuationOptions.ExecuteSynchronously,
                TaskScheduler.Default);
        }

        private void PublishImprovement(
            long generation,
            MonitorSnapshot snapshot)
        {
            EventHandler<MonitorSnapshotAvailableEventArgs> handler;
            lock (gate)
            {
                if (generation != latestGeneration ||
                    generation < lastSuccessfulGeneration)
                {
                    return;
                }

                lastSuccessfulSnapshot = snapshot;
                lastSuccessfulGeneration = generation;
                handler = SnapshotImproved;
            }

            if (handler != null)
            {
                handler(
                    this,
                    new MonitorSnapshotAvailableEventArgs(
                        generation,
                        snapshot));
            }
        }
    }
}

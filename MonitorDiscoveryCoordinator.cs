using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;

namespace LumaDeckApp
{
    internal sealed class PrimaryDiscoveryLaneResult
    {
        internal string Lane { get; set; }
        internal IList<MonitorInfo> Monitors { get; set; }
        internal Exception Error { get; set; }
        internal DateTime CompletedAt { get; set; }
    }

    internal sealed class PrimaryDiscoverySession
    {
        private readonly long reconciliationNamespace;

        internal PrimaryDiscoverySession(
            long generation,
            Task<PrimaryDiscoveryLaneResult> external,
            Task<PrimaryDiscoveryLaneResult> internalLane,
            IList<MonitorInterop.DisplayInventoryItem> inventory)
        {
            reconciliationNamespace = MonitorSnapshotIdentity.Next();
            Generation = generation;
            External = external;
            Internal = internalLane;
            Inventory = inventory == null
                ? new List<MonitorInterop.DisplayInventoryItem>().AsReadOnly()
                : new List<MonitorInterop.DisplayInventoryItem>(inventory).AsReadOnly();
        }

        internal long Generation { get; private set; }
        internal Task<PrimaryDiscoveryLaneResult> External { get; private set; }
        internal Task<PrimaryDiscoveryLaneResult> Internal { get; private set; }
        internal IList<MonitorInterop.DisplayInventoryItem> Inventory { get; private set; }

        internal async Task<MonitorSnapshotResult> FirstUsefulAsync(TimeSpan timeout)
        {
            if (timeout <= TimeSpan.Zero)
            {
                throw new ArgumentOutOfRangeException("timeout");
            }

            var remaining = new List<Task<PrimaryDiscoveryLaneResult>>
            {
                External,
                Internal
            };
            var completedLanes = new List<PrimaryDiscoveryLaneResult>();
            var timeoutTask = Task.Delay(timeout);

            while (remaining.Count > 0)
            {
                var candidates = remaining.Cast<Task>()
                    .Concat(new[] { timeoutTask })
                    .ToArray();
                var completed = await Task.WhenAny(candidates)
                    .ConfigureAwait(false);
                if (object.ReferenceEquals(completed, timeoutTask))
                {
                    return MonitorSnapshotResult.TimedOutWith(
                        null,
                        Generation);
                }

                var laneTask = (Task<PrimaryDiscoveryLaneResult>)completed;
                remaining.Remove(laneTask);
                var lane = await laneTask.ConfigureAwait(false);
                completedLanes.Add(lane);
                if (HasUsefulMonitors(lane))
                {
                    return MonitorSnapshotResult.Succeeded(
                        CreateSnapshot(lane.Monitors),
                        Generation);
                }
            }

            var error = completedLanes
                .Where(delegate(PrimaryDiscoveryLaneResult lane)
                {
                    return lane != null && lane.Error != null;
                })
                .Select(delegate(PrimaryDiscoveryLaneResult lane)
                {
                    return lane.Error;
                })
                .FirstOrDefault();
            if (error != null)
            {
                return MonitorSnapshotResult.Failed(
                    error,
                    null,
                    Generation);
            }

            return MonitorSnapshotResult.Succeeded(
                CreateSnapshot(new List<MonitorInfo>()),
                Generation);
        }

        internal async Task<MonitorSnapshot> CompleteSnapshotAsync()
        {
            var lanes = await Task.WhenAll(External, Internal)
                .ConfigureAwait(false);
            var monitors = new List<MonitorInfo>();
            foreach (var lane in lanes)
            {
                if (lane != null && lane.Monitors != null)
                {
                    monitors.AddRange(lane.Monitors.Where(
                        delegate(MonitorInfo monitor) { return monitor != null; }));
                }
            }

            return CreateSnapshot(monitors);
        }

        private MonitorSnapshot CreateSnapshot(IEnumerable<MonitorInfo> monitors)
        {
            return new MonitorSnapshot(
                monitors == null
                    ? new List<MonitorInfo>()
                    : monitors.ToList(),
                Inventory.ToList(),
                DateTime.UtcNow,
                reconciliationNamespace);
        }

        private static bool HasUsefulMonitors(PrimaryDiscoveryLaneResult lane)
        {
            return lane != null &&
                lane.Error == null &&
                lane.Monitors != null &&
                lane.Monitors.Any(delegate(MonitorInfo monitor)
                {
                    return monitor != null;
                });
        }
    }

    internal sealed class MonitorDiscoveryCoordinator
    {
        private const int MaximumWorkersPerLane = 2;
        private readonly Func<IList<MonitorInterop.DisplayInventoryItem>> readInventory;
        private readonly Func<IList<MonitorInfo>> readExternal;
        private readonly Func<IList<MonitorInfo>> readInternal;
        private readonly Func<Exception, bool> isUnsupportedWmi;
        private readonly SemaphoreSlim externalSlots =
            new SemaphoreSlim(MaximumWorkersPerLane, MaximumWorkersPerLane);
        private readonly SemaphoreSlim internalSlots =
            new SemaphoreSlim(MaximumWorkersPerLane, MaximumWorkersPerLane);
        private int internalUnsupported;

        internal MonitorDiscoveryCoordinator()
            : this(
                MonitorInterop.GetDisplayInventory,
                MonitorService.GetPrimaryExternalMonitors,
                MonitorService.GetPrimaryInternalMonitors,
                MonitorService.IsUnsupportedWmi)
        {
        }

        internal MonitorDiscoveryCoordinator(
            Func<IList<MonitorInterop.DisplayInventoryItem>> readInventory,
            Func<IList<MonitorInfo>> readExternal,
            Func<IList<MonitorInfo>> readInternal,
            Func<Exception, bool> isUnsupportedWmi)
        {
            if (readInventory == null)
            {
                throw new ArgumentNullException("readInventory");
            }
            if (readExternal == null)
            {
                throw new ArgumentNullException("readExternal");
            }
            if (readInternal == null)
            {
                throw new ArgumentNullException("readInternal");
            }
            if (isUnsupportedWmi == null)
            {
                throw new ArgumentNullException("isUnsupportedWmi");
            }

            this.readInventory = readInventory;
            this.readExternal = readExternal;
            this.readInternal = readInternal;
            this.isUnsupportedWmi = isUnsupportedWmi;
        }

        internal PrimaryDiscoverySession BeginPrimary(long generation)
        {
            IList<MonitorInterop.DisplayInventoryItem> inventory;
            try
            {
                inventory = readInventory() ??
                    new List<MonitorInterop.DisplayInventoryItem>();
            }
            catch
            {
                inventory = new List<MonitorInterop.DisplayInventoryItem>();
            }

            return new PrimaryDiscoverySession(
                generation,
                StartLane("External", readExternal, externalSlots, false),
                StartLane("Internal", readInternal, internalSlots, true),
                inventory);
        }

        private Task<PrimaryDiscoveryLaneResult> StartLane(
            string lane,
            Func<IList<MonitorInfo>> read,
            SemaphoreSlim slots,
            bool cacheUnsupported)
        {
            if (cacheUnsupported &&
                Interlocked.CompareExchange(ref internalUnsupported, 0, 0) != 0)
            {
                return Task.FromResult(CompletedLane(
                    lane,
                    new List<MonitorInfo>(),
                    null));
            }

            return slots.WaitAsync().ContinueWith(
                delegate(Task acquired)
                {
                    try
                    {
                        if (cacheUnsupported &&
                            Interlocked.CompareExchange(
                                ref internalUnsupported, 0, 0) != 0)
                        {
                            return CompletedLane(
                                lane,
                                new List<MonitorInfo>(),
                                null);
                        }

                        try
                        {
                            return CompletedLane(
                                lane,
                                read() ?? new List<MonitorInfo>(),
                                null);
                        }
                        catch (Exception ex)
                        {
                            if (cacheUnsupported && isUnsupportedWmi(ex))
                            {
                                Interlocked.Exchange(
                                    ref internalUnsupported, 1);
                                return CompletedLane(
                                    lane,
                                    new List<MonitorInfo>(),
                                    null);
                            }

                            return CompletedLane(
                                lane,
                                new List<MonitorInfo>(),
                                ex);
                        }
                    }
                    finally
                    {
                        slots.Release();
                    }
                },
                CancellationToken.None,
                TaskContinuationOptions.None,
                TaskScheduler.Default);
        }

        private static PrimaryDiscoveryLaneResult CompletedLane(
            string lane,
            IList<MonitorInfo> monitors,
            Exception error)
        {
            return new PrimaryDiscoveryLaneResult
            {
                Lane = lane,
                Monitors = monitors,
                Error = error,
                CompletedAt = DateTime.UtcNow
            };
        }
    }
}

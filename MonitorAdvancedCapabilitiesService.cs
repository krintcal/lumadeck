using System;
using System.Collections.Generic;
using System.Threading;
using System.Threading.Tasks;

namespace LumaDeckApp
{
    internal sealed class MonitorAdvancedCapabilitiesService
    {
        private const int MaximumReadersPerDevice = 2;
        private readonly object gate = new object();
        private readonly Func<MonitorInfo, MonitorAdvancedState> read;
        private readonly Dictionary<string, DeviceState> devices =
            new Dictionary<string, DeviceState>(
                StringComparer.OrdinalIgnoreCase);

        internal MonitorAdvancedCapabilitiesService()
            : this(MonitorService.ReadAdvancedControls)
        {
        }

        internal MonitorAdvancedCapabilitiesService(
            Func<MonitorInfo, MonitorAdvancedState> read)
        {
            if (read == null)
            {
                throw new ArgumentNullException("read");
            }

            this.read = read;
        }

        internal Task<MonitorAdvancedResult> LoadAsync(
            MonitorInfo target,
            long generation)
        {
            if (target == null)
            {
                throw new ArgumentNullException("target");
            }

            var deviceKey = MonitorDeviceIdentity.CreateStableKey(target);
            InFlightEntry start = null;
            Task<MonitorAdvancedState> shared;
            lock (gate)
            {
                var device = GetDevice(deviceKey);
                if (device.Cache != null)
                {
                    return Task.FromResult(Success(
                        deviceKey,
                        generation,
                        device.Cache));
                }

                if (device.Current == null)
                {
                    device.Current = new InFlightEntry(
                        CopyTarget(target),
                        device.Version);
                    if (device.ActiveReaders < MaximumReadersPerDevice)
                    {
                        device.ActiveReaders += 1;
                        device.Current.Started = true;
                        start = device.Current;
                    }
                    else
                    {
                        device.Pending = device.Current;
                    }
                }

                shared = device.Current.Completion.Task;
            }

            if (start != null)
            {
                StartRead(deviceKey, start);
            }

            return Project(shared, deviceKey, generation);
        }

        internal void Invalidate(string deviceKey)
        {
            if (string.IsNullOrWhiteSpace(deviceKey))
            {
                return;
            }

            InFlightEntry retired;
            lock (gate)
            {
                var device = GetDevice(deviceKey);
                device.Cache = null;
                device.Version += 1;
                retired = RetireCurrent(device);
            }

            CompleteRetired(retired);
        }

        internal void InvalidateAll()
        {
            var retired = new List<InFlightEntry>();
            lock (gate)
            {
                foreach (var device in devices.Values)
                {
                    device.Cache = null;
                    device.Version += 1;
                    var entry = RetireCurrent(device);
                    if (entry != null)
                    {
                        retired.Add(entry);
                    }
                }
            }

            foreach (var entry in retired)
            {
                CompleteRetired(entry);
            }
        }

        private DeviceState GetDevice(string deviceKey)
        {
            DeviceState device;
            if (!devices.TryGetValue(deviceKey, out device))
            {
                device = new DeviceState();
                devices.Add(deviceKey, device);
            }

            return device;
        }

        private static InFlightEntry RetireCurrent(DeviceState device)
        {
            var retired = device.Current;
            if (retired == null)
            {
                return null;
            }

            retired.Retired = true;
            device.Current = null;
            if (object.ReferenceEquals(device.Pending, retired))
            {
                device.Pending = null;
            }

            return retired;
        }

        private static void CompleteRetired(InFlightEntry retired)
        {
            if (retired != null)
            {
                retired.Completion.TrySetException(
                    new InvalidOperationException(
                        "Advanced monitor read was invalidated."));
            }
        }

        private void StartRead(string deviceKey, InFlightEntry entry)
        {
            Task.Factory.StartNew(
                delegate { RunRead(deviceKey, entry); },
                CancellationToken.None,
                TaskCreationOptions.DenyChildAttach,
                TaskScheduler.Default);
        }

        private void RunRead(string deviceKey, InFlightEntry entry)
        {
            MonitorAdvancedState result = null;
            Exception error = null;
            try
            {
                result = CopyState(read(entry.Target));
            }
            catch (Exception ex)
            {
                error = ex;
            }

            var publish = false;
            InFlightEntry next = null;
            lock (gate)
            {
                var device = GetDevice(deviceKey);
                device.ActiveReaders = Math.Max(
                    0,
                    device.ActiveReaders - 1);

                if (!entry.Retired &&
                    object.ReferenceEquals(device.Current, entry))
                {
                    publish = true;
                    if (error == null && device.Version == entry.Version)
                    {
                        device.Cache = CopyState(result);
                    }
                }

                if (device.Pending != null &&
                    device.ActiveReaders < MaximumReadersPerDevice)
                {
                    next = device.Pending;
                    device.Pending = null;
                    device.ActiveReaders += 1;
                    next.Started = true;
                }
            }

            if (publish)
            {
                if (error == null)
                {
                    entry.Completion.TrySetResult(result);
                }
                else
                {
                    entry.Completion.TrySetException(error);
                }

                lock (gate)
                {
                    var device = GetDevice(deviceKey);
                    if (object.ReferenceEquals(device.Current, entry))
                    {
                        device.Current = null;
                    }
                }
            }

            if (next != null)
            {
                StartRead(deviceKey, next);
            }
        }

        private static Task<MonitorAdvancedResult> Project(
            Task<MonitorAdvancedState> task,
            string deviceKey,
            long generation)
        {
            return task.ContinueWith(
                delegate(Task<MonitorAdvancedState> completed)
                {
                    if (completed.Status == TaskStatus.RanToCompletion)
                    {
                        return Success(
                            deviceKey,
                            generation,
                            completed.Result);
                    }

                    Exception error = completed.Exception;
                    var aggregate = error as AggregateException;
                    if (aggregate != null)
                    {
                        error = aggregate.Flatten().InnerExceptions.Count == 1
                            ? aggregate.Flatten().InnerExceptions[0]
                            : aggregate.Flatten();
                    }

                    return new MonitorAdvancedResult
                    {
                        DeviceKey = deviceKey,
                        Generation = generation,
                        State = null,
                        Error = error ?? new InvalidOperationException(
                            "Advanced monitor read did not complete.")
                    };
                },
                CancellationToken.None,
                TaskContinuationOptions.ExecuteSynchronously,
                TaskScheduler.Default);
        }

        private static MonitorAdvancedResult Success(
            string deviceKey,
            long generation,
            MonitorAdvancedState state)
        {
            return new MonitorAdvancedResult
            {
                DeviceKey = deviceKey,
                Generation = generation,
                State = CopyState(state),
                Error = null
            };
        }

        private static MonitorAdvancedState CopyState(
            MonitorAdvancedState state)
        {
            state = state ?? new MonitorAdvancedState();
            return new MonitorAdvancedState
            {
                Contrast = state.Contrast,
                MinContrast = state.MinContrast,
                MaxContrast = state.MaxContrast,
                InputSource = state.InputSource,
                InputSourceSupported = state.InputSourceSupported,
                SupportedInputSources = new List<int>(
                    state.SupportedInputSources ?? new int[0])
                    .AsReadOnly()
            };
        }

        private static MonitorInfo CopyTarget(MonitorInfo target)
        {
            return new MonitorInfo
            {
                Id = target.Id,
                Name = target.Name,
                Source = target.Source,
                Controller = target.Controller,
                PhysicalMonitorOrdinal = target.PhysicalMonitorOrdinal,
                CanControl = target.CanControl,
                Brightness = target.Brightness,
                MinBrightness = target.MinBrightness,
                MaxBrightness = target.MaxBrightness,
                Contrast = target.Contrast,
                MinContrast = target.MinContrast,
                MaxContrast = target.MaxContrast,
                InputSource = target.InputSource,
                InputSourceSupported = target.InputSourceSupported,
                SupportedInputSources = new List<int>(
                    target.SupportedInputSources ?? new int[0])
                    .AsReadOnly()
            };
        }

        private sealed class DeviceState
        {
            internal MonitorAdvancedState Cache;
            internal InFlightEntry Current;
            internal InFlightEntry Pending;
            internal int ActiveReaders;
            internal long Version;
        }

        private sealed class InFlightEntry
        {
            internal InFlightEntry(MonitorInfo target, long version)
            {
                Target = target;
                Version = version;
                Completion = new TaskCompletionSource<MonitorAdvancedState>();
            }

            internal MonitorInfo Target { get; private set; }
            internal long Version { get; private set; }
            internal TaskCompletionSource<MonitorAdvancedState> Completion
            {
                get;
                private set;
            }
            internal bool Retired { get; set; }
            internal bool Started { get; set; }
        }
    }
}

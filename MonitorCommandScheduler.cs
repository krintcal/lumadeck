using System;
using System.Collections.Generic;
using System.Threading;
using System.Threading.Tasks;

namespace LumaDeckApp
{
    internal sealed class MonitorCommandSupersededException : OperationCanceledException
    {
        internal MonitorCommandSupersededException()
            : base("The pending monitor command was superseded by a newer command.")
        {
        }
    }

    internal enum MonitorControlKind
    {
        Brightness,
        Contrast,
        InputSource
    }

    internal sealed class MonitorCommandScheduler : IDisposable
    {
        private readonly object gate = new object();
        private readonly object callbackGate = new object();
        private readonly Dictionary<string, DeviceQueue> deviceQueues = new Dictionary<string, DeviceQueue>();
        [ThreadStatic]
        private static MonitorCommandScheduler executingCompletionScheduler;
        private long reconciliationNamespace;
        private bool disposed;

        internal long NextReconciliationNamespace()
        {
            return Interlocked.Increment(ref reconciliationNamespace);
        }

        internal void Queue(string deviceKey, MonitorControlKind kind, int value, Action<int> write, Action<int, Exception> completed)
        {
            if (deviceKey == null)
            {
                throw new ArgumentNullException("deviceKey");
            }

            if (write == null)
            {
                throw new ArgumentNullException("write");
            }

            DeviceQueue deviceQueue;
            PendingCommand supersededCommand = null;
            var startWorker = false;
            lock (gate)
            {
                if (disposed)
                {
                    return;
                }

                if (!deviceQueues.TryGetValue(deviceKey, out deviceQueue))
                {
                    deviceQueue = new DeviceQueue();
                    deviceQueues.Add(deviceKey, deviceQueue);
                }

                lock (deviceQueue.Gate)
                {
                    if (!deviceQueue.Pending.TryGetValue(kind, out supersededCommand))
                    {
                        deviceQueue.Order.Enqueue(kind);
                    }

                    deviceQueue.Pending[kind] = new PendingCommand(value, write, completed);
                    if (!deviceQueue.WorkerRunning)
                    {
                        deviceQueue.WorkerRunning = true;
                        startWorker = true;
                    }
                }
            }

            if (supersededCommand != null)
            {
                NotifyCompleted(supersededCommand, new MonitorCommandSupersededException());
            }

            if (startWorker)
            {
                Task.Factory.StartNew(delegate { ProcessQueue(deviceKey, deviceQueue); }, CancellationToken.None,
                    TaskCreationOptions.DenyChildAttach, TaskScheduler.Default);
            }
        }

        internal bool IsPending(string deviceKey, MonitorControlKind kind)
        {
            if (deviceKey == null)
            {
                throw new ArgumentNullException("deviceKey");
            }

            lock (gate)
            {
                DeviceQueue deviceQueue;
                if (!deviceQueues.TryGetValue(deviceKey, out deviceQueue))
                {
                    return false;
                }

                lock (deviceQueue.Gate)
                {
                    return deviceQueue.Pending.ContainsKey(kind);
                }
            }
        }

        public void Dispose()
        {
            List<DeviceQueue> queues;
            lock (gate)
            {
                if (disposed)
                {
                    return;
                }

                disposed = true;
                queues = new List<DeviceQueue>(deviceQueues.Values);
                foreach (var deviceQueue in queues)
                {
                    lock (deviceQueue.Gate)
                    {
                        deviceQueue.Order.Clear();
                        deviceQueue.Pending.Clear();
                    }
                }
            }

            foreach (var deviceQueue in queues)
            {
                lock (deviceQueue.ExecutionGate)
                {
                }
            }

            if (executingCompletionScheduler != this)
            {
                lock (callbackGate)
                {
                }
            }
        }

        private void ProcessQueue(string deviceKey, DeviceQueue deviceQueue)
        {
            while (true)
            {
                PendingCommand command;
                if (!TryTakeNextCommand(deviceKey, deviceQueue, out command))
                {
                    return;
                }

                Exception error = null;
                var wrote = false;
                lock (deviceQueue.ExecutionGate)
                {
                    if (CanStartWrite())
                    {
                        wrote = true;
                        try
                        {
                            command.Write(command.Value);
                        }
                        catch (Exception ex)
                        {
                            error = ex;
                        }
                    }
                }

                if (wrote)
                {
                    NotifyCompleted(command, error);
                }
            }
        }

        private bool TryTakeNextCommand(string deviceKey, DeviceQueue deviceQueue, out PendingCommand command)
        {
            lock (gate)
            {
                lock (deviceQueue.Gate)
                {
                    if (disposed || deviceQueue.Order.Count == 0)
                    {
                        deviceQueue.WorkerRunning = false;
                        DeviceQueue registeredQueue;
                        if (!disposed && deviceQueues.TryGetValue(deviceKey, out registeredQueue) &&
                            object.ReferenceEquals(registeredQueue, deviceQueue))
                        {
                            deviceQueues.Remove(deviceKey);
                        }

                        command = null;
                        return false;
                    }

                    var kind = deviceQueue.Order.Dequeue();
                    command = deviceQueue.Pending[kind];
                    deviceQueue.Pending.Remove(kind);
                    return true;
                }
            }
        }

        private bool CanStartWrite()
        {
            lock (gate)
            {
                return !disposed;
            }
        }

        private void NotifyCompleted(PendingCommand command, Exception error)
        {
            if (command.Completed == null)
            {
                return;
            }

            lock (callbackGate)
            {
                lock (gate)
                {
                    if (disposed)
                    {
                        return;
                    }
                }

                var previousScheduler = executingCompletionScheduler;
                executingCompletionScheduler = this;
                try
                {
                    command.Completed(command.Value, error);
                }
                catch
                {
                }
                finally
                {
                    executingCompletionScheduler = previousScheduler;
                }
            }
        }

        private sealed class DeviceQueue
        {
            internal readonly object Gate = new object();
            internal readonly object ExecutionGate = new object();
            internal readonly Queue<MonitorControlKind> Order = new Queue<MonitorControlKind>();
            internal readonly Dictionary<MonitorControlKind, PendingCommand> Pending =
                new Dictionary<MonitorControlKind, PendingCommand>();
            internal bool WorkerRunning;
        }

        private sealed class PendingCommand
        {
            internal readonly int Value;
            internal readonly Action<int> Write;
            internal readonly Action<int, Exception> Completed;

            internal PendingCommand(int value, Action<int> write, Action<int, Exception> completed)
            {
                Value = value;
                Write = write;
                Completed = completed;
            }
        }
    }
}

using System;
using System.Collections.Generic;
using System.Windows;

namespace LumaDeckApp
{
    internal enum ProductPage
    {
        Displays,
        QuickBrightness,
        Settings,
        About
    }

    internal enum AppCommandId
    {
        OpenPanel,
        RefreshDisplays,
        OpenSettings,
        OpenAbout,
        OpenDataLocation,
        ResetSettings,
        OpenLogs,
        CopyDiagnostics,
        Exit
    }

    internal interface IProductNavigator
    {
        void Show(ProductPage page);
    }

    internal interface IDisplayRefreshTarget
    {
        void RefreshDisplays();
    }

    internal interface IProductPage : IDisposable
    {
        ProductPage Id { get; }
        UIElement Element { get; }
        bool IsDirty { get; }
        void OnActivated();
        void Save();
        void Discard();
    }

    internal sealed class AppCommand
    {
        private readonly Func<bool> canExecute;

        internal AppCommand(
            AppCommandId id,
            string labelKey,
            Action execute,
            Func<bool> canExecute)
        {
            Id = id;
            LabelKey = labelKey;
            Execute = execute;
            this.canExecute = canExecute;
        }

        internal AppCommandId Id { get; private set; }
        internal string LabelKey { get; private set; }
        internal Action Execute { get; private set; }
        internal bool IsEnabled
        {
            get { return canExecute(); }
        }
    }

    internal sealed class AppCommandRegistry
    {
        private readonly Dictionary<AppCommandId, AppCommand> commands =
            new Dictionary<AppCommandId, AppCommand>();

        internal void Register(AppCommandId id, string labelKey, Action execute)
        {
            Register(id, labelKey, execute, delegate { return true; });
        }

        internal void Register(
            AppCommandId id,
            string labelKey,
            Action execute,
            Func<bool> canExecute)
        {
            if (string.IsNullOrWhiteSpace(labelKey))
            {
                throw new ArgumentException("Command label key must not be empty.", "labelKey");
            }

            if (execute == null)
            {
                throw new ArgumentNullException("execute");
            }

            if (canExecute == null)
            {
                throw new ArgumentNullException("canExecute");
            }

            if (commands.ContainsKey(id))
            {
                throw new InvalidOperationException("Command is already registered: " + id);
            }

            commands.Add(
                id, new AppCommand(id, labelKey, execute, canExecute));
        }

        internal AppCommand Get(AppCommandId id)
        {
            AppCommand command;
            if (!commands.TryGetValue(id, out command))
            {
                throw new InvalidOperationException("Command is not registered: " + id);
            }

            return command;
        }

        internal bool CanExecute(AppCommandId id)
        {
            return Get(id).IsEnabled;
        }

        internal bool IsRegistered(AppCommandId id)
        {
            return commands.ContainsKey(id);
        }

        internal bool Execute(AppCommandId id)
        {
            Exception error;
            return TryExecute(id, out error);
        }

        internal bool TryExecute(
            AppCommandId id,
            out Exception error)
        {
            error = null;
            try
            {
                var command = Get(id);
                if (!command.IsEnabled)
                {
                    return false;
                }

                command.Execute();
                return true;
            }
            catch (Exception ex)
            {
                error = ex;
                return false;
            }
        }
    }
}

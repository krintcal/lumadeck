using System;
using System.Reflection;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace LumaDeckApp
{
    internal sealed class AboutPage : UserControl, IProductPage
    {
        private readonly AppCommandRegistry commands;
        private readonly Action<Action> requestResetConfirmation;
        private readonly Grid pageRoot;
        private readonly TextBlock titleText;
        private readonly TextBlock versionText;
        private readonly TextBlock privacyText;
        private readonly TextBlock licenseText;
        private readonly TextBlock statusText;
        private readonly Button openLogsButton;
        private readonly Button copyDiagnosticsButton;
        private readonly Button openDataLocationButton;
        private readonly Button resetSettingsButton;
        private bool disposed;

        internal AboutPage(
            AppCommandRegistry commands,
            Func<bool> confirmReset)
            : this(
                commands,
                delegate(Action confirmed)
                {
                    if (confirmReset())
                    {
                        confirmed();
                    }
                })
        {
            if (confirmReset == null)
            {
                throw new ArgumentNullException("confirmReset");
            }
        }

        internal AboutPage(
            AppCommandRegistry commands,
            Action<Action> requestResetConfirmation)
        {
            if (commands == null)
            {
                throw new ArgumentNullException("commands");
            }
            if (requestResetConfirmation == null)
            {
                throw new ArgumentNullException(
                    "requestResetConfirmation");
            }

            this.commands = commands;
            this.requestResetConfirmation =
                requestResetConfirmation;
            ProductVersion = Assembly.GetExecutingAssembly()
                .GetName().Version.ToString();
            Background = Theme.BgBrush();
            pageRoot = new Grid
            {
                Background = Theme.BgBrush(),
                Margin = new Thickness(24, 20, 24, 20),
                MaxWidth = 640,
                HorizontalAlignment = HorizontalAlignment.Stretch
            };
            pageRoot.RowDefinitions.Add(
                new RowDefinition { Height = GridLength.Auto });
            pageRoot.RowDefinitions.Add(new RowDefinition());
            pageRoot.RowDefinitions.Add(
                new RowDefinition { Height = GridLength.Auto });

            var header = new StackPanel();
            var identity = new StackPanel
            {
                Orientation = Orientation.Horizontal
            };
            var productIcon = new Image
            {
                Source = AppIcons.LoadWindowIcon(),
                Width = 40,
                Height = 40,
                Margin = new Thickness(0, 0, 12, 0),
                Stretch = Stretch.Uniform,
                IsHitTestVisible = false,
                Focusable = false
            };
            AutomationProperties.SetName(productIcon, "LumaDeck");
            var identityCopy = new StackPanel
            {
                VerticalAlignment = VerticalAlignment.Center
            };
            titleText = new TextBlock
            {
                Text = "LumaDeck",
                FontSize = 22,
                FontWeight = FontWeights.SemiBold
            };
            versionText = new TextBlock
            {
                Text = Localizer.Format(
                    "about_version",
                    ProductVersion),
                FontSize = 12,
                Margin = new Thickness(0, 2, 0, 0)
            };
            identityCopy.Children.Add(titleText);
            identityCopy.Children.Add(versionText);
            identity.Children.Add(productIcon);
            identity.Children.Add(identityCopy);
            privacyText = new TextBlock
            {
                Text = Localizer.Get("about_local_data"),
                FontSize = 12,
                TextWrapping = TextWrapping.Wrap,
                MaxWidth = 520,
                HorizontalAlignment = HorizontalAlignment.Left,
                Margin = new Thickness(0, 16, 0, 0)
            };
            licenseText = new TextBlock
            {
                Text = Localizer.Get("about_license"),
                FontSize = 12,
                TextWrapping = TextWrapping.Wrap,
                Margin = new Thickness(0, 6, 0, 0)
            };
            header.Children.Add(identity);
            header.Children.Add(privacyText);
            header.Children.Add(licenseText);
            pageRoot.Children.Add(header);

            var support = new StackPanel
            {
                Margin = new Thickness(0, 20, 0, 0)
            };
            support.Children.Add(new Border
            {
                Height = 1,
                Background = Theme.BorderBrush(),
                Margin = new Thickness(0, 0, 0, 16)
            });
            support.Children.Add(
                Theme.BuildSectionTitle(Localizer.Get("diagnostics")));
            var supportDetail = Theme.BuildHelperText(
                Localizer.Get("settings_diagnostics_detail"));
            supportDetail.Margin = new Thickness(0, 3, 0, 12);
            support.Children.Add(supportDetail);

            var actions = new WrapPanel
            {
                HorizontalAlignment = HorizontalAlignment.Left,
                VerticalAlignment = VerticalAlignment.Top
            };
            openLogsButton = BuildAction(
                Localizer.Get("open_log"),
                AppCommandId.OpenLogs);
            KeyboardNavigation.SetTabIndex(openLogsButton, 0);
            openLogsButton.Margin = new Thickness(0, 0, 8, 8);
            copyDiagnosticsButton = BuildAction(
                Localizer.Get("copy_diagnostics"),
                AppCommandId.CopyDiagnostics);
            KeyboardNavigation.SetTabIndex(copyDiagnosticsButton, 1);
            openDataLocationButton = BuildAction(
                Localizer.Get("open_data_location"),
                AppCommandId.OpenDataLocation);
            KeyboardNavigation.SetTabIndex(openDataLocationButton, 2);
            resetSettingsButton = BuildAction(
                Localizer.Get("restore_defaults"),
                AppCommandId.ResetSettings);
            KeyboardNavigation.SetTabIndex(resetSettingsButton, 3);
            copyDiagnosticsButton.Margin = new Thickness(0, 0, 8, 8);
            openDataLocationButton.Margin = new Thickness(0, 0, 8, 8);
            actions.Children.Add(openLogsButton);
            actions.Children.Add(copyDiagnosticsButton);
            actions.Children.Add(openDataLocationButton);
            support.Children.Add(actions);

            var dangerSection = new StackPanel
            {
                Margin = new Thickness(0, 10, 0, 0)
            };
            dangerSection.Children.Add(new Border
            {
                Height = 1,
                Background = Theme.BorderBrush(),
                Margin = new Thickness(0, 0, 0, 14)
            });
            dangerSection.Children.Add(
                Theme.BuildSectionTitle(
                    Localizer.Get("restore_defaults")));
            var resetDetail = Theme.BuildHelperText(
                Localizer.Get("restore_defaults_detail"));
            resetDetail.Margin = new Thickness(0, 3, 0, 10);
            dangerSection.Children.Add(resetDetail);
            resetSettingsButton.Margin = new Thickness(0);
            resetSettingsButton.HorizontalAlignment =
                HorizontalAlignment.Left;
            dangerSection.Children.Add(resetSettingsButton);
            support.Children.Add(dangerSection);
            Grid.SetRow(support, 1);
            pageRoot.Children.Add(support);

            statusText = Theme.BuildInlineStatus(
                string.Empty,
                ThemeStatusKind.Information);
            statusText.Margin = new Thickness(0, 12, 0, 0);
            AutomationProperties.SetLiveSetting(
                statusText,
                AutomationLiveSetting.Polite);
            AutomationProperties.SetName(
                statusText,
                Localizer.Get("about_status"));
            Grid.SetRow(statusText, 2);
            pageRoot.Children.Add(statusText);

            Content = pageRoot;
            ApplyTheme();
        }

        public ProductPage Id { get { return ProductPage.About; } }
        public UIElement Element { get { return this; } }
        public bool IsDirty { get { return false; } }
        internal string ProductVersion { get; private set; }
        public void OnActivated() { }
        public void Save() { }
        public void Discard() { }

        public void Dispose()
        {
            if (disposed)
            {
                return;
            }

            disposed = true;
        }

        internal void ApplyTheme()
        {
            Background = Theme.BgBrush();
            pageRoot.Background = Theme.BgBrush();
            titleText.Foreground = Theme.TextBrush();
            versionText.Foreground = Theme.MutedBrush();
            privacyText.Foreground = Theme.MutedBrush();
            licenseText.Foreground = Theme.MutedBrush();
        }

        private Button BuildAction(string text, AppCommandId command)
        {
            var button = command == AppCommandId.ResetSettings
                ? Theme.BuildDangerButton(text)
                : Theme.BuildSecondaryButton(text);
            button.ClearValue(FrameworkElement.WidthProperty);
            button.MinWidth =
                command == AppCommandId.CopyDiagnostics
                    ? 144
                    : 104;
            button.Padding = new Thickness(14, 0, 14, 0);
            button.ToolTip = text;
            button.IsEnabled =
                commands.IsRegistered(command) &&
                commands.CanExecute(command);
            ToolTipService.SetShowOnDisabled(button, true);
            AutomationProperties.SetName(button, text);
            AutomationProperties.SetHelpText(button, text);
            button.FocusVisualStyle = Theme.BuildFocusVisualStyle();
            button.Click += delegate
            {
                if (command == AppCommandId.ResetSettings)
                {
                    requestResetConfirmation(delegate
                    {
                        ExecuteCommand(command);
                    });
                    return;
                }
                ExecuteCommand(command);
            };
            return button;
        }

        private void ExecuteCommand(AppCommandId command)
        {
            Exception error;
            if (commands.TryExecute(command, out error))
            {
                SetStatus(
                    Localizer.Get(
                        command == AppCommandId.CopyDiagnostics
                            ? "about_diagnostics_copied"
                            : command == AppCommandId.OpenDataLocation
                                ? "about_data_opened"
                                : command == AppCommandId.ResetSettings
                                    ? "about_settings_reset"
                                    : "about_log_opened"),
                    ThemeStatusKind.Success);
                return;
            }

            SetStatus(
                Localizer.Get("about_command_failed"),
                ThemeStatusKind.Error);
        }

        private void SetStatus(string text, ThemeStatusKind kind)
        {
            statusText.Text = text ?? string.Empty;
            AutomationProperties.SetHelpText(statusText, statusText.Text);
            AutomationProperties.SetItemStatus(statusText, statusText.Text);
            statusText.Foreground = kind == ThemeStatusKind.Error
                ? Theme.ErrorBrush()
                : Theme.MutedBrush();
            statusText.Visibility = string.IsNullOrWhiteSpace(statusText.Text)
                ? Visibility.Collapsed
                : Visibility.Visible;
            Theme.RevealStatus(statusText);
        }
    }
}

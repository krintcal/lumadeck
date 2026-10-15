using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Data;

namespace LumaDeckApp
{
    internal static class WpfFirstFrameWarmup
    {
        private static readonly object Gate = new object();
        private static bool prepared;

        internal static void Prepare()
        {
            lock (Gate)
            {
                if (prepared)
                {
                    return;
                }

                var text = new TextBlock
                {
                    Text = "LumaDeck",
                    FontFamily = SystemFonts.MessageFontFamily,
                    FontSize = 12
                };
                text.Measure(new Size(
                    double.PositiveInfinity,
                    double.PositiveInfinity));
                prepared = true;
            }
        }
    }

    internal enum ThemeStatusKind
    {
        Information,
        Success,
        Warning,
        Error
    }

    internal static class Theme
    {
        // Typography contract in WPF DIPs; page literals migrate in separate rounds.
        internal const double PageTitleFontSize = 22.0;
        internal static readonly FontWeight PageTitleFontWeight = FontWeights.SemiBold;
        internal const double BrightnessValueFontSize = 18.0;
        internal static readonly FontWeight BrightnessValueFontWeight = FontWeights.SemiBold;
        internal const double SectionTitleCompactFontSize = 13.0;
        internal static readonly FontWeight SectionTitleCompactFontWeight = FontWeights.SemiBold;
        internal const double ActionLabelFontSize = 13.0;
        internal static readonly FontWeight ActionLabelFontWeight = FontWeights.Medium;
        internal const double BodyFontSize = 13.0;
        internal static readonly FontWeight BodyFontWeight = FontWeights.Normal;
        internal const double CaptionFontSize = 12.0;
        internal static readonly FontWeight CaptionFontWeight = FontWeights.Normal;

        // Tray-only presentation; typography stays on the DESIGN.md role table.
        internal static readonly Thickness TrayPanelInsets = new Thickness(12);
        internal static readonly Thickness TrayHeaderMargin = new Thickness(8, 0, 8, 8);
        internal static readonly Thickness TrayMonitorInsets = new Thickness(8, 12, 8, 12);
        internal static readonly Thickness TrayIdentityMargin = new Thickness(0, 0, 0, 12);
        internal static readonly Thickness TraySliderMargin = new Thickness(8, 0, 8, 0);
        internal const double TrayMonitorNameFontSize = 13.0;
        internal const double TraySupportingFontSize = 12.0;
        internal const double TrayValueFontSize = 18.0;
        internal const double TrayValueWidth = 54.0;
        internal const double TrayValueHeight = 30.0;
        internal const double TrayControlSize = 34.0;
        internal const double TraySliderHeight = 36.0;
        internal const double TrayPresetHeight = 32.0;
        internal const double TrayPresetHostHeight = 34.0;
        internal const double TrayPresetFontSize = 13.0;

        // Displays-only composition; existing shared geometry keeps its meaning.
        internal static readonly Thickness DisplaysPageInsets = new Thickness(28, 24, 28, 24);
        internal static readonly Thickness DisplaysHeaderMargin = new Thickness(0, 0, 0, 12);
        internal static readonly Thickness DisplaysMonitorPadding = new Thickness(0, 24, 0, 20);
        internal static readonly Thickness DisplaysIdentityMetaMargin = new Thickness(0);
        internal const double DisplaysMonitorNameFontSize = 14.0;
        internal const double DisplaysBrightnessFontSize = 16.0;
        internal const double DisplaysPresetMaxWidth = 60.0;

        // UI09 readability roles keep the existing 34-DIP identity band stable.
        internal const double DisplaysProMonitorMetaFontSize = 12.0;
        internal const double DisplaysProMonitorNameLineHeight = 18.0;
        internal const double DisplaysProMonitorMetaLineHeight = 16.0;
        internal const double DisplaysProControlLabelFontSize = 13.0;

        private const string ResourceCard = "LumaDeck.Theme.Card";
        private const string ResourceSurface = "LumaDeck.Theme.Surface";
        private const string ResourceBorder = "LumaDeck.Theme.Border";
        private const string ResourceMuted = "LumaDeck.Theme.Muted";
        private const string ResourceHover = "LumaDeck.Theme.Hover";
        private const string ResourceAccent = "LumaDeck.Theme.Accent";
        private const string ResourcePrimaryText = "LumaDeck.Theme.PrimaryText";
        private const string ResourceSliderTrack = "LumaDeck.Theme.SliderTrack";
        private const string ResourceSliderThumb = "LumaDeck.Theme.SliderThumb";
        private const string ResourceScroll = "LumaDeck.Theme.Scroll";
        private static readonly MutableBrushRole BgRole = new MutableBrushRole();
        private static readonly MutableBrushRole SurfaceRole = new MutableBrushRole();
        private static readonly MutableBrushRole CardRole = new MutableBrushRole();
        private static readonly MutableBrushRole BorderRole = new MutableBrushRole();
        private static readonly MutableBrushRole TextRole = new MutableBrushRole();
        private static readonly MutableBrushRole MutedRole = new MutableBrushRole();
        private static readonly MutableBrushRole SubtlRole = new MutableBrushRole();
        private static readonly MutableBrushRole HoverRole = new MutableBrushRole();
        private static readonly MutableBrushRole AccentRole = new MutableBrushRole();
        private static readonly MutableBrushRole CommandAccentRole = new MutableBrushRole();
        private static readonly MutableBrushRole PrimaryHoverRole = new MutableBrushRole();
        private static readonly MutableBrushRole AccentLightRole = new MutableBrushRole();
        private static readonly MutableBrushRole AccentTextRole = new MutableBrushRole();
        private static readonly MutableBrushRole PrimaryTextRole = new MutableBrushRole();
        private static readonly MutableBrushRole HoverTextRole = new MutableBrushRole();
        private static readonly MutableBrushRole ErrorRole = new MutableBrushRole();
        private static readonly MutableBrushRole CloseHoverRole = new MutableBrushRole();
        private static readonly MutableBrushRole HeaderRole = new MutableBrushRole();
        private static readonly MutableBrushRole SliderTrackRole = new MutableBrushRole();
        private static readonly MutableBrushRole SliderThumbRole = new MutableBrushRole();
        private static readonly MutableBrushRole ScrollRole = new MutableBrushRole();
        private static readonly List<WeakReference> PressElements =
            new List<WeakReference>();
        private static bool? verificationHighContrast;
        private static Color verificationHighlightColor;
        private static Color verificationWindowTextColor;

        private sealed class MutableBrushRole : DependencyObject
        {
            private static readonly DependencyProperty ColorProperty =
                DependencyProperty.Register(
                    "Color",
                    typeof(Color),
                    typeof(MutableBrushRole),
                    new PropertyMetadata(Colors.Transparent));

            internal MutableBrushRole()
            {
                Brush = new SolidColorBrush();
                BindingOperations.SetBinding(
                    Brush,
                    SolidColorBrush.ColorProperty,
                    new Binding("Color")
                    {
                        Source = this,
                        Mode = BindingMode.OneWay
                    });
            }

            internal SolidColorBrush Brush { get; private set; }

            internal Color Color
            {
                get { return (Color)GetValue(ColorProperty); }
                set { SetValue(ColorProperty, value); }
            }
        }

        internal static event EventHandler ThemeChanged;

        static Theme()
        {
            RefreshRoleBrushes();
            SystemParameters.StaticPropertyChanged +=
                OnSystemParametersChanged;
        }

        internal static void InstallApplicationResources(Application app)
        {
            if (app == null)
            {
                throw new ArgumentNullException("app");
            }

            app.Resources[typeof(ToolTip)] = BuildToolTipStyle();
        }

        internal static void NotifyThemeChanged()
        {
            RefreshRoleBrushes();
            ResetPressTransformsWhenDisabled();
            WpfOpacityMotionAdapter.FinishWhenDisabled();
            var handler = ThemeChanged;
            if (handler != null)
            {
                handler(null, EventArgs.Empty);
            }
        }

        internal static void RefreshPaletteForVerification(
            bool highContrast,
            Color highlightColor,
            Color windowTextColor)
        {
            verificationHighContrast = highContrast;
            verificationHighlightColor = highlightColor;
            verificationWindowTextColor = windowTextColor;
            NotifyThemeChanged();
        }

        internal static void ClearPaletteVerificationOverride()
        {
            verificationHighContrast = null;
            NotifyThemeChanged();
        }

        private static readonly Color DarkCanvasBase = Color.FromRgb(23, 26, 28);
        private static readonly Color DarkSurfaceBase = Color.FromRgb(30, 34, 37);
        private static readonly Color DarkCardBase = Color.FromRgb(37, 42, 46);
        private static readonly Color DarkBorderBase = Color.FromRgb(59, 67, 72);
        private static readonly Color DarkText = Color.FromRgb(247, 249, 250);
        private static readonly Color DarkMuted = Color.FromRgb(184, 192, 197);
        private static readonly Color DarkSubtl = Color.FromRgb(126, 135, 141);
        private static readonly Color DarkHoverBase = Color.FromRgb(48, 54, 59);
        private static readonly Color DarkSliderTrackBase = Color.FromRgb(72, 81, 88);
        private static readonly Color DarkScroll = Color.FromArgb(70, 255, 255, 255);
        private static readonly Color DarkHeaderBase = Color.FromRgb(28, 32, 35);

        private static readonly Color LightCanvasBase = Color.FromRgb(244, 246, 247);
        private static readonly Color LightSurfaceBase = Color.FromRgb(250, 251, 252);
        private static readonly Color LightCardBase = Color.FromRgb(255, 255, 255);
        private static readonly Color LightBorderBase = Color.FromRgb(221, 226, 229);
        private static readonly Color LightText = Color.FromRgb(23, 26, 28);
        private static readonly Color LightMuted = Color.FromRgb(80, 87, 93);
        private static readonly Color LightSubtl = Color.FromRgb(116, 124, 131);
        private static readonly Color LightHoverBase = Color.FromRgb(238, 242, 244);
        private static readonly Color LightSliderTrackBase = Color.FromRgb(213, 219, 222);
        private static readonly Color LightScroll = Color.FromArgb(72, 0, 0, 0);
        private static readonly Color LightHeaderBase = Color.FromRgb(248, 250, 251);

        // Text roles are separate from the destructive close-hover fill.
        private static readonly Color LightErrorText = Color.FromRgb(196, 43, 28);
        private static readonly Color DarkErrorText = Color.FromRgb(255, 153, 164);

        // Skeleton-only optical gaps preserve the geometry of the live controls.
        private const double SkeletonCompactTrackInset = 10;
        private const double SkeletonControlsTopGap = 14;
        private const double SkeletonValueUnitGap = 3;
        private const double SkeletonDisclosureTopGap = 10;

        private static Color DarkBg { get { return TintNeutral(DarkCanvasBase, 0.035); } }
        private static Color DarkSurface { get { return TintNeutral(DarkSurfaceBase, 0.03); } }
        private static Color DarkCard { get { return TintNeutral(DarkCardBase, 0.025); } }
        private static Color DarkBorder { get { return TintNeutral(DarkBorderBase, 0.04); } }
        private static Color DarkHover { get { return TintNeutral(DarkHoverBase, 0.045); } }
        private static Color DarkSliderTrack { get { return TintNeutral(DarkSliderTrackBase, 0.04); } }
        private static Color DarkHeaderBg { get { return TintNeutral(DarkHeaderBase, 0.03); } }

        private static Color LightBg { get { return TintNeutral(LightCanvasBase, 0.025); } }
        private static Color LightSurface { get { return TintNeutral(LightSurfaceBase, 0.018); } }
        private static Color LightCard { get { return TintNeutral(LightCardBase, 0.01); } }
        private static Color LightBorder { get { return TintNeutral(LightBorderBase, 0.035); } }
        private static Color LightHover { get { return TintNeutral(LightHoverBase, 0.04); } }
        private static Color LightSliderTrack { get { return TintNeutral(LightSliderTrackBase, 0.035); } }
        private static Color LightHeaderBg { get { return TintNeutral(LightHeaderBase, 0.02); } }

        private static bool IsLight
        {
            get { return !SystemTheme.IsDarkMode; }
        }

        private static Color Bg
        {
            get { return SystemParameters.HighContrast ? SystemColors.WindowColor : (IsLight ? LightBg : DarkBg); }
        }

        private static Color Surface
        {
            get { return SystemParameters.HighContrast ? SystemColors.WindowColor : (IsLight ? LightSurface : DarkSurface); }
        }

        private static Color Card
        {
            get { return SystemParameters.HighContrast ? SystemColors.WindowColor : (IsLight ? LightCard : DarkCard); }
        }

        private static Color Border
        {
            get { return SystemParameters.HighContrast ? SystemColors.WindowTextColor : (IsLight ? LightBorder : DarkBorder); }
        }

        private static Color Text
        {
            get { return SystemParameters.HighContrast ? SystemColors.WindowTextColor : (IsLight ? LightText : DarkText); }
        }

        private static Color Muted
        {
            get { return SystemParameters.HighContrast ? SystemColors.GrayTextColor : (IsLight ? LightMuted : DarkMuted); }
        }

        private static Color Subtl
        {
            get { return SystemParameters.HighContrast ? SystemColors.GrayTextColor : (IsLight ? LightSubtl : DarkSubtl); }
        }

        private static Color HoverBg
        {
            get { return SystemParameters.HighContrast ? SystemColors.HighlightColor : (IsLight ? LightHover : DarkHover); }
        }

        private static Color SliderTrack
        {
            get { return SystemParameters.HighContrast ? SystemColors.GrayTextColor : (IsLight ? LightSliderTrack : DarkSliderTrack); }
        }

        private static Color HeaderBg
        {
            get { return SystemParameters.HighContrast ? SystemColors.WindowColor : (IsLight ? LightHeaderBg : DarkHeaderBg); }
        }

        internal static bool IsDark
        {
            get { return !IsLight; }
        }

        internal static Color Accent
        {
            get { return SystemParameters.HighContrast ? SystemColors.HighlightColor : SystemTheme.AccentColor; }
        }

        internal static Color AccentL
        {
            get { return SystemParameters.HighContrast ? SystemColors.HighlightColor : SystemTheme.AccentLight; }
        }

        internal static CornerRadius ControlRadius() { return new CornerRadius(6); }

        internal static CornerRadius IndicatorRadius()
        {
            return new CornerRadius(4);
        }

        internal static CornerRadius ContainerRadius()
        {
            return new CornerRadius(8);
        }

        internal static CornerRadius WindowRadius()
        {
            return new CornerRadius(12);
        }

        internal const double MonitorLabelColumnWidth = 74;
        internal const double MonitorStepColumnWidth = 30;
        internal const double MonitorValueColumnWidth = 68;
        internal const double MonitorIdentityHeight = 34;
        internal const double MonitorValueGroupWidth = 60;

        internal static void AddMonitorValueColumns(Grid grid)
        {
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(MonitorLabelColumnWidth) });
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(MonitorStepColumnWidth) });
            grid.ColumnDefinitions.Add(new ColumnDefinition());
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(MonitorStepColumnWidth) });
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(MonitorValueColumnWidth) });
        }

        internal static Thickness MonitorPresetMargin()
        {
            return new Thickness(MonitorLabelColumnWidth, 8, MonitorValueColumnWidth, 0);
        }

        internal static FrameworkElement BuildMonitorSkeleton(bool compact)
        {
            if (!compact)
            {
                return BuildDisplaysMonitorSkeleton();
            }

            var root = new Grid
            {
                MinHeight = 154,
                HorizontalAlignment = HorizontalAlignment.Stretch,
                Opacity = 0.58
            };
            root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(34) });
            root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(42) });
            root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(38) });
            root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(30) });

            var identity = new Grid();
            identity.ColumnDefinitions.Add(new ColumnDefinition());
            identity.ColumnDefinitions.Add(new ColumnDefinition
            {
                Width = new GridLength(compact ? 52 : 58)
            });
            var name = SkeletonBlock(compact ? 176 : 248, 12);
            name.HorizontalAlignment = HorizontalAlignment.Left;
            name.VerticalAlignment = VerticalAlignment.Top;
            identity.Children.Add(name);
            var value = SkeletonBlock(compact ? 46 : 52, 30);
            value.HorizontalAlignment = HorizontalAlignment.Right;
            value.VerticalAlignment = VerticalAlignment.Top;
            Grid.SetColumn(value, 1);
            identity.Children.Add(value);
            root.Children.Add(identity);

            var controls = new Grid { Margin = new Thickness(0, 4, 0, 4) };
            controls.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(30) });
            controls.ColumnDefinitions.Add(new ColumnDefinition());
            controls.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(30) });
            var minus = SkeletonBlock(30, 30);
            controls.Children.Add(minus);
            var track = SkeletonBlock(double.NaN, 4);
            track.HorizontalAlignment = HorizontalAlignment.Stretch;
            track.VerticalAlignment = VerticalAlignment.Center;
            track.Margin = new Thickness(SkeletonCompactTrackInset, 0, SkeletonCompactTrackInset, 0);
            Grid.SetColumn(track, 1);
            controls.Children.Add(track);
            var plus = SkeletonBlock(30, 30);
            Grid.SetColumn(plus, 2);
            controls.Children.Add(plus);
            Grid.SetRow(controls, 1);
            root.Children.Add(controls);

            var presets = new Grid { Margin = new Thickness(0, 2, 0, 2) };
            for (var column = 0; column < 7; column += 1)
            {
                presets.ColumnDefinitions.Add(new ColumnDefinition
                {
                    Width = column % 2 == 0
                        ? new GridLength(1, GridUnitType.Star)
                        : new GridLength(6)
                });
            }
            for (var index = 0; index < 4; index += 1)
            {
                var preset = SkeletonBlock(double.NaN, 30);
                preset.HorizontalAlignment = HorizontalAlignment.Stretch;
                Grid.SetColumn(preset, index * 2);
                presets.Children.Add(preset);
            }
            Grid.SetRow(presets, 2);
            root.Children.Add(presets);

            var disclosure = SkeletonBlock(compact ? 82 : 96, 12);
            disclosure.HorizontalAlignment = HorizontalAlignment.Left;
            disclosure.VerticalAlignment = VerticalAlignment.Center;
            Grid.SetRow(disclosure, 3);
            root.Children.Add(disclosure);
            return root;
        }

        private static FrameworkElement BuildDisplaysMonitorSkeleton()
        {
            var root = new Grid
            {
                MinHeight = 158,
                HorizontalAlignment = HorizontalAlignment.Stretch,
                Opacity = 0.58
            };
            root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(34) });
            root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(44) });
            root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(38) });
            root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(42) });

            var identity = new Grid { Height = MonitorIdentityHeight };
            identity.ColumnDefinitions.Add(new ColumnDefinition());
            var identityStack = new StackPanel();
            var name = SkeletonBlock(248, 12);
            name.HorizontalAlignment = HorizontalAlignment.Left;
            identityStack.Children.Add(name);
            var meta = SkeletonBlock(124, 10);
            meta.HorizontalAlignment = HorizontalAlignment.Left;
            meta.Margin = new Thickness(0, 4, 0, 0);
            identityStack.Children.Add(meta);
            identity.Children.Add(identityStack);
            root.Children.Add(identity);

            var controls = new Grid
            {
                Height = 30,
                Margin = new Thickness(0, SkeletonControlsTopGap, 0, 0)
            };
            AddMonitorValueColumns(controls);
            var label = SkeletonBlock(54, 12);
            label.HorizontalAlignment = HorizontalAlignment.Left;
            label.VerticalAlignment = VerticalAlignment.Center;
            controls.Children.Add(label);
            var minus = SkeletonBlock(30, 30);
            Grid.SetColumn(minus, 1);
            controls.Children.Add(minus);
            var track = SkeletonBlock(double.NaN, 4);
            track.HorizontalAlignment = HorizontalAlignment.Stretch;
            track.VerticalAlignment = VerticalAlignment.Center;
            track.Margin = new Thickness(8, 0, 8, 0);
            Grid.SetColumn(track, 2);
            controls.Children.Add(track);
            var plus = SkeletonBlock(30, 30);
            Grid.SetColumn(plus, 3);
            controls.Children.Add(plus);
            var valueGroup = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                Width = MonitorValueGroupWidth,
                HorizontalAlignment = HorizontalAlignment.Right,
                VerticalAlignment = VerticalAlignment.Center
            };
            valueGroup.Children.Add(SkeletonBlock(46, 28));
            var unit = SkeletonBlock(11, 12);
            unit.Margin = new Thickness(SkeletonValueUnitGap, 0, 0, 0);
            valueGroup.Children.Add(unit);
            Grid.SetColumn(valueGroup, 4);
            controls.Children.Add(valueGroup);
            Grid.SetRow(controls, 1);
            root.Children.Add(controls);

            var presets = new Grid
            {
                Height = 30,
                Margin = MonitorPresetMargin()
            };
            for (var column = 0; column < 7; column += 1)
            {
                presets.ColumnDefinitions.Add(new ColumnDefinition
                {
                    Width = column % 2 == 0
                        ? new GridLength(1, GridUnitType.Star)
                        : new GridLength(6)
                });
            }
            for (var index = 0; index < 4; index += 1)
            {
                var preset = SkeletonBlock(double.NaN, 28);
                preset.HorizontalAlignment = HorizontalAlignment.Stretch;
                preset.VerticalAlignment = VerticalAlignment.Center;
                Grid.SetColumn(preset, index * 2);
                presets.Children.Add(preset);
            }
            Grid.SetRow(presets, 2);
            root.Children.Add(presets);

            var disclosure = new Grid
            {
                Height = 32,
                Margin = new Thickness(0, SkeletonDisclosureTopGap, 0, 0)
            };
            var disclosureBar = SkeletonBlock(96, 12);
            disclosureBar.HorizontalAlignment = HorizontalAlignment.Left;
            disclosureBar.VerticalAlignment = VerticalAlignment.Center;
            disclosure.Children.Add(disclosureBar);
            Grid.SetRow(disclosure, 3);
            root.Children.Add(disclosure);
            return root;
        }

        private static Border SkeletonBlock(double width, double height)
        {
            var block = new Border
            {
                Height = height,
                Background = SubtlBrush(),
                CornerRadius = ControlRadius()
            };
            if (!double.IsNaN(width))
            {
                block.Width = width;
            }
            return block;
        }

        internal static bool AnimationsEnabled()
        {
            return MotionPolicy.Current.AnimationsEnabled;
        }

        private static void OnSystemParametersChanged(
            object sender,
            PropertyChangedEventArgs args)
        {
            if (args == null ||
                args.PropertyName == "HighContrast" ||
                args.PropertyName == "ClientAreaAnimation" ||
                args.PropertyName == "MenuAnimation")
            {
                MotionPolicy.RefreshSystemPreferences(
                    SystemParameters.ClientAreaAnimation,
                    SystemParameters.MenuAnimation,
                    SystemParameters.HighContrast);
                NotifyThemeChanged();
            }
        }

        internal static void BeginEntrance(FrameworkElement element)
        {
            WpfFlyoutEntranceAdapter.Apply(
                element,
                AnimationsEnabled());
        }

        internal static void EnablePressMotion(Button button)
        {
            if (button == null ||
                (bool)button.GetValue(PressMotionBoundProperty))
            {
                return;
            }

            button.SetValue(PressMotionBoundProperty, true);
            lock (PressElements)
            {
                PressElements.Add(new WeakReference(button));
            }
            button.PreviewMouseLeftButtonDown += delegate
            {
                if (AnimationsEnabled())
                {
                    AnimateOpacity(
                        button,
                        0.82,
                        TimeSpan.FromMilliseconds(
                            MotionPolicy.PressMilliseconds));
                }
                else
                {
                    ResetPressOpacity(button);
                }
            };
            MouseButtonEventHandler release = delegate
            {
                if (AnimationsEnabled())
                {
                    AnimateOpacity(
                        button,
                        1,
                        TimeSpan.FromMilliseconds(
                            MotionPolicy.PressMilliseconds));
                }
                else
                {
                    ResetPressOpacity(button);
                }
            };
            button.PreviewMouseLeftButtonUp += release;
            button.LostMouseCapture += delegate { release(button, null); };
            button.MouseLeave += delegate { release(button, null); };
        }

        private static readonly DependencyProperty PressMotionBoundProperty =
            DependencyProperty.RegisterAttached(
                "PressMotionBound",
                typeof(bool),
                typeof(Theme),
                new PropertyMetadata(false));

        internal static void RevealStatus(FrameworkElement element)
        {
            if (element == null || element.Visibility != Visibility.Visible)
            {
                return;
            }

            WpfOpacityMotionAdapter.Animate(
                element, 0.35, 1,
                TimeSpan.FromMilliseconds(MotionPolicy.StatusMilliseconds));
        }

        private static void AnimateOpacity(
            UIElement element,
            double target,
            TimeSpan duration)
        {
            WpfOpacityMotionAdapter.Animate(element, null, target, duration);
        }

        private static void ResetPressTransformsWhenDisabled()
        {
            if (AnimationsEnabled())
            {
                return;
            }

            lock (PressElements)
            {
                for (var index = PressElements.Count - 1; index >= 0; index--)
                {
                    var element = PressElements[index].Target as UIElement;
                    if (element == null)
                    {
                        PressElements.RemoveAt(index);
                    }
                    else
                    {
                        ResetPressOpacity(element);
                    }
                }
            }
        }

        private static void ResetPressOpacity(UIElement element)
        {
            element.BeginAnimation(UIElement.OpacityProperty, null);
            element.Opacity = 1;
        }

        private static Color TintNeutral(Color baseColor, double amount)
        {
            var accent = SystemTheme.AccentColor;
            amount = Math.Max(0, Math.Min(1, amount));
            return Color.FromRgb(
                (byte)Math.Round((baseColor.R * (1 - amount)) + (accent.R * amount)),
                (byte)Math.Round((baseColor.G * (1 - amount)) + (accent.G * amount)),
                (byte)Math.Round((baseColor.B * (1 - amount)) + (accent.B * amount)));
        }

        private static void RefreshRoleBrushes()
        {
            if (EffectiveHighContrast)
            {
                BgRole.Color = SystemColors.WindowColor;
                SurfaceRole.Color = SystemColors.WindowColor;
                CardRole.Color = SystemColors.WindowColor;
                BorderRole.Color = EffectiveWindowTextColor;
                TextRole.Color = EffectiveWindowTextColor;
                MutedRole.Color = EffectiveWindowTextColor;
                SubtlRole.Color = EffectiveWindowTextColor;
                HoverRole.Color = EffectiveHighlightColor;
                AccentRole.Color = EffectiveHighlightColor;
                CommandAccentRole.Color = EffectiveHighlightColor;
                PrimaryHoverRole.Color = EffectiveHighlightColor;
                AccentLightRole.Color = EffectiveHighlightColor;
                AccentTextRole.Color = EffectiveWindowTextColor;
                PrimaryTextRole.Color = SystemColors.HighlightTextColor;
                HoverTextRole.Color = SystemColors.HighlightTextColor;
                ErrorRole.Color = EffectiveWindowTextColor;
                CloseHoverRole.Color = EffectiveHighlightColor;
                HeaderRole.Color = SystemColors.WindowColor;
                SliderTrackRole.Color = EffectiveWindowTextColor;
                SliderThumbRole.Color = SystemColors.WindowColor;
                ScrollRole.Color = EffectiveWindowTextColor;
                return;
            }

            BgRole.Color = Bg;
            SurfaceRole.Color = Surface;
            CardRole.Color = Card;
            BorderRole.Color = Border;
            TextRole.Color = Text;
            MutedRole.Color = Muted;
            SubtlRole.Color = Subtl;
            HoverRole.Color = HoverBg;
            var interactionAccent = FindCommandAccent(Accent);
            AccentRole.Color = interactionAccent;
            CommandAccentRole.Color = interactionAccent;
            AccentLightRole.Color = Color.FromArgb(
                IsLight ? (byte)30 : (byte)44,
                CommandAccentRole.Color.R,
                CommandAccentRole.Color.G,
                CommandAccentRole.Color.B);
            AccentTextRole.Color = FindContrastSafeAccentText(
                CommandAccentRole.Color,
                Bg,
                Surface,
                Card);
            PrimaryTextRole.Color =
                ContrastRatio(Colors.White, CommandAccentRole.Color) >= 4.5
                    ? Colors.White
                    : Colors.Black;
            PrimaryHoverRole.Color = FindPrimaryHoverColor(
                CommandAccentRole.Color,
                PrimaryTextRole.Color);
            HoverTextRole.Color = SystemParameters.HighContrast
                ? SystemColors.HighlightTextColor
                : Muted;
            ErrorRole.Color = SystemParameters.HighContrast
                ? SystemColors.WindowTextColor
                : (IsLight ? LightErrorText : DarkErrorText);
            CloseHoverRole.Color = EffectiveHighContrast
                ? EffectiveHighlightColor
                : Color.FromRgb(196, 43, 28);
            HeaderRole.Color = HeaderBg;
            SliderTrackRole.Color = SliderTrack;
            SliderThumbRole.Color = SystemParameters.HighContrast
                ? SystemColors.WindowColor
                : (IsLight ? Color.FromRgb(26, 26, 26) : Colors.White);
            ScrollRole.Color = SystemParameters.HighContrast
                ? SystemColors.GrayTextColor
                : (IsLight ? LightScroll : DarkScroll);
        }

        private static bool EffectiveHighContrast
        {
            get
            {
                return verificationHighContrast ??
                    SystemParameters.HighContrast;
            }
        }

        private static Color FindContrastSafeAccentText(
            Color accent,
            params Color[] backgrounds)
        {
            Color blackCandidate;
            var blackSteps = FindContrastCandidate(
                accent,
                Colors.Black,
                backgrounds,
                out blackCandidate);
            Color whiteCandidate;
            var whiteSteps = FindContrastCandidate(
                accent,
                Colors.White,
                backgrounds,
                out whiteCandidate);
            return blackSteps <= whiteSteps
                ? blackCandidate
                : whiteCandidate;
        }

        private static int FindContrastCandidate(
            Color accent,
            Color target,
            Color[] backgrounds,
            out Color candidate)
        {
            candidate = accent;
            for (var step = 0; step <= 255; step += 1)
            {
                var amount = step / 255.0;
                candidate = Color.FromRgb(
                    BlendChannel(accent.R, target.R, amount),
                    BlendChannel(accent.G, target.G, amount),
                    BlendChannel(accent.B, target.B, amount));
                var meetsContrast = true;
                foreach (var background in backgrounds)
                {
                    if (ContrastRatio(candidate, background) < 4.5)
                    {
                        meetsContrast = false;
                        break;
                    }
                }

                if (meetsContrast)
                {
                    return step;
                }
            }

            candidate = target;
            return int.MaxValue;
        }

        private static Color FindPrimaryHoverColor(
            Color accent,
            Color primaryText)
        {
            var preferredEndpoint = IsLight ? Colors.Black : Colors.White;
            var preferred = BlendColor(accent, preferredEndpoint, 0.08);
            if (preferred != accent &&
                ContrastRatio(primaryText, preferred) >= 4.5)
            {
                return preferred;
            }

            var alternateEndpoint = preferredEndpoint == Colors.Black
                ? Colors.White
                : Colors.Black;
            for (var step = 20; step <= 255; step += 1)
            {
                var candidate = BlendColor(
                    accent,
                    alternateEndpoint,
                    step / 255.0);
                if (candidate != accent &&
                    ContrastRatio(primaryText, candidate) >= 4.5)
                {
                    return candidate;
                }
            }

            return BlendColor(accent, primaryText, 1);
        }

        private static Color FindCommandAccent(Color accent)
        {
            var channelSpread = Math.Max(accent.R, Math.Max(accent.G, accent.B)) -
                Math.Min(accent.R, Math.Min(accent.G, accent.B));
            var background = IsLight ? LightSurface : DarkSurface;
            if (!(channelSpread < 20 && RelativeLuminance(accent) < 0.16) &&
                ContrastRatio(accent, background) >= 3.0)
            {
                return accent;
            }

            return IsLight
                ? Color.FromRgb(0, 103, 192)
                : Color.FromRgb(0, 120, 212);
        }

        private static Color BlendColor(
            Color source,
            Color target,
            double amount)
        {
            return Color.FromRgb(
                BlendChannel(source.R, target.R, amount),
                BlendChannel(source.G, target.G, amount),
                BlendChannel(source.B, target.B, amount));
        }

        private static byte BlendChannel(
            byte source,
            byte target,
            double amount)
        {
            return (byte)Math.Round(
                source + ((target - source) * amount));
        }

        private static double ContrastRatio(Color first, Color second)
        {
            var firstLuminance = RelativeLuminance(first);
            var secondLuminance = RelativeLuminance(second);
            return (Math.Max(firstLuminance, secondLuminance) + 0.05) /
                (Math.Min(firstLuminance, secondLuminance) + 0.05);
        }

        private static double RelativeLuminance(Color color)
        {
            return
                (0.2126 * LinearChannel(color.R)) +
                (0.7152 * LinearChannel(color.G)) +
                (0.0722 * LinearChannel(color.B));
        }

        private static double LinearChannel(byte value)
        {
            var channel = value / 255.0;
            return channel <= 0.04045
                ? channel / 12.92
                : Math.Pow((channel + 0.055) / 1.055, 2.4);
        }

        private static Color EffectiveHighlightColor
        {
            get
            {
                return verificationHighContrast.HasValue
                    ? verificationHighlightColor
                    : SystemColors.HighlightColor;
            }
        }

        private static Color EffectiveWindowTextColor
        {
            get
            {
                return verificationHighContrast.HasValue
                    ? verificationWindowTextColor
                    : SystemColors.WindowTextColor;
            }
        }

        private static ControlTemplate AddThemeResources(
            ControlTemplate template)
        {
            template.Resources[ResourceCard] = CardRole.Brush;
            template.Resources[ResourceSurface] = SurfaceRole.Brush;
            template.Resources[ResourceBorder] = BorderRole.Brush;
            template.Resources[ResourceMuted] = MutedRole.Brush;
            template.Resources[ResourceHover] = HoverRole.Brush;
            template.Resources[ResourceAccent] = AccentRole.Brush;
            template.Resources[ResourcePrimaryText] = PrimaryTextRole.Brush;
            template.Resources[ResourceSliderTrack] = SliderTrackRole.Brush;
            template.Resources[ResourceSliderThumb] = SliderThumbRole.Brush;
            template.Resources[ResourceScroll] = ScrollRole.Brush;
            return template;
        }

        internal static CornerRadius Radius()
        {
            return ControlRadius();
        }

        internal static CornerRadius RadiusCard()
        {
            return ContainerRadius();
        }

        internal static CornerRadius RadiusWindow()
        {
            return WindowRadius();
        }

        internal static CornerRadius RadiusPill()
        {
            return new CornerRadius(999);
        }

        internal static Brush BgBrush()
        {
            return BgRole.Brush;
        }

        internal static Brush SurfaceBrush()
        {
            return SurfaceRole.Brush;
        }

        internal static Brush CardBrush()
        {
            return CardRole.Brush;
        }

        internal static Brush BorderBrush()
        {
            return BorderRole.Brush;
        }

        internal static Brush TextBrush()
        {
            return TextRole.Brush;
        }

        internal static Brush MutedBrush()
        {
            return MutedRole.Brush;
        }

        internal static Brush SubtlBrush()
        {
            return SubtlRole.Brush;
        }

        internal static Brush HoverBrush()
        {
            return HoverRole.Brush;
        }

        internal static Brush AccentBrush()
        {
            return AccentRole.Brush;
        }

        internal static Brush CommandAccentBrush()
        {
            return CommandAccentRole.Brush;
        }

        internal static SolidColorBrush PrimaryHoverBrush()
        {
            return PrimaryHoverRole.Brush;
        }

        internal static Brush AccentLightBrush()
        {
            return AccentLightRole.Brush;
        }

        internal static Brush SelectedSurfaceBrush()
        {
            return AccentLightRole.Brush;
        }

        internal static Brush AccentTextBrush()
        {
            return AccentTextRole.Brush;
        }

        internal static Brush PrimaryTextBrush()
        {
            return PrimaryTextRole.Brush;
        }

        internal static Brush HoverTextBrush()
        {
            return HoverTextRole.Brush;
        }

        internal static Brush ErrorBrush()
        {
            return ErrorRole.Brush;
        }

        internal static Brush CloseHoverBrush()
        {
            return CloseHoverRole.Brush;
        }

        internal static Brush HeaderBrush()
        {
            return HeaderRole.Brush;
        }

        internal static Brush SliderTrackBrush()
        {
            return SliderTrackRole.Brush;
        }

        internal static Brush ScrollBrush()
        {
            return ScrollRole.Brush;
        }

        internal static Brush TransparentBrush()
        {
            return Brushes.Transparent;
        }

        internal static Style BuildFocusVisualStyle()
        {
            var template = new ControlTemplate(typeof(Control));
            var border = new FrameworkElementFactory(typeof(Border));
            border.SetValue(
                System.Windows.Controls.Border.BorderBrushProperty,
                SystemColors.HighlightBrush);
            border.SetValue(
                System.Windows.Controls.Border.BorderThicknessProperty,
                new Thickness(2));
            border.SetValue(
                System.Windows.Controls.Border.CornerRadiusProperty,
                ControlRadius());
            border.SetValue(
                FrameworkElement.MarginProperty,
                new Thickness(-2));
            border.SetValue(UIElement.IsHitTestVisibleProperty, false);
            border.AppendChild(
                new FrameworkElementFactory(typeof(AdornedElementPlaceholder)));
            template.VisualTree = border;

            var style = new Style(typeof(Control));
            style.Setters.Add(new Setter(Control.TemplateProperty, template));
            return style;
        }

        internal static void ApplyAccessibility(
            FrameworkElement element,
            string name,
            string helpText,
            int tabIndex)
        {
            if (element == null)
            {
                return;
            }

            AutomationProperties.SetName(element, name ?? string.Empty);
            AutomationProperties.SetHelpText(
                element,
                string.IsNullOrWhiteSpace(helpText)
                    ? name ?? string.Empty
                    : helpText);
            KeyboardNavigation.SetTabIndex(element, tabIndex);
            element.FocusVisualStyle = BuildFocusVisualStyle();
        }

        internal static UIElement BuildTitleBar(string title, Window window)
        {
            var grid = new Grid
            {
                Height = 36,
                Background = HeaderBrush()
            };
            grid.ColumnDefinitions.Add(new ColumnDefinition());
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            var titleBlock = new TextBlock
            {
                Text = title,
                Foreground = TextBrush(),
                FontSize = 12,
                FontWeight = FontWeights.Medium,
                VerticalAlignment = VerticalAlignment.Center,
                Margin = new Thickness(18, 0, 0, 0),
                IsHitTestVisible = false
            };
            grid.Children.Add(titleBlock);

            var actions = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                VerticalAlignment = VerticalAlignment.Stretch
            };

            actions.Children.Add(BuildCaptionButton(AppGlyphs.Minimize, false, Localizer.Get("minimize"), delegate { window.WindowState = WindowState.Minimized; }));
            actions.Children.Add(BuildCaptionButton(AppGlyphs.Maximize, false, Localizer.Get("maximize_restore"), delegate
            {
                window.WindowState = window.WindowState == WindowState.Maximized ? WindowState.Normal : WindowState.Maximized;
            }));
            actions.Children.Add(BuildCaptionButton(AppGlyphs.Close, true, Localizer.Get("hide_to_tray"), delegate { window.Close(); }));

            Grid.SetColumn(actions, 1);
            grid.Children.Add(actions);
            return grid;
        }

        private static Button BuildCaptionButton(string text, bool isClose, string tooltip, Action onClick)
        {
            var btn = new Button
            {
                Content = AppGlyphs.BuildIcon(text, 10),
                Width = 46,
                VerticalAlignment = VerticalAlignment.Stretch,
                Background = TransparentBrush(),
                Foreground = MutedBrush(),
                BorderThickness = new Thickness(0),
                Cursor = Cursors.Hand,
                Template = BuildCaptionButtonTemplate(isClose),
                Tag = isClose ? "Close" : "Secondary"
            };
            AttachDismissableToolTip(btn, tooltip);
            AutomationProperties.SetName(btn, tooltip);
            AutomationProperties.SetHelpText(btn, tooltip);
            btn.FocusVisualStyle = BuildFocusVisualStyle();
            btn.Click += delegate { onClick(); };
            EnablePressMotion(btn);
            WpfHoverFillAdapter.Bind(btn);
            return btn;
        }

        private static ControlTemplate BuildCaptionButtonTemplate(bool isClose)
        {
            var template = new ControlTemplate(typeof(Button));
            var borderEl = new FrameworkElementFactory(typeof(System.Windows.Controls.Border));
            borderEl.Name = "Chrome";
            borderEl.SetValue(System.Windows.Controls.Border.BackgroundProperty, new TemplateBindingExtension(Control.BackgroundProperty));
            borderEl.SetValue(System.Windows.Controls.Border.BorderBrushProperty, AccentBrush());
            borderEl.SetValue(System.Windows.Controls.Border.BorderThicknessProperty, new Thickness(0));
            borderEl.SetValue(System.Windows.Controls.Border.CornerRadiusProperty, ControlRadius());

            var content = new FrameworkElementFactory(typeof(ContentPresenter));
            content.SetValue(ContentPresenter.HorizontalAlignmentProperty, HorizontalAlignment.Center);
            content.SetValue(ContentPresenter.VerticalAlignmentProperty, VerticalAlignment.Center);
            borderEl.AppendChild(content);
            template.VisualTree = borderEl;

            var hover = new Trigger { Property = UIElement.IsMouseOverProperty, Value = true };
            if (isClose)
            {
                hover.Setters.Add(new Setter(Control.ForegroundProperty, PrimaryTextBrush()));
            }
            else
            {
                hover.Setters.Add(new Setter(Control.ForegroundProperty, HoverTextBrush()));
            }
            template.Triggers.Add(hover);

            var focused = new Trigger { Property = UIElement.IsKeyboardFocusedProperty, Value = true };
            focused.Setters.Add(new Setter(System.Windows.Controls.Border.BorderThicknessProperty, new Thickness(2), "Chrome"));
            template.Triggers.Add(focused);

            return template;
        }

        internal static Button ActionButton(string text, bool primary)
        {
            var button = new Button
            {
                Width = primary ? 148 : 118,
                Height = 34,
                BorderThickness = new Thickness(1),
                BorderBrush = primary ? CommandAccentBrush() : BorderBrush(),
                Background = primary ? CommandAccentBrush() : SurfaceBrush(),
                Foreground = primary ? PrimaryTextBrush() : MutedBrush(),
                FontWeight = ActionLabelFontWeight,
                FontSize = ActionLabelFontSize,
                Content = text,
                Tag = primary ? "Primary" : "Secondary",
                Template = BuildButtonTemplate(ControlRadius().TopLeft),
                Cursor = Cursors.Hand,
                FocusVisualStyle = BuildFocusVisualStyle()
            };
            EnablePressMotion(button);
            WpfHoverFillAdapter.Bind(button);
            return button;
        }

        internal static Button BuildPrimaryButton(string text)
        {
            return ActionButton(text, true);
        }

        internal static Button BuildSecondaryButton(string text)
        {
            return ActionButton(text, false);
        }

        internal static StackPanel BuildIconLabel(
            string glyph,
            string label,
            double iconSize)
        {
            var content = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                VerticalAlignment = VerticalAlignment.Center
            };
            var icon = AppGlyphs.BuildIcon(glyph, iconSize);
            ((FrameworkElement)icon).Margin = new Thickness(0, 0, 8, 0);
            content.Children.Add(icon);
            content.Children.Add(new TextBlock
            {
                Text = label,
                VerticalAlignment = VerticalAlignment.Center
            });
            return content;
        }

        internal static Button BuildDangerButton(string text)
        {
            var button = ActionButton(text, false);
            button.Tag = "Danger";
            button.BorderBrush = ErrorBrush();
            button.Foreground = ErrorBrush();
            button.Background = TransparentBrush();
            return button;
        }

        internal static Style BuildDisclosureExpanderStyle()
        {
            var style = new Style(typeof(Expander));
            style.Setters.Add(new Setter(
                Control.ForegroundProperty,
                TextBrush()));
            style.Setters.Add(new Setter(
                Control.BackgroundProperty,
                TransparentBrush()));
            style.Setters.Add(new Setter(
                Control.FontSizeProperty,
                12.0));
            style.Setters.Add(new Setter(
                Control.FontWeightProperty,
                FontWeights.Medium));
            style.Setters.Add(new Setter(
                Control.TemplateProperty,
                BuildDisclosureExpanderTemplate()));
            return style;
        }

        private static ControlTemplate BuildDisclosureExpanderTemplate()
        {
            var hover = "{DynamicResource " + ResourceHover + "}";
            var accent = "{DynamicResource " + ResourceAccent + "}";
            var xaml =
                "<ControlTemplate xmlns=\"http://schemas.microsoft.com/winfx/2006/xaml/presentation\" " +
                "xmlns:x=\"http://schemas.microsoft.com/winfx/2006/xaml\" TargetType=\"{x:Type Expander}\">" +
                "<StackPanel SnapsToDevicePixels=\"True\">" +
                "<ToggleButton x:Name=\"HeaderSite\" Content=\"{TemplateBinding Header}\" " +
                "ContentTemplate=\"{TemplateBinding HeaderTemplate}\" Foreground=\"{TemplateBinding Foreground}\" " +
                "FontSize=\"{TemplateBinding FontSize}\" FontWeight=\"{TemplateBinding FontWeight}\" " +
                "IsChecked=\"{Binding IsExpanded, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}\" " +
                "Focusable=\"True\" Cursor=\"Hand\" Background=\"Transparent\" BorderThickness=\"0\">" +
                "<ToggleButton.Template><ControlTemplate TargetType=\"{x:Type ToggleButton}\">" +
                "<Border x:Name=\"HeaderChrome\" Height=\"32\" Background=\"{TemplateBinding Background}\" " +
                "BorderBrush=\"Transparent\" BorderThickness=\"1\" CornerRadius=\"6\" Padding=\"8,0\">" +
                "<Grid><Grid.ColumnDefinitions><ColumnDefinition Width=\"16\"/><ColumnDefinition Width=\"*\"/></Grid.ColumnDefinitions>" +
                "<TextBlock x:Name=\"Chevron\" Text=\"&#xE76C;\" FontFamily=\"Segoe Fluent Icons, Segoe MDL2 Assets\" " +
                "FontSize=\"10\" Foreground=\"{TemplateBinding Foreground}\" VerticalAlignment=\"Center\"/>" +
                "<ContentPresenter Grid.Column=\"1\" Margin=\"6,0,0,0\" VerticalAlignment=\"Center\" " +
                "RecognizesAccessKey=\"True\"/></Grid></Border>" +
                "<ControlTemplate.Triggers>" +
                "<Trigger Property=\"IsMouseOver\" Value=\"True\"><Setter TargetName=\"HeaderChrome\" Property=\"Background\" Value=\"" + hover + "\"/></Trigger>" +
                "<Trigger Property=\"IsKeyboardFocused\" Value=\"True\"><Setter TargetName=\"HeaderChrome\" Property=\"BorderBrush\" Value=\"" + accent + "\"/><Setter TargetName=\"HeaderChrome\" Property=\"BorderThickness\" Value=\"2\"/></Trigger>" +
                "<Trigger Property=\"IsChecked\" Value=\"True\"><Setter TargetName=\"Chevron\" Property=\"Text\" Value=\"&#xE70D;\"/></Trigger>" +
                "<Trigger Property=\"IsEnabled\" Value=\"False\"><Setter Property=\"Opacity\" Value=\"0.45\"/></Trigger>" +
                "</ControlTemplate.Triggers></ControlTemplate></ToggleButton.Template></ToggleButton>" +
                "<ContentPresenter x:Name=\"ExpandSite\" ContentSource=\"Content\" Visibility=\"Collapsed\"/>" +
                "</StackPanel><ControlTemplate.Triggers>" +
                "<Trigger Property=\"IsExpanded\" Value=\"True\"><Setter TargetName=\"ExpandSite\" Property=\"Visibility\" Value=\"Visible\"/></Trigger>" +
                "</ControlTemplate.Triggers></ControlTemplate>";
            return AddThemeResources(
                (ControlTemplate)System.Windows.Markup.XamlReader.Parse(xaml));
        }

        internal static TextBlock BuildSectionTitle(string text)
        {
            return new TextBlock
            {
                Text = text,
                Foreground = TextBrush(),
                FontSize = 13,
                FontWeight = FontWeights.SemiBold,
                Margin = new Thickness(0, 0, 0, 3)
            };
        }

        internal static TextBlock BuildHelperText(string text)
        {
            return new TextBlock
            {
                Text = text ?? string.Empty,
                Foreground = MutedBrush(),
                FontSize = 13,
                TextWrapping = TextWrapping.Wrap,
                LineHeight = 17
            };
        }

        internal static TextBlock BuildInlineStatus(string text, ThemeStatusKind kind)
        {
            Brush foreground = kind == ThemeStatusKind.Error ? ErrorBrush() :
                kind == ThemeStatusKind.Success ? AccentTextBrush() : MutedBrush();

            return new TextBlock
            {
                Text = text ?? string.Empty,
                Foreground = foreground,
                FontSize = 12,
                TextWrapping = TextWrapping.Wrap,
                Visibility = string.IsNullOrWhiteSpace(text) ? Visibility.Collapsed : Visibility.Visible
            };
        }

        internal static TextBox BuildInputTextBox(string text)
        {
            return new TextBox
            {
                Text = text ?? string.Empty,
                Height = 28,
                MinWidth = 54,
                TextAlignment = TextAlignment.Center,
                VerticalContentAlignment = VerticalAlignment.Center,
                Background = CardBrush(),
                Foreground = TextBrush(),
                BorderBrush = BorderBrush(),
                BorderThickness = new Thickness(1),
                Padding = new Thickness(4, 0, 4, 0),
                Template = BuildInputTemplate(),
                FocusVisualStyle = BuildFocusVisualStyle()
            };
        }

        internal static void SetInputErrorState(TextBox input, bool hasError)
        {
            if (input != null)
            {
                input.Tag = hasError ? "Error" : null;
            }
        }

        internal static Button BuildProfileButton(UIElement content, bool selected)
        {
            return new Button
            {
                Content = content,
                MinHeight = 46,
                Margin = new Thickness(2, 0, 2, 0),
                Padding = new Thickness(4, 5, 4, 5),
                Background = selected ? AccentLightBrush() : CardBrush(),
                BorderBrush = selected ? AccentBrush() : BorderBrush(),
                BorderThickness = new Thickness(1),
                Foreground = selected ? AccentTextBrush() : TextBrush(),
                Cursor = Cursors.Hand,
                Template = BuildButtonTemplate(ControlRadius().TopLeft)
            };
        }

        internal static Style BuildCheckBoxStyle()
        {
            var style = new Style(typeof(CheckBox));
            style.Setters.Add(new Setter(Control.ForegroundProperty, TextBrush()));
            style.Setters.Add(new Setter(Control.FontSizeProperty, 12.0));
            style.Setters.Add(new Setter(FrameworkElement.CursorProperty, Cursors.Hand));
            style.Setters.Add(new Setter(
                FrameworkElement.FocusVisualStyleProperty,
                BuildFocusVisualStyle()));
            style.Setters.Add(new Setter(Control.TemplateProperty, BuildCheckBoxTemplate()));
            return style;
        }

        private static ControlTemplate BuildCheckBoxTemplate()
        {
            var background = "{DynamicResource " + ResourceCard + "}";
            var border = "{DynamicResource " + ResourceBorder + "}";
            var muted = "{DynamicResource " + ResourceMuted + "}";
            var accent = "{DynamicResource " + ResourceAccent + "}";
            var check = "{DynamicResource " + ResourcePrimaryText + "}";
            var radius = IndicatorRadius().TopLeft.ToString(System.Globalization.CultureInfo.InvariantCulture);
            var xaml =
                "<ControlTemplate xmlns=\"http://schemas.microsoft.com/winfx/2006/xaml/presentation\" " +
                "xmlns:x=\"http://schemas.microsoft.com/winfx/2006/xaml\" TargetType=\"{x:Type CheckBox}\">" +
                "<Grid SnapsToDevicePixels=\"True\">" +
                "<Grid.ColumnDefinitions><ColumnDefinition Width=\"18\"/><ColumnDefinition Width=\"*\"/></Grid.ColumnDefinitions>" +
                "<Border x:Name=\"Box\" Width=\"16\" Height=\"16\" HorizontalAlignment=\"Left\" VerticalAlignment=\"Center\" " +
                "CornerRadius=\"" + radius + "\" Background=\"" + background + "\" BorderBrush=\"" + border + "\" BorderThickness=\"1\">" +
                "<Path x:Name=\"CheckMark\" Data=\"M 3,8 L 7,12 L 14,4\" Stroke=\"" + check + "\" StrokeThickness=\"2\" " +
                "StrokeStartLineCap=\"Round\" StrokeEndLineCap=\"Round\" Visibility=\"Collapsed\"/>" +
                "</Border>" +
                "<ContentPresenter Grid.Column=\"1\" Margin=\"8,0,0,0\" VerticalAlignment=\"Center\" RecognizesAccessKey=\"True\"/>" +
                "</Grid>" +
                "<ControlTemplate.Triggers>" +
                "<Trigger Property=\"IsChecked\" Value=\"True\"><Setter TargetName=\"Box\" Property=\"Background\" Value=\"" + accent + "\"/>" +
                "<Setter TargetName=\"Box\" Property=\"BorderBrush\" Value=\"" + accent + "\"/><Setter TargetName=\"CheckMark\" Property=\"Visibility\" Value=\"Visible\"/></Trigger>" +
                "<Trigger Property=\"IsMouseOver\" Value=\"True\"><Setter TargetName=\"Box\" Property=\"BorderBrush\" Value=\"" + muted + "\"/></Trigger>" +
                "<Trigger Property=\"IsKeyboardFocused\" Value=\"True\"><Setter TargetName=\"Box\" Property=\"BorderBrush\" Value=\"" + accent + "\"/>" +
                "<Setter TargetName=\"Box\" Property=\"BorderThickness\" Value=\"2\"/></Trigger>" +
                "<Trigger Property=\"IsEnabled\" Value=\"False\"><Setter Property=\"Opacity\" Value=\"0.42\"/></Trigger>" +
                "</ControlTemplate.Triggers></ControlTemplate>";
            return AddThemeResources(
                (ControlTemplate)System.Windows.Markup.XamlReader.Parse(xaml));
        }

        internal static Style BuildComboBoxStyle()
        {
            var style = new Style(typeof(ComboBox));
            style.Setters.Add(new Setter(Control.ForegroundProperty, TextBrush()));
            style.Setters.Add(new Setter(Control.BackgroundProperty, CardBrush()));
            style.Setters.Add(new Setter(Control.BorderBrushProperty, BorderBrush()));
            style.Setters.Add(new Setter(Control.BorderThicknessProperty, new Thickness(1)));
            style.Setters.Add(new Setter(Control.PaddingProperty, new Thickness(10, 0, 30, 0)));
            style.Setters.Add(new Setter(FrameworkElement.MinWidthProperty, 72.0));
            style.Setters.Add(new Setter(Control.TemplateProperty, BuildComboBoxTemplate()));
            style.Setters.Add(new Setter(ItemsControl.ItemContainerStyleProperty, BuildComboBoxItemStyle()));
            return style;
        }

        internal static Style BuildToolTipStyle()
        {
            var style = new Style(typeof(ToolTip));
            style.Setters.Add(new Setter(
                Control.ForegroundProperty,
                TextBrush()));
            style.Setters.Add(new Setter(
                Control.BackgroundProperty,
                SurfaceBrush()));
            style.Setters.Add(new Setter(
                Control.BorderBrushProperty,
                BorderBrush()));
            style.Setters.Add(new Setter(
                Control.BorderThicknessProperty,
                new Thickness(1)));
            style.Setters.Add(new Setter(
                Control.PaddingProperty,
                new Thickness(8, 5, 8, 5)));
            style.Setters.Add(new Setter(
                Control.FontSizeProperty,
                12.0));
            style.Setters.Add(new Setter(
                Control.FontFamilyProperty,
                new FontFamily(
                    "Segoe UI Variable Text, Microsoft YaHei UI, HarmonyOS Sans SC, MiSans, Segoe UI")));
            style.Setters.Add(new Setter(
                FrameworkElement.MaxWidthProperty,
                320.0));
            style.Setters.Add(new Setter(
                ToolTip.HasDropShadowProperty,
                false));

            var template = new ControlTemplate(typeof(ToolTip));
            var border = new FrameworkElementFactory(
                typeof(System.Windows.Controls.Border));
            border.SetValue(
                System.Windows.Controls.Border.BackgroundProperty,
                new TemplateBindingExtension(Control.BackgroundProperty));
            border.SetValue(
                System.Windows.Controls.Border.BorderBrushProperty,
                new TemplateBindingExtension(Control.BorderBrushProperty));
            border.SetValue(
                System.Windows.Controls.Border.BorderThicknessProperty,
                new TemplateBindingExtension(Control.BorderThicknessProperty));
            border.SetValue(
                System.Windows.Controls.Border.CornerRadiusProperty,
                ControlRadius());
            border.SetValue(
                System.Windows.Controls.Border.PaddingProperty,
                new TemplateBindingExtension(Control.PaddingProperty));
            border.SetValue(
                System.Windows.Controls.Border.SnapsToDevicePixelsProperty,
                true);

            var content = new FrameworkElementFactory(
                typeof(ContentPresenter));
            content.SetValue(
                ContentPresenter.RecognizesAccessKeyProperty,
                true);
            border.AppendChild(content);
            template.VisualTree = border;
            style.Setters.Add(new Setter(
                Control.TemplateProperty,
                template));
            return style;
        }

        internal static ToolTip AttachDismissableToolTip(
            Button button,
            string text)
        {
            if (button == null)
            {
                throw new ArgumentNullException("button");
            }

            var toolTip = new ToolTip
            {
                Content = text,
                Style = BuildToolTipStyle()
            };
            button.ToolTip = toolTip;
            button.PreviewMouseLeftButtonDown += delegate
            {
                DismissCommandToolTip(button);
            };
            button.Click += delegate
            {
                DismissCommandToolTip(button);
            };
            button.MouseLeave += delegate
            {
                ToolTipService.SetIsEnabled(button, true);
            };
            button.MouseEnter += delegate
            {
                ToolTipService.SetIsEnabled(button, true);
            };
            return toolTip;
        }

        private static void DismissCommandToolTip(Button button)
        {
            ToolTipService.SetIsEnabled(button, false);
            var toolTip = button.ToolTip as ToolTip;
            if (toolTip != null)
            {
                toolTip.IsOpen = false;
            }
        }

        private static ControlTemplate BuildComboBoxTemplate()
        {
            var background = "{DynamicResource " + ResourceCard + "}";
            var surface = "{DynamicResource " + ResourceSurface + "}";
            var border = "{DynamicResource " + ResourceBorder + "}";
            var muted = "{DynamicResource " + ResourceMuted + "}";
            var accent = "{DynamicResource " + ResourceAccent + "}";
            var radius = ControlRadius().TopLeft.ToString(System.Globalization.CultureInfo.InvariantCulture);
            var xaml =
                "<ControlTemplate xmlns=\"http://schemas.microsoft.com/winfx/2006/xaml/presentation\" " +
                "xmlns:x=\"http://schemas.microsoft.com/winfx/2006/xaml\" TargetType=\"{x:Type ComboBox}\">" +
                "<Grid SnapsToDevicePixels=\"True\">" +
                "<Border x:Name=\"Chrome\" CornerRadius=\"" + radius + "\" Background=\"" + background + "\" " +
                "BorderBrush=\"" + border + "\" BorderThickness=\"{TemplateBinding BorderThickness}\">" +
                "<Grid><ContentPresenter Margin=\"{TemplateBinding Padding}\" VerticalAlignment=\"Center\" HorizontalAlignment=\"Left\" " +
                "Content=\"{TemplateBinding SelectionBoxItem}\" ContentTemplate=\"{TemplateBinding SelectionBoxItemTemplate}\" " +
                "ContentStringFormat=\"{TemplateBinding SelectionBoxItemStringFormat}\"/>" +
                "<ToggleButton x:Name=\"DropDownToggle\" Focusable=\"False\" Background=\"Transparent\" BorderThickness=\"0\" " +
                "IsChecked=\"{Binding IsDropDownOpen, RelativeSource={RelativeSource TemplatedParent}, Mode=TwoWay}\" HorizontalAlignment=\"Stretch\">" +
                "<ToggleButton.Template><ControlTemplate TargetType=\"{x:Type ToggleButton}\"><Grid Background=\"Transparent\">" +
                "<Path Width=\"8\" Height=\"5\" Data=\"M 0,0 L 4,4 L 8,0\" Stroke=\"" + muted + "\" StrokeThickness=\"1.5\" " +
                "StrokeStartLineCap=\"Round\" StrokeEndLineCap=\"Round\" HorizontalAlignment=\"Right\" Margin=\"0,0,11,0\" VerticalAlignment=\"Center\"/>" +
                "</Grid></ControlTemplate></ToggleButton.Template></ToggleButton></Grid></Border>" +
                "<Popup x:Name=\"PART_Popup\" Placement=\"Bottom\" IsOpen=\"{TemplateBinding IsDropDownOpen}\" PopupAnimation=\"None\" AllowsTransparency=\"True\" StaysOpen=\"False\" Focusable=\"False\">" +
                "<Border Margin=\"0,4,0,0\" MinWidth=\"{Binding ActualWidth, RelativeSource={RelativeSource TemplatedParent}}\" " +
                "MaxHeight=\"{TemplateBinding MaxDropDownHeight}\" CornerRadius=\"" + radius + "\" Background=\"" + surface + "\" BorderBrush=\"" + border + "\" BorderThickness=\"1\" Padding=\"2\">" +
                "<ScrollViewer CanContentScroll=\"True\"><ItemsPresenter/></ScrollViewer></Border></Popup></Grid>" +
                "<ControlTemplate.Triggers>" +
                "<Trigger Property=\"IsMouseOver\" Value=\"True\"><Setter TargetName=\"Chrome\" Property=\"BorderBrush\" Value=\"" + muted + "\"/></Trigger>" +
                "<Trigger Property=\"IsKeyboardFocusWithin\" Value=\"True\"><Setter TargetName=\"Chrome\" Property=\"BorderBrush\" Value=\"" + accent + "\"/>" +
                "<Setter TargetName=\"Chrome\" Property=\"BorderThickness\" Value=\"2\"/></Trigger>" +
                "<Trigger Property=\"IsEnabled\" Value=\"False\"><Setter Property=\"Opacity\" Value=\"0.42\"/></Trigger>" +
                "</ControlTemplate.Triggers></ControlTemplate>";
            return AddThemeResources(
                (ControlTemplate)System.Windows.Markup.XamlReader.Parse(xaml));
        }

        private static Style BuildComboBoxItemStyle()
        {
            var style = new Style(typeof(ComboBoxItem));
            style.Setters.Add(new Setter(Control.ForegroundProperty, TextBrush()));
            style.Setters.Add(new Setter(Control.BackgroundProperty, TransparentBrush()));
            style.Setters.Add(new Setter(Control.PaddingProperty, new Thickness(8, 6, 8, 6)));
            style.Setters.Add(new Setter(Control.HorizontalContentAlignmentProperty, HorizontalAlignment.Stretch));
            style.Setters.Add(new Setter(Control.TemplateProperty, BuildComboBoxItemTemplate()));
            return style;
        }

        private static ControlTemplate BuildComboBoxItemTemplate()
        {
            var hover = "{DynamicResource " + ResourceHover + "}";
            var accent = "{DynamicResource " + ResourceAccent + "}";
            var radius = IndicatorRadius().TopLeft.ToString(System.Globalization.CultureInfo.InvariantCulture);
            var xaml =
                "<ControlTemplate xmlns=\"http://schemas.microsoft.com/winfx/2006/xaml/presentation\" " +
                "xmlns:x=\"http://schemas.microsoft.com/winfx/2006/xaml\" TargetType=\"{x:Type ComboBoxItem}\">" +
                "<Border x:Name=\"ItemChrome\" CornerRadius=\"" + radius + "\" Background=\"{TemplateBinding Background}\" Padding=\"{TemplateBinding Padding}\">" +
                "<ContentPresenter VerticalAlignment=\"Center\"/></Border><ControlTemplate.Triggers>" +
                "<Trigger Property=\"IsHighlighted\" Value=\"True\"><Setter TargetName=\"ItemChrome\" Property=\"Background\" Value=\"" + hover + "\"/></Trigger>" +
                "<Trigger Property=\"IsSelected\" Value=\"True\"><Setter TargetName=\"ItemChrome\" Property=\"BorderBrush\" Value=\"" + accent + "\"/>" +
                "<Setter TargetName=\"ItemChrome\" Property=\"BorderThickness\" Value=\"1\"/></Trigger>" +
                "<Trigger Property=\"IsEnabled\" Value=\"False\"><Setter Property=\"Opacity\" Value=\"0.42\"/></Trigger>" +
                "</ControlTemplate.Triggers></ControlTemplate>";
            return AddThemeResources(
                (ControlTemplate)System.Windows.Markup.XamlReader.Parse(xaml));
        }

        internal static ControlTemplate BuildButtonTemplate(double radius)
        {
            var template = new ControlTemplate(typeof(Button));
            var borderEl = new FrameworkElementFactory(typeof(System.Windows.Controls.Border));
            borderEl.Name = "Chrome";
            borderEl.SetValue(System.Windows.Controls.Border.BackgroundProperty, new TemplateBindingExtension(Control.BackgroundProperty));
            borderEl.SetValue(System.Windows.Controls.Border.BorderBrushProperty, new TemplateBindingExtension(Control.BorderBrushProperty));
            borderEl.SetValue(System.Windows.Controls.Border.BorderThicknessProperty, new TemplateBindingExtension(Control.BorderThicknessProperty));
            borderEl.SetValue(System.Windows.Controls.Border.CornerRadiusProperty, new CornerRadius(radius));
            borderEl.SetValue(System.Windows.Controls.Border.PaddingProperty, new TemplateBindingExtension(Control.PaddingProperty));

            var content = new FrameworkElementFactory(typeof(ContentPresenter));
            content.SetValue(ContentPresenter.HorizontalAlignmentProperty, HorizontalAlignment.Center);
            content.SetValue(ContentPresenter.VerticalAlignmentProperty, VerticalAlignment.Center);
            content.SetValue(ContentPresenter.RecognizesAccessKeyProperty, true);
            borderEl.AppendChild(content);
            template.VisualTree = borderEl;

            var hover = new Trigger { Property = UIElement.IsMouseOverProperty, Value = true };
            hover.Setters.Add(new Setter(Control.ForegroundProperty, HoverTextBrush()));
            template.Triggers.Add(hover);

            var primaryHover = new MultiTrigger();
            primaryHover.Conditions.Add(new Condition(UIElement.IsMouseOverProperty, true));
            primaryHover.Conditions.Add(new Condition(FrameworkElement.TagProperty, "Primary"));
            primaryHover.Setters.Add(new Setter(Control.ForegroundProperty, PrimaryTextBrush()));
            template.Triggers.Add(primaryHover);

            var pressed = new Trigger { Property = ButtonBase.IsPressedProperty, Value = true };
            pressed.Setters.Add(new Setter(UIElement.OpacityProperty, 0.78));
            template.Triggers.Add(pressed);

            var disabled = new Trigger { Property = UIElement.IsEnabledProperty, Value = false };
            disabled.Setters.Add(new Setter(UIElement.OpacityProperty, 0.42));
            template.Triggers.Add(disabled);

            var focused = new Trigger { Property = UIElement.IsKeyboardFocusedProperty, Value = true };
            focused.Setters.Add(new Setter(System.Windows.Controls.Border.BorderBrushProperty, AccentBrush(), "Chrome"));
            focused.Setters.Add(new Setter(System.Windows.Controls.Border.BorderThicknessProperty, new Thickness(2), "Chrome"));
            template.Triggers.Add(focused);

            var primaryFocused = new MultiTrigger();
            primaryFocused.Conditions.Add(new Condition(UIElement.IsKeyboardFocusedProperty, true));
            primaryFocused.Conditions.Add(new Condition(FrameworkElement.TagProperty, "Primary"));
            primaryFocused.Setters.Add(new Setter(System.Windows.Controls.Border.BorderBrushProperty,
                PrimaryTextBrush(), "Chrome"));
            primaryFocused.Setters.Add(new Setter(System.Windows.Controls.Border.BorderThicknessProperty, new Thickness(2), "Chrome"));
            template.Triggers.Add(primaryFocused);

            return template;
        }

        internal static ControlTemplate BuildInputTemplate()
        {
            var template = new ControlTemplate(typeof(TextBox));
            var borderEl = new FrameworkElementFactory(typeof(System.Windows.Controls.Border));
            borderEl.Name = "InputChrome";
            borderEl.SetValue(System.Windows.Controls.Border.BackgroundProperty, new TemplateBindingExtension(Control.BackgroundProperty));
            borderEl.SetValue(System.Windows.Controls.Border.BorderBrushProperty, new TemplateBindingExtension(Control.BorderBrushProperty));
            borderEl.SetValue(System.Windows.Controls.Border.BorderThicknessProperty, new TemplateBindingExtension(Control.BorderThicknessProperty));
            borderEl.SetValue(System.Windows.Controls.Border.CornerRadiusProperty, ControlRadius());

            var contentHost = new FrameworkElementFactory(typeof(ScrollViewer));
            contentHost.Name = "PART_ContentHost";
            borderEl.AppendChild(contentHost);
            template.VisualTree = borderEl;

            var hover = new Trigger { Property = UIElement.IsMouseOverProperty, Value = true };
            hover.Setters.Add(new Setter(System.Windows.Controls.Border.BorderBrushProperty, MutedBrush(), "InputChrome"));
            template.Triggers.Add(hover);

            var focused = new Trigger { Property = UIElement.IsKeyboardFocusedProperty, Value = true };
            focused.Setters.Add(new Setter(System.Windows.Controls.Border.BorderBrushProperty, AccentBrush(), "InputChrome"));
            focused.Setters.Add(new Setter(System.Windows.Controls.Border.BorderThicknessProperty, new Thickness(2), "InputChrome"));
            template.Triggers.Add(focused);

            var invalid = new Trigger { Property = Validation.HasErrorProperty, Value = true };
            invalid.Setters.Add(new Setter(System.Windows.Controls.Border.BorderBrushProperty, ErrorBrush(), "InputChrome"));
            invalid.Setters.Add(new Setter(System.Windows.Controls.Border.BorderThicknessProperty, new Thickness(2), "InputChrome"));
            template.Triggers.Add(invalid);

            var explicitError = new Trigger { Property = FrameworkElement.TagProperty, Value = "Error" };
            explicitError.Setters.Add(new Setter(System.Windows.Controls.Border.BorderBrushProperty, ErrorBrush(), "InputChrome"));
            explicitError.Setters.Add(new Setter(System.Windows.Controls.Border.BorderThicknessProperty, new Thickness(2), "InputChrome"));
            template.Triggers.Add(explicitError);

            var disabled = new Trigger { Property = UIElement.IsEnabledProperty, Value = false };
            disabled.Setters.Add(new Setter(UIElement.OpacityProperty, 0.42));
            template.Triggers.Add(disabled);
            return template;
        }

        internal static ControlTemplate BuildSliderTemplate(string accent, string track, string thumb)
        {
            return BuildSliderTemplateCore(accent, track, thumb, 32);
        }

        internal static Style BuildCompactSliderStyle()
        {
            var style = new Style(typeof(Slider));
            style.Setters.Add(new Setter(FrameworkElement.HeightProperty, 28.0));
            style.Setters.Add(new Setter(Control.TemplateProperty, BuildCompactSliderTemplate(null, null, null)));
            style.Setters.Add(new Setter(Control.ForegroundProperty, AccentBrush()));
            style.Setters.Add(new Setter(Control.BackgroundProperty, SliderTrackBrush()));
            return style;
        }

        internal static ControlTemplate BuildCompactSliderTemplate(string accent, string track, string thumb)
        {
            return BuildSliderTemplateCore(accent, track, thumb, 28);
        }

        private static ControlTemplate BuildSliderTemplateCore(string accent, string track, string thumb, int height)
        {
            accent = "{DynamicResource " + ResourceAccent + "}";
            track = "{DynamicResource " + ResourceSliderTrack + "}";
            thumb = "{DynamicResource " + ResourceSliderThumb + "}";
            var focusRadius = ControlRadius().TopLeft.ToString(System.Globalization.CultureInfo.InvariantCulture);
            var xaml =
                "<ControlTemplate xmlns=\"http://schemas.microsoft.com/winfx/2006/xaml/presentation\" " +
                "xmlns:x=\"http://schemas.microsoft.com/winfx/2006/xaml\" " +
                "TargetType=\"{x:Type Slider}\">" +
                "<Grid Height=\"" + height + "\" SnapsToDevicePixels=\"False\">" +
                "<Border x:Name=\"FocusChrome\" BorderBrush=\"Transparent\" BorderThickness=\"2\" CornerRadius=\"" + focusRadius + "\" IsHitTestVisible=\"False\" />" +
                "<Track x:Name=\"PART_Track\" VerticalAlignment=\"Center\">" +
                "<Track.DecreaseRepeatButton>" +
                "<RepeatButton Focusable=\"False\">" +
                "<RepeatButton.Template><ControlTemplate TargetType=\"{x:Type RepeatButton}\">" +
                "<Border Height=\"4\" CornerRadius=\"2\" Background=\"" + accent + "\" VerticalAlignment=\"Center\" />" +
                "</ControlTemplate></RepeatButton.Template>" +
                "</RepeatButton>" +
                "</Track.DecreaseRepeatButton>" +
                "<Track.IncreaseRepeatButton>" +
                "<RepeatButton Focusable=\"False\">" +
                "<RepeatButton.Template><ControlTemplate TargetType=\"{x:Type RepeatButton}\">" +
                "<Border Height=\"4\" CornerRadius=\"2\" Background=\"" + track + "\" VerticalAlignment=\"Center\" />" +
                "</ControlTemplate></RepeatButton.Template>" +
                "</RepeatButton>" +
                "</Track.IncreaseRepeatButton>" +
                "<Track.Thumb>" +
                "<Thumb Width=\"20\" Height=\"20\" BorderThickness=\"0\">" +
                "<Thumb.Template><ControlTemplate TargetType=\"{x:Type Thumb}\">" +
                "<Grid Width=\"20\" Height=\"20\">" +
                "<Ellipse Width=\"20\" Height=\"20\" Fill=\"" + thumb + "\" Stroke=\"" + accent + "\" StrokeThickness=\"2\" />" +
                "<Ellipse Width=\"8\" Height=\"8\" Fill=\"" + accent + "\" />" +
                "</Grid>" +
                "</ControlTemplate></Thumb.Template>" +
                "</Thumb>" +
                "</Track.Thumb>" +
                "</Track>" +
                "</Grid>" +
                "<ControlTemplate.Triggers>" +
                "<Trigger Property=\"IsKeyboardFocused\" Value=\"True\">" +
                "<Setter TargetName=\"FocusChrome\" Property=\"BorderBrush\" Value=\"" + accent + "\" />" +
                "</Trigger>" +
                "</ControlTemplate.Triggers>" +
                "</ControlTemplate>";

            return AddThemeResources(
                (ControlTemplate)System.Windows.Markup.XamlReader.Parse(xaml));
        }

        internal static Style BuildScrollBarStyle()
        {
            var style = new Style(typeof(ScrollBar));
            style.Setters.Add(new Setter(FrameworkElement.WidthProperty, 8.0));
            style.Setters.Add(new Setter(FrameworkElement.MinWidthProperty, 8.0));
            style.Setters.Add(new Setter(Control.BackgroundProperty, TransparentBrush()));
            style.Setters.Add(new Setter(Control.BorderThicknessProperty, new Thickness(0)));
            style.Setters.Add(new Setter(Control.TemplateProperty, BuildScrollBarTemplate()));
            return style;
        }

        internal static ControlTemplate BuildScrollBarTemplate()
        {
            var thumb = "{DynamicResource " + ResourceScroll + "}";
            var xaml =
                "<ControlTemplate xmlns=\"http://schemas.microsoft.com/winfx/2006/xaml/presentation\" " +
                "xmlns:x=\"http://schemas.microsoft.com/winfx/2006/xaml\" TargetType=\"{x:Type ScrollBar}\">" +
                "<Grid Width=\"8\" Background=\"Transparent\">" +
                "<Track x:Name=\"PART_Track\" IsDirectionReversed=\"True\" Focusable=\"False\" " +
                "Minimum=\"{TemplateBinding Minimum}\" Maximum=\"{TemplateBinding Maximum}\" Value=\"{TemplateBinding Value}\" " +
                "ViewportSize=\"{TemplateBinding ViewportSize}\">" +
                "<Track.DecreaseRepeatButton><RepeatButton Command=\"{x:Static ScrollBar.PageUpCommand}\" " +
                "CommandTarget=\"{Binding RelativeSource={RelativeSource TemplatedParent}}\" Focusable=\"False\" Opacity=\"0\"/></Track.DecreaseRepeatButton>" +
                "<Track.Thumb><Thumb Width=\"8\" MinHeight=\"24\" Focusable=\"False\">" +
                "<Thumb.Template><ControlTemplate TargetType=\"{x:Type Thumb}\">" +
                "<Border x:Name=\"ThumbChrome\" Width=\"6\" Margin=\"1,2\" CornerRadius=\"4\" Background=\"" + thumb + "\"/>" +
                "</ControlTemplate></Thumb.Template></Thumb></Track.Thumb>" +
                "<Track.IncreaseRepeatButton><RepeatButton Command=\"{x:Static ScrollBar.PageDownCommand}\" " +
                "CommandTarget=\"{Binding RelativeSource={RelativeSource TemplatedParent}}\" Focusable=\"False\" Opacity=\"0\"/></Track.IncreaseRepeatButton>" +
                "</Track></Grid><ControlTemplate.Triggers>" +
                "<Trigger Property=\"IsEnabled\" Value=\"False\"><Setter Property=\"Opacity\" Value=\"0.35\"/></Trigger>" +
                "</ControlTemplate.Triggers></ControlTemplate>";
            return AddThemeResources(
                (ControlTemplate)System.Windows.Markup.XamlReader.Parse(xaml));
        }

        internal static Style BuildScrollThumbStyle()
        {
            var style = new Style(typeof(Thumb));
            var template = new ControlTemplate(typeof(Thumb));
            var borderEl = new FrameworkElementFactory(typeof(System.Windows.Controls.Border));
            borderEl.SetValue(System.Windows.Controls.Border.BackgroundProperty, ScrollBrush());
            borderEl.SetValue(System.Windows.Controls.Border.CornerRadiusProperty, new CornerRadius(4));
            template.VisualTree = borderEl;
            style.Setters.Add(new Setter(Control.TemplateProperty, template));
            return style;
        }

        internal static Style BuildScrollButtonStyle()
        {
            var style = new Style(typeof(RepeatButton));
            style.Setters.Add(new Setter(Control.BackgroundProperty, TransparentBrush()));
            style.Setters.Add(new Setter(Control.BorderThicknessProperty, new Thickness(0)));
            return style;
        }

    }

    internal static class WpfPanelChildOrder
    {
        internal static void Place(
            Panel panel,
            UIElement child,
            int desiredIndex)
        {
            if (panel == null)
            {
                throw new ArgumentNullException("panel");
            }
            if (child == null)
            {
                throw new ArgumentNullException("child");
            }

            desiredIndex = Math.Max(
                0,
                Math.Min(desiredIndex, panel.Children.Count));
            var currentIndex = panel.Children.IndexOf(child);
            if (currentIndex == desiredIndex)
            {
                return;
            }

            IInputElement focusedElement = null;
            if (currentIndex >= 0 && child.IsKeyboardFocusWithin)
            {
                focusedElement = Keyboard.FocusedElement;
            }
            IInputElement capturedElement = null;
            if (currentIndex >= 0 && child.IsMouseCaptureWithin)
            {
                capturedElement = Mouse.Captured;
            }

            if (currentIndex >= 0)
            {
                panel.Children.RemoveAt(currentIndex);
            }
            desiredIndex = Math.Max(
                0,
                Math.Min(desiredIndex, panel.Children.Count));
            panel.Children.Insert(desiredIndex, child);

            if (focusedElement != null &&
                !object.ReferenceEquals(
                    Keyboard.FocusedElement,
                    focusedElement))
            {
                Keyboard.Focus(focusedElement);
            }
            if (capturedElement != null &&
                !object.ReferenceEquals(
                    Mouse.Captured,
                    capturedElement))
            {
                Mouse.Capture(capturedElement);
            }
        }
    }
}

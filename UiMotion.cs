using System;
using System.Collections.Generic;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;

namespace LumaDeckApp
{
    internal sealed class MotionPolicy
    {
        internal const int ContinuousInputMilliseconds = 0;
        internal const int PressMilliseconds = 60;
        internal const int HoverMilliseconds = 80;
        internal const int StatusMilliseconds = 120;
        internal const int FlyoutMilliseconds = 120;
        internal const int PageMilliseconds = 140;
        internal const int TransitionMilliseconds = PageMilliseconds;
        internal const int SuccessHoldMilliseconds = 1200;

        private static bool userEffectsEnabled = true;
        private static bool clientAreaAnimation =
            SystemParameters.ClientAreaAnimation;
        private static bool menuAnimation = SystemParameters.MenuAnimation;
        private static bool highContrast = SystemParameters.HighContrast;
        private static MotionPolicy current = CreateCurrent();

        private MotionPolicy(
            bool animationsEnabled,
            bool userEffectsEnabled)
        {
            AnimationsEnabled = animationsEnabled;
            UserEffectsEnabled = userEffectsEnabled;
        }

        internal bool AnimationsEnabled { get; private set; }
        internal bool UserEffectsEnabled { get; private set; }

        internal static MotionPolicy Current
        {
            get { return current; }
        }

        internal static void ApplySettings(AppSettings settings)
        {
            userEffectsEnabled =
                settings == null || settings.EnableMotion;
            var updated = CreateCurrent();
            var changed =
                updated.AnimationsEnabled != current.AnimationsEnabled ||
                updated.UserEffectsEnabled != current.UserEffectsEnabled;
            current = updated;
            if (changed)
            {
                Theme.NotifyThemeChanged();
            }
        }

        internal static MotionPolicy For(AppSettings settings)
        {
            return For(
                settings,
                SystemParameters.ClientAreaAnimation,
                SystemParameters.HighContrast);
        }

        internal static MotionPolicy For(
            AppSettings settings,
            bool clientAreaAnimation,
            bool highContrast)
        {
            var userEnabled = settings == null || settings.EnableMotion;
            return new MotionPolicy(
                userEnabled &&
                clientAreaAnimation &&
                SystemParameters.MenuAnimation &&
                !highContrast,
                userEnabled);
        }

        internal static bool RefreshSystemPolicy(
            bool clientAreaAnimationEnabled,
            bool highContrastEnabled)
        {
            return RefreshSystemPreferences(
                clientAreaAnimationEnabled,
                SystemParameters.MenuAnimation,
                highContrastEnabled);
        }

        internal static bool RefreshSystemPreferences(
            bool clientAreaAnimationEnabled,
            bool menuAnimationEnabled,
            bool highContrastEnabled)
        {
            clientAreaAnimation = clientAreaAnimationEnabled;
            menuAnimation = menuAnimationEnabled;
            highContrast = highContrastEnabled;
            var updated = CreateCurrent();
            var changed =
                updated.AnimationsEnabled != current.AnimationsEnabled ||
                updated.UserEffectsEnabled != current.UserEffectsEnabled;
            current = updated;
            return changed;
        }

        private static MotionPolicy CreateCurrent()
        {
            return new MotionPolicy(
                userEffectsEnabled &&
                clientAreaAnimation &&
                menuAnimation &&
                !highContrast,
                userEffectsEnabled);
        }
    }

    internal static class TransparencyPolicy
    {
        private static bool userEnabled = true;

        internal static bool UserEnabled
        {
            get { return userEnabled; }
        }

        internal static void ApplySettings(AppSettings settings)
        {
            var updated = settings == null || settings.EnableTransparency;
            if (updated == userEnabled)
            {
                return;
            }

            userEnabled = updated;
            Theme.NotifyThemeChanged();
        }

        internal static bool IsEnabled()
        {
            return userEnabled &&
                SystemTheme.TransparencyEffectsEnabled &&
                !SystemParameters.HighContrast;
        }

        internal static bool IsEnabled(AppSettings settings)
        {
            return IsEnabled(
                settings,
                SystemTheme.TransparencyEffectsEnabled,
                SystemParameters.HighContrast);
        }

        internal static bool IsEnabled(
            AppSettings settings,
            bool transparencyEffectsEnabled,
            bool highContrast)
        {
            var preferenceEnabled = settings == null || settings.EnableTransparency;
            return preferenceEnabled &&
                transparencyEffectsEnabled &&
                !highContrast;
        }
    }

    internal interface IFlyoutEntranceAdapter
    {
        void Begin(
            FrameworkElement element,
            bool animationsEnabled);
    }

    internal static class WpfHoverFillAdapter
    {
        private static readonly DependencyProperty HoverFillStateProperty =
            DependencyProperty.RegisterAttached(
                "HoverFillState",
                typeof(HoverFillState),
                typeof(WpfHoverFillAdapter),
                new PropertyMetadata(null));

        internal static void Bind(Button button)
        {
            if (button == null)
            {
                return;
            }

            var state = button.GetValue(HoverFillStateProperty)
                as HoverFillState;
            if (state != null)
            {
                return;
            }

            state = new HoverFillState(button);
            button.SetValue(HoverFillStateProperty, state);
            state.Attach();
        }

        private sealed class HoverFillState
        {
            private readonly Button button;
            private Brush normalBrush;
            private int generation;
            private bool isHovered;
            private bool isRestoring;
            private bool isThemeSubscribed;

            internal HoverFillState(Button button)
            {
                this.button = button;
                normalBrush = button.Background ?? Brushes.Transparent;
            }

            internal void Attach()
            {
                button.MouseEnter += OnMouseEnter;
                button.MouseLeave += OnMouseLeave;
                button.Loaded += OnLoaded;
                button.Unloaded += OnUnloaded;
                if (button.IsLoaded)
                {
                    SubscribeThemeChanged();
                }
            }

            private void OnLoaded(object sender, RoutedEventArgs e)
            {
                SubscribeThemeChanged();
            }

            private void OnUnloaded(object sender, RoutedEventArgs e)
            {
                UnsubscribeThemeChanged();
            }

            private void SubscribeThemeChanged()
            {
                if (isThemeSubscribed)
                {
                    return;
                }

                Theme.ThemeChanged += OnThemeChanged;
                isThemeSubscribed = true;
            }

            private void UnsubscribeThemeChanged()
            {
                if (!isThemeSubscribed)
                {
                    return;
                }

                Theme.ThemeChanged -= OnThemeChanged;
                isThemeSubscribed = false;
            }

            private void OnMouseEnter(object sender, MouseEventArgs e)
            {
                if (!isHovered && !isRestoring)
                {
                    normalBrush = button.Background ?? Brushes.Transparent;
                }
                isHovered = true;
                isRestoring = false;
                var hoverGeneration = ++generation;
                var hoverBrush = ResolveHoverBrush(button);
                Animate(
                    button,
                    hoverBrush,
                    delegate
                    {
                        if (hoverGeneration == generation && isHovered)
                        {
                            button.Background = hoverBrush;
                        }
                    });
            }

            private void OnMouseLeave(object sender, MouseEventArgs e)
            {
                var restoreGeneration = ++generation;
                isHovered = false;
                isRestoring = true;
                var restoreBrush = normalBrush ?? Brushes.Transparent;
                Animate(
                    button,
                    restoreBrush,
                    delegate
                    {
                        if (restoreGeneration == generation && isRestoring)
                        {
                            button.Background = restoreBrush;
                            isRestoring = false;
                        }
                    });
            }

            private void OnThemeChanged(object sender, EventArgs e)
            {
                if (isHovered)
                {
                    generation += 1;
                    button.Background = ResolveHoverBrush(button);
                }
                else if (isRestoring)
                {
                    generation += 1;
                    button.Background = normalBrush ?? Brushes.Transparent;
                    isRestoring = false;
                }
            }
        }

        internal static ColorAnimation CreateAnimation(
            Color from,
            Color to)
        {
            return new ColorAnimation(
                from,
                to,
                TimeSpan.FromMilliseconds(
                    MotionPolicy.HoverMilliseconds))
            {
                EasingFunction = new QuinticEase
                {
                    EasingMode = EasingMode.EaseOut
                }
            };
        }

        private static Brush ResolveHoverBrush(Button button)
        {
            var role = Convert.ToString(button.Tag);
            if (string.Equals(
                role,
                "Close",
                StringComparison.Ordinal))
            {
                return Theme.CloseHoverBrush();
            }
            if (string.Equals(
                role,
                "Primary",
                StringComparison.Ordinal))
            {
                return Theme.PrimaryHoverBrush();
            }
            return Theme.HoverBrush();
        }

        private static void Animate(
            Button button,
            Brush target,
            Action completed)
        {
            var from = BrushColor(button.Background);
            var to = BrushColor(target);
            var brush = new SolidColorBrush(from);
            button.Background = brush;
            if (!MotionPolicy.Current.AnimationsEnabled)
            {
                button.Background = target;
                if (completed != null)
                {
                    completed();
                }
                return;
            }

            var animation = CreateAnimation(from, to);
            animation.Completed += delegate
            {
                brush.BeginAnimation(
                    SolidColorBrush.ColorProperty,
                    null);
                if (completed != null)
                {
                    completed();
                }
            };
            brush.BeginAnimation(
                SolidColorBrush.ColorProperty,
                animation);
        }

        private static Color BrushColor(Brush brush)
        {
            var solid = brush as SolidColorBrush;
            return solid == null
                ? Colors.Transparent
                : solid.Color;
        }
    }

    // Theme retains control binding/lifetime; this adapter owns opacity execution.
    internal static class WpfOpacityMotionAdapter
    {
        private sealed class ActiveMotion
        {
            internal WeakReference Element;
            internal bool ResetTransform;
        }

        private static readonly List<ActiveMotion> active = new List<ActiveMotion>();

        internal static void Track(UIElement element, bool resetTransform)
        {
            Forget(element);
            active.Add(new ActiveMotion
            {
                Element = new WeakReference(element),
                ResetTransform = resetTransform
            });
        }

        internal static void Forget(UIElement element)
        {
            for (var index = active.Count - 1; index >= 0; index--)
            {
                var target = active[index].Element.Target;
                if (target == null || ReferenceEquals(target, element))
                {
                    active.RemoveAt(index);
                }
            }
        }

        internal static void FinishWhenDisabled()
        {
            if (MotionPolicy.Current.AnimationsEnabled) { return; }
            foreach (var motion in active)
            {
                var element = motion.Element.Target as UIElement;
                if (element == null) { continue; }
                element.BeginAnimation(UIElement.OpacityProperty, null);
                element.Opacity = 1;
                if (motion.ResetTransform)
                {
                    element.RenderTransform = Transform.Identity;
                }
            }
            active.Clear();
        }

        internal static void Animate(
            UIElement element, double? from, double target, TimeSpan duration)
        {
            if (!MotionPolicy.Current.AnimationsEnabled)
            {
                Forget(element);
                element.BeginAnimation(UIElement.OpacityProperty, null);
                element.Opacity = target;
                return;
            }
            Track(element, false);
            var animation = new DoubleAnimation
            {
                From = from,
                To = target,
                Duration = new Duration(duration),
                EasingFunction = new QuinticEase { EasingMode = EasingMode.EaseOut }
            };
            animation.Completed += delegate { Forget(element); };
            element.BeginAnimation(UIElement.OpacityProperty, animation);
        }
    }

    internal static class WpfPageTransitionAdapter
    {
        internal static void Apply(
            FrameworkElement element,
            bool animationsEnabled)
        {
            if (element == null)
            {
                return;
            }

            WpfOpacityMotionAdapter.Forget(element);
            element.BeginAnimation(
                UIElement.OpacityProperty,
                null);
            if (!animationsEnabled)
            {
                element.Opacity = 1;
                element.RenderTransform = Transform.Identity;
                return;
            }

            var translate = new TranslateTransform(0, 2);
            element.RenderTransform = translate;
            element.Opacity = 0;
            var duration = new Duration(
                TimeSpan.FromMilliseconds(
                    MotionPolicy.PageMilliseconds));
            var easing = new QuinticEase
            {
                EasingMode = EasingMode.EaseOut
            };
            var opacity = new DoubleAnimation(0, 1, duration)
            {
                EasingFunction = easing
            };
            WpfOpacityMotionAdapter.Track(element, true);
            opacity.Completed += delegate
            {
                WpfOpacityMotionAdapter.Forget(element);
                element.BeginAnimation(
                    UIElement.OpacityProperty,
                    null);
                element.Opacity = 1;
                element.RenderTransform = Transform.Identity;
            };
            element.BeginAnimation(
                UIElement.OpacityProperty,
                opacity);
            translate.BeginAnimation(
                TranslateTransform.YProperty,
                new DoubleAnimation(2, 0, duration)
                {
                    EasingFunction = easing
                });
        }
    }

    internal sealed class WpfFlyoutEntranceAdapter :
        IFlyoutEntranceAdapter
    {
        public void Begin(
            FrameworkElement element,
            bool animationsEnabled)
        {
            Apply(element, animationsEnabled);
        }

        internal static void Apply(
            FrameworkElement element,
            bool animationsEnabled)
        {
            if (element == null)
            {
                return;
            }

            WpfOpacityMotionAdapter.Forget(element);
            element.BeginAnimation(
                UIElement.OpacityProperty,
                null);
            if (!animationsEnabled)
            {
                element.Opacity = 1;
                element.RenderTransform = Transform.Identity;
                return;
            }

            var window = element as Window;
            var translate = window == null
                ? new TranslateTransform(0, 4)
                : null;
            element.RenderTransform = translate == null
                ? Transform.Identity
                : translate;
            element.Opacity = 0;

            var duration = new Duration(TimeSpan.FromMilliseconds(
                MotionPolicy.FlyoutMilliseconds));
            var easing = new QuinticEase
            {
                EasingMode = EasingMode.EaseOut
            };
            var opacity = new DoubleAnimation(0, 1, duration)
            {
                EasingFunction = easing
            };
            WpfOpacityMotionAdapter.Track(element, true);
            opacity.Completed += delegate
            {
                WpfOpacityMotionAdapter.Forget(element);
                element.BeginAnimation(
                    UIElement.OpacityProperty,
                    null);
                element.Opacity = 1;
                element.RenderTransform = Transform.Identity;
            };
            element.BeginAnimation(
                UIElement.OpacityProperty,
                opacity);
            if (translate != null)
            {
                translate.BeginAnimation(
                    TranslateTransform.YProperty,
                    new DoubleAnimation(4, 0, duration)
                    {
                        EasingFunction = easing
                    });
            }
        }
    }
}

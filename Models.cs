using System;
using System.Collections.Generic;
using System.Globalization;

namespace LumaDeckApp
{
    internal sealed class AppState
    {
        public AppState()
        {
            Language = DetectLanguage();
            Monitors = new List<MonitorInfo>();
            Localizer.CurrentLanguage = Language;
        }

        public AppLanguage Language { get; set; }
        public List<MonitorInfo> Monitors { get; set; }

        internal static AppLanguage DetectLanguage()
        {
            try
            {
                return string.Equals(CultureInfo.CurrentUICulture.TwoLetterISOLanguageName, "zh", StringComparison.OrdinalIgnoreCase)
                    ? AppLanguage.Chinese
                    : AppLanguage.English;
            }
            catch
            {
                return AppLanguage.English;
            }
        }
    }

    internal enum AppLanguage
    {
        Chinese,
        English
    }

    internal enum AppThemePreference
    {
        System,
        Light,
        Dark
    }

    internal sealed class AppSettings
    {
        internal const int DefaultRefreshIntervalSeconds = 4;
        internal const string DefaultProfileKeyValue = "work";
        internal static readonly int[] DefaultQuickBrightnessPresets = { 25, 50, 75, 100 };

        public AppSettings()
        {
            ShowStartupFlyout = true;
            RefreshIntervalSeconds = DefaultRefreshIntervalSeconds;
            DefaultProfileKey = DefaultProfileKeyValue;
            ThemePreference = AppThemePreference.System;
            EnableMotion = true;
            EnableTransparency = true;
            QuickBrightnessPresets = new List<int> { 25, 50, 75, 100 };
            Profiles = new List<ProfileSetting>();
        }

        public bool ShowStartupFlyout { get; set; }
        public int RefreshIntervalSeconds { get; set; }
        public string DefaultProfileKey { get; set; }
        public AppThemePreference ThemePreference { get; set; }
        public bool EnableMotion { get; set; }
        public bool EnableTransparency { get; set; }
        public List<int> QuickBrightnessPresets { get; set; }
        public List<ProfileSetting> Profiles { get; set; }

        internal static AppSettings CreateDefault()
        {
            return new AppSettings();
        }

        internal AppSettings Clone()
        {
            var clone = new AppSettings
            {
                ShowStartupFlyout = ShowStartupFlyout,
                RefreshIntervalSeconds = RefreshIntervalSeconds,
                DefaultProfileKey = DefaultProfileKey,
                ThemePreference = ThemePreference,
                EnableMotion = EnableMotion,
                EnableTransparency = EnableTransparency,
                QuickBrightnessPresets = QuickBrightnessPresets == null
                    ? new List<int>(DefaultQuickBrightnessPresets)
                    : new List<int>(QuickBrightnessPresets),
                Profiles = new List<ProfileSetting>()
            };

            if (Profiles != null)
            {
                foreach (var profile in Profiles)
                {
                    clone.Profiles.Add(profile == null ? new ProfileSetting() : profile.Clone());
                }
            }

            return clone;
        }
    }

    internal sealed class ProfileSetting
    {
        public ProfileSetting()
        {
            MonitorOverrides = new List<MonitorProfileOverride>();
        }

        public string Key { get; set; }
        public int TargetBrightness { get; set; }
        public List<MonitorProfileOverride> MonitorOverrides { get; set; }

        internal ProfileSetting Clone()
        {
            var clone = new ProfileSetting
            {
                Key = Key,
                TargetBrightness = TargetBrightness,
                MonitorOverrides = new List<MonitorProfileOverride>()
            };

            if (MonitorOverrides != null)
            {
                foreach (var item in MonitorOverrides)
                {
                    clone.MonitorOverrides.Add(item == null ? new MonitorProfileOverride() : item.Clone());
                }
            }

            return clone;
        }
    }

    internal sealed class MonitorProfileOverride
    {
        public string MonitorId { get; set; }
        public int? TargetBrightness { get; set; }

        internal MonitorProfileOverride Clone()
        {
            return new MonitorProfileOverride
            {
                MonitorId = MonitorId,
                TargetBrightness = TargetBrightness
            };
        }
    }

    internal sealed class BrightnessProfile
    {
        public BrightnessProfile(string key, string nameKey, string descriptionKey, int targetBrightness)
        {
            Key = key;
            NameKey = nameKey;
            DescriptionKey = descriptionKey;
            TargetBrightness = targetBrightness;
        }

        public string Key { get; private set; }
        public string NameKey { get; private set; }
        public string DescriptionKey { get; private set; }
        public int TargetBrightness { get; private set; }

        public string Name
        {
            get { return Localizer.Get(NameKey); }
        }

        public string Description
        {
            get { return Localizer.Get(DescriptionKey); }
        }
    }

    internal sealed class MonitorInfo
    {
        public string Id { get; set; }
        public string Name { get; set; }
        public MonitorSource Source { get; set; }
        public string Controller { get; set; }
        public int PhysicalMonitorOrdinal { get; set; }
        public bool CanControl { get; set; }

        // Brightness
        public int? Brightness { get; set; }
        public int? MinBrightness { get; set; }
        public int? MaxBrightness { get; set; }

        // Contrast
        public int? Contrast { get; set; }
        public int? MinContrast { get; set; }
        public int? MaxContrast { get; set; }

        // Input Source
        public int? InputSource { get; set; }
        public bool InputSourceSupported { get; set; }
        public IList<int> SupportedInputSources { get; set; }
    }

    internal sealed class MonitorAdvancedState
    {
        internal int? Contrast { get; set; }
        internal int? MinContrast { get; set; }
        internal int? MaxContrast { get; set; }
        internal int? InputSource { get; set; }
        internal bool InputSourceSupported { get; set; }
        internal IList<int> SupportedInputSources { get; set; }
    }

    internal sealed class MonitorAdvancedResult
    {
        internal string DeviceKey { get; set; }
        internal long Generation { get; set; }
        internal MonitorAdvancedState State { get; set; }
        internal Exception Error { get; set; }
    }

    internal static class MonitorDeviceIdentity
    {
        internal static string CreateStableKey(MonitorInfo monitor)
        {
            if (monitor == null)
            {
                throw new ArgumentNullException("monitor");
            }

            var source = Normalize(monitor.Source.ToString());
            var id = Normalize(monitor.Id);
            var controller = Normalize(monitor.Controller);
            var name = Normalize(monitor.Name);
            return (source.Length == 0 ? "SOURCE" : source) +
                "|ID:" + (id.Length == 0 ? "DISPLAY" : id) +
                "|CONTROLLER:" +
                    (controller.Length == 0 ? "CONTROLLER" : controller) +
                "|PHYSICAL:" + monitor.PhysicalMonitorOrdinal.ToString(
                    System.Globalization.CultureInfo.InvariantCulture) +
                "|NAME:" + (name.Length == 0 ? "DISPLAY" : name);
        }

        private static string Normalize(string value)
        {
            return string.IsNullOrWhiteSpace(value)
                ? string.Empty
                : value.Trim().ToUpperInvariant();
        }
    }

    internal static class InputSourceNames
    {
        private static readonly Dictionary<int, string> names = new Dictionary<int, string>
        {
            { 0x01, "VGA-1" },
            { 0x02, "VGA-2" },
            { 0x03, "DVI-1" },
            { 0x04, "DVI-2" },
            { 0x0F, "DisplayPort-1" },
            { 0x10, "DisplayPort-2" },
            { 0x11, "HDMI-1" },
            { 0x12, "HDMI-2" }
        };

        internal static string GetName(int value)
        {
            string name;
            if (names.TryGetValue(value, out name))
                return name;
            return Localizer.Format(
                "input_source_fallback",
                "0x" + value.ToString(
                    "X2",
                    CultureInfo.InvariantCulture));
        }

        internal static IList<int> GetSelectableValues(
            IList<int> supportedValues,
            int? currentValue)
        {
            var values = new List<int>();
            var seen = new HashSet<int>();
            if (supportedValues != null &&
                supportedValues.Count > 0)
            {
                foreach (var value in supportedValues)
                {
                    if (seen.Add(value))
                    {
                        values.Add(value);
                    }
                }
            }
            else
            {
                foreach (var value in new[]
                    {
                        0x0F,
                        0x10,
                        0x11,
                        0x12
                    })
                {
                    seen.Add(value);
                    values.Add(value);
                }
            }

            if (currentValue.HasValue &&
                seen.Add(currentValue.Value))
            {
                values.Add(currentValue.Value);
            }

            return new List<int>(values).AsReadOnly();
        }
    }

    internal enum MonitorSource
    {
        Internal,
        External
    }
}


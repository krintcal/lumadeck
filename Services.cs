using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Windows;
using System.Windows.Media;
using System.Xml;
using Microsoft.Win32;

namespace LumaDeckApp
{
    internal sealed class SystemThemeValues
    {
        internal bool IsDarkMode;
        internal Color AccentColor;
        internal bool TransparencyEffectsEnabled;
    }

    internal static class SystemTheme
    {
        private static bool? visualModeOverride;
        internal static bool IsDarkMode { get; private set; }
        internal static Color AccentColor { get; private set; }
        internal static Color AccentLight { get; private set; }
        internal static bool TransparencyEffectsEnabled { get; private set; }

        internal static bool HasVisualModeOverride
        {
            get { return visualModeOverride.HasValue; }
        }

        internal static void Initialize()
        {
            ApplySystemValues(ReadSystemValues());
        }

        internal static void RefreshPreference(
            AppThemePreference preference)
        {
            RefreshPreference(preference, ReadSystemValues);
        }

        internal static void RefreshPreference(
            AppThemePreference preference,
            Func<SystemThemeValues> readValues)
        {
            if (preference != AppThemePreference.System)
            {
                return;
            }

            if (readValues == null)
            {
                throw new ArgumentNullException("readValues");
            }

            var wasDark = IsDarkMode;
            var oldAccent = AccentColor;
            var oldTransparency = TransparencyEffectsEnabled;
            visualModeOverride = null;
            ApplySystemValues(readValues());
            if (wasDark != IsDarkMode ||
                oldAccent != AccentColor ||
                oldTransparency != TransparencyEffectsEnabled)
            {
                Theme.NotifyThemeChanged();
            }
        }

        private static SystemThemeValues ReadSystemValues()
        {
            var isDarkMode = true;
            var accentColor = Color.FromRgb(0, 103, 192);
            var transparencyEffectsEnabled = true;
            try
            {
                using (var key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"))
                {
                    if (key != null)
                    {
                        var value = key.GetValue("AppsUseLightTheme");
                        isDarkMode = value == null || (int)value == 0;
                        var transparency = key.GetValue("EnableTransparency");
                        transparencyEffectsEnabled = !(transparency is int) || (int)transparency != 0;
                    }
                }

                using (var key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\DWM"))
                {
                    if (key != null)
                    {
                        var accentRaw = key.GetValue("AccentColor");
                        if (accentRaw != null && accentRaw is int)
                        {
                            int accentInt = (int)accentRaw;
                            accentColor = Color.FromRgb(
                                (byte)(accentInt & 0xFF),
                                (byte)((accentInt >> 8) & 0xFF),
                                (byte)((accentInt >> 16) & 0xFF));
                        }
                    }
                }
            }
            catch
            {
                isDarkMode = true;
                accentColor = Color.FromRgb(0, 103, 192);
            }

            return new SystemThemeValues
            {
                IsDarkMode = isDarkMode,
                AccentColor = accentColor,
                TransparencyEffectsEnabled = transparencyEffectsEnabled
            };
        }

        private static void ApplySystemValues(SystemThemeValues values)
        {
            values = values ?? new SystemThemeValues
            {
                IsDarkMode = true,
                AccentColor = Color.FromRgb(0, 103, 192),
                TransparencyEffectsEnabled = true
            };
            AccentColor = values.AccentColor;
            TransparencyEffectsEnabled = values.TransparencyEffectsEnabled;
            if (visualModeOverride.HasValue)
            {
                IsDarkMode = visualModeOverride.Value;
                RefreshAccentVariant();
                return;
            }

            IsDarkMode = values.IsDarkMode;
            RefreshAccentVariant();
        }

        internal static void SetVisualModeOverride(bool isDark)
        {
            visualModeOverride = isDark;
            IsDarkMode = isDark;
            RefreshAccentVariant();
        }

        internal static void ApplyPreference(AppThemePreference preference)
        {
            if (preference == AppThemePreference.Light)
            {
                SetVisualModeOverride(false);
            }
            else if (preference == AppThemePreference.Dark)
            {
                SetVisualModeOverride(true);
            }
            else
            {
                visualModeOverride = null;
                Initialize();
            }

            Theme.NotifyThemeChanged();
        }

        private static void RefreshAccentVariant()
        {
            AccentLight = Color.FromArgb(70, AccentColor.R, AccentColor.G, AccentColor.B);
        }
    }
    internal static class Localizer
    {
        private static readonly Dictionary<string, string> Zh = new Dictionary<string, string>
        {
            { "app_title", "LumaDeck" },
            { "startup_failed", "程序启动失败。" },
            { "unhandled_error", "程序发生未处理的异常，详情已写入日志。" },
            { "refresh", "刷新" },
            { "enumeration_failed", "显示器识别失败。" },
            { "no_controllable", "没有找到可控制亮度的显示器。" },
            { "no_controllable_detail", "请确认显示器已开启 DDC/CI，或当前设备支持 WMI 亮度控制。" },
            { "chip_external", "外接" },
            { "chip_internal", "内置" },
            { "chip_detected_only", "仅识别" },
            { "brightness", "亮度" },
            { "contrast", "对比度" },
            { "input", "输入" },
            { "input_source_fallback", "输入 {0}" },
            { "update_failed", "亮度更新失败" },
            { "control_update_failed", "控制写入失败" },
            { "writing_device", "正在写入" },
            { "device_synced", "已同步" },
            { "selected_brightness", "已选择 {0}% 亮度" },
            { "not_selected", "未选择" },
            { "selected", "已选择" },
            { "available_status", "可用" },
            { "unavailable_status", "不可用" },
            { "valid_status", "有效" },
            { "invalid_status", "无效" },
            { "control_status", "控制状态" },
            { "brightness_for_monitor", "{0} 的亮度" },
            { "value_for_monitor", "{0} 的亮度数值" },
            { "monitor_identity", "显示器：{0}" },
            { "monitor_controls_help", "调整 {0} 的亮度与显示器控制。" },
            { "current_status", "当前状态：{0}" },
            { "detected_only", "仅识别（无控制）" },
            { "internal_display", "内置显示器" },
            { "external_display", "外接显示器" },
            { "display_fallback", "显示器" },
            { "wmi_unavailable", "WMI 不可用" },
            { "brightness_write_failed", "亮度写入失败" },
            { "contrast_write_failed", "对比度写入失败" },
            { "input_write_failed", "输入源切换失败" },
            { "displays_title", "显示器" },
            { "display_controls_subtitle", "亮度与显示控制" },
            { "scanning", "扫描中..." },
            { "refreshing_displays", "正在刷新显示器..." },
            { "refresh_monitors", "刷新显示器" },
            { "no_displays", "未发现显示器" },
            { "no_displays_detail", "重新连接显示器或唤醒显示适配器后再刷新。" },
            { "no_windows_displays", "Windows 未返回任何显示器。" },
            { "no_control_status", "已识别 {0} 台显示器，但没有设备暴露亮度控制。请在显示器菜单中启用 DDC/CI，或检查内置屏 WMI 支持。" },
            { "last_refreshed_at", "上次刷新 {0}" },
            { "summary_no_displays", "无显示器" },
            { "summary_controllable", "{0} / {1} 可控制" },
            { "external_display_label", "外接显示器" },
            { "internal_display_label", "内置显示器" },
            { "control", "可控制" },
            { "controllable", "可控制" },
            { "control_available_detail", "此显示器支持亮度控制。" },
            { "read_only", "只读" },
            { "read_only_metadata", "只读" },
            { "more_controls", "更多控制" },
            { "current_input_source", "当前输入源" },
            { "no_additional_controls", "此显示器未报告其他控制项。" },
            { "unavailable_displays", "不可用的显示器（{0}）" },
            { "detected_read_only_detail", "Windows 已识别此显示器，但亮度控制不可用。外接显示器请开启 DDC/CI；内置屏请检查 WMI 亮度支持。" },
            { "brightness_down", "降低亮度" },
            { "brightness_up", "提高亮度" },
            { "enter_brightness", "输入 0-100 的亮度值" },
            { "enter_value", "输入自定义数值" },
            { "contrast_down", "降低对比度" },
            { "contrast_up", "提高对比度" },
            { "tray_empty", "没有可控制的显示器" },
            { "tray_tooltip", "LumaDeck - 左键快速控制，右键打开菜单" },
            { "close_flyout", "关闭快速控制" },
            { "retry", "\u91CD\u8BD5" },
            { "restore", "\u6062\u590d" },
            { "brightness_write_failed_value", "\u65e0\u6cd5\u5e94\u7528 {0}%\u3002\u663e\u793a\u5668\u4ecd\u4fdd\u6301\u5728 {1}%\u3002" },
            { "retry_failed_value", "\u91CD\u8BD5 {0}%" },
            { "restore_confirmed_value", "\u6062\u590d {0}%" },
            { "loading_displays", "正在读取显示器..." },
            { "monitor_load_timeout", "显示器响应较慢，请稍后再试。" },
            { "minimize", "最小化" },
            { "maximize_restore", "最大化/还原" },
            { "hide_to_tray", "隐藏到托盘" },
            { "exit_app", "退出应用" },
            { "quick_controls", "亮度调节" },
            { "open_full_panel", "显示器控制" },
            { "settings", "设置" },
            { "settings_title", "LumaDeck 设置" },
            { "settings_general_title", "常规" },
            { "settings_general_detail", "控制应用启动与显示器刷新行为。" },
            { "settings_page_detail", "管理启动、刷新与外观偏好。" },
            { "settings_launch_title", "启动" },
            { "settings_launch_detail", "选择应用启动时是否立即显示快速控制。" },
            { "settings_refresh_title", "刷新" },
            { "settings_refresh_detail", "设置快速控制重新读取显示器状态的间隔。" },
            { "settings_appearance_title", "外观" },
            { "settings_appearance_detail", "分别设置主题、界面动效与窗口材质。" },
            { "theme_system", "跟随系统" },
            { "theme_light", "浅色" },
            { "theme_dark", "深色" },
            { "interface_motion_setting", "界面动效" },
            { "interface_motion_detail", "为页面切换、状态变化与按键反馈启用短动效。" },
            { "window_material_setting", "窗口材质" },
            { "window_material_detail", "允许 Windows 在支持时使用系统透明背景。" },
            { "quick_brightness_title", "快捷亮度预设" },
            { "quick_brightness_settings_title", "快捷亮度预设" },
            { "quick_brightness_current_values", "当前快捷亮度预设" },
            { "edit_quick_brightness", "编辑预设值" },
            { "about", "关于" },
            { "about_version", "版本 {0}" },
            { "about_license", "许可：专有软件，保留所有权利。" },
            { "open_data_location", "打开数据文件夹" },
            { "about_data_opened", "已打开数据文件夹" },
            { "about_settings_reset", "设置已恢复为默认值" },
            { "about_local_data", "LumaDeck 在本机保存设置与诊断日志，不会发送显示器标识或硬件错误。" },
            { "copy_diagnostics", "复制诊断信息" },
            { "about_status", "命令状态" },
            { "about_diagnostics_copied", "已复制" },
            { "about_log_opened", "已打开日志" },
            { "about_command_failed", "操作失败，请重试。" },
            { "unsaved_changes_title", "保存更改？" },
            { "unsaved_changes_detail", "离开前保存设置，或放弃本页尚未保存的更改。" },
            { "quick_brightness_detail", "设置快速控制中显示的四个亮度值。" },
            { "quick_brightness_invalid", "亮度值必须是 0 到 100 的整数。" },
            { "quick_brightness_page_title", "快捷亮度预设" },
            { "quick_brightness_page_detail", "自定义四个直接亮度值。保存时会按从低到高排列。" },
            { "quick_brightness_unique", "四个亮度值必须互不相同。" },
            { "quick_brightness_preview", "快速控制预览" },
            { "quick_brightness_preview_noninteractive", "快速控制的只读预览。" },
            { "quick_brightness_sorted_saved", "设置已排序并保存。" },
            { "quick_value_label", "快速值 {0}" },
            { "quick_value_help", "输入 0 到 100 的整数百分比。" },
            { "quick_value_range_error", "请输入 0 到 100 的整数。" },
            { "quick_value_duplicate_error", "此值与另一个快速值重复。" },
            { "save", "保存" },
            { "discard", "放弃更改" },
            { "cancel", "取消" },
            { "set_brightness_to", "设为 {0}%" },
            { "diagnostics", "诊断" },
            { "settings_diagnostics_detail", "查看运行日志以排查显示器识别或控制问题。" },
            { "restore_defaults", "恢复默认值" },
            { "restore_defaults_confirm", "确定要恢复默认设置吗？" },
            { "restore_defaults_detail", "这会把设置重置为当前的内存默认值。" },
            { "settings_saved", "设置已保存。" },
            { "settings_save_failed", "设置保存失败。" },
            { "startup_flyout_setting", "启动时显示快速控制" },
            { "refresh_interval_setting", "快速控制刷新间隔" },
            { "save_settings", "保存设置" },
            { "profile_work", "工作" },
            { "profile_work_detail", "清晰稳定的日常亮度" },
            { "profile_cinema", "影音" },
            { "profile_cinema_detail", "降低干扰，适合观看内容" },
            { "profile_night", "夜间" },
            { "profile_night_detail", "低亮度，减少晚间刺激" },
            { "profile_max", "最高" },
            { "profile_max_detail", "明亮环境下快速恢复" },
            { "profiles", "场景" },
            { "apply_profile_failed", "场景应用失败" },
            { "quick_status_ready", "{0}/{1} 台可控制" },
            { "quick_status_profile", "默认：{0}" },
            { "more_commands", "更多命令" },
            { "open_log", "打开日志" },
            { "exit", "退出" }
        };

        private static readonly Dictionary<string, string> En = new Dictionary<string, string>
        {
            { "app_title", "LumaDeck" },
            { "startup_failed", "Application startup failed." },
            { "unhandled_error", "An unhandled error occurred. The details were written to the log." },
            { "refresh", "Refresh" },
            { "enumeration_failed", "Monitor enumeration failed." },
            { "no_controllable", "No controllable display was found." },
            { "no_controllable_detail", "Confirm that DDC/CI is enabled, or that the device exposes a usable WMI brightness interface." },
            { "chip_external", "External" },
            { "chip_internal", "Internal" },
            { "chip_detected_only", "Detected" },
            { "brightness", "Brightness" },
            { "contrast", "Contrast" },
            { "input", "Input" },
            { "input_source_fallback", "Input {0}" },
            { "update_failed", "Brightness update failed" },
            { "control_update_failed", "Control update failed" },
            { "writing_device", "Writing" },
            { "device_synced", "Synced" },
            { "selected_brightness", "Selected brightness {0}%" },
            { "not_selected", "Not selected" },
            { "selected", "Selected" },
            { "available_status", "Available" },
            { "unavailable_status", "Unavailable" },
            { "valid_status", "Valid" },
            { "invalid_status", "Invalid" },
            { "control_status", "Control status" },
            { "brightness_for_monitor", "Brightness for {0}" },
            { "value_for_monitor", "Brightness value for {0}" },
            { "monitor_identity", "Monitor: {0}" },
            { "monitor_controls_help", "Adjust brightness and display controls for {0}." },
            { "current_status", "Current status: {0}" },
            { "detected_only", "Detected (no control)" },
            { "internal_display", "Internal Display" },
            { "external_display", "External Display" },
            { "display_fallback", "Display" },
            { "wmi_unavailable", "WMI unavailable" },
            { "brightness_write_failed", "Brightness write failed" },
            { "contrast_write_failed", "Contrast write failed" },
            { "input_write_failed", "Input source switch failed" },
            { "displays_title", "Displays" },
            { "display_controls_subtitle", "Brightness and display controls" },
            { "scanning", "Scanning..." },
            { "refreshing_displays", "Refreshing displays..." },
            { "refresh_monitors", "Refresh monitors" },
            { "no_displays", "No displays found" },
            { "no_displays_detail", "Refresh again after reconnecting a monitor or waking the display adapter." },
            { "no_windows_displays", "No displays were reported by Windows." },
            { "no_control_status", "Detected {0} display(s), but none exposes brightness control. Enable DDC/CI in the monitor OSD or check WMI support." },
            { "last_refreshed_at", "Last refreshed {0}" },
            { "summary_no_displays", "No displays" },
            { "summary_controllable", "{0} / {1} controllable" },
            { "external_display_label", "External display" },
            { "internal_display_label", "Internal display" },
            { "control", "Control" },
            { "controllable", "Controllable" },
            { "control_available_detail", "Brightness control is available for this display." },
            { "read_only", "Read only" },
            { "read_only_metadata", "Read only" },
            { "more_controls", "More controls" },
            { "current_input_source", "Current input source" },
            { "no_additional_controls", "No additional controls were reported for this display." },
            { "unavailable_displays", "Unavailable displays ({0})" },
            { "detected_read_only_detail", "Detected by Windows, but brightness control is unavailable. Enable DDC/CI for external monitors or check WMI brightness support for internal displays." },
            { "brightness_down", "Brightness down" },
            { "brightness_up", "Brightness up" },
            { "enter_brightness", "Enter a brightness from 0 to 100" },
            { "enter_value", "Enter a custom value" },
            { "contrast_down", "Contrast down" },
            { "contrast_up", "Contrast up" },
            { "tray_empty", "No controllable display" },
            { "tray_tooltip", "LumaDeck - left click quick controls, right click menu" },
            { "close_flyout", "Close quick controls" },
            { "retry", "Retry" },
            { "restore", "Restore" },
            { "brightness_write_failed_value", "Could not apply {0}%. The display remains at {1}%." },
            { "retry_failed_value", "Retry {0}%" },
            { "restore_confirmed_value", "Restore {0}%" },
            { "loading_displays", "Loading displays..." },
            { "monitor_load_timeout", "Displays are responding slowly. Try again shortly." },
            { "minimize", "Minimize" },
            { "maximize_restore", "Maximize / restore" },
            { "hide_to_tray", "Hide to tray" },
            { "exit_app", "Exit app" },
            { "quick_controls", "Adjust brightness" },
            { "open_full_panel", "Display controls" },
            { "settings", "Settings" },
            { "settings_title", "LumaDeck Settings" },
            { "settings_general_title", "General" },
            { "settings_general_detail", "Control app startup and display refresh behavior." },
            { "settings_page_detail", "Manage launch, refresh, and appearance preferences." },
            { "settings_launch_title", "Launch" },
            { "settings_launch_detail", "Choose whether quick controls appear when the app starts." },
            { "settings_refresh_title", "Refresh" },
            { "settings_refresh_detail", "Set how often quick controls read display state." },
            { "settings_appearance_title", "Appearance" },
            { "settings_appearance_detail", "Set theme, interface motion, and window material independently." },
            { "theme_system", "System" },
            { "theme_light", "Light" },
            { "theme_dark", "Dark" },
            { "interface_motion_setting", "Interface motion" },
            { "interface_motion_detail", "Use brief motion for page, status, and press feedback." },
            { "window_material_setting", "Window material" },
            { "window_material_detail", "Allow the Windows system backdrop when it is supported." },
            { "quick_brightness_title", "Brightness presets" },
            { "quick_brightness_settings_title", "Brightness presets" },
            { "quick_brightness_current_values", "Current brightness presets" },
            { "edit_quick_brightness", "Edit presets" },
            { "about", "About" },
            { "about_version", "Version {0}" },
            { "about_license", "License: Proprietary software. All rights reserved." },
            { "open_data_location", "Open data folder" },
            { "about_data_opened", "Data folder opened" },
            { "about_settings_reset", "Settings restored to defaults" },
            { "about_local_data", "LumaDeck stores settings and diagnostic logs locally. Display identifiers and raw hardware errors are never copied." },
            { "copy_diagnostics", "Copy diagnostics" },
            { "about_status", "Command status" },
            { "about_diagnostics_copied", "Copied" },
            { "about_log_opened", "Log opened" },
            { "about_command_failed", "The action failed. Try again." },
            { "unsaved_changes_title", "Save changes?" },
            { "unsaved_changes_detail", "Save the settings before leaving, or discard the unsaved changes on this page." },
            { "quick_brightness_detail", "Choose the four brightness values shown in quick controls." },
            { "quick_brightness_invalid", "Brightness values must be whole numbers from 0 to 100." },
            { "quick_brightness_page_title", "Brightness presets" },
            { "quick_brightness_page_detail", "Choose four direct brightness values. They are sorted from low to high when saved." },
            { "quick_brightness_unique", "Each brightness value must be different." },
            { "quick_brightness_preview", "Quick controls preview" },
            { "quick_brightness_preview_noninteractive", "Read-only preview of the quick controls." },
            { "quick_brightness_sorted_saved", "Values sorted and settings saved." },
            { "quick_value_label", "Quick value {0}" },
            { "quick_value_help", "Enter a whole-number percentage from 0 to 100." },
            { "quick_value_range_error", "Enter a whole number from 0 to 100." },
            { "quick_value_duplicate_error", "This value duplicates another quick value." },
            { "save", "Save" },
            { "discard", "Discard" },
            { "cancel", "Cancel" },
            { "set_brightness_to", "Set brightness to {0}%" },
            { "diagnostics", "Diagnostics" },
            { "settings_diagnostics_detail", "Open the runtime log when display discovery or controls need investigation." },
            { "restore_defaults", "Restore defaults" },
            { "restore_defaults_confirm", "Restore the default settings?" },
            { "restore_defaults_detail", "This resets the settings back to the current in-memory defaults." },
            { "settings_saved", "Settings saved." },
            { "settings_save_failed", "Failed to save settings." },
            { "startup_flyout_setting", "Show quick controls on startup" },
            { "refresh_interval_setting", "Quick controls refresh interval" },
            { "save_settings", "Save settings" },
            { "profile_work", "Work" },
            { "profile_work_detail", "Clear everyday brightness" },
            { "profile_cinema", "Cinema" },
            { "profile_cinema_detail", "Lower distraction for media" },
            { "profile_night", "Night" },
            { "profile_night_detail", "Reduced late-night brightness" },
            { "profile_max", "Max" },
            { "profile_max_detail", "Fast recovery for bright rooms" },
            { "profiles", "Profiles" },
            { "apply_profile_failed", "Profile apply failed" },
            { "quick_status_ready", "{0}/{1} controllable" },
            { "quick_status_profile", "Default: {0}" },
            { "more_commands", "More commands" },
            { "open_log", "Open log" },
            { "exit", "Exit" }
        };

        internal static AppLanguage CurrentLanguage { get; set; }

        internal static string Get(string key)
        {
            var source = CurrentLanguage == AppLanguage.English ? En : Zh;
            return source.ContainsKey(key) ? source[key] : key;
        }

        internal static string Format(string key, params object[] args)
        {
            return string.Format(Get(key), args);
        }
    }

    internal static class BrightnessProfiles
    {
        internal const string DefaultKey = "work";

        private static readonly List<BrightnessProfile> profiles = new List<BrightnessProfile>
        {
            new BrightnessProfile("work", "profile_work", "profile_work_detail", 72),
            new BrightnessProfile("cinema", "profile_cinema", "profile_cinema_detail", 45),
            new BrightnessProfile("night", "profile_night", "profile_night_detail", 25),
            new BrightnessProfile("max", "profile_max", "profile_max_detail", 100)
        };

        internal static IList<BrightnessProfile> All
        {
            get { return profiles.AsReadOnly(); }
        }

        internal static BrightnessProfile Get(string key)
        {
            foreach (var profile in profiles)
            {
                if (string.Equals(profile.Key, key, StringComparison.OrdinalIgnoreCase))
                {
                    return profile;
                }
            }

            return profiles[0];
        }

        internal static BrightnessProfile GetDefault(AppSettings settings)
        {
            return Get(settings == null ? DefaultKey : settings.DefaultProfileKey);
        }

        internal static IList<BrightnessProfile> ForSettings(AppSettings settings)
        {
            var result = new List<BrightnessProfile>();
            foreach (var profile in profiles)
            {
                result.Add(new BrightnessProfile(
                    profile.Key,
                    profile.NameKey,
                    profile.DescriptionKey,
                    SettingsService.GetProfileTarget(settings, profile.Key)));
            }

            return result.AsReadOnly();
        }

        internal static bool IsKnown(string key)
        {
            foreach (var profile in profiles)
            {
                if (string.Equals(profile.Key, key, StringComparison.OrdinalIgnoreCase))
                {
                    return true;
                }
            }

            return false;
        }
    }

    internal static class SettingsService
    {
        internal const int CurrentSchemaVersion = 2;
        private static readonly object SettingsSync = new object();

        internal static string SettingsDirectory
        {
            get
            {
                var verificationRoot =
                    Environment.GetEnvironmentVariable(
                        "LUMADECK_SETTINGS_ROOT");
                if (verificationRoot == null)
                {
                    return Path.Combine(
                        AppDomain.CurrentDomain.BaseDirectory,
                        "runtime",
                        "settings");
                }

                if (string.IsNullOrWhiteSpace(verificationRoot) ||
                    !Path.IsPathRooted(verificationRoot))
                {
                    throw new InvalidOperationException(
                        "LUMADECK_SETTINGS_ROOT must be an absolute path.");
                }

                return Path.GetFullPath(verificationRoot);
            }
        }

        internal static string SettingsPath
        {
            get { return Path.Combine(SettingsDirectory, "lumadeck-settings.xml"); }
        }

        internal static string SettingsBackupPath
        {
            get { return SettingsPath + ".bak"; }
        }

        internal static string SettingsTemporaryPath
        {
            get { return SettingsPath + ".tmp"; }
        }

        internal static AppSettings Load()
        {
            lock (SettingsSync)
            {
                var settings = new AppSettings();
                if (!File.Exists(SettingsPath))
                {
                    Save(settings);
                    return settings;
                }

                bool needsMigration;
                Exception primaryError;
                if (TryLoadSettings(SettingsPath, out settings, out needsMigration, out primaryError))
                {
                    if (needsMigration)
                    {
                        Save(settings);
                    }

                    return settings;
                }

                Logger.Log("Primary settings load failed: " + primaryError);

                AppSettings recoveredSettings;
                bool backupNeedsMigration;
                Exception backupError;
                var recoveredFromBackup = TryLoadSettings(
                    SettingsBackupPath,
                    out recoveredSettings,
                    out backupNeedsMigration,
                    out backupError);

                if (!recoveredFromBackup && backupError != null)
                {
                    Logger.Log("Backup settings load failed: " + backupError);
                }

                if (!PreserveCorruptPrimary())
                {
                    return recoveredFromBackup ? recoveredSettings : new AppSettings();
                }

                settings = recoveredFromBackup ? recoveredSettings : new AppSettings();
                Save(settings);
                return settings;
            }
        }

        internal static void Save(AppSettings settings)
        {
            Save(settings, SettingsPath);
        }

        internal static void Save(
            AppSettings settings, string settingsPath)
        {
            lock (SettingsSync)
            {
                if (string.IsNullOrWhiteSpace(settingsPath))
                {
                    throw new ArgumentException(
                        "Settings path must not be empty.",
                        "settingsPath");
                }

                settingsPath = Path.GetFullPath(settingsPath);
                var settingsDirectory =
                    Path.GetDirectoryName(settingsPath);
                var temporaryPath = settingsPath + ".tmp";
                var backupPath = settingsPath + ".bak";
                if (settings == null)
                {
                    settings = new AppSettings();
                }

                settings.RefreshIntervalSeconds = ClampRefreshInterval(settings.RefreshIntervalSeconds);
                settings.DefaultProfileKey = NormalizeProfileKey(settings.DefaultProfileKey);
                settings.QuickBrightnessPresets = NormalizeQuickBrightnessPresets(settings.QuickBrightnessPresets);
                EnsureProfiles(settings);

                Directory.CreateDirectory(settingsDirectory);
                var document = new XmlDocument();
                var root = document.CreateElement("settings");
                root.SetAttribute(
                    "schemaVersion",
                    CurrentSchemaVersion.ToString(System.Globalization.CultureInfo.InvariantCulture));
                document.AppendChild(root);
                Append(document, root, "showStartupFlyout", settings.ShowStartupFlyout ? "true" : "false");
                Append(document, root, "refreshIntervalSeconds", settings.RefreshIntervalSeconds.ToString(System.Globalization.CultureInfo.InvariantCulture));
                Append(document, root, "defaultProfileKey", settings.DefaultProfileKey);
                Append(document, root, "themePreference", settings.ThemePreference.ToString());
                Append(document, root, "enableMotion", settings.EnableMotion ? "true" : "false");
                Append(document, root, "enableTransparency", settings.EnableTransparency ? "true" : "false");
                AppendQuickBrightnessPresets(document, root, settings);
                AppendProfiles(document, root, settings);

                try
                {
                    WriteTemporarySettings(document, temporaryPath);
                    if (File.Exists(settingsPath))
                    {
                        File.Replace(
                            temporaryPath,
                            settingsPath,
                            backupPath,
                            true);
                    }
                    else
                    {
                        File.Move(temporaryPath, settingsPath);
                    }
                }
                finally
                {
                    if (File.Exists(temporaryPath))
                    {
                        File.Delete(temporaryPath);
                    }
                }
            }
        }

        private static bool TryLoadSettings(
            string path,
            out AppSettings settings,
            out bool needsMigration,
            out Exception error)
        {
            settings = new AppSettings();
            needsMigration = false;
            error = null;

            if (!File.Exists(path))
            {
                return false;
            }

            try
            {
                var document = new XmlDocument();
                document.Load(path);
                var root = document.DocumentElement;
                if (root == null || !string.Equals(root.Name, "settings", StringComparison.Ordinal))
                {
                    throw new InvalidDataException("Settings XML has no valid settings root.");
                }

                var schemaText = root.GetAttribute("schemaVersion");
                var schemaVersion = 0;
                if (!string.IsNullOrWhiteSpace(schemaText) &&
                    (!int.TryParse(schemaText, out schemaVersion) || schemaVersion < 1))
                {
                    throw new InvalidDataException("Settings XML has an invalid schema version.");
                }

                if (schemaVersion > CurrentSchemaVersion)
                {
                    throw new InvalidDataException("Settings XML was created by a newer LumaDeck version.");
                }

                needsMigration = schemaVersion != CurrentSchemaVersion;
                settings.ShowStartupFlyout = ReadBool(root, "showStartupFlyout", true);
                settings.RefreshIntervalSeconds = ClampRefreshInterval(
                    ReadInt(root, "refreshIntervalSeconds", AppSettings.DefaultRefreshIntervalSeconds));
                settings.DefaultProfileKey = NormalizeProfileKey(
                    ReadString(root, "defaultProfileKey", BrightnessProfiles.DefaultKey));
                settings.ThemePreference = ParseThemePreference(
                    ReadString(root, "themePreference", AppThemePreference.System.ToString()));
                var legacyVisualEffects = ReadBool(root, "enableVisualEffects", true);
                settings.EnableMotion =
                    ReadOptionalBool(root, "enableMotion") ?? legacyVisualEffects;
                settings.EnableTransparency =
                    ReadOptionalBool(root, "enableTransparency") ?? legacyVisualEffects;
                settings.QuickBrightnessPresets = ReadQuickBrightnessPresets(root);
                LoadProfiles(root, settings);
                EnsureProfiles(settings);
                return true;
            }
            catch (Exception ex)
            {
                settings = new AppSettings();
                needsMigration = false;
                error = ex;
                return false;
            }
        }

        private static void WriteTemporarySettings(
            XmlDocument document, string temporaryPath)
        {
            var writerSettings = new XmlWriterSettings
            {
                Encoding = new UTF8Encoding(false),
                Indent = true,
                NewLineChars = Environment.NewLine
            };

            using (var stream = new FileStream(
                temporaryPath,
                FileMode.Create,
                FileAccess.Write,
                FileShare.None))
            {
                using (var writer = XmlWriter.Create(stream, writerSettings))
                {
                    document.Save(writer);
                }

                stream.Flush(true);
            }
        }

        private static bool PreserveCorruptPrimary()
        {
            if (!File.Exists(SettingsPath))
            {
                return true;
            }

            var timestamp = DateTime.UtcNow.ToString(
                "yyyyMMdd-HHmmss-fff",
                System.Globalization.CultureInfo.InvariantCulture);
            var archivePath = Path.Combine(
                SettingsDirectory,
                "lumadeck-settings.corrupt-" + timestamp + ".xml");
            var suffix = 1;
            while (File.Exists(archivePath))
            {
                archivePath = Path.Combine(
                    SettingsDirectory,
                    "lumadeck-settings.corrupt-" + timestamp + "-" +
                    suffix.ToString(System.Globalization.CultureInfo.InvariantCulture) + ".xml");
                suffix += 1;
            }

            try
            {
                File.Move(SettingsPath, archivePath);
                return true;
            }
            catch (Exception ex)
            {
                Logger.Log("Corrupt settings could not be preserved: " + ex);
                return false;
            }
        }

        internal static int GetProfileTarget(AppSettings settings, string profileKey)
        {
            EnsureProfiles(settings);
            var profile = GetProfileSetting(settings, profileKey);
            return profile == null ? BrightnessProfiles.Get(profileKey).TargetBrightness : ClampBrightness(profile.TargetBrightness);
        }

        internal static int ResolveBrightnessForMonitor(AppSettings settings, string profileKey, string monitorId)
        {
            EnsureProfiles(settings);
            var profile = GetProfileSetting(settings, profileKey);
            if (profile != null && !string.IsNullOrWhiteSpace(monitorId))
            {
                foreach (var item in profile.MonitorOverrides)
                {
                    if (string.Equals(item.MonitorId, monitorId, StringComparison.OrdinalIgnoreCase) && item.TargetBrightness.HasValue)
                    {
                        return ClampBrightness(item.TargetBrightness.Value);
                    }
                }
            }

            return GetProfileTarget(settings, profileKey);
        }

        internal static void EnsureProfiles(AppSettings settings)
        {
            if (settings == null)
            {
                return;
            }

            if (settings.Profiles == null)
            {
                settings.Profiles = new List<ProfileSetting>();
            }

            foreach (var profile in BrightnessProfiles.All)
            {
                var existing = GetProfileSetting(settings, profile.Key);
                if (existing == null)
                {
                    settings.Profiles.Add(new ProfileSetting
                    {
                        Key = profile.Key,
                        TargetBrightness = profile.TargetBrightness
                    });
                    continue;
                }

                existing.Key = NormalizeProfileKey(existing.Key);
                existing.TargetBrightness = ClampBrightness(existing.TargetBrightness);
                if (existing.MonitorOverrides == null)
                {
                    existing.MonitorOverrides = new List<MonitorProfileOverride>();
                }
            }
        }

        internal static int ClampBrightness(int value)
        {
            return Math.Max(0, Math.Min(100, value));
        }

        internal static int ClampRefreshInterval(int value)
        {
            if (value <= 2)
            {
                return 2;
            }

            if (value <= 4)
            {
                return 4;
            }

            if (value <= 8)
            {
                return 8;
            }

            return 15;
        }

        internal static List<int> NormalizeQuickBrightnessPresets(IEnumerable<int> values)
        {
            var normalized = new List<int>(4);
            if (values != null)
            {
                foreach (var value in values)
                {
                    if (normalized.Count == 4)
                    {
                        break;
                    }

                    normalized.Add(ClampBrightness(value));
                }
            }

            while (normalized.Count < 4)
            {
                normalized.Add(AppSettings.DefaultQuickBrightnessPresets[normalized.Count]);
            }

            return normalized;
        }

        internal static string NormalizeProfileKey(string key)
        {
            return BrightnessProfiles.IsKnown(key) ? key.ToLowerInvariant() : BrightnessProfiles.DefaultKey;
        }

        private static void Append(XmlDocument document, XmlElement root, string name, string value)
        {
            var element = document.CreateElement(name);
            element.InnerText = value;
            root.AppendChild(element);
        }

        private static void AppendQuickBrightnessPresets(XmlDocument document, XmlElement root, AppSettings settings)
        {
            var values = NormalizeQuickBrightnessPresets(settings.QuickBrightnessPresets);
            settings.QuickBrightnessPresets = values;
            var text = new string[values.Count];
            for (var index = 0; index < values.Count; index += 1)
            {
                text[index] = values[index].ToString(System.Globalization.CultureInfo.InvariantCulture);
            }

            Append(document, root, "quickBrightnessPresets", string.Join(",", text));
        }

        private static void AppendProfiles(XmlDocument document, XmlElement root, AppSettings settings)
        {
            var profilesElement = document.CreateElement("profiles");
            root.AppendChild(profilesElement);

            foreach (var profile in settings.Profiles)
            {
                if (!BrightnessProfiles.IsKnown(profile.Key))
                {
                    continue;
                }

                var profileElement = document.CreateElement("profile");
                profileElement.SetAttribute("key", NormalizeProfileKey(profile.Key));
                profileElement.SetAttribute("target", ClampBrightness(profile.TargetBrightness).ToString(System.Globalization.CultureInfo.InvariantCulture));
                profilesElement.AppendChild(profileElement);

                if (profile.MonitorOverrides == null)
                {
                    continue;
                }

                foreach (var item in profile.MonitorOverrides)
                {
                    if (string.IsNullOrWhiteSpace(item.MonitorId) || !item.TargetBrightness.HasValue)
                    {
                        continue;
                    }

                    var overrideElement = document.CreateElement("override");
                    overrideElement.SetAttribute("monitorId", item.MonitorId);
                    overrideElement.SetAttribute("target", ClampBrightness(item.TargetBrightness.Value).ToString(System.Globalization.CultureInfo.InvariantCulture));
                    profileElement.AppendChild(overrideElement);
                }
            }
        }

        private static void LoadProfiles(XmlElement root, AppSettings settings)
        {
            var profileNodes = root.SelectNodes("profiles/profile");
            if (profileNodes == null)
            {
                return;
            }

            foreach (XmlElement profileNode in profileNodes)
            {
                var key = NormalizeProfileKey(profileNode.GetAttribute("key"));
                var profile = GetProfileSetting(settings, key);
                if (profile == null)
                {
                    profile = new ProfileSetting { Key = key };
                    settings.Profiles.Add(profile);
                }

                profile.TargetBrightness = ClampBrightness(ReadIntAttribute(profileNode, "target", BrightnessProfiles.Get(key).TargetBrightness));
                profile.MonitorOverrides = new List<MonitorProfileOverride>();

                var overrides = profileNode.SelectNodes("override");
                if (overrides == null)
                {
                    continue;
                }

                foreach (XmlElement overrideNode in overrides)
                {
                    var monitorId = overrideNode.GetAttribute("monitorId");
                    if (string.IsNullOrWhiteSpace(monitorId))
                    {
                        continue;
                    }

                    profile.MonitorOverrides.Add(new MonitorProfileOverride
                    {
                        MonitorId = monitorId,
                        TargetBrightness = ClampBrightness(ReadIntAttribute(overrideNode, "target", profile.TargetBrightness))
                    });
                }
            }
        }

        private static List<int> ReadQuickBrightnessPresets(XmlElement root)
        {
            var raw = ReadString(root, "quickBrightnessPresets", string.Empty);
            if (string.IsNullOrWhiteSpace(raw))
            {
                return NormalizeQuickBrightnessPresets(null);
            }

            var parts = raw.Split(',');
            var values = new List<int>(4);
            for (var index = 0; index < 4; index += 1)
            {
                int value;
                var fallback = AppSettings.DefaultQuickBrightnessPresets[index];
                values.Add(index < parts.Length && int.TryParse(parts[index].Trim(), out value) ? value : fallback);
            }

            return NormalizeQuickBrightnessPresets(values);
        }

        private static ProfileSetting GetProfileSetting(AppSettings settings, string key)
        {
            if (settings == null || settings.Profiles == null)
            {
                return null;
            }

            var normalized = NormalizeProfileKey(key);
            foreach (var profile in settings.Profiles)
            {
                if (string.Equals(profile.Key, normalized, StringComparison.OrdinalIgnoreCase))
                {
                    return profile;
                }
            }

            return null;
        }

        private static string ReadString(XmlElement root, string name, string fallback)
        {
            var node = root.SelectSingleNode(name);
            return node == null || string.IsNullOrWhiteSpace(node.InnerText) ? fallback : node.InnerText.Trim();
        }

        private static int ReadInt(XmlElement root, string name, int fallback)
        {
            int value;
            return int.TryParse(ReadString(root, name, fallback.ToString(System.Globalization.CultureInfo.InvariantCulture)), out value) ? value : fallback;
        }

        private static bool ReadBool(XmlElement root, string name, bool fallback)
        {
            bool value;
            return bool.TryParse(ReadString(root, name, fallback ? "true" : "false"), out value) ? value : fallback;
        }

        private static bool? ReadOptionalBool(XmlElement root, string name)
        {
            var node = root.SelectSingleNode(name);
            bool value;
            return node != null && bool.TryParse(node.InnerText.Trim(), out value)
                ? (bool?)value
                : null;
        }

        internal static AppThemePreference ParseThemePreference(string value)
        {
            AppThemePreference parsed;
            return Enum.TryParse(value, true, out parsed)
                ? parsed
                : AppThemePreference.System;
        }

        private static int ReadIntAttribute(XmlElement element, string name, int fallback)
        {
            int value;
            return int.TryParse(element.GetAttribute(name), out value) ? value : fallback;
        }
    }

    internal static class DialogService
    {
        internal static void ShowError(string summary, string detail)
        {
            Show(summary, detail, MessageBoxImage.Error);
        }

        internal static void ShowWarning(string summary, string detail)
        {
            Show(summary, detail, MessageBoxImage.Warning);
        }

        internal static void ShowInfo(string summary, string detail)
        {
            Show(summary, detail, MessageBoxImage.Information);
        }

        private static void Show(string summary, string detail, MessageBoxImage icon)
        {
            try
            {
                MessageBox.Show(summary + Environment.NewLine + Environment.NewLine + detail, "LumaDeck", MessageBoxButton.OK, icon);
            }
            catch
            {
            }
        }

    }

    internal static class Logger
    {
        private static string logPath;

        internal static void Initialize()
        {
            var logDirectory = System.IO.Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "runtime", "logs");
            Directory.CreateDirectory(logDirectory);
            logPath = System.IO.Path.Combine(logDirectory, "LumaDeck.log");
            RotateIfNeeded();
            Log("Logger initialized.");
        }

        internal static string LogPath
        {
            get { return logPath; }
        }

        internal static void EnsureLogFile()
        {
            try
            {
                if (!File.Exists(logPath))
                {
                    File.WriteAllText(logPath, "", System.Text.Encoding.UTF8);
                }
            }
            catch
            {
            }
        }

        internal static void Log(string message)
        {
            try
            {
                File.AppendAllText(logPath, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + " | " + message + Environment.NewLine, System.Text.Encoding.UTF8);
            }
            catch
            {
            }
        }

        private static void RotateIfNeeded()
        {
            try
            {
                if (!File.Exists(logPath))
                {
                    return;
                }

                var file = new FileInfo(logPath);
                if (file.Length < 512 * 1024)
                {
                    return;
                }

                var archive = System.IO.Path.Combine(System.IO.Path.GetDirectoryName(logPath), "LumaDeck.previous.log");
                if (File.Exists(archive))
                {
                    File.Delete(archive);
                }

                File.Move(logPath, archive);
            }
            catch
            {
            }
        }
    }

    internal interface IClipboardSink
    {
        void SetText(string text);
    }

    internal sealed class ClipboardSink : IClipboardSink
    {
        public void SetText(string text)
        {
            Clipboard.SetText(text ?? string.Empty);
        }
    }

    internal static class DiagnosticSummary
    {
        internal static string Build(
            AppSettings settings,
            MonitorSnapshot snapshot)
        {
            var controllableCount = 0;
            if (snapshot != null)
            {
                foreach (var monitor in snapshot.Monitors)
                {
                    if (monitor != null && monitor.CanControl)
                    {
                        controllableCount += 1;
                    }
                }
            }

            var version = System.Reflection.Assembly
                .GetExecutingAssembly().GetName().Version;
            return string.Join(Environment.NewLine, new[]
            {
                "ProductVersion " + version,
                "WindowsVersion " + Environment.OSVersion.Version,
                "Theme " + (settings ?? AppSettings.CreateDefault()).ThemePreference,
                "ControllableCount " + controllableCount,
                "LogPath " + (Logger.LogPath ?? string.Empty)
            });
        }
    }
}


param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$models = Get-Content -LiteralPath (Join-Path $root "Models.cs") -Raw
$program = Get-Content -LiteralPath (Join-Path $root "Program.cs") -Raw
$services = Get-Content -LiteralPath (Join-Path $root "Services.cs") -Raw
$systemTheme = [regex]::Match($services, '(?s)internal\s+static\s+class\s+SystemTheme\s*\{(.*?)\n\s*\}\s*\n\s*internal\s+static\s+class\s+Localizer').Groups[1].Value
$settingsPage = Get-Content -LiteralPath (Join-Path $root "SettingsPage.cs") -Raw
$aboutPage = Get-Content -LiteralPath (Join-Path $root "AboutPage.cs") -Raw
$controller = Get-Content -LiteralPath (Join-Path $root "TrayController.cs") -Raw
$flyout = Get-Content -LiteralPath (Join-Path $root "TrayFlyout.cs") -Raw
$rows = Get-Content -LiteralPath (Join-Path $root "TrayFlyoutRows.cs") -Raw
$monitorServices = Get-Content -LiteralPath (Join-Path $root "MonitorServices.cs") -Raw
$advancedServicePath = Join-Path $root "MonitorAdvancedCapabilitiesService.cs"
$advancedService = if (Test-Path -LiteralPath $advancedServicePath) {
    Get-Content -LiteralPath $advancedServicePath -Raw
} else { "" }
$fullPanel = Get-Content -LiteralPath (Join-Path $root "DisplaysPage.cs") -Raw
$brightnessState = Get-Content -LiteralPath (Join-Path $root "BrightnessControlState.cs") -Raw
$shell = Get-Content -LiteralPath (Join-Path $root "ProductShellWindow.cs") -Raw
$quickPage = Get-Content -LiteralPath (Join-Path $root "QuickBrightnessPage.cs") -Raw
$quickEditor = Get-Content -LiteralPath (Join-Path $root "QuickValueEditor.cs") -Raw
$theme = Get-Content -LiteralPath (Join-Path $root "Theme.cs") -Raw
$build = Get-Content -LiteralPath (Join-Path $root "build-exe.cmd") -Raw
$release = Get-Content -LiteralPath (Join-Path $root "verify-release.ps1") -Raw
$readme = Get-Content -LiteralPath (Join-Path $root "README.md") -Raw
$requiredSettingsKeys = @(
    "settings_general_title",
    "settings_general_detail",
    "quick_brightness_title",
    "quick_brightness_detail",
    "quick_brightness_invalid",
    "quick_brightness_page_title",
    "quick_brightness_page_detail",
    "quick_brightness_unique",
    "quick_brightness_preview",
    "save",
    "discard",
    "cancel",
    "set_brightness_to",
    "diagnostics",
    "restore_defaults",
    "restore_defaults_confirm",
    "restore_defaults_detail",
    "settings_saved",
    "settings_save_failed",
    "enter_brightness",
    "enter_value",
    "retry",
    "restore",
    "brightness_write_failed_value",
    "retry_failed_value",
    "restore_confirmed_value"
)
$failures = New-Object System.Collections.Generic.List[string]

if ($advancedService -notmatch 'class\s+MonitorAdvancedCapabilitiesService' -or
    $advancedService -notmatch 'LoadAsync\s*\(\s*MonitorInfo\s+target\s*,\s*long\s+generation\s*\)' -or
    $advancedService -notmatch 'Invalidate\s*\(\s*string\s+deviceKey\s*\)' -or
    $advancedService -notmatch 'InvalidateAll\s*\(\s*\)') {
    $failures.Add("Task 2 requires the lazy advanced-capabilities service boundary and invalidation API.")
}

if ($monitorServices -notmatch 'ReadAdvancedControls\s*\(\s*MonitorInfo\s+target\s*\)') {
    $failures.Add("MonitorService must expose the lazy ReadAdvancedControls target boundary.")
}

if ($fullPanel -notmatch 'MonitorAdvancedCapabilitiesService' -or
    $fullPanel -notmatch 'moreControls\.Expanded' -or
    $fullPanel -notmatch 'TimeSpan\.FromMilliseconds\s*\(\s*250\s*\)') {
    $failures.Add("Displays must lazily mount advanced controls and delay visible pending feedback for 250ms.")
}

if ($rows -notmatch 'TimeSpan\.FromMilliseconds\s*\(\s*250\s*\)') {
    $failures.Add("Tray brightness rows must delay visible pending feedback for 250ms.")
}

if ($shell -notmatch 'MonitorAdvancedCapabilitiesService' -or
    $controller -notmatch 'MonitorAdvancedCapabilitiesService') {
    $failures.Add("ProductShellWindow and TrayController must share the advanced-capabilities service with Displays.")
}

if ($models -notmatch 'class\s+AppSettings') {
    $failures.Add("Models.cs must define AppSettings.")
}

if ($models -notmatch 'CreateDefault\(\)') {
    $failures.Add("AppSettings must expose CreateDefault().")
}

if ($models -notmatch '(?s)QuickBrightnessPresets\s*=\s*new\s+List<int>\s*\{\s*25\s*,\s*50\s*,\s*75\s*,\s*100\s*\}' -or
    $models -notmatch '(?s)internal\s+AppSettings\s+Clone\s*\(\s*\).*?QuickBrightnessPresets\s*=\s*QuickBrightnessPresets\s*==\s*null.*?new\s+List<int>\s*\(\s*DefaultQuickBrightnessPresets\s*\).*?new\s+List<int>\s*\(\s*QuickBrightnessPresets\s*\).*?Profiles\s*=\s*new\s+List<ProfileSetting>\s*\(\s*\)') {
    $failures.Add("AppSettings must default to four quick brightness values and clone their list independently.")
}

if ($models -notmatch 'class\s+BrightnessProfile') {
    $failures.Add("Models.cs must define BrightnessProfile.")
}

if ($models -notmatch 'class\s+ProfileSetting') {
    $failures.Add("Models.cs must define editable ProfileSetting.")
}

if ($models -notmatch '(?s)internal\s+ProfileSetting\s+Clone\s*\(\s*\)\s*\{\s*var\s+clone\s*=\s*new\s+ProfileSetting\s*\{\s*Key\s*=\s*Key\s*,\s*TargetBrightness\s*=\s*TargetBrightness\s*,\s*MonitorOverrides\s*=\s*new\s+List<MonitorProfileOverride>\s*\(\s*\)') {
    $failures.Add("ProfileSetting.Clone() must deep-copy the profile key, target brightness, and override list.")
}

if ($models -notmatch 'class\s+MonitorProfileOverride') {
    $failures.Add("Models.cs must define per-display MonitorProfileOverride.")
}

if ($models -notmatch '(?s)internal\s+MonitorProfileOverride\s+Clone\s*\(\s*\)\s*\{\s*return\s+new\s+MonitorProfileOverride\s*\{\s*MonitorId\s*=\s*MonitorId\s*,\s*TargetBrightness\s*=\s*TargetBrightness\s*\}\s*;') {
    $failures.Add("MonitorProfileOverride.Clone() must copy monitor id and target brightness.")
}

if ($services -notmatch 'class\s+SettingsService') {
    $failures.Add("Services.cs must define SettingsService.")
}

foreach ($pattern in @(
    'class\s+QuickBrightnessPage\s*:\s*UserControl\s*,\s*IProductPage',
    'TextBox\[\]\s+inputs\s*=\s*new\s+TextBox\[4\]',
    'TryReadValues\s*\(\s*out\s+List<int>\s+values\s*\)',
    'RefreshValidationState\s*\(',
    'values\.Sort\(\)',
    'DefaultQuickBrightnessPresets',
    'SettingsService\.Save'
)) {
    if ($quickPage -notmatch $pattern) {
        $failures.Add("QuickBrightnessPage.cs is missing $pattern")
    }
}

if ($quickEditor -notmatch 'parsed\.Count\s*\(' -or
    $quickPage -match '\bBuildPreview\s*\(') {
    $failures.Add("QuickValueEditor must own duplicate validation and QuickBrightnessPage must not duplicate the four values in a fake preview.")
}

if ($shell -notmatch 'pages\[ProductPage\.QuickBrightness\]\s*=\s*quickBrightnessPage' -or
    $shell -notmatch 'event\s+Action<AppSettings>\s+SettingsSaved') {
    $failures.Add("ProductShellWindow must register Quick brightness and publish cloned settings updates.")
}

if ($fullPanel -notmatch 'UpdateQuickBrightnessPresets' -or
    $rows -notmatch 'UpdateQuickBrightnessPresets') {
    $failures.Add("Mounted Displays and tray rows must support in-place quick-value updates.")
}

if ($services -notmatch 'NormalizeQuickBrightnessPresets' -or
    $services -notmatch 'ReadQuickBrightnessPresets' -or
    $services -notmatch 'AppendQuickBrightnessPresets') {
    $failures.Add("SettingsService must normalize and persist the four quick brightness presets.")
}

if ($services -notmatch 'private\s+static\s+bool\?\s+visualModeOverride\s*;') {
    $failures.Add("SystemTheme must define persistent in-process visualModeOverride state.")
}

if ($services -notmatch '(?s)internal\s+static\s+void\s+Initialize\s*\(\s*\)\s*\{\s*ApplySystemValues\s*\(\s*ReadSystemValues\s*\(\s*\)\s*\)\s*;\s*\}' -or
    $services -notmatch '(?s)ApplySystemValues\s*\(.*?if\s*\(\s*visualModeOverride\.HasValue\s*\).*?IsDarkMode\s*=\s*visualModeOverride\.Value.*?return\s*;.*?IsDarkMode\s*=\s*values\.IsDarkMode') {
    $failures.Add("SystemTheme.Initialize() must preserve a forced visual theme override while still reading normal registry theme state when no override is set.")
}

if ($systemTheme -notmatch 'Registry\.CurrentUser\.OpenSubKey' -or $systemTheme -match 'Registry\.CurrentUser\.(CreateSubKey|SetValue)|\bkey\.SetValue\s*\(') {
    $failures.Add("SystemTheme must read the Windows theme from the registry without writing registry values.")
}

if ($services -notmatch 'internal\s+static\s+void\s+SetVisualModeOverride\s*\(\s*bool\s+isDark\s*\)\s*\{\s*visualModeOverride\s*=\s*isDark\s*;\s*IsDarkMode\s*=\s*isDark\s*;\s*RefreshAccentVariant\s*\(\s*\)\s*;\s*\}') {
    $failures.Add("SystemTheme.SetVisualModeOverride(bool isDark) must persist the override and update IsDarkMode immediately.")
}

$accentVariant = [regex]::Match(
    $services,
    '(?s)private\s+static\s+void\s+RefreshAccentVariant\s*\(\s*\)\s*\{(.*?)\n\s*\}')
if (-not $accentVariant.Success -or
    $accentVariant.Groups[1].Value -match 'AccentColor\s*=' -or
    $accentVariant.Groups[1].Value -notmatch 'AccentLight\s*=\s*Color\.FromArgb\s*\(\s*70\s*,\s*AccentColor\.R\s*,\s*AccentColor\.G\s*,\s*AccentColor\.B\s*\)') {
    $failures.Add("SystemTheme must preserve the raw Windows accent and derive only its translucent non-text variant.")
}

if ($services -notmatch 'runtime["\\]\s*,\s*["'']settings' -and $services -notmatch 'runtime\\settings') {
    $failures.Add("SettingsService must persist under runtime/settings.")
}

if ($services -notmatch 'class\s+BrightnessProfiles') {
    $failures.Add("Services.cs must define BrightnessProfiles.")
}

foreach ($key in $requiredSettingsKeys) {
    if ($services -notmatch '"' + [regex]::Escape($key) + '"') {
        $failures.Add("Services.cs must include localization key '$key'.")
    }
}

if ($services -notmatch '\{\s*"retry"\s*,\s*"\\u91CD\\u8BD5"\s*\}') {
    $failures.Add('Services.cs must include the exact Zh retry entry `{ "retry", "\u91CD\u8BD5" },`.')
}

if ($services -notmatch '\{\s*"retry"\s*,\s*"Retry"\s*\}') {
    $failures.Add('Services.cs must include the exact En retry entry `{ "retry", "Retry" },`.')
}

if ($services -notmatch 'ResolveBrightnessForMonitor') {
    $failures.Add("SettingsService must resolve per-display profile brightness.")
}

if ($services -notmatch 'ForSettings') {
    $failures.Add("BrightnessProfiles must expose editable profile values from settings.")
}

if ($program -notmatch '--visual-theme-light') {
    $failures.Add("Program help and argument parsing must include --visual-theme-light.")
}

if ($program -notmatch '--visual-theme-dark') {
    $failures.Add("Program help and argument parsing must include --visual-theme-dark.")
}

if ($program -notmatch '--preview-page' -or
    $program -notmatch '--visual-scale' -or
    $controller -notmatch 'OpenPageForVerification') {
    $failures.Add("Program and TrayController must expose explicit page, theme, and scale preview parsing.")
}

if ($program -notmatch 'TryParsePreviewArguments' -or
    $program -notmatch 'Visual theme and scale arguments require' -or
    $program -notmatch 'scale\s*!=\s*100\s*&&\s*scale\s*!=\s*150\s*&&\s*scale\s*!=\s*200' -or
    $program -notmatch 'Choose only one visual verification theme' -or
    $program -notmatch 'Environment\.ExitCode\s*=\s*2') {
    $failures.Add("Program must reject invalid page/theme/scale previews before application startup.")
}

if ($program -notmatch '(?s)SystemTheme\.SetVisualModeOverride\s*\(\s*(false|true)\s*\)\s*;.*?new\s+TrayController\s*\(\s*app\s*,') {
    $failures.Add("Program must apply any visual theme override before constructing TrayController.")
}

foreach ($profile in @("work", "cinema", "night", "max")) {
    if ($services -notmatch '"' + $profile + '"') {
        $failures.Add("BrightnessProfiles must include '$profile'.")
    }
}

if ($theme -notmatch '(?s)internal\s+enum\s+ThemeStatusKind\s*\{\s*Information\s*,\s*Success\s*,\s*Warning\s*,\s*Error\s*,?\s*\}') {
    $failures.Add("Theme.cs must define internal enum ThemeStatusKind with Information, Success, Warning, and Error.")
}

if ($theme -notmatch '(?s)internal\s+static\s+Button\s+ActionButton\s*\(\s*string\s+text\s*,\s*bool\s+primary\s*\)\s*\{\s*var\s+button\s*=\s*new\s+Button\s*\{\s*Width\s*=\s*primary\s*\?\s*148\s*:\s*118\s*,\s*Height\s*=\s*34\s*,.*?Template\s*=\s*BuildButtonTemplate\s*\(\s*ControlRadius\s*\(\s*\)\.TopLeft\s*\).*?EnablePressMotion\s*\(\s*button\s*\).*?return\s+button') {
    $failures.Add("Theme.ActionButton(string text, bool primary) must preserve Width 148/118 and Height 34 while consuming the shared control radius.")
}

$themeChecks = @(
    @{
        Pattern = '(?s)internal\s+static\s+Button\s+BuildPrimaryButton\s*\(\s*string\s+text\s*\)\s*\{\s*return\s+ActionButton\s*\(\s*text\s*,\s*true\s*\)\s*;'
        Failure = "BuildPrimaryButton must be declared as `internal static Button BuildPrimaryButton(string text)` and return `ActionButton(text, true)`."
    },
    @{
        Pattern = '(?s)internal\s+static\s+Button\s+BuildSecondaryButton\s*\(\s*string\s+text\s*\)\s*\{\s*return\s+ActionButton\s*\(\s*text\s*,\s*false\s*\)\s*;'
        Failure = "BuildSecondaryButton must be declared as `internal static Button BuildSecondaryButton(string text)` and return `ActionButton(text, false)`."
    },
    @{
        Pattern = '(?s)internal\s+static\s+TextBlock\s+BuildSectionTitle\s*\(\s*string\s+text\s*\)'
        Failure = "BuildSectionTitle must be declared as `internal static TextBlock BuildSectionTitle(string text)`."
    },
    @{
        Pattern = '(?s)internal\s+static\s+TextBlock\s+BuildHelperText\s*\(\s*string\s+text\s*\)'
        Failure = "BuildHelperText must be declared as `internal static TextBlock BuildHelperText(string text)`."
    },
    @{
        Pattern = '(?s)internal\s+static\s+TextBlock\s+BuildInlineStatus\s*\(\s*string\s+text\s*,\s*ThemeStatusKind\s+kind\s*\).*?kind\s*==\s*ThemeStatusKind\.Error\s*\?\s*ErrorBrush\s*\(\s*\)\s*:\s*.*?kind\s*==\s*ThemeStatusKind\.Success\s*\?\s*AccentTextBrush\s*\(\s*\)'
        Failure = "BuildInlineStatus must be declared as `internal static TextBlock BuildInlineStatus(string text, ThemeStatusKind kind)` and include shared Error and contrast-safe Success branches."
    },
    @{
        Pattern = '(?s)internal\s+static\s+TextBox\s+BuildInputTextBox\s*\(\s*string\s+text\s*\)'
        Failure = "BuildInputTextBox must be declared as `internal static TextBox BuildInputTextBox(string text)`."
    },
    @{
        Pattern = '(?s)internal\s+static\s+Button\s+BuildProfileButton\s*\(\s*UIElement\s+content\s*,\s*bool\s+selected\s*\)'
        Failure = "BuildProfileButton must be declared as `internal static Button BuildProfileButton(UIElement content, bool selected)`."
    }
)

foreach ($check in $themeChecks) {
    if ($theme -notmatch $check.Pattern) {
        $failures.Add($check.Failure)
    }
}

foreach ($tokenCheck in @(
    @{ Pattern = 'internal\s+static\s+CornerRadius\s+ControlRadius\s*\(\s*\)\s*\{\s*return\s+new\s+CornerRadius\s*\(\s*6\s*\)\s*;'; Failure = 'Theme must expose the shared 6px compact-control radius.' },
    @{ Pattern = 'internal\s+static\s+CornerRadius\s+ContainerRadius\s*\(\s*\)\s*\{\s*return\s+new\s+CornerRadius\s*\(\s*8\s*\)\s*;'; Failure = 'Theme must expose the shared 8px container radius.' },
    @{ Pattern = 'internal\s+static\s+CornerRadius\s+WindowRadius\s*\(\s*\)\s*\{\s*return\s+new\s+CornerRadius\s*\(\s*12\s*\)\s*;'; Failure = 'Theme must expose the shared 12px top-level window radius.' },
    @{ Pattern = '(?s)internal\s+static\s+bool\s+AnimationsEnabled\s*\(\s*\)\s*\{\s*return\s+MotionPolicy\.Current\.AnimationsEnabled\s*;'; Failure = 'Theme motion must read the live combined motion policy.' }
)) {
    if ($theme -notmatch $tokenCheck.Pattern) {
        $failures.Add($tokenCheck.Failure)
    }
}

if ($theme -notmatch 'SystemParameters\.HighContrast') {
    $failures.Add('Theme colors must honor Windows high-contrast mode.')
}

if ($flyout -notmatch '(?s)WinTheme\s+Current\s*\(\s*\).*?PanelBrush\s*=\s*Theme\.SurfaceBrush\s*\(\s*\).*?AccentBrush\s*=\s*Theme\.AccentBrush\s*\(\s*\)' -or
    $theme -notmatch '(?s)private\s+static\s+Color\s+Surface.*?SystemParameters\.HighContrast\s*\?\s*SystemColors\.WindowColor' -or
    $theme -notmatch '(?s)internal\s+static\s+Color\s+Accent.*?SystemParameters\.HighContrast\s*\?\s*SystemColors\.HighlightColor') {
    $failures.Add('Tray flyout colors must also honor Windows high-contrast system colors.')
}

if ($theme -notmatch '(?s)BuildButtonTemplate.*?IsKeyboardFocusedProperty.*?BorderThicknessProperty\s*,\s*new\s+Thickness\s*\(\s*2\s*\)' -or
    $theme -notmatch '(?s)BuildInputTemplate.*?IsKeyboardFocusedProperty.*?BorderThicknessProperty\s*,\s*new\s+Thickness\s*\(\s*2\s*\)') {
    $failures.Add('Shared button and input templates must render a visible two-pixel keyboard focus state.')
}

if ($theme -notmatch '(?s)BuildSliderTemplateCore.*?x:Name=\\"FocusChrome\\".*?BorderThickness=\\"2\\".*?Trigger\s+Property=\\"IsKeyboardFocused\\"\s+Value=\\"True\\".*?TargetName=\\"FocusChrome\\".*?Property=\\"BorderBrush\\"') {
    $failures.Add('Shared slider templates must render a visible two-pixel keyboard focus ring.')
}

if ($theme -notmatch 'using\s+System\.Windows\.Automation\s*;' -or
    $theme -notmatch '(?s)BuildCaptionButton.*?AutomationProperties\.SetName\s*\(\s*btn\s*,\s*tooltip\s*\)' -or
    $flyout -notmatch 'using\s+System\.Windows\.Automation\s*;' -or
    $flyout -notmatch '(?s)BuildHeaderButton.*?AutomationProperties\.SetName\s*\(\s*button\s*,\s*tooltip\s*\)') {
    $failures.Add('Icon-only caption and flyout header buttons must expose their localized tooltip as an automation name.')
}

if ($theme -notmatch '(?s)if\s*\(\s*EffectiveHighContrast\s*\).*?PrimaryTextRole\.Color\s*=\s*SystemColors\.HighlightTextColor' -or
    $theme -notmatch '(?s)PrimaryTextRole\.Color\s*=\s*ContrastRatio\s*\(\s*Colors\.White\s*,\s*CommandAccentRole\.Color\s*\)\s*>=\s*4\.5\s*\?\s*Colors\.White\s*:\s*Colors\.Black' -or
    $theme -notmatch '(?s)ActionButton.*?Foreground\s*=\s*primary\s*\?\s*PrimaryTextBrush\s*\(\s*\)' -or
    $theme -notmatch '(?s)primaryFocused.*?PrimaryTextBrush\s*\(\s*\)') {
    $failures.Add('Primary button text and focus must use HighlightTextColor in high contrast and a WCAG-selected black/white role otherwise.')
}

if ($theme -notmatch '(?s)HoverTextRole\.Color\s*=\s*SystemParameters\.HighContrast\s*\?\s*SystemColors\.HighlightTextColor\s*:\s*Muted' -or
    $theme -notmatch '(?s)BuildCaptionButtonTemplate.*?hover\.Setters\.Add\(new\s+Setter\(Control\.ForegroundProperty,\s*HoverTextBrush\s*\(\s*\)\)\)' -or
    $theme -notmatch '(?s)BuildButtonTemplate.*?hover\.Setters\.Add\(new\s+Setter\(Control\.ForegroundProperty,\s*HoverTextBrush\s*\(\s*\)\)\)') {
    $failures.Add('Secondary and caption hover states must pair high-contrast Highlight backgrounds with HighlightTextColor.')
}

if ($theme -notmatch '(?s)ScrollRole\.Color\s*=\s*SystemParameters\.HighContrast\s*\?\s*SystemColors\.GrayTextColor') {
    $failures.Add('Shared scrollbars must use a system color in high-contrast mode.')
}

if ($theme -notmatch '(?s)SliderThumbRole\.Color\s*=\s*SystemParameters\.HighContrast\s*\?\s*SystemColors\.WindowColor' -or
    $theme -notmatch 'ResourceSliderThumb' -or
    $flyout -notmatch '(?s)BuildSliderTemplate\s*\(\s*WinTheme\s+theme\s*\).*?Theme\.BuildSliderTemplate') {
    $failures.Add('Tray and full-panel slider thumbs must use the system window color in high-contrast mode.')
}

if ($theme -notmatch '(?s)SetInputErrorState\s*\(\s*TextBox\s+input\s*,\s*bool\s+hasError\s*\).*?input\.Tag\s*=\s*hasError\s*\?\s*"Error"\s*:\s*null' -or
    $theme -notmatch '(?s)BuildInputTemplate.*?FrameworkElement\.TagProperty.*?"Error".*?ErrorBrush\s*\(\s*\)') {
    $failures.Add('Shared numeric inputs must expose a real reusable error state instead of an unused validation trigger.')
}

if ($fullPanel -notmatch '(?s)recoveryPanel\s*=\s*new\s+StackPanel\s*\{.*?Visibility\s*=\s*Visibility\.Collapsed.*?\}\s*;\s*Grid\.SetRow\s*\(\s*recoveryPanel\s*,\s*1\s*\).*?recoveryPanel\.Children\.Add\s*\(\s*errorText\s*\).*?(?:recoveryActions\.Children\.Add\s*\(\s*retryButton\s*\)\s*;\s*recoveryActions\.Children\.Add\s*\(\s*restoreButton\s*\)\s*;\s*recoveryPanel\.Children\.Add\s*\(\s*recoveryActions\s*\)|recoveryPanel\.Children\.Add\s*\(\s*retryButton\s*\)\s*;\s*recoveryPanel\.Children\.Add\s*\(\s*restoreButton\s*\)).*?Element\.Children\.Add\s*\(\s*recoveryPanel\s*\)' -or
    $fullPanel -notmatch '(?s)private\s+void\s+ShowBrightnessFailure\s*\(\s*\).*?brightnessState\.FailedValue.*?brightnessState\.ConfirmedValue.*?Localizer\.Format\s*\(\s*"brightness_write_failed_value"\s*,\s*failedValue\s*,\s*confirmedValue\s*\).*?retryButton\.Content\s*=\s*retryText.*?restoreButton\.Content\s*=\s*restoreText.*?AutomationProperties\.SetHelpText\s*\(\s*retryButton\s*,\s*message\s*\).*?AutomationProperties\.SetHelpText\s*\(\s*restoreButton\s*,\s*message\s*\).*?recoveryPanel\.Visibility\s*=\s*Visibility\.Visible.*?SetWriteState\s*\(\s*ControlWriteState\.Failed\s*,\s*null\s*,\s*message\s*\)' -or
    $fullPanel -notmatch '(?s)private\s+void\s+SetWriteState\s*\(\s*ControlWriteState\s+state\s*,\s*Exception\s+error\s*,\s*string\s+failureMessage\s*\).*?failureMessage.*?opticalSignal\.Set\s*\(\s*state\s*,\s*error\s*,\s*failureMessage\s*\)') {
    $failures.Add('Full-panel brightness failures must keep contextual inline output and accessible Retry/Restore recovery actions beside the affected control.')
}

if ($rows -match 'DropShadowEffect|CornerRadius\s*=\s*new\s+CornerRadius\s*\(\s*(18|20)\s*\)|System\.Windows\.Media\.Animation' -or
    $theme -match 'CardShadow\s*\(') {
    $failures.Add('In-window monitor rows must use flat 8px containers without decorative shadows or row animation.')
}

if ($flyout -match 'CornerRadius\s*=\s*new\s+CornerRadius\s*\(\s*20\s*\)' -or
    $flyout -notmatch 'BorderThickness\s*=\s*new\s+Thickness\s*\(\s*0\s*\)' -or
    $flyout -notmatch 'CornerRadius\s*=\s*new\s+CornerRadius\s*\(\s*0\s*\)' -or
    $flyout -notmatch 'roundedWindowController\.Apply\s*\(' -or
    $flyout -notmatch 'entranceAdapter\.Begin\s*\(') {
    $failures.Add('The flyout must leave its WPF surface square beneath the single native window outline and retain the reduced-motion-aware shared entrance transition.')
}

if ($settingsPage -notmatch 'class\s+SettingsPage\s*:\s*UserControl\s*,\s*IProductPage' -or
    $settingsPage -notmatch 'IList\s+settingGroups' -or
    $settingsPage -notmatch 'SettingsSaved' -or
    $settingsPage -notmatch 'SystemTheme\.ApplyPreference' -or
    $settingsPage -notmatch 'MotionPolicy\.ApplySettings') {
    $failures.Add("SettingsPage must own three divider groups, cloned save publication, and live appearance updates.")
}

if ($aboutPage -notmatch 'Assembly\.GetExecutingAssembly' -or
    $aboutPage -notmatch 'AppCommandId\.OpenLogs' -or
    $aboutPage -notmatch 'AppCommandId\.CopyDiagnostics') {
    $failures.Add("AboutPage must show the assembly version and execute shared log/diagnostic commands.")
}

if ($shell -match 'MessageBox' -or
    $shell -notmatch 'ShowDirtyPageGuard' -or
    $shell -notmatch 'guardSaveButton' -or
    $shell -notmatch 'guardDiscardButton' -or
    $shell -notmatch 'guardCancelButton') {
    $failures.Add("ProductShellWindow must own the non-MessageBox Save/Discard/Cancel dirty guard.")
}

if ($controller -notmatch 'OpenSettings') {
    $failures.Add("TrayController must expose a settings entry.")
}

if ($controller -notmatch '(?s)AppCommandId\.OpenSettings\s*,\s*"settings".*?OpenProductPage\s*\(\s*ProductPage\.Settings\s*\).*?IsProductPageAvailable\s*\(\s*ProductPage\.Settings\s*\)') {
    $failures.Add("TrayController must expose Settings as unavailable until the shell registers that page.")
}

if ($flyout -match 'BuildProfileStrip|profileButtons|activeProfileKey|ApplyProfile|Theme\.BuildProfileButton') {
    $failures.Add("TrayFlyout must not render or retain the four named quick-profile controls.")
}

if ($flyout -notmatch 'BuildStatePanel') {
    $failures.Add("TrayFlyout must define BuildStatePanel for retryable states.")
}

if ($flyout -notmatch 'Theme\.BuildSecondaryButton\s*\(\s*Localizer\.Get\("retry"\)\s*\)') {
    $failures.Add('TrayFlyout retryable states must use Theme.BuildSecondaryButton(Localizer.Get("retry")).')
}

if ($controller -match 'ApplyProfileFromTray|BrightnessProfiles\.ForSettings\s*\(\s*settings\s*\)') {
    $failures.Add("The tray command registry must not mix named brightness profiles into its primary command list.")
}

if ($controller -match 'ContextMenuStrip|BuildNativeTrayMenu|TrayMenuRenderer' -or
    $flyout -match '\bContextMenu\b|\bMenuItem\b' -or
    $flyout -notmatch '(?s)BuildCommandPanel.*?AppCommandId\.OpenPanel.*?AppCommandId\.RefreshDisplays.*?AppCommandId\.OpenSettings.*?AppCommandId\.OpenAbout.*?AppCommandId\.Exit') {
    $failures.Add("The inline tray command panel must contain Open panel, Refresh displays, Settings, About, and Exit without a second popup path.")
}

if ($controller -match 'MouseDoubleClick|OnTrayMouseDoubleClick') {
    $failures.Add("The tray icon must have one unambiguous left-click behavior.")
}

if ($flyout -notmatch 'BeginLoadMonitors') {
    $failures.Add("TrayFlyout must retain BeginLoadMonitors for monitor loading and retry.")
}

if ($flyout -notmatch 'BuildCommandButton\s*\(\s*commands\s*,\s*AppCommandId\.OpenSettings' -or
    $flyout -notmatch 'button\.Click\s*\+=\s*delegate\s*\{\s*commands\.Execute\(commandId\)') {
    $failures.Add("TrayFlyout must route its settings entry through AppCommandRegistry.")
}

if ($monitorServices -notmatch 'internal\s+sealed\s+class\s+LatestValueWriter') {
    $failures.Add("MonitorServices must define LatestValueWriter for non-blocking device writes.")
}

if ($monitorServices -notmatch 'SetExternalBrightness\s*\(\s*monitor\s*,\s*target\s*\)' -or
    $monitorServices -notmatch 'SetExternalContrast\s*\(\s*monitor\s*,\s*target\s*\)' -or
    $monitorServices -notmatch 'SetExternalInputSource\s*\(\s*monitor\s*,\s*inputSource\s*\)') {
    $failures.Add("External control wrappers must preserve the full MonitorInfo target, including PhysicalMonitorOrdinal.")
}

if ($monitorServices -notmatch 'SetExternalBrightness\s*\(\s*MonitorInfo\s+target\s*,\s*int\s+brightness\s*\)' -or
    $monitorServices -notmatch 'SetExternalContrast\s*\(\s*MonitorInfo\s+target\s*,\s*int\s+contrast\s*\)' -or
    $monitorServices -notmatch 'SetExternalInputSource\s*\(\s*MonitorInfo\s+target\s*,\s*int\s+inputSource\s*\)' -or
    $monitorServices -notmatch 'SetExternalVcpFeature\s*\(\s*MonitorInfo\s+target\s*,\s*byte\s+vcpCode\s*,\s*uint\s+value\s*\)') {
    $failures.Add("MonitorInterop write APIs must carry the physical target through the common VCP seam.")
}

if ($monitorServices -match '(?s)SetExternalVcpFeature\s*\(.*?foreach\s*\(\s*var\s+physical\s+in\s+physicals\s*\)') {
    $failures.Add("SetExternalVcpFeature must never broadcast a row write across every physical handle.")
}

if ($monitorServices -notmatch '(?s)pendingValue\s*=\s*value\s*;\s*hasPendingValue\s*=\s*true\s*;.*?if\s*\(\s*!workerRunning\s*\).*?Task\.Factory\.StartNew\s*\(\s*ProcessPendingValues\s*,\s*CancellationToken\.None\s*,\s*TaskCreationOptions\.DenyChildAttach\s*,\s*TaskScheduler\.Default\s*\)') {
    $failures.Add("LatestValueWriter must coalesce pending values and start device work off the UI thread.")
}

if ($rows -match 'new\s+LatestValueWriter' -or $rows -notmatch 'commandScheduler\.Queue' -or $rows -notmatch 'SmallChange\s*=\s*1' -or $rows -notmatch 'AdjustBrightness\s*\(\s*-1\s*\)' -or $rows -notmatch 'AdjustBrightness\s*\(\s*1\s*\)') {
    $failures.Add("Tray brightness rows must use the shared command scheduler and exact one-point step controls.")
}

if ($rows -notmatch 'suppressValueChanged' -or $rows -notmatch 'UpdateSnapshot' -or $rows -notmatch 'HasPendingWrite') {
    $failures.Add("Tray brightness rows must reconcile snapshots without writing or replacing pending local state.")
}

if ($rows -notmatch 'Theme\.BuildInputTextBox\s*\(\s*pendingBrightness\.ToString\s*\(\s*\)\s*\)' -or $rows -notmatch 'CommitBrightnessInput') {
    $failures.Add("Tray brightness rows must allow direct custom brightness input.")
}

if ($rows -notmatch 'IEnumerable<int>\s+quickBrightnessPresets' -or
    $rows -notmatch 'new\s+SegmentedBrightnessRail\s*\(' -or
    $rows -notmatch 'quickBrightnessButtons' -or
    $rows -notmatch 'RunTransientInteraction\s*\(\s*delegate\s*\{\s*SetBrightness\s*\(\s*value\s*\)') {
    $failures.Add("Tray brightness rows must expose four configurable exact-value buttons through the existing interaction path.")
}

if ($rows -notmatch 'long\s+writeGeneration' -or
    $rows -notmatch 'brightnessState\.Complete\s*\(\s*generation\s*,' -or
    $brightnessState -notmatch 'generation\s*!=\s*Generation' -or
    $rows -match 'value\s*!=\s*pendingBrightness\s*\|\|' -or
    $rows -match 'commandScheduler\.IsPending\s*\(\s*DeviceKey\s*,\s*MonitorControlKind\.Brightness\s*\)') {
    $failures.Add("Tray brightness completion must settle by monotonic write generation so ABA value sequences cannot clear newer pending state.")
}

if ($rows -notmatch 'var\s+writeTarget\s*=\s*monitor\s*;' -or
    $rows -notmatch 'monitorControlWriter\.SetBrightness\s*\(\s*writeTarget\s*,\s*completedValue\s*\)') {
    $failures.Add("Tray brightness commands must capture an immutable monitor target when each command is queued.")
}

if ($rows -notmatch 'CreateReconciliationDeviceKeys\s*\(\s*IList<MonitorInfo>\s+monitors\s*,\s*long\s+reconciliationNamespace\s*\)' -or
    $rows -notmatch 'AMBIGUOUS@' -or
    $models -notmatch 'class\s+MonitorDeviceIdentity' -or
    $models -notmatch 'ID:' -or $models -notmatch 'CONTROLLER:' -or $models -notmatch 'NAME:') {
    $failures.Add("Shared monitor keys must use all stable identity fields and namespace ambiguous duplicates per reconciliation.")
}

if ($flyout -notmatch 'BrightnessRow\.CreateReconciliationDeviceKeys\s*\(\s*controllable\s*,\s*reconciliationNamespace\s*\)' -or
    $flyout -notmatch '(result\.Snapshot|snapshot)\.ReconciliationNamespace' -or
    $flyout -match 'BrightnessRow\.CreateDeviceKeys\s*\(') {
    $failures.Add("Tray reconciliation must obtain ambiguous-device namespaces from the shared snapshot.")
}

if ($fullPanel -match 'AddPresetButton\s*\(' -or $fullPanel -match '"25%"|"50%"|"75%"|"100%"') {
    $failures.Add("The full panel must not render fixed 25/50/75/100 brightness presets.")
}

if ($fullPanel -match 'var\s+availability\s*=\s*new\s+Border') {
    $failures.Add("Controllable monitor rows must not repeat the header summary with a redundant status pill.")
}

if ($aboutPage -match 'Theme\.BuildHelperText\s*\(\s*Localizer\.Get\("open_log"\)\s*\)') {
    $failures.Add("The diagnostics section must not repeat the Open log button label as helper text.")
}

if ($fullPanel -notmatch 'LoadMonitorsAsync' -or $fullPanel -notmatch 'snapshotService\.RefreshAsync\s*\(\s*\)') {
    $failures.Add("The full panel must refresh asynchronously through MonitorSnapshotService.RefreshAsync().")
}

if ($fullPanel -match 'MonitorService\.GetMonitors\s*\(\s*\)' -or $fullPanel -match 'MonitorInterop\.GetDisplayInventory\s*\(\s*\)') {
    $failures.Add("The full panel must not enumerate displays on the UI thread.")
}

if ($fullPanel -match 'new\s+LatestValueWriter|card\.BeginAnimation|DropShadowEffect|Theme\.CardShadow\s*\(') {
    $failures.Add("The full panel must use stable vertical rows without per-control writers, card shadows, or entrance animations.")
}

$wrapPanelCount = ([regex]::Matches($fullPanel, 'new\s+WrapPanel')).Count
if ($wrapPanelCount -gt 1 -or ($wrapPanelCount -eq 1 -and $fullPanel -notmatch 'var\s+recoveryActions\s*=\s*new\s+WrapPanel\s*\(\s*\)')) {
    $failures.Add("WrapPanel in the full panel is only allowed as the recovery-actions container; everything else stays stable vertical rows.")
}

if ($fullPanel -notmatch 'StackPanel\s+monitorListPanel' -or $fullPanel -notmatch 'Orientation\s*=\s*Orientation\.Vertical') {
    $failures.Add("The full panel must render controllable displays as one full-width vertical list.")
}

if ($fullPanel -notmatch 'new\s+Expander' -or $fullPanel -notmatch 'Localizer\.Get\("more_controls"\)' -or
    $fullPanel -notmatch 'BuildUnavailableExpander' -or $fullPanel -notmatch 'Localizer\.Format\s*\(\s*"unavailable_displays"') {
    $failures.Add("The full panel must disclose advanced controls and a count-labeled unavailable display inventory with collapsed Expanders.")
}

if ($fullPanel -notmatch 'void\s+SetInputSource\s*\(\s*MonitorInfo\s+monitor\s*,\s*int\s+value\s*\)' -or
    $fullPanel -notmatch 'MonitorService\.SetInputSource\s*\(' -or
    $fullPanel -notmatch 'class\s+InputSourceControl' -or
    $fullPanel -notmatch 'new\s+ComboBox' -or
    $fullPanel -notmatch 'MonitorControlKind\.InputSource' -or
    $fullPanel -notmatch 'AutomationProperties\.SetName\s*\(\s*selector' -or
    $fullPanel -match 'BuildInputSourceMetadata') {
    $failures.Add("The advanced panel must expose an accessible scheduler-backed input-source selector instead of read-only metadata.")
}

if ($models -notmatch '\{\s*0x11\s*,\s*"HDMI-1"\s*\}' -or
    $models -notmatch '\{\s*0x12\s*,\s*"HDMI-2"\s*\}' -or
    $models -notmatch '\{\s*0x0F\s*,\s*"DisplayPort-1"\s*\}' -or
    $models -notmatch '\{\s*0x10\s*,\s*"DisplayPort-2"\s*\}' -or
    $models -match '"USB-C"' -or
    $models -notmatch 'GetSelectableValues\s*\(\s*IList<int>\s+\w+\s*,\s*int\?\s+\w+\s*\)') {
    $failures.Add("Input-source semantics must use standard MCCS HDMI/DisplayPort values, omit universal USB-C, and select from reported capabilities.")
}

if ($monitorServices -notmatch '(?s)\[DllImport\("dxva2\.dll",\s*SetLastError\s*=\s*true\)\]\s*private\s+static\s+extern\s+bool\s+GetCapabilitiesStringLength\s*\(\s*IntPtr\s+handle\s*,\s*out\s+uint\s+length\s*\)' -or
    $monitorServices -notmatch '(?s)\[DllImport\("dxva2\.dll",\s*CharSet\s*=\s*CharSet\.Ansi,\s*SetLastError\s*=\s*true\)\]\s*private\s+static\s+extern\s+bool\s+CapabilitiesRequestAndCapabilitiesReply\s*\(\s*IntPtr\s+handle\s*,\s*StringBuilder\s+capabilities\s*,\s*uint\s+length\s*\)') {
    $failures.Add("Monitor discovery must expose the exact DXVA2 MCCS capabilities retrieval boundaries.")
}

$externalDiscoveryStart = $monitorServices.IndexOf(
    "internal static List<ExternalMonitor> GetExternalMonitors",
    [StringComparison]::Ordinal)
$physicalOwnerStart = $monitorServices.IndexOf(
    "internal static List<ExternalMonitor> OwnPhysicalMonitors",
    [StringComparison]::Ordinal)
$primaryDiscoveryStart = $monitorServices.IndexOf(
    "internal static List<ExternalMonitor> GetPrimaryExternalMonitors",
    [StringComparison]::Ordinal)
$externalDiscoveryEnd = if (
    $primaryDiscoveryStart -gt $externalDiscoveryStart
) {
    $primaryDiscoveryStart
}
else {
    $physicalOwnerStart
}
$externalDiscovery = if (
    $externalDiscoveryStart -ge 0 -and
    $externalDiscoveryEnd -gt $externalDiscoveryStart
) {
    $monitorServices.Substring(
        $externalDiscoveryStart,
        $externalDiscoveryEnd - $externalDiscoveryStart)
}
else {
    ""
}
$destroyCalls = if (
    [string]::IsNullOrWhiteSpace($externalDiscovery)
) {
    0
}
else {
    [regex]::Matches(
        $externalDiscovery,
        'DestroyPhysicalMonitors\s*\(').Count
}
if ([string]::IsNullOrWhiteSpace($externalDiscovery) -or
    $externalDiscovery -match 'GetMonitorBrightness\s*\(' -or
    $externalDiscovery -match 'GetVCPFeatureAndVCPFeatureReply\s*\(' -or
    $destroyCalls -ne 1 -or
    $externalDiscovery -notmatch '(?s)OwnPhysicalMonitors\s*\(\s*info\.szDevice\s*,\s*physicals\s*,\s*nativePhysicalMonitorReader\s*,\s*delegate\s*\{\s*DestroyPhysicalMonitors\s*\(\s*count\s*,\s*physicals\s*\)\s*;\s*\}\s*\)') {
    $failures.Add("GetExternalMonitors must delegate the acquired physical array to its owner with the real exactly-once destroy callback and no early native reads or destruction.")
}

if ($fullPanel -notmatch 'commandScheduler\.Queue' -or
    $fullPanel -notmatch 'MonitorControlKind\.Brightness' -or
    $fullPanel -notmatch 'MonitorControlKind\.Contrast' -or
    $fullPanel -notmatch 'BrightnessRow\.CreateReconciliationDeviceKeys') {
    $failures.Add("Every full-panel write must use the shared scheduler and Task 3-compatible stable display keys.")
}

if ($fullPanel -notmatch 'suppressValueChanged' -or $fullPanel -notmatch 'UpdateSnapshot' -or
    $fullPanel -notmatch 'hasPendingWrite' -or $fullPanel -notmatch 'ApplyControlWriteResult') {
    $failures.Add("Full-panel controls must keep local-first values and suppress writes while reconciling snapshots.")
}

if ($fullPanel -notmatch '(?s)UpdateSnapshot\s*\(\s*int\s+value\s*,\s*int\s+min\s*,\s*int\s+max\s*\)\s*\{\s*if\s*\(\s*disposed\s*\).*?brightnessState\.AcceptSnapshot\s*\(\s*value\s*,\s*min\s*,\s*max\s*,\s*owner\.IsControlInteracting\s*\(\s*slider\s*,\s*valueInput\s*\)\s*\)' -or
    $fullPanel -notmatch '(?s)class\s+WpfDisplayControlInteractionState.*?slider\.IsMouseCaptureWithin.*?slider\.IsKeyboardFocusWithin.*?input\.IsKeyboardFocusWithin') {
    $failures.Add('Displays refresh must not overwrite pending, pointer-active, keyboard-active, or directly edited values.')
}

if ($brightnessState -notmatch 'class\s+BrightnessControlState' -or
    $brightnessState -notmatch '(?s)AcceptSnapshot\s*\(\s*int\s+confirmedValue\s*,\s*bool\s+isInteracting\s*\).*?isInteracting\s*\|\|\s*QueuedValue\.HasValue\s*\|\|\s*FailedValue\.HasValue' -or
    $fullPanel -notmatch 'new\s+BrightnessControlState\s*\(\s*initialValue\s*,\s*min\s*,\s*max\s*\)' -or
    $fullPanel -notmatch 'brightnessState\.Request\s*\(' -or
    $fullPanel -notmatch 'brightnessState\.Complete\s*\(\s*generation\s*,\s*value\s*,\s*error\s*\)' -or
    $fullPanel -notmatch 'brightnessState\.Retry\s*\(\s*\)' -or
    $fullPanel -notmatch 'brightnessState\.Restore\s*\(\s*\)' -or
    $fullPanel -notmatch 'brightnessState\.MarkPending\s*\(\s*pendingGeneration\s*\)' -or
    $fullPanel -notmatch 'private\s+void\s+ApplyVisibleValue\s*\(\s*int\s+value\s*\)') {
    $failures.Add('Full-panel brightness must use BrightnessControlState for requests, accepted completion, pending timing, retry, restore, and guarded synchronization.')
}

if ($fullPanel -notmatch '(?s)internal\s+void\s+UpdateSnapshot\s*\(\s*MonitorInfo\s+nextMonitor\s*\).*?var\s+brightnessAccepted\s*=\s*brightnessControl\.UpdateSnapshot.*?if\s*\(\s*!brightnessAccepted\s*\).*?monitor\.Brightness\s*=\s*brightnessControl\.VisibleValue.*?if\s*\(\s*brightnessAccepted\s*\).*?UpdateQuickBrightnessSelection' -or
    $fullPanel -notmatch '(?s)internal\s+bool\s+UpdateSnapshot\s*\(\s*int\s+value\s*,\s*int\s+min\s*,\s*int\s+max\s*\).*?if\s*\(\s*brightnessState\s*!=\s*null\s*\).*?if\s*\(\s*!brightnessState\.AcceptSnapshot.*?return\s+false\s*;.*?CancelPendingFeedback\s*\(\s*\)' -or
    $fullPanel -notmatch '(?s)private\s+void\s+SetWriteState\s*\(.*?recoveryPanel\.Visibility\s*=\s*state\s*==\s*ControlWriteState\.Idle\s*\?\s*Visibility\.Collapsed\s*:\s*Visibility\.Visible') {
    $failures.Add('Rejected brightness snapshots must preserve local controls and pending feedback, while shared status output is visible for pending, confirmed, and failed states only.')
}

if ($fullPanel -notmatch 'retryButton\.Focusable' -and
    $fullPanel -notmatch 'retryButton\.FocusVisualStyle') {
    $failures.Add('Full-panel brightness Retry must remain keyboard focusable.')
}

$renderMonitorRows = [regex]::Match($fullPanel, '(?s)private\s+void\s+RenderMonitorRows\s*\(\s*\)\s*\{(.*?)\n\s*\}\s*\n\s*private\s+void\s+ShowLoadingRow').Groups[1].Value
if ([string]::IsNullOrWhiteSpace($renderMonitorRows) -or
    $renderMonitorRows -match 'monitorListPanel\.Children\.Clear\s*\(' -or
    $renderMonitorRows -notmatch 'monitorListPanel\.Children\.Remove\s*\(\s*existing\.Value\.Element\s*\)' -or
    $renderMonitorRows -notmatch '(?s)WpfPanelChildOrder\.Place\s*\(\s*monitorListPanel\s*,\s*nextRows\s*\[\s*deviceKeys\s*\[\s*index\s*\]\s*\]\.Element\s*,\s*index\s*\)') {
    $failures.Add("Successful full-panel refresh must remove missing rows and place every retained or new row in snapshot order.")
}

if ($renderMonitorRows -notmatch '(?s)existing\.Value\.Dispose\s*\(\s*\)\s*;\s*monitorListPanel\.Children\.Remove\s*\(\s*existing\.Value\.Element\s*\)') {
    $failures.Add("Full-panel rows must be disposed before visual detachment so LostKeyboardFocus cannot queue a removal write.")
}

$advancedStart = $fullPanel.IndexOf(
    "private void BuildAdvancedContent",
    [StringComparison]::Ordinal)
$inputControlStart = $fullPanel.IndexOf(
    "private sealed class InputSourceControl",
    [StringComparison]::Ordinal)
$panelControlStart = $fullPanel.IndexOf(
    "private sealed class PanelValueControl",
    [StringComparison]::Ordinal)
$advancedContent = if (
    $advancedStart -ge 0 -and
    $inputControlStart -gt $advancedStart
) {
    $fullPanel.Substring(
        $advancedStart,
        $inputControlStart - $advancedStart)
}
else {
    ""
}
$inputSourceControl = if (
    $inputControlStart -ge 0 -and
    $panelControlStart -gt $inputControlStart
) {
    $fullPanel.Substring(
        $inputControlStart,
        $panelControlStart - $inputControlStart)
}
else {
    ""
}
if ([string]::IsNullOrWhiteSpace($advancedContent) -or
    $advancedContent -match 'advancedPanel\.Children\.Clear\s*\(' -or
    $advancedContent -notmatch 'contrastControl\.UpdateSnapshot' -or
    $advancedContent -notmatch 'inputSourceControl\.UpdateSnapshot') {
    $failures.Add("Advanced panel refresh must retain and update its existing contrast and input-source controls in place.")
}

if ($advancedContent -notmatch '(?s)contrastControl\.Dispose\s*\(\s*\)\s*;\s*advancedPanel\.Children\.Remove\s*\(\s*contrastControl\.Element\s*\)' -or
    $advancedContent -notmatch '(?s)inputSourceControl\.Dispose\s*\(\s*\)\s*;\s*advancedPanel\.Children\.Remove\s*\(\s*inputSourceControl\.Element\s*\)') {
    $failures.Add("Disappearing advanced controls must be disposed before visual detachment.")
}

if ([string]::IsNullOrWhiteSpace($inputSourceControl) -or
    $inputSourceControl -notmatch 'long\s+writeGeneration' -or
    $inputSourceControl -notmatch 'var\s+generation\s*=\s*\+\+writeGeneration' -or
    $inputSourceControl -notmatch 'generation\s*!=\s*writeGeneration' -or
    $inputSourceControl -match 'value\s*!=\s*latestValue\s*\|\|' -or
    $inputSourceControl -match 'commandScheduler\.IsPending\s*\(\s*deviceKey\s*,\s*kind\s*\)') {
    $failures.Add("InputSourceControl completion must settle by monotonic write generation so ABA value sequences cannot clear newer pending state.")
}

if ($fullPanel -notmatch 'Func<Action<int>>\s+captureApplyAction' -or
    $fullPanel -notmatch 'var\s+writeTarget\s*=\s*monitor\s*;' -or
    $fullPanel -notmatch 'var\s+applyAction\s*=\s*captureApplyAction\s*\(\s*\)\s*;') {
    $failures.Add("Full-panel commands must capture an immutable monitor target when each command is queued.")
}

if ($fullPanel -notmatch 'BrightnessRow\.CreateReconciliationDeviceKeys\s*\(\s*controllable\s*,\s*reconciliationNamespace\s*\)' -or
    $fullPanel -notmatch 'snapshot\.ReconciliationNamespace' -or
    $fullPanel -match 'BrightnessRow\.CreateDeviceKeys\s*\(') {
    $failures.Add("Full-panel reconciliation must obtain ambiguous-device namespaces from the shared snapshot.")
}

if ($rows -notmatch 'MonitorCommandSupersededException' -or $fullPanel -notmatch 'MonitorCommandSupersededException') {
    $failures.Add("Tray and full-panel controls must settle quietly when another surface supersedes their pending command.")
}

if ($fullPanel -notmatch 'ShowRefreshFailureRow' -or
    $fullPanel -notmatch '(?s)if\s*\(\s*!hasRenderedSnapshot\s*\).*?ShowRefreshFailureRow') {
    $failures.Add("A terminal first-load failure without cache must replace the loading skeleton with compact failure UI.")
}

if ($fullPanel -notmatch 'event\s+EventHandler\s+MonitorRefreshSettled' -or
    $fullPanel -notmatch 'OnMonitorRefreshSettled\s*\(' -or
    $controller -notmatch 'targetPanel\.MonitorRefreshSettled\s*\+=') {
    $failures.Add("Full-panel verification must subscribe to an explicit terminal monitor refresh event before capturing.")
}

if ($controller -match '(?s)OpenPanelForVerification\s*\(\s*\).*?TimeSpan\.FromMilliseconds\s*\(\s*700\s*\).*?CaptureWindowForVerification\s*\(\s*productWindow') {
    $failures.Add("Full-panel verification must not use the fixed 700ms capture delay.")
}

if ($fullPanel -notmatch 'ObserveDispatcherOperation\s*\(\s*Dispatcher\.BeginInvoke') {
    $failures.Add("LoadMonitorsAsync must intentionally observe its fire-and-forget Dispatcher operation.")
}

if ($fullPanel -notmatch 'refreshButton\.IsEnabled\s*=\s*false' -or
    $fullPanel -notmatch 'refreshPending' -or $fullPanel -notmatch 'Dispatcher\.BeginInvoke') {
    $failures.Add("A pending full-panel refresh must disable only refresh, preserve mounted rows, and dispatch results to the UI thread.")
}

if ($shell -notmatch 'MinWidth\s*=\s*640' -or
    $shell -notmatch 'MinHeight\s*=\s*420' -or
    $shell -notmatch 'Width\s*=\s*760' -or
    $shell -notmatch 'Height\s*=\s*460') {
    $failures.Add("The product shell must use the compact 640x420 minimum and 760x460 default size.")
}

if ($fullPanel -notmatch 'SmallChange\s*=\s*1' -or
    $fullPanel -notmatch 'LargeChange\s*=\s*1' -or
    $fullPanel -notmatch 'IsMoveToPointEnabled\s*=\s*true' -or
    $fullPanel -notmatch 'Theme\.BuildInputTextBox\s*\(\s*initialValue\.ToString\s*\(\s*\)\s*\)') {
    $failures.Add("The full panel must support direct track clicks, exact one-point controls, and editable numeric brightness/contrast values.")
}

if ($fullPanel -notmatch 'DisplaysPage\s*\(\s*AppSettings\s+settings\s*,\s*MonitorSnapshotService\s+snapshotService\s*,\s*MonitorCommandScheduler\s+commandScheduler\s*\)' -or
    $controller -notmatch '(?s)new\s+ProductShellWindow\s*\(\s*settings\s*,\s*snapshotService\s*,\s*commandScheduler\s*,\s*commands\s*,\s*saveSettings\s*,\s*monitorControlWriter\s*,\s*backdropController\s*,\s*null\s*,\s*trayIconState\s*,\s*advancedCapabilitiesService\s*\)') {
    $failures.Add("TrayController must pass settings and its process-owned monitor services into the single product shell.")
}

if ($fullPanel -match '\bexitApp\b' -or $fullPanel -match 'Localizer\.Get\("exit_app"\)') {
    $failures.Add("The full panel must rely on its standard title bar and tray command menu instead of rendering a duplicate Exit button in the content header.")
}

if (-not (Test-Path -LiteralPath (Join-Path $root "verify-visual-regression.ps1"))) {
    $failures.Add("verify-visual-regression.ps1 must exist.")
}
else {
    $visual = Get-Content -LiteralPath (Join-Path $root "verify-visual-regression.ps1") -Raw
    $visualParseErrors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root "verify-visual-regression.ps1"), [ref]$null, [ref]$visualParseErrors)
    if ($visualParseErrors.Count -gt 0) {
        $failures.Add("verify-visual-regression.ps1 must parse cleanly. First syntax error: $($visualParseErrors[0].Message)")
    }
    foreach ($artifact in @(
        'visual-flyout\.png',
        'visual-displays\.png',
        'visual-quick\.png',
        'visual-settings\.png',
        'visual-about\.png')) {
        if ($visual -notmatch $artifact) {
            $failures.Add(
                "Visual regression must declare the light artifact matching $artifact.")
        }
    }

    foreach ($artifact in @(
        'visual-flyout-dark\.png',
        'visual-displays-dark\.png',
        'visual-quick-dark\.png',
        'visual-settings-dark\.png',
        'visual-about-dark\.png')) {
        if ($visual -notmatch $artifact) {
            $failures.Add("Visual regression must declare the dark artifact name matching $artifact.")
        }
    }

    if ($visual -notmatch 'function\s+Assert-ActionContrast') {
        $failures.Add("Visual regression must define Assert-ActionContrast.")
    }

    if ($visual -notmatch '(?s)\$firstVisible\.Restart\s*\(\s*\).*?Capture-Rect\s+-Rect\s+\$rect\s+-Path\s+\$firstFramePath.*?Assert-FirstFrameReady.*?-VisibleMilliseconds\s+\$firstVisible\.ElapsedMilliseconds') {
        $failures.Add("First-frame verification must time from window discovery through completed capture, not from process launch.")
    }

    if ($visual -match 'CopyFromScreen') {
        $failures.Add("Visual regression must not use desktop CopyFromScreen capture.")
    }

    if ($visual -match 'SetForegroundWindow' -or $visual -match 'GetForegroundWindow') {
        $failures.Add("Visual regression must not depend on SetForegroundWindow or GetForegroundWindow success.")
    }

    if ($visual -notmatch '(?s)public\s+sealed\s+class\s+WindowRect.*?public\s+IntPtr\s+Handle\s*;') {
        $failures.Add("Visual regression probe must retain each window handle with its rect.")
    }

    if ($visual -notmatch '(?s)windows\.Add\(new\s+WindowRect\s*\{\s*Handle\s*=\s*hWnd\s*,\s*Left\s*=\s*rect\.Left\s*,\s*Top\s*=\s*rect\.Top\s*,\s*Right\s*=\s*rect\.Right\s*,\s*Bottom\s*=\s*rect\.Bottom\s*\}\)') {
        $failures.Add("Visual regression probe must store hwnd and bounds together.")
    }

    if ($visual -notmatch '(?s)\[DllImport\(\"user32\.dll\"\)\]\s*private\s+static\s+extern\s+bool\s+PrintWindow' -or
        $visual -notmatch '(?s)PrintWindow\(hWnd,\s*hdc,\s*PW_RENDERFULLCONTENT\)') {
        $failures.Add("Visual regression must capture the discovered HWND directly with PrintWindow.")
    }

    if ($visual -match 'SetWindowPos' -or $visual -match 'SetWindowTopmost' -or $visual -match 'SetWindowNotTopmost') {
        $failures.Add("Visual regression must not use SetWindowPos or topmost promotion for capture.")
    }

    if ($visual -notmatch '(?s)\$hdc\s*=\s*\$graphics\.GetHdc\(\).*?\[VisualRegressionProbe\]::CaptureWindow\(\$Rect\.Handle,\s*\$hdc\).*?\$graphics\.ReleaseHdc\(\$hdc\)') {
        $failures.Add("Visual regression capture must render the exact discovered HWND and release its HDC.")
    }

    if ($visual -notmatch '(?s)if\s*\(\s*\$Rect\.Width\s*-le\s*0\s*-or\s*\$Rect\.Height\s*-le\s*0\s*\)\s*\{.*?throw\s+\".*?invalid window bounds.*?\"') {
        $failures.Add("Visual regression capture must fail clearly when the discovered rectangle is invalid.")
    }

    if ($visual -notmatch '220' -or $visual -notmatch '-le\s+45') {
        $failures.Add("Assert-ActionContrast must require luminance above 220 and at or below 45.")
    }

    if ($visual -notmatch '--visual-theme-light' -or $visual -notmatch '--visual-theme-dark') {
        $failures.Add("Visual regression must launch captures with both visual theme override flags.")
    }

    if ($visual -notmatch '(?s)--preview-page",\s*"settings".*?--visual-theme-light') {
        $failures.Add("Visual regression settings capture must combine --preview-page settings with --visual-theme-light.")
    }

    if ($visual -notmatch '(?s)--preview-page",\s*"settings".*?--visual-theme-dark') {
        $failures.Add("Visual regression settings capture must combine --preview-page settings with --visual-theme-dark.")
    }

    if ($visual -notmatch '\[switch\]\$InteractiveGui' -or
        $visual -notmatch 'requires explicit -InteractiveGui permission' -or
        $visual -match 'Invoke-GeneratedCapture|SendKeys|mouse_event|keybd_event') {
        $failures.Add("Visual regression must require -InteractiveGui and contain no generated, pointer, or keyboard automation.")
    }

    if ($visual -notmatch
        '(?s)function\s+Stop-VisualProcess.+?--exit.+?if\s*\(\s*-not\s+\$exitRequest\.WaitForExit.+?if\s*\(\s*\$Process\.WaitForExit\s*\(\s*5000\s*\)\s*\)\s*\{\s*return\s*\}.+?Stop-Process\s+`\s*-Id\s+\$Process\.Id.+?-Force.+?if\s*\(\s*-not\s+\$Process\.WaitForExit') {
        $failures.Add("Visual regression cleanup must request graceful --exit, wait, and only then force and re-wait as a timeout fallback.")
    }

    if ($visual -notmatch '(?s)--preview-page",\s*"displays".*?--visual-theme-light' -or
        $visual -notmatch '(?s)--preview-page",\s*"displays".*?--visual-theme-dark') {
        $failures.Add("Visual regression full-panel captures must combine --preview-page displays with both forced themes.")
    }

    foreach ($page in @("quick", "about")) {
        if ($visual -notmatch
                ('(?s)--preview-page",\s*"' + $page +
                    '".*?--visual-theme-light') -or
            $visual -notmatch
                ('(?s)--preview-page",\s*"' + $page +
                    '".*?--visual-theme-dark')) {
            $failures.Add(
                "Visual regression must capture $page with both forced themes.")
        }
    }

    if ($visual -notmatch
            '(?s)--preview-flyout.*?--visual-theme-light' -or
        $visual -notmatch
            '(?s)--preview-flyout.*?--visual-theme-dark') {
        $failures.Add(
            "Visual regression must capture the real tray flyout with both themes.")
    }

    if ($visual -notmatch '(?s)Assert-VisualSignal\s*-Path\s*\$flyoutPng.*?Assert-ActionContrast\s*-Path\s*\$flyoutPng' -or
        $visual -notmatch '(?s)Assert-VisualSignal\s*-Path\s*\$flyoutDarkPng.*?Assert-ActionContrast\s*-Path\s*\$flyoutDarkPng' -or
        $visual -notmatch '(?s)Assert-VisualSignal\s*-Path\s*\$settingsPng.*?Assert-ActionContrast\s*-Path\s*\$settingsPng' -or
        $visual -notmatch '(?s)Assert-VisualSignal\s*-Path\s*\$settingsDarkPng.*?Assert-ActionContrast\s*-Path\s*\$settingsDarkPng' -or
        $visual -notmatch '(?s)foreach\s*\(\s*\$pageArtifact.*?Assert-VisualSignal\s+-Path\s+\$pageArtifact\.Path.*?Assert-ActionContrast\s+-Path\s+\$pageArtifact\.Path') {
        $failures.Add("Visual regression must run Assert-ActionContrast after Assert-VisualSignal for all ten captures.")
    }
}

if ($controller -notmatch '(?s)OpenSettingsForVerification\s*\(\s*\).*?OpenProductPage\s*\(\s*ProductPage\.Settings\s*\).*?CaptureWindowForVerification\s*\(\s*verificationWindow\s*,\s*"visual-settings"\s*\)' -or
    $controller -notmatch 'private\s+static\s+void\s+CaptureWindowForVerification\s*\(\s*Window\s+window\s*,\s*string\s+fileStem\s*\)') {
    $failures.Add("Settings verification must use the single ProductShell Settings page.")
}

if ($build -notmatch 'SettingsPage\.cs' -or
    $build -notmatch 'AboutPage\.cs') {
    $failures.Add("build-exe.cmd must compile SettingsPage and AboutPage.")
}

if ($release -notmatch 'Product controls') {
    $failures.Add("verify-release.ps1 must include product controls verification.")
}

if ($release -notmatch 'verify-quick-brightness-page\.ps1') {
    $failures.Add("verify-release.ps1 must include the quick brightness runtime probe.")
}

if ($readme -notmatch 'verify-product-controls\.ps1') {
    $failures.Add("README.md must document product controls verification.")
}

if ($readme -notmatch 'Visual regression') {
    $failures.Add("README.md must include a Visual regression section.")
}

foreach ($token in @(
    'visual-flyout.png',
    'visual-flyout-dark.png',
    'visual-displays.png',
    'visual-displays-dark.png',
    'visual-quick.png',
    'visual-quick-dark.png',
    'visual-settings.png',
    'visual-settings-dark.png',
    'visual-about.png',
    'visual-about-dark.png',
    'contrast')) {
    if ($readme -notmatch [regex]::Escape($token)) {
        $failures.Add("README.md Visual regression section must mention $token.")
    }
}

if ($readme -notmatch 'without editing system preferences' -and $readme -notmatch 'without changing system preferences') {
    $failures.Add("README.md must explain that visual verification forces themes in-process without editing system preferences.")
}

if ($failures.Count -gt 0) {
    Write-Host "FAIL product controls verification failed:"
    foreach ($failure in $failures) {
        Write-Host " - $failure"
    }
    exit 1
}

Write-Host "PASS product controls and settings behavior are statically verified."

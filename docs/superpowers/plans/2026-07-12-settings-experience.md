# LumaDeck Settings Experience Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (- [ ]) syntax for tracking.

**Goal:** Make LumaDeck settings and quick controls feel like one coherent Windows utility while preserving all current brightness and profile behavior.

**Architecture:** Persistence and localization remain in Services.cs. Theme.cs owns reusable WPF styling, SettingsWindow.cs owns draft editing and confirmation, and TrayFlyout.cs owns transient monitor controls. AppSettings receives a small factory for a new in-memory default draft.

**Tech Stack:** C# 7-compatible WPF on .NET Framework, WinForms tray interop, PowerShell static and visual regression scripts.

## Global Constraints

- Support Windows only and keep the current .NET Framework-compatible C# style.
- Preserve the existing XML schema and profile keys: work, cinema, night, max.
- Add every user-visible string to both Localizer.Zh and Localizer.En.
- Never change hardware brightness while saving or restoring settings.
- Retain asynchronous tray monitor discovery and its 2500 ms timeout.
- Do not add image assets, packages, importer/exporter work, startup registration, installer, or update logic.
- The workspace .git directory is empty. Do not initialize or overwrite it. Run the listed commit commands only after its metadata is restored.

---

## File Structure

- Models.cs: fresh in-memory settings model for restore-defaults.
- Services.cs: Chinese and English strings for the redesigned interface.
- Theme.cs: semantic buttons, headings, field styling, selected profiles, and inline statuses.
- SettingsWindow.cs: four-section layout, draft editing, reset confirmation, validation feedback, and save action.
- TrayFlyout.cs: active-profile selection and retryable monitor states.
- verify-product-controls.ps1: static behavior and localization assertions.
- verify-visual-regression.ps1: available light/dark visual captures and stronger image checks.
- README.md: visual verification instructions and artifact locations.

## Task 1: Define Restore Defaults and Localized Copy

**Files:**
- Modify: Models.cs:31-52
- Modify: Services.cs:61-146
- Modify: Services.cs:148-232
- Modify: verify-product-controls.ps1:1-117

**Interfaces:**
- Produces: AppSettings.CreateDefault(): AppSettings.
- Produces: settings_general_title, settings_general_detail, settings_default_title, settings_default_detail, settings_profiles_detail, settings_overrides_detail, restore_defaults, restore_defaults_confirm, restore_defaults_detail, settings_saved, settings_save_failed.
- Consumes: SettingsService.EnsureProfiles(AppSettings).

- [ ] **Step 1: Write static checks that initially fail**

Add after the current Models.cs and Services.cs reads in verify-product-controls.ps1:

    $settingsWindow = Get-Content -LiteralPath (Join-Path $root "SettingsWindow.cs") -Raw
    $requiredSettingsKeys = @(
        "settings_general_title", "settings_general_detail", "settings_default_title",
        "settings_default_detail", "settings_profiles_detail", "settings_overrides_detail",
        "restore_defaults", "restore_defaults_confirm", "restore_defaults_detail",
        "settings_saved", "settings_save_failed"
    )

Add before the final failures branch:

    if ($models -notmatch 'static\s+AppSettings\s+CreateDefault\s*\(\s*\)') {
        $failures.Add("AppSettings must expose CreateDefault for a non-persistent reset draft.")
    }
foreach ($key in $requiredSettingsKeys) {
        if ($services -notmatch '"' + [regex]::Escape($key) + '"') {
            $failures.Add("Services.cs must localize '$key'.")
        }
    }

- [ ] **Step 2: Run the check and confirm it fails**

Run:

    powershell -ExecutionPolicy Bypass -File .\verify-product-controls.ps1

Expected: FAIL product controls verification failed, mentioning CreateDefault and missing keys.

- [ ] **Step 3: Implement the factory and dictionaries**

Insert in AppSettings after its constructor:

    internal static AppSettings CreateDefault()
    {
        return new AppSettings();
    }

Add these Chinese entries beside the current settings strings:

    { "settings_general_title", "常用行为" },
    { "settings_general_detail", "控制快速面板的启动方式与刷新频率。" },
    { "settings_default_title", "默认场景" },
    { "settings_default_detail", "用于未设置单独覆盖的显示器。" },
    { "settings_profiles_detail", "调整各场景的默认亮度。" },
    { "settings_overrides_detail", "留空时会使用对应场景的默认亮度。" },
    { "restore_defaults", "恢复默认" },
    { "restore_defaults_confirm", "恢复默认设置？" },
    { "restore_defaults_detail", "这会替换当前窗口中的设置，直到你点击保存才会写入磁盘。" },
    { "settings_saved", "设置已保存。" },
    { "settings_save_failed", "无法保存设置，请检查日志后重试。" },

Add matching English entries:

    { "settings_general_title", "General behavior" },
    { "settings_general_detail", "Control quick-panel startup and refresh frequency." },
    { "settings_default_title", "Default profile" },
    { "settings_default_detail", "Used for displays without a separate override." },
    { "settings_profiles_detail", "Adjust the default brightness for each profile." },
    { "settings_overrides_detail", "Leave a value blank to use that profile's default brightness." },
    { "restore_defaults", "Restore defaults" },
    { "restore_defaults_confirm", "Restore default settings?" },
    { "restore_defaults_detail", "This replaces the settings in this window. Nothing is written until you save." },
    { "settings_saved", "Settings saved." },
    { "settings_save_failed", "Settings could not be saved. Check the log and try again." },

- [ ] **Step 4: Re-run the static check**

Run:

    powershell -ExecutionPolicy Bypass -File .\verify-product-controls.ps1

Expected: product controls PASS for the Task 1 contract.

- [ ] **Step 5: Commit when Git is available**

    git add Models.cs Services.cs verify-product-controls.ps1
    git commit -m "feat: add settings reset copy and defaults"

## Task 2: Add Semantic Theme Builders

**Files:**
- Modify: Theme.cs:127-351
- Modify: verify-product-controls.ps1

**Interfaces:**
- Produces: ThemeStatusKind with Information, Success, Warning, Error.
- Produces: Theme.BuildSectionTitle, BuildHelperText, BuildInlineStatus, BuildInputTextBox, BuildPrimaryButton, BuildSecondaryButton, BuildProfileButton.
- Consumes: current palette methods and BuildButtonTemplate(double).

- [ ] **Step 1: Write failing theme checks**

Add to verify-product-controls.ps1:

    $theme = Get-Content -LiteralPath (Join-Path $root "Theme.cs") -Raw
    foreach ($member in @("BuildSectionTitle", "BuildHelperText", "BuildInlineStatus", "BuildInputTextBox", "BuildPrimaryButton", "BuildSecondaryButton", "BuildProfileButton")) {
        if ($theme -notmatch $member) {
            $failures.Add("Theme.cs must expose $member for the settings experience.")
        }
    }

- [ ] **Step 2: Run the check and verify theme failures**

    powershell -ExecutionPolicy Bypass -File .\verify-product-controls.ps1

Expected: missing Theme member failures plus outstanding settings work.

- [ ] **Step 3: Implement the smallest reusable theme surface**

Add before Theme:

    internal enum ThemeStatusKind
    {
        Information,
        Success,
        Warning,
        Error
    }

Add inside Theme after ActionButton:

    internal static Button BuildPrimaryButton(string text)
    {
        return ActionButton(text, true);
    }

    internal static Button BuildSecondaryButton(string text)
    {
        return ActionButton(text, false);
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
            Text = text,
            Foreground = MutedBrush(),
            FontSize = 12,
            TextWrapping = TextWrapping.Wrap,
            LineHeight = 17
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
            BorderThickness = new Thickness(1)
        };
    }

    internal static TextBlock BuildInlineStatus(string text, ThemeStatusKind kind)
    {
        Brush foreground = kind == ThemeStatusKind.Error ? new SolidColorBrush(Color.FromRgb(196, 43, 28)) :
            kind == ThemeStatusKind.Success ? AccentBrush() : MutedBrush();
        return new TextBlock
        {
            Text = text ?? string.Empty,
            Foreground = foreground,
            FontSize = 12,
            TextWrapping = TextWrapping.Wrap,
            Visibility = string.IsNullOrWhiteSpace(text) ? Visibility.Collapsed : Visibility.Visible
        };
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
            Foreground = selected ? AccentBrush() : TextBrush(),
            Cursor = Cursors.Hand,
            Template = BuildButtonTemplate(8)
        };
    }

Keep ActionButton unchanged for existing callers.

- [ ] **Step 4: Run static checks**

    powershell -ExecutionPolicy Bypass -File .\verify-product-controls.ps1

Expected: product controls PASS for the Task 1 and Task 2 contracts.

- [ ] **Step 5: Commit when Git is available**

    git add Theme.cs verify-product-controls.ps1
    git commit -m "feat: add semantic settings theme controls"

## Task 3: Rebuild the Settings Window Around Draft Editing

**Files:**
- Modify: SettingsWindow.cs:11-419
- Modify: verify-product-controls.ps1

**Interfaces:**
- Consumes: Task 1 factory and strings; Task 2 theme helpers; SettingsService.EnsureProfiles and Save.
- Produces: BuildSettingsSection, BuildFooter, ApplySettingsToControls, SetStatus, TrySaveSettings, OnRestoreDefaults.
- Invariant: reset changes only the in-memory settings draft and persists only after Save.

- [ ] **Step 1: Add failing settings-layout checks**

Add to verify-product-controls.ps1:

foreach ($member in @("BuildSettingsSection", "BuildFooter", "ApplySettingsToControls", "SetStatus", "TrySaveSettings", "OnRestoreDefaults")) {
        if ($settingsWindow -notmatch $member) {
            $failures.Add("SettingsWindow must expose $member for the redesigned settings flow.")
}
if ($settingsWindow -notmatch 'AppSettings\.CreateDefault') {
    $failures.Add("SettingsWindow must restore its draft through AppSettings.CreateDefault.")
}
    }
    if ($settingsWindow -notmatch 'SettingsService\.Save\(settings\)' -or $settingsWindow -match 'SettingsService\.Save\(settings\)[\s\S]{0,180}Close\(\)') {
        $failures.Add("Saving settings must persist the draft and keep the window open for feedback.")
    }

- [ ] **Step 2: Run the expected failing test**

    powershell -ExecutionPolicy Bypass -File .\verify-product-controls.ps1

Expected: the six SettingsWindow methods and old save-then-close behavior fail.

- [ ] **Step 3: Build four ordered settings sections and a fixed footer**

Change the root grid to have title, scroll, and footer rows. Keep the title bar in row 0 and place a ScrollViewer in row 1. Add exactly these sections to the scrolling StackPanel:

    body.Children.Add(BuildSettingsSection(Localizer.Get("settings_general_title"), Localizer.Get("settings_general_detail"), BuildGeneralBehaviorContent()));
    body.Children.Add(BuildSettingsSection(Localizer.Get("settings_default_title"), Localizer.Get("settings_default_detail"), BuildDefaultProfileContent()));
    body.Children.Add(BuildSettingsSection(Localizer.Get("profile_editor_title"), Localizer.Get("settings_profiles_detail"), BuildProfileContent()));
    body.Children.Add(BuildSettingsSection(Localizer.Get("monitor_override_title"), Localizer.Get("settings_overrides_detail"), BuildMonitorOverrideContent()));

Add the section builder:

    private UIElement BuildSettingsSection(string title, string detail, UIElement content)
    {
        var panel = new StackPanel { Margin = new Thickness(0, 0, 0, 20) };
        panel.Children.Add(Theme.BuildSectionTitle(title));
        panel.Children.Add(Theme.BuildHelperText(detail));
        panel.Children.Add(new Border
        {
            Margin = new Thickness(0, 10, 0, 0),
            Padding = new Thickness(12),
            Background = Theme.CardBrush(),
            BorderBrush = Theme.BorderBrush(),
            BorderThickness = new Thickness(1),
            CornerRadius = Theme.RadiusCard(),
            Child = content
        });
        return panel;
    }

Before calling those section builders, add these fields beside the existing ComboBox fields:

    private StackPanel profileContent;
    private StackPanel monitorOverrideContent;
    private TextBlock statusText;

Implement the four content methods in the same task. BuildGeneralBehaviorContent creates a StackPanel containing the existing startupFlyout checkbox and refreshInterval ComboBox; BuildDefaultProfileContent creates a StackPanel containing defaultProfile; BuildProfileContent assigns and returns profileContent after adding one BuildProfileEditor result per editable profile; BuildMonitorOverrideContent assigns and returns monitorOverrideContent after adding the existing empty copy or one BuildMonitorOverrideEditor result per controllable monitor.

BuildFooter must create statusText from Theme.BuildInlineStatus(string.Empty, ThemeStatusKind.Information), a secondary reset button, and a primary save button. The footer is outside the ScrollViewer.

- [ ] **Step 4: Implement reset, status feedback, and non-closing save**

Add these methods:

    private void OnRestoreDefaults(object sender, RoutedEventArgs e)
    {
        var result = MessageBox.Show(
            Localizer.Get("restore_defaults_detail"),
            Localizer.Get("restore_defaults_confirm"),
            MessageBoxButton.OKCancel,
            MessageBoxImage.Warning);
        if (result != MessageBoxResult.OK)
        {
            return;
        }

        var defaults = AppSettings.CreateDefault();
        settings.ShowStartupFlyout = defaults.ShowStartupFlyout;
        settings.RefreshIntervalSeconds = defaults.RefreshIntervalSeconds;
        settings.DefaultProfileKey = defaults.DefaultProfileKey;
        settings.Profiles = defaults.Profiles;
        SettingsService.EnsureProfiles(settings);
        ApplySettingsToControls();
        SetStatus(Localizer.Get("restore_defaults_detail"), ThemeStatusKind.Information);
    }

    private void SetStatus(string text, ThemeStatusKind kind)
    {
        statusText.Text = text ?? string.Empty;
        statusText.Foreground = Theme.BuildInlineStatus("x", kind).Foreground;
        statusText.Visibility = string.IsNullOrWhiteSpace(text) ? Visibility.Collapsed : Visibility.Visible;
    }

    private bool TrySaveSettings()
    {
        try
        {
            SaveProfileTargets();
            SaveMonitorOverrides();
            SettingsService.Save(settings);
            if (saved != null)
            {
                saved(settings);
            }
            SetStatus(Localizer.Get("settings_saved"), ThemeStatusKind.Success);
            return true;
        }
        catch (Exception ex)
        {
            Logger.Log("Settings save failed: " + ex);
            SetStatus(Localizer.Get("settings_save_failed"), ThemeStatusKind.Error);
            return false;
        }
    }

Make OnSave set checkbox and combo values, then call TrySaveSettings without Close(). ApplySettingsToControls must normalize settings, update checkbox and combos, rebuild profile and override host panels, and clear status. Change BuildBrightnessBox to return Theme.BuildInputTextBox(text).

- [ ] **Step 5: Build and run static controls**

    powershell -ExecutionPolicy Bypass -File .\verify-product-controls.ps1
    cmd /c .\build-exe.cmd

Expected: static controls PASS and LumaDeck.exe builds with no compiler errors.

- [ ] **Step 6: Manually prove reset persistence rules**

    .\LumaDeck.exe --preview-settings

Expected: cancel once, confirm once, close without Save, reopen and observe persisted values. Then Save defaults and reopen to observe the defaults. Hardware brightness must not move in either case.

- [ ] **Step 7: Commit when Git is available**

    git add SettingsWindow.cs verify-product-controls.ps1
    git commit -m "feat: redesign settings workflow"

## Task 4: Clarify Quick Controls State and Profile Selection

**Files:**
- Modify: TrayFlyout.cs:222-344
- Modify: TrayFlyout.cs:525-580
- Modify: Services.cs:119-146
- Modify: Services.cs:205-232
- Modify: verify-product-controls.ps1

**Interfaces:**
- Consumes: Theme.BuildProfileButton and BeginLoadMonitors().
- Produces: SetActiveProfile(string) and BuildStatePanel(string, string, bool).
- Invariant: applying a profile updates its selected state, updates statusText, then uses the existing BrightnessRow.ApplyProfile path.

- [ ] **Step 1: Write failing flyout checks**

Add to verify-product-controls.ps1:

    foreach ($member in @("SetActiveProfile", "BuildStatePanel", "Theme.BuildProfileButton", "BeginLoadMonitors")) {
        if ($flyout -notmatch [regex]::Escape($member)) {
            $failures.Add("TrayFlyout must include $member for profile and transient-state feedback.")
        }
    }
    if ($services -notmatch '"retry"') {
        $failures.Add("Services.cs must localize retry for the quick-controls timeout state.")
    }

- [ ] **Step 2: Run the expected failing test**

    powershell -ExecutionPolicy Bypass -File .\verify-product-controls.ps1

Expected: failures for the missing selected-profile, state-panel, and retry contracts.

- [ ] **Step 3: Add retry copy and active profile state**

Add { "retry", "重试" }, to Zh and { "retry", "Retry" }, to En.

Add fields beside statusText:

    private readonly Dictionary<string, Button> profileButtons = new Dictionary<string, Button>();
    private string activeProfileKey;

Replace direct profile button construction with:

    var button = Theme.BuildProfileButton(content, string.Equals(profile.Key, activeProfileKey, StringComparison.OrdinalIgnoreCase));
    button.ToolTip = profile.Description;
    profileButtons[profile.Key] = button;
    button.Click += delegate { ApplyProfile(profile); };
    return button;

Add and call SetActiveProfile(profile.Key) at the start of ApplyProfile:

    private void SetActiveProfile(string profileKey)
    {
        activeProfileKey = profileKey ?? string.Empty;
        foreach (var entry in profileButtons)
        {
            var selected = string.Equals(entry.Key, activeProfileKey, StringComparison.OrdinalIgnoreCase);
            entry.Value.Background = selected ? Theme.AccentLightBrush() : Theme.CardBrush();
            entry.Value.BorderBrush = selected ? Theme.AccentBrush() : Theme.BorderBrush();
        }
    }

- [ ] **Step 4: Replace one-line monitor states with a reusable panel**

    private UIElement BuildStatePanel(string title, string detail, bool canRetry)
    {
        var panel = new StackPanel
        {
            HorizontalAlignment = HorizontalAlignment.Center,
            Margin = new Thickness(12, 14, 12, 12)
        };
        panel.Children.Add(Theme.BuildSectionTitle(title));
        panel.Children.Add(Theme.BuildHelperText(detail));
        if (canRetry)
        {
            var retry = Theme.BuildSecondaryButton(Localizer.Get("retry"));
            retry.Margin = new Thickness(0, 10, 0, 0);
            retry.HorizontalAlignment = HorizontalAlignment.Center;
            retry.Click += delegate { BeginLoadMonitors(); };
            panel.Children.Add(retry);
        }
        return panel;
    }

Use canRetry false for loading and true for timeout, error, and empty states. Keep the existing PlaceNearWorkAreaCorner calls after state changes.

- [ ] **Step 5: Build and run static controls**

    powershell -ExecutionPolicy Bypass -File .\verify-product-controls.ps1
    cmd /c .\build-exe.cmd

Expected: product controls PASS and executable builds without compiler errors.

- [ ] **Step 6: Manual quick-controls verification**

    .\LumaDeck.exe

Expected: every profile immediately has a selected visual state and updated status. Timeout and no-display states show a working Retry action. Escape and header close continue to dismiss the flyout.

- [ ] **Step 7: Commit when Git is available**

    git add TrayFlyout.cs Services.cs verify-product-controls.ps1
    git commit -m "feat: clarify quick controls states"

## Task 5: Strengthen Visual Regression and Documentation

**Files:**
- Modify: Services.cs:11-58
- Modify: Program.cs:28-115
- Modify: verify-visual-regression.ps1:1-239
- Modify: verify-product-controls.ps1
- Modify: README.md

**Interfaces:**
- Produces: visual-flyout.png, visual-settings.png, visual-flyout-dark.png, visual-settings-dark.png under runtime/diagnostics.
- Produces: SystemTheme.SetVisualModeOverride(bool) and command-line arguments --visual-theme-light and --visual-theme-dark; neither writes the registry.
- Consumes: LumaDeck.exe, --preview-settings, and current capture helpers.

- [ ] **Step 1: Add a failing artifact-name check**

Add to the visual-script check branch in verify-product-controls.ps1:

    if ($visual -notmatch 'visual-flyout-dark\.png' -or $visual -notmatch 'visual-settings-dark\.png') {
        $failures.Add("Visual regression must capture light and dark flyout and settings screenshots.")
    }

- [ ] **Step 2: Run the expected failing test**

    powershell -ExecutionPolicy Bypass -File .\verify-product-controls.ps1

Expected: only the missing light-and-dark visual coverage fails.

- [ ] **Step 3: Add mode artifact paths and contrast assertion**

Add this failing static check before the product-controls failure branch:

    $program = Get-Content -LiteralPath (Join-Path $root "Program.cs") -Raw
    if ($program -notmatch 'visual-theme-light' -or $program -notmatch 'visual-theme-dark' -or $services -notmatch 'SetVisualModeOverride') {
        $failures.Add("Visual regression must force light and dark application themes without writing user registry settings.")
    }

Add paths:

    $flyoutDarkPng = Join-Path $diagnostics "visual-flyout-dark.png"
    $settingsDarkPng = Join-Path $diagnostics "visual-settings-dark.png"

Add this image-level assertion:

    function Assert-ActionContrast {
        param([string]$Path, [string]$Name)

        $bitmap = [System.Drawing.Bitmap]::FromFile($Path)
        try {
            $bright = 0
            $dark = 0
            for ($x = 0; $x -lt $bitmap.Width; $x += [Math]::Max(1, [Math]::Floor($bitmap.Width / 20))) {
                for ($y = 0; $y -lt $bitmap.Height; $y += [Math]::Max(1, [Math]::Floor($bitmap.Height / 20))) {
                    $pixel = $bitmap.GetPixel($x, $y)
                    $luminance = (0.2126 * $pixel.R) + (0.7152 * $pixel.G) + (0.0722 * $pixel.B)
                    if ($luminance -gt 220) { $bright++ }
                    if ($luminance -lt 45) { $dark++ }
                }
            }
            if ($bright -eq 0 -or $dark -eq 0) {
                Write-Host "FAIL $Name screenshot lacks action contrast."
                exit 8
            }
        }
        finally {
            $bitmap.Dispose()
        }
    }

Keep existing nonblank and variation assertions. Add this method after SystemTheme.Initialize in Services.cs:

    internal static void SetVisualModeOverride(bool isDark)
    {
        IsDarkMode = isDark;
    }

In Program.Main, directly after SystemTheme.Initialize(), parse --visual-theme-light and --visual-theme-dark, reject both flags together with an error exit code, and call SetVisualModeOverride(false) for light or SetVisualModeOverride(true) for dark before constructing TrayController. Extend --help with both verification-only switches.

In verify-visual-regression.ps1, capture the existing two artifacts by launching with --visual-theme-light and capture the dark artifacts by launching with --visual-theme-dark. Call AssertVisualSignal and AssertActionContrast for all four paths. The script must never read or write the Windows theme registry values.

- [ ] **Step 4: Document visual verification**

Add to README.md near current verification commands:

    ### Visual regression

    Run powershell -ExecutionPolicy Bypass -File .\verify-visual-regression.ps1 after building. It captures quick controls and settings in the available light and dark theme modes under runtime\diagnostics, checks that each image is nonblank and visually varied, and checks command-surface contrast.

- [ ] **Step 5: Run full verification**

    powershell -ExecutionPolicy Bypass -File .\verify-product-controls.ps1
    cmd /c .\build-exe.cmd
    powershell -ExecutionPolicy Bypass -File .\verify-visual-regression.ps1

Expected: controls PASS, executable build succeeds, and all four deterministic theme captures pass without modifying the user's Windows theme.

- [ ] **Step 6: Commit when Git is available**

    git add verify-visual-regression.ps1 verify-product-controls.ps1 README.md
    git commit -m "test: expand settings visual regression"

## Final Review Checklist

- [ ] Every new string appears in both dictionaries.
- [ ] Reset changes neither hardware nor disk settings before Save.
- [ ] Successful Save stays in the window and shows localized feedback.
- [ ] Failed Save keeps typed values and shows localized error feedback.
- [ ] Four profile buttons retain equal width and a visible selected state in both theme modes.
- [ ] Timeout, error, and empty flyout states retry without changing the 2500 ms timeout.
- [ ] Run every Task 5 command and inspect every generated image.

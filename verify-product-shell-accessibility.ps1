param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$exe = if ([string]::IsNullOrWhiteSpace($env:LUMADECK_VERIFY_EXE)) {
    Join-Path $root "LumaDeck.exe"
} else {
    [IO.Path]::GetFullPath($env:LUMADECK_VERIFY_EXE)
}
$failures = New-Object 'System.Collections.Generic.List[string]'

function Add-Failure {
    param([string]$Message)

    if (-not [string]::IsNullOrWhiteSpace($Message)) {
        $failures.Add($Message)
    }
}

function Get-VisualDescendants {
    param([System.Windows.DependencyObject]$Root)

    if ($null -eq $Root) {
        return
    }

    $count = [System.Windows.Media.VisualTreeHelper]::GetChildrenCount($Root)
    for ($index = 0; $index -lt $count; $index++) {
        $child = [System.Windows.Media.VisualTreeHelper]::GetChild($Root, $index)
        $child
        Get-VisualDescendants -Root $child
    }
}

function Assert-AccessibleControl {
    param(
        [System.Windows.Controls.Control]$Control,
        [string]$Description,
        [switch]$RequireHelpText,
        [switch]$RequireToolTip
    )

    $name = [System.Windows.Automation.AutomationProperties]::GetName($Control)
    if ([string]::IsNullOrWhiteSpace($name)) {
        Add-Failure "$Description has no Automation Name."
    }

    if ($RequireHelpText) {
        $help = [System.Windows.Automation.AutomationProperties]::GetHelpText($Control)
        if ([string]::IsNullOrWhiteSpace($help)) {
            Add-Failure "$Description has no Automation HelpText."
        }
    }

    if ($RequireToolTip -and
        [string]::IsNullOrWhiteSpace([string]$Control.ToolTip)) {
        Add-Failure "$Description has no localized tooltip."
    }

    if ($null -eq $Control.FocusVisualStyle) {
        Add-Failure "$Description has no explicit FocusVisualStyle."
    }
}

function Assert-SourceContract {
    $sourceContracts = @{
        "ProductShellWindow.cs" = @(
            "AutomationProperties.SetHelpText",
            "AutomationProperties.SetItemStatus",
            "FocusVisualStyle",
            "KeyboardNavigation.SetTabIndex")
        "TrayFlyout.cs" = @(
            "AutomationProperties.SetHelpText",
            "AutomationProperties.SetLiveSetting",
            "FocusVisualStyle")
        "TrayFlyoutRows.cs" = @(
            "AutomationProperties.SetName",
            "AutomationProperties.SetHelpText",
            "AutomationProperties.SetItemStatus",
            "KeyboardNavigation.SetTabIndex",
            "FocusVisualStyle")
        "DisplaysPage.cs" = @(
            "AutomationProperties.SetHelpText",
            "AutomationProperties.SetItemStatus",
            "AutomationProperties.SetLiveSetting",
            "KeyboardNavigation.SetTabIndex",
            "FocusVisualStyle",
            "TextTrimming.CharacterEllipsis")
        "QuickBrightnessPage.cs" = @(
            "AutomationProperties.SetHelpText",
            "AutomationProperties.SetItemStatus",
            "KeyboardNavigation.SetTabIndex",
            "FocusVisualStyle")
        "QuickValueEditor.cs" = @(
            "AutomationProperties.SetName",
            "AutomationProperties.SetHelpText",
            "AutomationProperties.SetItemStatus",
            "AutomationProperties.SetLiveSetting",
            "KeyboardNavigation.SetTabIndex",
            "FocusVisualStyle")
        "SettingsPage.cs" = @(
            "AutomationProperties.SetHelpText",
            "KeyboardNavigation.SetTabIndex",
            "FocusVisualStyle")
        "AboutPage.cs" = @(
            "AutomationProperties.SetHelpText",
            "AutomationProperties.SetLiveSetting",
            "KeyboardNavigation.SetTabIndex",
            "FocusVisualStyle")
        "SegmentedBrightnessRail.cs" = @(
            "AutomationProperties.SetName",
            "AutomationProperties.SetHelpText",
            "AutomationProperties.SetItemStatus",
            "KeyboardNavigation.SetTabIndex",
            "FocusVisualStyle")
    }

    foreach ($entry in $sourceContracts.GetEnumerator()) {
        $path = Join-Path $root $entry.Key
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
            Add-Failure "$($entry.Key) is missing."
            continue
        }

        $source = Get-Content -LiteralPath $path -Raw
        foreach ($token in $entry.Value) {
            if ($source.IndexOf($token, [StringComparison]::Ordinal) -lt 0) {
                Add-Failure "$($entry.Key) must use $token."
            }
        }
    }

    $program = Get-Content -LiteralPath (Join-Path $root "Program.cs") -Raw
    foreach ($token in @(
        "--preview-page",
        "--preview-flyout",
        "--visual-theme-light",
        "--visual-theme-dark",
        "--visual-scale",
        "displays",
        "quick",
        "settings",
        "about")) {
        if ($program.IndexOf($token, [StringComparison]::OrdinalIgnoreCase) -lt 0) {
            Add-Failure "Program preview parser is missing '$token'."
        }
    }

    foreach ($token in @("100", "150", "200")) {
        if ($program.IndexOf($token, [StringComparison]::Ordinal) -lt 0) {
            Add-Failure "Program preview scale parser is missing '$token'."
        }
    }
    foreach ($token in @(
        "themeCount",
        "Unknown or malformed preview argument",
        "IsFlyout")) {
        if ($program.IndexOf(
            $token, [StringComparison]::Ordinal) -lt 0) {
            Add-Failure "Program strict preview parser is missing '$token'."
        }
    }
    $parseIndex = $program.IndexOf(
        "TryParsePreviewArguments(",
        [StringComparison]::Ordinal)
    $applicationIndex = $program.IndexOf(
        "var app = new Application",
        [StringComparison]::Ordinal)
    $trayIndex = $program.IndexOf(
        "new TrayController",
        [StringComparison]::Ordinal)
    $isolationIndex = $program.IndexOf(
        "CreatePreviewSettingsScope",
        [StringComparison]::Ordinal)
    if ($parseIndex -lt 0 -or
        $isolationIndex -lt 0 -or
        $applicationIndex -lt 0 -or
        $trayIndex -lt 0 -or
        $parseIndex -gt $applicationIndex -or
        $parseIndex -gt $trayIndex -or
        $isolationIndex -gt $applicationIndex -or
        $isolationIndex -gt $trayIndex) {
        Add-Failure(
            "Preview parsing and intrinsic settings isolation must precede Application and TrayController creation.")
    }
    foreach ($token in @(
        "PreviewSettingsScope",
        "LUMADECK_SETTINGS_ROOT",
        "Directory.Delete")) {
        if ($program.IndexOf(
            $token, [StringComparison]::Ordinal) -lt 0) {
            Add-Failure "Program preview isolation is missing '$token'."
        }
    }

    $services = Get-Content -LiteralPath (
        Join-Path $root "Services.cs") -Raw
    foreach ($token in @(
        "available_status",
        "unavailable_status",
        "valid_status",
        "invalid_status")) {
        if ($services.IndexOf(
            $token, [StringComparison]::Ordinal) -lt 0) {
            Add-Failure "Localized accessibility status '$token' is missing."
        }
    }
}

Assert-SourceContract

if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) {
    Add-Failure "LumaDeck.exe must be built before accessibility verification."
}
else {
    Add-Type -AssemblyName PresentationFramework
    Add-Type -AssemblyName PresentationCore
    Add-Type -AssemblyName WindowsBase
    Add-Type -AssemblyName UIAutomationTypes

    $assembly = [Reflection.Assembly]::LoadFrom($exe)
    $staticFlags = [Reflection.BindingFlags]::NonPublic -bor
        [Reflection.BindingFlags]::Public -bor
        [Reflection.BindingFlags]::Static
    $instanceFlags = [Reflection.BindingFlags]::NonPublic -bor
        [Reflection.BindingFlags]::Public -bor
        [Reflection.BindingFlags]::Instance

    try {
        $systemThemeType = $assembly.GetType("LumaDeckApp.SystemTheme", $true)
        $themeType = $assembly.GetType("LumaDeckApp.Theme", $true)
        $appSettingsType = $assembly.GetType("LumaDeckApp.AppSettings", $true)
        $commandRegistryType = $assembly.GetType(
            "LumaDeckApp.AppCommandRegistry", $true)
        $commandIdType = $assembly.GetType("LumaDeckApp.AppCommandId", $true)
        $snapshotType = $assembly.GetType(
            "LumaDeckApp.MonitorSnapshotService", $true)
        $schedulerType = $assembly.GetType(
            "LumaDeckApp.MonitorCommandScheduler", $true)
        $panelType = $assembly.GetType(
            "LumaDeckApp.ProductShellWindow", $true)
        $pageType = $assembly.GetType("LumaDeckApp.ProductPage", $true)
        $displaysPageType = $assembly.GetType(
            "LumaDeckApp.DisplaysPage", $true)
        $rowType = $assembly.GetType(
            "LumaDeckApp.DisplaysPage+MonitorControlRow", $true)
        $monitorType = $assembly.GetType("LumaDeckApp.MonitorInfo", $true)
        $sourceType = $assembly.GetType("LumaDeckApp.MonitorSource", $true)
        $flyoutType = $assembly.GetType(
            "LumaDeckApp.TrayFlyoutWindow", $true)
        $localizerType = $assembly.GetType("LumaDeckApp.Localizer", $true)
        $localizerGet = $localizerType.GetMethod("Get", $staticFlags)

        [void]$systemThemeType.GetMethod(
            "Initialize", $staticFlags).Invoke($null, @())
        $settings = $appSettingsType.GetMethod(
            "CreateDefault", $staticFlags).Invoke($null, @())
        $commands = [Activator]::CreateInstance($commandRegistryType, $true)
        $register = $commandRegistryType.GetMethod(
            "Register",
            $instanceFlags,
            $null,
            [Type[]]@($commandIdType, [string], [Action]),
            $null)
        foreach ($command in @(
            @{ Id = "OpenPanel"; Key = "open_full_panel" },
            @{ Id = "RefreshDisplays"; Key = "refresh" },
            @{ Id = "OpenSettings"; Key = "settings" },
            @{ Id = "OpenAbout"; Key = "about" },
            @{ Id = "OpenDataLocation"; Key = "open_data_location" },
            @{ Id = "ResetSettings"; Key = "restore_defaults" },
            @{ Id = "OpenLogs"; Key = "open_log" },
            @{ Id = "CopyDiagnostics"; Key = "copy_diagnostics" },
            @{ Id = "Exit"; Key = "exit" })) {
            [void]$register.Invoke($commands, @(
                [Enum]::Parse($commandIdType, $command.Id),
                $command.Key,
                [Action]{ }))
        }

        $snapshot = [Activator]::CreateInstance($snapshotType, $true)
        $scheduler = [Activator]::CreateInstance($schedulerType, $true)
        try {
            $panelConstructor = @(
                $panelType.GetConstructors($instanceFlags) |
                    Where-Object { $_.GetParameters().Count -eq 4 }
            ) | Select-Object -First 1
            $panel = $panelConstructor.Invoke(
                @($settings, $snapshot, $scheduler, $commands))
            $panelContent = [System.Windows.FrameworkElement]$panel.Content
            $panelContent.Measure((New-Object System.Windows.Size(720, 520)))
            $panelContent.Arrange((New-Object System.Windows.Rect(0, 0, 720, 520)))
            $panelContent.UpdateLayout()

            $navigation = $panelType.GetField(
                "navigationButtons", $instanceFlags).GetValue($panel)
            $expectedTab = 0
            foreach ($pageName in @(
                "Displays", "Settings", "About")) {
                $page = [Enum]::Parse($pageType, $pageName)
                $button = [System.Windows.Controls.Button]$navigation[$page]
                Assert-AccessibleControl `
                    -Control $button `
                    -Description "$pageName navigation" `
                    -RequireHelpText
                if ($null -ne $button.ToolTip) {
                    Add-Failure "$pageName labeled navigation has a redundant popup tooltip."
                }
                $actualTab = [System.Windows.Input.KeyboardNavigation]::GetTabIndex(
                    $button)
                if ($actualTab -ne $expectedTab) {
                    Add-Failure "$pageName navigation TabIndex is $actualTab; expected $expectedTab."
                }

                $itemStatus = [System.Windows.Automation.AutomationProperties]::GetItemStatus(
                    $button)
                if ([string]::IsNullOrWhiteSpace($itemStatus)) {
                    Add-Failure "$pageName navigation has no current-selection ItemStatus."
                }
                $expectedTab++
            }

            [void]$panelType.GetMethod(
                "UpdateNavigationLayout", $instanceFlags).Invoke(
                    $panel, @([double]700))
            foreach ($pageName in @(
                "Displays", "Settings", "About")) {
                $page = [Enum]::Parse($pageType, $pageName)
                $button = [System.Windows.Controls.Button]$navigation[$page]
                $toolTip = $button.ToolTip -as [System.Windows.Controls.ToolTip]
                $label = [System.Windows.Automation.AutomationProperties]::GetName(
                    $button)
                if ($null -eq $toolTip -or
                    $null -eq $toolTip.Style -or
                    [string]$toolTip.Content -ne $label) {
                    Add-Failure "$pageName compact navigation lost its themed icon explanation."
                }
            }
            [void]$panelType.GetMethod(
                "UpdateNavigationLayout", $instanceFlags).Invoke(
                    $panel, @([double]820))

            $quickPageValue = [Enum]::Parse(
                $pageType, "QuickBrightness")
            [void]$panelType.GetMethod(
                "RequestPage", $instanceFlags).Invoke(
                    $panel, @($quickPageValue))
            $panelContent.Measure((New-Object System.Windows.Size(720, 520)))
            $panelContent.Arrange((New-Object System.Windows.Rect(0, 0, 720, 520)))
            $panelContent.UpdateLayout()

            $quickPage = $panelType.GetField(
                "quickBrightnessPage", $instanceFlags).GetValue($panel)
            if ($null -eq $quickPage) {
                Add-Failure "Quick Brightness page was not created for accessibility audit."
            }
            else {
                $quickType = $quickPage.GetType()
                $inputs = @($quickType.GetField(
                    "inputs", $instanceFlags).GetValue($quickPage))
                $editor = $quickType.GetField(
                    "valueEditor", $instanceFlags).GetValue($quickPage)
                $editorType = $editor.GetType()
                $labels = @($editorType.GetField(
                    "labels", $instanceFlags).GetValue($editor))
                $suffixes = @($editorType.GetField(
                    "suffixes", $instanceFlags).GetValue($editor))
                $errors = @($editorType.GetField(
                    "errors", $instanceFlags).GetValue($editor))
                $validStatus = [string]$localizerGet.Invoke(
                    $null, @("valid_status"))
                $invalidStatus = [string]$localizerGet.Invoke(
                    $null, @("invalid_status"))
                if ($inputs.Count -ne 4 -or $labels.Count -ne 4 -or
                    $suffixes.Count -ne 4 -or $errors.Count -ne 4) {
                    Add-Failure "Quick Brightness must expose four complete accessible field groups."
                }
                else {
                    $quickDescendants = @(Get-VisualDescendants -Root $quickPage)
                    for ($index = 0; $index -lt 4; $index++) {
                        $input = [System.Windows.Controls.TextBox]$inputs[$index]
                        Assert-AccessibleControl `
                            -Control $input `
                            -Description "quick value field $($index + 1)" `
                            -RequireHelpText `
                            -RequireToolTip
                        $tabIndex = [System.Windows.Input.KeyboardNavigation]::GetTabIndex(
                            $input)
                        if ($tabIndex -ne $index) {
                            Add-Failure "Quick value field $($index + 1) TabIndex is $tabIndex; expected $index."
                        }
                        $itemStatus = [System.Windows.Automation.AutomationProperties]::GetItemStatus(
                            $input)
                        if ($itemStatus -ne $validStatus) {
                            Add-Failure "Quick value field $($index + 1) valid state is '$itemStatus'; expected '$validStatus'."
                        }
                        if ([string]::IsNullOrWhiteSpace(
                                [string]$labels[$index].Text) -or
                            $labels[$index].Visibility -ne
                                [System.Windows.Visibility]::Collapsed -or
                            [string]$suffixes[$index].Text -ne "%") {
                            Add-Failure "Quick value field $($index + 1) is missing its hidden accessible label or visible percent suffix."
                        }
                        $targetInput = $input
                        $associatedLabels = @($quickDescendants | Where-Object {
                            $_ -is [System.Windows.Controls.Label] -and
                            $_.Target -eq $targetInput
                        })
                        if ($associatedLabels.Count -ne 0) {
                            Add-Failure "Quick value field $($index + 1) still exposes a visible ordinal Label."
                        }
                        if ([System.Windows.Automation.AutomationProperties]::GetLiveSetting(
                                $errors[$index]) -ne
                            [System.Windows.Automation.AutomationLiveSetting]::Polite) {
                            Add-Failure "Quick value field $($index + 1) error is not a polite live region."
                        }
                    }

                    $inputs[0].Text = "20"
                    $inputs[1].Text = "20"
                    $inputs[2].Text = "70"
                    $inputs[3].Text = "90"
                    $visibleErrors = @($errors | Where-Object {
                        $_.Visibility -eq [System.Windows.Visibility]::Visible
                    })
                    if ($visibleErrors.Count -ne 2 -or
                        @($visibleErrors | Where-Object {
                            $help = [System.Windows.Automation.AutomationProperties]::GetHelpText($_)
                            $status = [System.Windows.Automation.AutomationProperties]::GetItemStatus($_)
                            $name = [System.Windows.Automation.AutomationProperties]::GetName($_)
                            [string]::IsNullOrWhiteSpace($help) -or
                                $status -ne $help -or
                                -not $name.EndsWith(
                                    $help, [StringComparison]::Ordinal)
                        }).Count -ne 0) {
                        Add-Failure "Duplicate quick values must expose two complete field-local live announcements."
                    }
                    if ([System.Windows.Automation.AutomationProperties]::GetItemStatus(
                            $inputs[0]) -ne $invalidStatus -or
                        [System.Windows.Automation.AutomationProperties]::GetItemStatus(
                            $inputs[1]) -ne $invalidStatus) {
                        Add-Failure "Invalid quick values expose '$([System.Windows.Automation.AutomationProperties]::GetItemStatus($inputs[0]))' and '$([System.Windows.Automation.AutomationProperties]::GetItemStatus($inputs[1]))'; expected '$invalidStatus'."
                    }
                }

                if ($null -ne $quickType.GetField(
                        "previewRoot", $instanceFlags)) {
                    Add-Failure "Quick Brightness still exposes a duplicate preview surface."
                }

                $quickActions = @(
                    @{ Name = "restoreDefaultsButton"; Tab = 4; Description = "quick Restore Defaults" },
                    @{ Name = "discardButton"; Tab = 5; Description = "quick Discard" },
                    @{ Name = "saveButton"; Tab = 6; Description = "quick Save" })
                foreach ($action in $quickActions) {
                    $button = [System.Windows.Controls.Button]$quickType.GetField(
                        $action.Name, $instanceFlags).GetValue($quickPage)
                    Assert-AccessibleControl `
                        -Control $button `
                        -Description $action.Description `
                        -RequireHelpText `
                        -RequireToolTip
                    $tabIndex = [System.Windows.Input.KeyboardNavigation]::GetTabIndex(
                        $button)
                    if ($tabIndex -ne $action.Tab) {
                        Add-Failure "$($action.Description) TabIndex is $tabIndex; expected $($action.Tab)."
                    }
                }
            }

            $monitor = [Activator]::CreateInstance($monitorType, $true)
            $monitorType.GetProperty("Id").SetValue(
                $monitor, "A11Y-STATIC-DISPLAY", $null)
            $monitorType.GetProperty("Name").SetValue(
                $monitor, "Accessibility Reference Monitor", $null)
            $monitorType.GetProperty("Source").SetValue(
                $monitor, [Enum]::Parse($sourceType, "External"), $null)
            $monitorType.GetProperty("Controller").SetValue(
                $monitor, "DDC/CI", $null)
            $monitorType.GetProperty("CanControl").SetValue(
                $monitor, $true, $null)
            $monitorType.GetProperty("Brightness").SetValue(
                $monitor, 72, $null)
            $monitorType.GetProperty("MinBrightness").SetValue(
                $monitor, 0, $null)
            $monitorType.GetProperty("MaxBrightness").SetValue(
                $monitor, 100, $null)

            $displaysPage = $panelType.GetField(
                "displaysPage", $instanceFlags).GetValue($panel)
            $rowConstructor = @(
                $rowType.GetConstructors($instanceFlags)
            ) | Select-Object -First 1
            $row = $rowConstructor.Invoke(@(
                $displaysPage,
                $monitor,
                $scheduler,
                "A11Y-STATIC-DISPLAY"))
            try {
                $element = [System.Windows.FrameworkElement]$rowType.GetProperty(
                    "Element", $instanceFlags).GetValue($row, $null)
                $element.Measure((New-Object System.Windows.Size(520, 400)))
                $element.Arrange((New-Object System.Windows.Rect(0, 0, 520, 400)))
                $element.UpdateLayout()

                $controls = @(Get-VisualDescendants -Root $element |
                    Where-Object { $_ -is [System.Windows.Controls.Control] })
                $slider = @($controls |
                    Where-Object { $_ -is [System.Windows.Controls.Slider] }) |
                    Select-Object -First 1
                if ($null -eq $slider) {
                    Add-Failure "Monitor row did not expose its production slider."
                }
                else {
                    Assert-AccessibleControl `
                        -Control $slider `
                        -Description "monitor slider" `
                        -RequireHelpText
                    $sliderName = [System.Windows.Automation.AutomationProperties]::GetName(
                        $slider)
                    if ($sliderName.IndexOf(
                        "Accessibility Reference Monitor",
                        [StringComparison]::OrdinalIgnoreCase) -lt 0) {
                        Add-Failure "Monitor slider Automation Name does not contain monitor identity."
                    }
                }

                foreach ($control in $controls) {
                    if ($control -is [System.Windows.Controls.TextBox]) {
                        Assert-AccessibleControl `
                            -Control $control `
                            -Description "monitor numeric input" `
                            -RequireHelpText `
                            -RequireToolTip
                    }
                }
            }
            finally {
                if ($row -is [IDisposable]) {
                    $row.Dispose()
                }
            }

            $winThemeType = $assembly.GetType("LumaDeckApp.WinTheme", $true)
            $winTheme = $winThemeType.GetMethod(
                "Current", $staticFlags).Invoke($null, @())
            $buildCommands = $flyoutType.GetMethod(
                "BuildCommandPanel", $staticFlags)
            $commandPanel = [System.Windows.Controls.Grid]$buildCommands.Invoke(
                $null, @($commands, $winTheme))
            $commandIndex = 0
            foreach ($commandButton in @(Get-VisualDescendants -Root $commandPanel |
                Where-Object {
                    $_ -is [System.Windows.Controls.Button] -and
                    $null -ne $_.CommandParameter
                })) {
                Assert-AccessibleControl `
                    -Control $commandButton `
                    -Description "tray command button $commandIndex" `
                    -RequireHelpText
                $commandIndex++
            }
            if ($commandIndex -ne 5) {
                throw "Expected five accessible inline tray commands, found $commandIndex."
            }
        }
        finally {
            if ($scheduler -is [IDisposable]) {
                $scheduler.Dispose()
            }
        }

        $focusStyleMethod = $themeType.GetMethod(
            "BuildFocusVisualStyle", $staticFlags)
        if ($null -eq $focusStyleMethod) {
            Add-Failure "Theme.BuildFocusVisualStyle is missing."
        }
    }
    catch {
        Add-Failure "Runtime accessibility audit could not complete: $($_.Exception.Message) $($_.ScriptStackTrace)"
    }
}

if ($failures.Count -gt 0) {
    foreach ($failure in $failures) {
        Write-Host "FAIL $failure"
    }
    Write-Host "FAIL product shell accessibility: $($failures.Count) issue(s)."
    exit 1
}

Write-Host "PASS product shell accessibility metadata and focus order verified."

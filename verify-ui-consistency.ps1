param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$theme = Get-Content -LiteralPath (Join-Path $root "Theme.cs") -Raw
$settings = Get-Content -LiteralPath (Join-Path $root "SettingsPage.cs") -Raw
$trayFlyout = Get-Content -LiteralPath (Join-Path $root "TrayFlyout.cs") -Raw
$design = Get-Content -LiteralPath (Join-Path $root "DESIGN.md") -Raw
$failures = New-Object System.Collections.Generic.List[string]

$checks = @(
    @{ Source = $theme; Pattern = 'ControlRadius\s*\(\s*\).*?new\s+CornerRadius\s*\(\s*6\s*\)'; Message = 'Shared control radius must use the 6px compact-control geometry.' },
    @{ Source = $theme; Pattern = 'IndicatorRadius\s*\(\s*\).*?new\s+CornerRadius\s*\(\s*4\s*\)'; Message = 'Small semantic indicators must use the documented 4px exception.' },
    @{ Source = $theme; Pattern = 'ContainerRadius\s*\(\s*\).*?new\s+CornerRadius\s*\(\s*8\s*\)'; Message = 'Shared container radius must be 8px.' },
    @{ Source = $theme; Pattern = 'WindowRadius\s*\(\s*\).*?new\s+CornerRadius\s*\(\s*12\s*\)'; Message = 'Shared top-level window radius must be 12px.' },
    @{ Source = $theme; Pattern = 'internal\s+static\s+Style\s+BuildCheckBoxStyle\s*\('; Message = 'Theme must provide a shared CheckBox style.' },
    @{ Source = $theme; Pattern = 'internal\s+static\s+Style\s+BuildComboBoxStyle\s*\('; Message = 'Theme must provide a shared ComboBox style.' },
    @{ Source = $theme; Pattern = 'BuildButtonTemplate\s*\(\s*ControlRadius\s*\(\s*\)\.TopLeft\s*\)'; Message = 'Shared buttons must consume the control-radius token.' },
    @{ Source = $theme; Pattern = 'CornerRadiusProperty\s*,\s*ControlRadius\s*\(\s*\)'; Message = 'Shared inputs must consume the control-radius token.' },
    @{ Source = $theme; Pattern = 'BuildCaptionButtonTemplate.*?CornerRadiusProperty\s*,\s*ControlRadius\s*\(\s*\)'; Message = 'Caption-button hover surfaces must use the same soft-control radius.' },
    @{ Source = $theme; Pattern = 'var\s+focusRadius\s*=\s*ControlRadius\s*\(\s*\)\.TopLeft\.ToString'; Message = 'Slider focus geometry must consume the control-radius token.' },
    @{ Source = $theme; Pattern = 'DropDownToggle.*?HorizontalAlignment=\\"Stretch\\"'; Message = 'The entire ComboBox face must open the dropdown, not only the arrow area.' },
    @{ Source = $theme; Pattern = 'PART_Popup.*?PopupAnimation=\\"None\\".*?AllowsTransparency=\\"True\\".*?StaysOpen=\\"False\\"'; Message = 'ComboBox popups must disable the system popup animation and declare a deterministic transparent-host policy.' },
    @{ Source = $theme; Pattern = 'internal\s+static\s+Style\s+BuildToolTipStyle.*?ToolTip\.HasDropShadowProperty\s*,\s*false.*?Border\.CornerRadiusProperty\s*,\s*ControlRadius\s*\(\s*\)'; Message = 'ToolTips must use the shared themed, shadow-free 6px template.' },
    @{ Source = $theme; Pattern = 'InstallApplicationResources.*?app\.Resources\[typeof\(ToolTip\)\]\s*=\s*BuildToolTipStyle\s*\(\s*\)'; Message = 'The application must install the shared ToolTip style globally.' },
    @{ Source = $theme; Pattern = 'internal\s+static\s+ControlTemplate\s+BuildScrollBarTemplate\s*\('; Message = 'Theme must replace the legacy WPF scrollbar chrome.' },
    @{ Source = $theme; Pattern = 'ThumbChrome.*?CornerRadius=\\"4\\"'; Message = 'Scrollbars must use one thin rounded thumb instead of square arrow blocks.' },
    @{ Source = $theme; Pattern = 'PageUpCommand.*?Opacity=\\"0\\".*?PageDownCommand.*?Opacity=\\"0\\"'; Message = 'Scrollbar page regions must be invisible and must not render square buttons.' },
    @{ Source = $settings; Pattern = 'Style\s*=\s*Theme\.BuildCheckBoxStyle\s*\(\s*\)'; Message = 'Settings CheckBoxes must use the shared style.' },
    @{ Source = $settings; Pattern = 'Style\s*=\s*Theme\.BuildComboBoxStyle\s*\(\s*\)'; Message = 'Settings ComboBoxes must use the shared style.' },
    @{ Source = $settings; Pattern = 'BorderThickness\s*=\s*new\s+Thickness\s*\(\s*0\s*,\s*0\s*,\s*0\s*,\s*1\s*\)'; Message = 'Settings groups must use divider geometry instead of cards.' },
    @{ Source = $trayFlyout; Pattern = 'BuildCommandPanel.*?BuildCommandButton'; Message = 'Tray commands must be mounted in the flyout visual tree.' },
    @{ Source = $trayFlyout; Pattern = 'BuildCommandButton.*?Theme\.BuildButtonTemplate\s*\(\s*Theme\.ControlRadius\(\)\.TopLeft\s*\)'; Message = 'Inline tray command buttons must use the shared 6px control geometry.' },
    @{ Source = $design; Pattern = 'control:\s*"6px"'; Message = 'DESIGN.md must document the 6px compact-control radius.' },
    @{ Source = $design; Pattern = 'window:\s*"12px"'; Message = 'DESIGN.md must document the 12px top-level window radius.' }
)

foreach ($check in $checks) {
    if ($check.Source -notmatch ('(?s)' + $check.Pattern)) {
        $failures.Add($check.Message)
    }
}

if ($theme -match 'BuildButtonTemplate\s*\(\s*6\s*\)') {
    $failures.Add('Shared button builders must not bypass the control-radius token with a literal 6px radius.')
}

if ($theme -match 'FocusChrome.*?CornerRadius=\\"6\\"') {
    $failures.Add('Slider focus geometry must not use the control radius.')
}

if ($failures.Count -gt 0) {
    Write-Host "FAIL UI consistency verification failed:"
    foreach ($failure in $failures) {
        Write-Host " - $failure"
    }
    exit 1
}

Write-Host "PASS UI geometry and settings controls use one shared Fluent system."

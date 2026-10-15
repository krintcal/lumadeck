param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$failures = New-Object System.Collections.Generic.List[string]

function Read-Source([string]$name) {
    return Get-Content -LiteralPath (Join-Path $root $name) -Raw
}

function Require-Pattern(
    [string]$source,
    [string]$pattern,
    [string]$failure) {
    if ($source -notmatch $pattern) {
        $script:failures.Add($failure)
    }
}

function Reject-Pattern(
    [string]$source,
    [string]$pattern,
    [string]$failure) {
    if ($source -match $pattern) {
        $script:failures.Add($failure)
    }
}

$theme = Read-Source "Theme.cs"
$motion = Read-Source "UiMotion.cs"
$flyout = Read-Source "TrayFlyout.cs"
$flyoutRows = Read-Source "TrayFlyoutRows.cs"
$displays = Read-Source "DisplaysPage.cs"
$shell = Read-Source "ProductShellWindow.cs"
$rail = Read-Source "SegmentedBrightnessRail.cs"
$settings = Read-Source "SettingsPage.cs"
$quick = Read-Source "QuickBrightnessPage.cs"
$about = Read-Source "AboutPage.cs"

Require-Pattern $theme 'ControlRadius\s*\(\s*\)[\s\S]*?CornerRadius\s*\(\s*6\s*\)' `
    "Controls must use the shared 6-DIP radius."
Require-Pattern $theme 'ContainerRadius\s*\(\s*\)[\s\S]*?CornerRadius\s*\(\s*8\s*\)' `
    "Repeated surfaces must use the shared 8-DIP radius."
Require-Pattern $theme 'WindowRadius\s*\(\s*\)[\s\S]*?CornerRadius\s*\(\s*12\s*\)' `
    "Top-level surfaces must use the shared 12-DIP radius."
Require-Pattern $flyout 'Width\s*=\s*392\s*;' `
    "The tray flyout must be exactly 392 DIP wide."
Require-Pattern $settings 'BorderThickness\s*=\s*new\s+Thickness\s*\(\s*0\s*,\s*0\s*,\s*0\s*,\s*1\s*\)' `
    "Settings groups must use restrained separators on one content plane."
Reject-Pattern $settings 'BuildGroup[\s\S]*?Background\s*=\s*Theme\.SurfaceBrush\s*\(\s*\)' `
    "Settings groups must not use floating card chrome."
Reject-Pattern $flyoutRows 'section\s*=\s*new\s+Border[\s\S]*?CornerRadius[\s\S]*?BorderThickness\s*=\s*new\s+Thickness\s*\(\s*0\s*,\s*0\s*,\s*0\s*,\s*1\s*\)' `
    "Flyout monitor rows must not combine rounded chrome with a bottom-only divider."
Reject-Pattern $displays 'Element\s*=\s*new\s+Border[\s\S]*?CornerRadius[\s\S]*?BorderThickness\s*=\s*new\s+Thickness\s*\(\s*0\s*,\s*1\s*,\s*0\s*,\s*0\s*\)' `
    "Displays monitor rows must not combine rounded chrome with a top-only divider."
Reject-Pattern ($flyout + $displays) 'CornerRadius\s*=\s*new\s+CornerRadius\s*\(\s*4\s*\)' `
    "Loading geometry must use shared roles instead of arbitrary 4-DIP corners."
foreach ($pageSource in @($displays, $quick, $settings, $about)) {
    Require-Pattern $pageSource 'FontSize\s*=\s*22\s*,' `
        "Each product page title must use the shared 22-DIP display size."
}
# The flyout brightness value must stay on the 18-DIP value track (DESIGN.md
# `headline` role). The control may name the shared token instead of the literal,
# but then the token itself has to resolve to 18 -- so the intent is still pinned.
if ($flyoutRows -match 'brightnessInput\.FontSize\s*=\s*Theme\.TrayValueFontSize\s*;') {
    Require-Pattern $theme 'TrayValueFontSize\s*=\s*18\.0\s*;' `
        "The flyout brightness value token must resolve to the 18-DIP headline role."
} else {
    Require-Pattern $flyoutRows 'brightnessInput\.FontSize\s*=\s*18\s*;' `
        "The flyout brightness value must use a stable 18-DIP value track."
}

if ($flyoutRows -match 'FontSize\s*=\s*Theme\.TrayMonitorNameFontSize\s*,') {
    Require-Pattern $theme 'TrayMonitorNameFontSize\s*=\s*13\.0\s*;' `
        "The flyout monitor name token must resolve to the 13-DIP title role."
}
if (($flyout + $flyoutRows) -match 'FontSize\s*=\s*Theme\.TraySupportingFontSize\s*,') {
    Require-Pattern $theme 'TraySupportingFontSize\s*=\s*12\.0\s*;' `
        "The flyout supporting text token must resolve to the 12-DIP caption role."
}

Require-Pattern $rail 'new\s+GridLength\s*\(\s*6\s*\)' `
    "The four preset buttons must have visible 6-DIP gaps."
Require-Pattern $rail 'button\.BorderThickness\s*=\s*new\s+Thickness\s*\(\s*1\s*\)' `
    "Each preset must own its individual boundary."
Require-Pattern $rail 'Element\s*=\s*new\s+Border[\s\S]*?BorderThickness\s*=\s*new\s+Thickness\s*\(\s*0\s*\)' `
    "The preset group must not be a connected bordered rail."
Reject-Pattern $rail 'separator\s*=\s*new\s+Border' `
    "Separate presets must not use connected-rail separators."
Require-Pattern $quick 'new\s+QuickValueEditor\s*\(' `
    "Quick Brightness must use the shared four-value editor."
Reject-Pattern $quick '\bBuildPreview\s*\(|\bpreviewRoot\b|\bpreviewLabels\b' `
    "Quick Brightness must not duplicate the four editable values in a fake preview."

Require-Pattern $flyoutRows 'BuildPrimaryMetaText\s*\(\s*monitor\s*\)' `
    "Flyout monitor rows must use sanitized primary metadata."
Require-Pattern $displays 'BuildPrimaryMonitorMeta\s*\(\s*monitor\s*\)' `
    "Displays monitor rows must use sanitized primary metadata."
Reject-Pattern $flyoutRows 'BuildPrimaryMetaText\s*\([^)]*\)\s*\{[^}]*monitor\.Controller' `
    "Flyout primary metadata must never expose raw controller capability text."
Reject-Pattern $displays 'BuildPrimaryMonitorMeta\s*\([^)]*\)\s*\{[^}]*monitor\.Controller' `
    "Displays primary metadata must never expose raw controller capability text."

Reject-Pattern $shell 'navigationMarkers|new\s+GridLength\s*\(\s*3\s*\)' `
    "Navigation selection must not use a hard stripe."
Require-Pattern $shell 'Theme\.SelectedSurfaceBrush\s*\(\s*\)' `
    "Selected navigation must use the shared tonal selected surface."
Require-Pattern $shell 'Theme\.BuildButtonTemplate\s*\(\s*Theme\.ContainerRadius\s*\(\s*\)\.TopLeft\s*\)' `
    "Navigation rows must use the shared 8-DIP surface radius."
Require-Pattern $shell 'navigationIcons[\s\S]*?Theme\.CommandAccentBrush\s*\(\s*\)' `
    "Selected navigation must use a calibrated accent icon."
Require-Pattern $theme 'interactionAccent\s*=\s*FindCommandAccent\s*\(\s*Accent\s*\)[\s\S]*?AccentRole\.Color\s*=\s*interactionAccent[\s\S]*?CommandAccentRole\.Color\s*=\s*interactionAccent' `
    "All interactive controls must calibrate unsafe near-black system accents."
Require-Pattern $theme 'primary\s*\?\s*CommandAccentBrush\s*\(\s*\)\s*:\s*BorderBrush' `
    "Primary command boundaries must use the calibrated command accent."

Require-Pattern $motion 'FlyoutMilliseconds\s*=\s*120\s*;' `
    "Flyout entrance must be exactly 120ms."
Require-Pattern $motion 'PageMilliseconds\s*=\s*140\s*;' `
    "Page transition must be exactly 140ms."
Require-Pattern $motion 'HoverMilliseconds\s*=\s*80\s*;' `
    "Hover feedback must be exactly 80ms."
Require-Pattern $motion 'PressMilliseconds\s*=\s*60\s*;' `
    "Press feedback must be exactly 60ms."
Require-Pattern $motion 'ContinuousInputMilliseconds\s*=\s*0\s*;' `
    "Slider input feedback must remain immediate."
Require-Pattern $motion 'new\s+TranslateTransform\s*\(\s*0\s*,\s*4\s*\)' `
    "Flyout entrance must use a 4-DIP Y correction."
Require-Pattern $motion 'new\s+TranslateTransform\s*\(\s*0\s*,\s*2\s*\)' `
    "Page transition must use at most a 2-DIP Y correction."
Reject-Pattern $motion 'WpfFlyoutEntranceAdapter[\s\S]*?new\s+ScaleTransform' `
    "Flyout entrance must not scale."

Require-Pattern $theme 'BuildMonitorSkeleton\s*\(\s*bool\s+compact\s*\)[\s\S]*?EllipseWidth|BuildMonitorSkeleton\s*\(\s*bool\s+compact\s*\)[\s\S]*?presets' `
    "Loading skeletons must share identity, control, preset, and disclosure geometry."
Require-Pattern $flyout 'Theme\.BuildMonitorSkeleton\s*\(\s*true\s*\)' `
    "Tray loading must use the shared geometry-matched monitor skeleton."
Require-Pattern $displays 'Theme\.BuildMonitorSkeleton\s*\(\s*false\s*\)' `
    "Displays loading must use the shared geometry-matched monitor skeleton."
Reject-Pattern $quick 'BuildEditorBand[\s\S]*?Background\s*=\s*Theme\.SurfaceBrush\s*\(\s*\)' `
    "Quick Brightness must not use a floating editor card."
Require-Pattern $quick 'MaxWidth\s*=\s*640' `
    "Quick Brightness must use the shared bounded content track."
Require-Pattern $about 'MaxWidth\s*=\s*640[\s\S]*?Localizer\.Get\(\s*"diagnostics"\s*\)' `
    "About must use the shared bounded product and diagnostics information column."

if ($failures.Count -gt 0) {
    throw ("Task 4 visual-system contract failures:`n- " +
        ($failures -join "`n- "))
}

Write-Host "Task 4 visual-system contracts passed."

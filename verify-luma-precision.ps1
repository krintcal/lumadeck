param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$theme = Get-Content -LiteralPath (Join-Path $root "Theme.cs") -Raw
$motion = Get-Content -LiteralPath (Join-Path $root "UiMotion.cs") -Raw
$icons = Get-Content -LiteralPath (Join-Path $root "Icons.cs") -Raw
$flyout = Get-Content -LiteralPath (Join-Path $root "TrayFlyout.cs") -Raw
$rows = Get-Content -LiteralPath (Join-Path $root "TrayFlyoutRows.cs") -Raw
$panel = Get-Content -LiteralPath (Join-Path $root "DisplaysPage.cs") -Raw
$settings = Get-Content -LiteralPath (Join-Path $root "SettingsPage.cs") -Raw
$design = Get-Content -LiteralPath (Join-Path $root "docs\superpowers\specs\2026-07-14-luma-precision-theme-design.md") -Raw
$failures = New-Object System.Collections.Generic.List[string]

if ($theme -notmatch 'TintNeutral\s*\(' -or
    $theme -notmatch 'SystemTheme\.AccentColor' -or
    $theme -notmatch 'LightCanvasBase|DarkCanvasBase') {
    $failures.Add("Luma Precision must derive light and dark neutral surfaces from explicit bases plus the calibrated system accent.")
}

if ($motion -notmatch 'FlyoutMilliseconds\s*=\s*120' -or
    $motion -notmatch 'PageMilliseconds\s*=\s*140' -or
    $motion -notmatch 'PressMilliseconds\s*=\s*60' -or
    $motion -notmatch 'HoverMilliseconds\s*=\s*80' -or
    $motion -notmatch '(?s)class\s+WpfFlyoutEntranceAdapter.*?animationsEnabled.*?TranslateTransform\s*\(\s*0\s*,\s*4\s*\).*?MotionPolicy\.FlyoutMilliseconds' -or
    $motion -match '(?s)class\s+WpfFlyoutEntranceAdapter.*?new\s+ScaleTransform' -or
    $theme -notmatch '(?s)BeginEntrance\s*\(\s*FrameworkElement\s+element\s*\).*?WpfFlyoutEntranceAdapter\.Apply.*?AnimationsEnabled\s*\(\s*\)' -or
    $theme -notmatch '(?s)EnablePressMotion\s*\(\s*Button\s+button\s*\).*?AnimationsEnabled\s*\(\s*\).*?MotionPolicy\.PressMilliseconds') {
    $failures.Add("Theme must provide reduced-motion-aware 120/140ms translation-only transitions and 80/60ms interaction feedback.")
}

if ($motion -notmatch 'StatusMilliseconds\s*=\s*120' -or
    $theme -notmatch '(?s)RevealStatus\s*\(\s*FrameworkElement\s+element\s*\).*?WpfOpacityMotionAdapter\.Animate\s*\(.*?MotionPolicy\.StatusMilliseconds' -or
    $motion -notmatch '(?s)class\s+WpfOpacityMotionAdapter.*?AnimationsEnabled' -or
    $settings -notmatch 'Theme\.RevealStatus\s*\(\s*statusText\s*\)' -or
    $panel -notmatch 'Theme\.RevealStatus\s*\(\s*statusText\s*\)') {
    $failures.Add("Status feedback must use the shared reduced-motion-aware 120ms reveal.")
}

if ($icons -notmatch 'internal\s+static\s+class\s+AppGlyphs' -or
    $icons -notmatch 'Segoe Fluent Icons, Segoe MDL2 Assets' -or
    $icons -notmatch 'BuildIcon\s*\(' -or
    $icons -notmatch 'internal\s+const\s+string\s+Settings' -or
    $icons -notmatch 'internal\s+const\s+string\s+Refresh') {
    $failures.Add("Icons.cs must own the dependency-free Segoe Fluent/MDL2 glyph system.")
}

foreach ($surface in @($theme, $flyout, $panel)) {
    if ($surface -match '"\\uE[0-9A-Fa-f]{3,4}"') {
        $failures.Add("UI surfaces must use AppGlyphs names instead of scattered hard-coded glyph literals.")
        break
    }
}

if ($flyout -notmatch 'entranceAdapter\.Begin\s*\(' -or
    $flyout -notmatch 'AppGlyphs\.Settings' -or
    $flyout -notmatch 'AppGlyphs\.Close') {
    $failures.Add("The quick flyout must use the shared entrance motion and named header glyphs.")
}

if ($rows -notmatch 'List<Button>\s+quickBrightnessButtons' -or
    $rows -notmatch 'UpdateQuickBrightnessSelection\s*\(' -or
    $rows -notmatch '(?s)OnSliderValueChanged.*?UpdateQuickBrightnessSelection') {
    $failures.Add("Quick brightness buttons must expose a selected state synchronized with the local slider value.")
}

if ($design -notmatch 'DESIGN_VARIANCE.*5' -or
    $design -notmatch 'MOTION_INTENSITY.*4' -or
    $design -notmatch 'VISUAL_DENSITY.*7') {
    $failures.Add("The approved TasteSkill dials must be recorded in the design spec.")
}

if ($failures.Count -gt 0) {
    Write-Host "FAIL Luma Precision verification failed:"
    foreach ($failure in $failures) {
        Write-Host " - $failure"
    }
    exit 1
}

Write-Host "PASS Luma Precision theme, motion, glyph, and quick-state contracts are present."

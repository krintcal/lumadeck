param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$flyout = Get-Content -LiteralPath (Join-Path $root "TrayFlyout.cs") -Raw
$rows = Get-Content -LiteralPath (Join-Path $root "TrayFlyoutRows.cs") -Raw
$displays = Get-Content -LiteralPath (Join-Path $root "DisplaysPage.cs") -Raw
$segmented = Get-Content -LiteralPath (Join-Path $root "SegmentedBrightnessRail.cs") -Raw
$shell = Get-Content -LiteralPath (Join-Path $root "ProductShellWindow.cs") -Raw
$optical = Get-Content -LiteralPath (Join-Path $root "OpticalSignal.cs") -Raw
$chromePath = Join-Path $root "WindowChromeService.cs"
$theme = Get-Content -LiteralPath (Join-Path $root "Theme.cs") -Raw
$chrome = if (Test-Path -LiteralPath $chromePath) {
    Get-Content -LiteralPath $chromePath -Raw
} else {
    [string]::Empty
}
$failures = New-Object System.Collections.Generic.List[string]

if ($theme -notmatch '(?s)CornerRadius\s+WindowRadius\s*\(\s*\).*?return\s+new\s+CornerRadius\(12\)') {
    $failures.Add("The shared top-level flyout radius must be exactly 12 DIP.")
}

if ([string]::IsNullOrWhiteSpace($chrome) -or
    $chrome -notmatch 'class\s+RoundedWindowController\s*:\s*IDisposable' -or
    $chrome -notmatch 'interface\s+IWindowRegionAdapter' -or
    $chrome -notmatch 'interface\s+IDwmCornerAdapter' -or
    $chrome -notmatch 'DwmWindowCornerPreference\s*=\s*33' -or
    $chrome -notmatch 'DwmWindowCornerRound\s*=\s*2') {
    $failures.Add("Flyout must own injectable DWM preference 2 and rounded-window-region boundaries.")
}

if ($flyout -match '(?s)private\s+void\s+PlaceNearWorkAreaCorner\s*\(\s*\)\s*\{[^}]*UpdateLayout\s*\(') {
    $failures.Add("Flyout placement must not call UpdateLayout directly.")
}

if ($chrome -notmatch 'class\s+RenderPlacementScheduler\s*:\s*IDisposable' -or
    $chrome -notmatch 'DispatcherPriority\.Render' -or
    $flyout -notmatch 'placementScheduler\.Request\s*\(\s*\)' -or
    $flyout -notmatch 'WM_DPICHANGED') {
    $failures.Add("Open, load, size, and DPI placement must share one render-priority coalesced scheduler.")
}

if ($flyout -notmatch 'RoundedWindowController' -or
    $flyout -notmatch 'Theme\.WindowRadius\(\)\.TopLeft' -or
    $flyout -notmatch 'roundedWindowController\.Apply\s*\(') {
    $failures.Add("TrayFlyout must apply the exact shared 12 DIP radius to the physical HWND.")
}

if ($shell -notmatch 'RoundedWindowController' -or
    $shell -notmatch 'WindowChrome\.SetWindowChrome' -or
    $shell -notmatch 'Theme\.WindowRadius\(\)\.TopLeft' -or
    $shell -notmatch 'roundedWindowController\.Apply\s*\(' -or
    $shell -notmatch 'roundedWindowController\.Clear\s*\(' -or
    $shell -notmatch 'roundedWindowController\.Dispose\s*\(' -or
    $shell -notmatch 'WmDpiChanged') {
    $failures.Add("ProductShellWindow must extend content through the native frame, use one physical HWND outline, clear fallback clipping when maximized, and refresh for size and DPI changes.")
}

if ($rows -match '\bsignalLine\b' -or
    $optical -match '\bsignalLine\b') {
    $failures.Add("Brightness write feedback must use explicit status text without the redundant full-width signal line.")
}

if ($flyout -match '\bContextMenu\b|\bMenuItem\b' -or
    $flyout -notmatch '(?s)BuildCommandButton.*?Theme\.BuildButtonTemplate\s*\(\s*Theme\.ControlRadius\(\)\.TopLeft\s*\)') {
    $failures.Add("Tray commands must remain inline and retain the 6 DIP control radius.")
}

if ($rows -notmatch 'var section = new Border') {
    $failures.Add("Tray quick controls must render each monitor as an unframed list section.")
}

if ($rows -notmatch 'Background = Brushes\.Transparent') {
    $failures.Add("Quick-control monitor sections must not introduce another filled card inside the flyout.")
}

if ($rows -notmatch 'BorderThickness = new Thickness\(0, 0, 0, 1\)') {
    $failures.Add("Quick-control monitor sections must separate with one quiet divider instead of a boxed border.")
}

if ($flyout -notmatch 'Width = 392') {
    $failures.Add("Tray flyout must use the approved 392-DIP width.")
}

$rowInsetsValid = $rows -match 'Padding = new Thickness\(8, 12, 8, 12\)'
if ($rows -match 'Padding\s*=\s*Theme\.TrayMonitorInsets') {
    $rowInsetsValid = $theme -match 'TrayMonitorInsets\s*=\s*new Thickness\(8, 12, 8, 12\)'
}
if (-not $rowInsetsValid -or
    $rows -match 'DropShadowEffect') {
    $failures.Add("Monitor sections must use compact spacing and no shadows.")
}

if ($rows -match '(?s)var section = new Border\s*\{.*?CornerRadius\s*=.*?BorderThickness\s*=\s*new Thickness\(0, 0, 0, 1\)') {
    $failures.Add("Tray rows must not combine rounded corners with a bottom-only divider.")
}

if ($displays -match '(?s)Element = new Border\s*\{.*?CornerRadius\s*=.*?BorderThickness\s*=\s*new Thickness\(0, 1, 0, 0\)') {
    $failures.Add("Displays rows must not combine rounded corners with a top-only divider.")
}

if ($theme -notmatch 'BuildDisclosureExpanderStyle' -or
    $displays -notmatch 'Style\s*=\s*Theme\.BuildDisclosureExpanderStyle\(\)') {
    $failures.Add("Every display disclosure must use the shared native chevron Expander style.")
}

if ($rows -notmatch 'IsMoveToPointEnabled\s*=\s*true' -or
    $rows -notmatch 'TickFrequency\s*=\s*1' -or
    $rows -notmatch 'SmallChange\s*=\s*1' -or
    $rows -notmatch 'LargeChange\s*=\s*1') {
    $failures.Add("Quick brightness sliders must jump on track click and use exact one-point changes.")
}

if ($rows -notmatch 'IEnumerable<int>\s+quickBrightnessPresets' -or
    $rows -notmatch 'new\s+SegmentedBrightnessRail\s*\(' -or
    $segmented -notmatch 'index\s*<\s*4' -or
    $rows -notmatch 'SetBrightness\s*\(\s*value\s*\)' -or
    $flyout -notmatch 'settings\.QuickBrightnessPresets') {
    $failures.Add("Each quick-control monitor row must render four configurable exact-brightness buttons from AppSettings.")
}

if ($segmented -notmatch 'Localizer\.Format\s*\(\s*"set_brightness_to"\s*,\s*value\s*\)') {
    $failures.Add("Quick brightness buttons must expose a localized exact-value tooltip without visible preset names.")
}

if ($flyout -match 'ToolTip = string\.IsNullOrWhiteSpace\(monitor\.Id\)' -or $rows -match 'ToolTip = string\.IsNullOrWhiteSpace\(monitor\.Id\)') {
    $failures.Add("Quick controls must not show the monitor id tooltip over the tray.")
}

$panelInsetsValid = $flyout -match 'Padding\s*=\s*new\s+Thickness\(12\)'
if ($flyout -match 'Padding\s*=\s*Theme\.TrayPanelInsets') {
    $panelInsetsValid = $theme -match 'TrayPanelInsets\s*=\s*new Thickness\(12\)'
}
if (-not $panelInsetsValid -or
    $flyout -notmatch '(?s)AllowsTransparency\s*=\s*false.*?outerBorder\s*=\s*new\s+Border\s*\{.*?Margin\s*=\s*new\s+Thickness\(0\).*?Padding\s*=\s*(?:new\s+Thickness\(12\)|Theme\.TrayPanelInsets).*?Background\s*=\s*theme\.PanelBrush.*?BorderThickness\s*=\s*new\s+Thickness\(0\).*?CornerRadius\s*=\s*new\s+CornerRadius\(0\).*?Effect\s*=\s*null.*?Content\s*=\s*outerBorder' -or
    $flyout -notmatch 'CreateBackdropSurfaceBrush' -or
    $flyout -notmatch '(?s)Background\s*=\s*useBackdrop\s*\?\s*Brushes\.Transparent\s*:\s*theme\.PanelBrush') {
    $failures.Add("Tray flyout must keep its WPF surface square beneath the single DWM-owned outline, preserve visible backdrop alpha, and retain a solid no-shadow fallback.")
}

if ($flyout -notmatch 'OnCloseFlyout') {
    $failures.Add("Tray flyout must expose a direct close button handler.")
}

if ($flyout -notmatch 'Localizer\.Get\("close_flyout"\)') {
    $failures.Add("Tray flyout close button must use localized close text.")
}

if ($flyout -notmatch 'Template\s*=\s*Theme\.BuildButtonTemplate\s*\(\s*Theme\.ControlRadius\s*\(\s*\)\.TopLeft\s*\)') {
    $failures.Add("Flyout header icon buttons must not fall back to the square legacy WPF button template.")
}

if ($flyout -notmatch 'Key\.Escape') {
    $failures.Add("Tray flyout must close directly with Escape.")
}

if ($flyout -notmatch 'WndProc' -or $flyout -notmatch 'WM_KEYDOWN' -or $flyout -notmatch 'VK_ESCAPE') {
    $failures.Add("Tray flyout must handle Escape through a native window-message fallback.")
}

if ($flyout -notmatch 'Deactivated \+= OnDeactivated') {
    $failures.Add("Tray flyout must close when focus leaves the tray surface.")
}

if ($failures.Count -gt 0) {
    Write-Host "FAIL flyout surface verification failed:"
    foreach ($failure in $failures) {
        Write-Host " - $failure"
    }
    exit 1
}

Write-Host "PASS tray flyout uses a compact themed panel with focused display controls."

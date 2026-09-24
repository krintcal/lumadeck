param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
$exe = if ($env:LUMADECK_VERIFY_EXE) { $env:LUMADECK_VERIFY_EXE } else { Join-Path $PSScriptRoot 'LumaDeck.exe' }
$assembly = [Reflection.Assembly]::LoadFrom($exe)
$flags = [Reflection.BindingFlags]'Static,Public,NonPublic'
$instance = [Reflection.BindingFlags]'Instance,Public,NonPublic'
$policy = $assembly.GetType('LumaDeckApp.MotionPolicy')
$theme = $assembly.GetType('LumaDeckApp.Theme')
$settingsType = $assembly.GetType('LumaDeckApp.AppSettings')
$settings = $settingsType.GetMethod('CreateDefault', $flags).Invoke($null, @())
$preference = $settingsType.GetProperty('EnableMotion', $instance)
function Invoke-Static($type, $name, [object[]]$values) {
    $unwrapped = New-Object object[] $values.Length
    for ($i = 0; $i -lt $values.Length; $i++) {
        $unwrapped[$i] = if ($null -eq $values[$i]) { $null } else { $values[$i].PSObject.BaseObject }
    }
    $type.GetMethod($name, $flags).Invoke($null, $unwrapped)
}
function Assert($condition, $message) {
    if (-not $condition) { throw $message }
}
function Set-Policy([bool]$client, [bool]$menu, [bool]$contrast) {
    [void](Invoke-Static $policy 'RefreshSystemPreferences' @($client, $menu, $contrast))
    [void](Invoke-Static $theme 'NotifyThemeChanged' @())
}
function Assert-Final($element, [bool]$transform, $label) {
    Assert ($element.Opacity -eq 1) "$label opacity must be final"
    $source = [System.Windows.DependencyPropertyHelper]::GetValueSource($element, [System.Windows.UIElement]::OpacityProperty)
    Assert (-not $source.IsAnimated) "$label must clear the opacity clock"
    if ($transform) { Assert ($element.RenderTransform.Value.IsIdentity) "$label transform must be final" }
}
foreach ($user in @($false, $true)) {
    $preference.SetValue($settings, $user, $null)
    [void](Invoke-Static $policy 'ApplySettings' @($settings))
    foreach ($client in @($false, $true)) {
        foreach ($menu in @($false, $true)) {
            foreach ($contrast in @($false, $true)) {
                Set-Policy $client $menu $contrast
                $current = $policy.GetProperty('Current', $flags).GetValue($null, $null)
                $enabled = $policy.GetProperty('AnimationsEnabled', $instance).GetValue($current, $null)
                Assert ($enabled -eq ($user -and $client -and $menu -and -not $contrast)) 'four-input policy mismatch'
            }
        }
    }
}
$preference.SetValue($settings, $true, $null)
[void](Invoke-Static $policy 'ApplySettings' @($settings))
foreach ($gate in @('client', 'menu', 'contrast', 'user')) {
    Set-Policy $true $true $false
    $preference.SetValue($settings, $true, $null)
    [void](Invoke-Static $policy 'ApplySettings' @($settings))
    $status = New-Object System.Windows.Controls.Border
    $page = New-Object System.Windows.Controls.Border
    $flyout = New-Object System.Windows.Controls.Border
    $button = New-Object System.Windows.Controls.Button
    $button.Background = [System.Windows.Media.Brushes]::White
    [void](Invoke-Static $theme 'EnablePressMotion' @($button))
    $mouse = New-Object System.Windows.Input.MouseButtonEventArgs([System.Windows.Input.Mouse]::PrimaryDevice, 0, [System.Windows.Input.MouseButton]::Left)
    $mouse.RoutedEvent = [System.Windows.UIElement]::PreviewMouseLeftButtonDownEvent
    $button.RaiseEvent($mouse)
    $hover = New-Object System.Windows.Controls.Button
    $hover.Background = [System.Windows.Media.Brushes]::White
    [void](Invoke-Static ($assembly.GetType('LumaDeckApp.WpfHoverFillAdapter')) 'Bind' @($hover))
    $hover.RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.FrameworkElement]::LoadedEvent)))
    $enter = New-Object System.Windows.Input.MouseEventArgs([System.Windows.Input.Mouse]::PrimaryDevice, 0)
    $enter.RoutedEvent = [System.Windows.UIElement]::MouseEnterEvent
    $hover.RaiseEvent($enter)
    [void](Invoke-Static $theme 'RevealStatus' @($status))
    foreach ($pair in @(@('WpfPageTransitionAdapter', $page), @('WpfFlyoutEntranceAdapter', $flyout))) {
        [void](Invoke-Static ($assembly.GetType('LumaDeckApp.' + $pair[0])) 'Apply' @($pair[1], $true))
    }
    # Unconnected WPF elements do not reliably tick; assert queued work, not frames.
    $adapter = $assembly.GetType('LumaDeckApp.WpfOpacityMotionAdapter')
    $active = $adapter.GetField('active', $flags).GetValue($null)
    Assert ($active.Count -ge 3) 'status/page/flyout must register pending transitions'
    switch ($gate) {
        client { Set-Policy $false $true $false }
        menu { Set-Policy $true $false $false }
        contrast { Set-Policy $true $true $true }
        user {
            $preference.SetValue($settings, $false, $null)
            [void](Invoke-Static $policy 'ApplySettings' @($settings))
        }
    }
    Assert ($active.Count -eq 0) "$gate must discard all pending opacity work"
    Assert-Final $status $false "$gate status"
    Assert-Final $page $true "$gate page"
    Assert-Final $flyout $true "$gate flyout"
    Assert-Final $button $false "$gate press"
    Assert (-not $hover.Background.HasAnimatedProperties) "$gate hover must use a final brush"
    $hover.RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.FrameworkElement]::UnloadedEvent)))
    # Re-enter every public adapter while disabled, with a stale opacity clock.
    $stale = New-Object System.Windows.Media.Animation.DoubleAnimation(0.2, 0.4, [System.Windows.Duration]::new([TimeSpan]::FromSeconds(10)))
    $clock = $stale.CreateClock()
    $status.ApplyAnimationClock([System.Windows.UIElement]::OpacityProperty, $clock)
    $clock.Controller.Begin()
    $clock.Controller.SeekAlignedToLastTick([TimeSpan]::FromSeconds(1), [System.Windows.Media.Animation.TimeSeekOrigin]::BeginTime)
    Assert ([System.Windows.DependencyPropertyHelper]::GetValueSource($status, [System.Windows.UIElement]::OpacityProperty).IsAnimated) 'stale clock must be active before cancellation'
    [void](Invoke-Static $theme 'RevealStatus' @($status))
    Assert-Final $status $false "$gate repeated status"
    foreach ($pair in @(@('WpfPageTransitionAdapter', $page), @('WpfFlyoutEntranceAdapter', $flyout))) {
        [void](Invoke-Static ($assembly.GetType('LumaDeckApp.' + $pair[0])) 'Apply' @($pair[1], $false))
        Assert-Final $pair[1] $true "$gate disabled entrance"
    }
}
# Exercise the actual Theme listener using the newly supported property name.
$preference.SetValue($settings, $true, $null)
[void](Invoke-Static $policy 'ApplySettings' @($settings))
$actualEnabled = [System.Windows.SystemParameters]::ClientAreaAnimation -and [System.Windows.SystemParameters]::MenuAnimation -and -not [System.Windows.SystemParameters]::HighContrast
Set-Policy (-not $actualEnabled) $true $false
$change = New-Object System.ComponentModel.PropertyChangedEventArgs('MenuAnimation')
[void](Invoke-Static $theme 'OnSystemParametersChanged' @($null, $change))
$current = $policy.GetProperty('Current', $flags).GetValue($null, $null)
Assert ($policy.GetProperty('AnimationsEnabled', $instance).GetValue($current, $null) -eq $actualEnabled) 'MenuAnimation event must refresh actual system preferences'
Write-Host 'PASS motion policy: 16 combinations; four live disable gates; status/press/hover/page/flyout final states and stale-clock cancellation. Offscreen only; no real interaction or frame-rate measurement.'

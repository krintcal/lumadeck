param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$failures = New-Object System.Collections.Generic.List[string]

function Assert-SourcePattern {
    param(
        [string] $Path,
        [string] $Pattern,
        [string] $Message
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        $failures.Add("$([IO.Path]::GetFileName($Path)) is missing.")
        return
    }

    $source = Get-Content -LiteralPath $Path -Raw
    if ($source -notmatch $Pattern) {
        $failures.Add($Message)
    }
}

function Assert-SourceAbsent {
    param(
        [string] $Path,
        [string] $Pattern,
        [string] $Message
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        $failures.Add("$([IO.Path]::GetFileName($Path)) is missing.")
        return
    }

    $source = Get-Content -LiteralPath $Path -Raw
    if ($source -match $Pattern) {
        $failures.Add($Message)
    }
}

$shellPath = Join-Path $root "ProductShellWindow.cs"
$pagePath = Join-Path $root "DisplaysPage.cs"
$quickPagePath = Join-Path $root "QuickBrightnessPage.cs"
$commandsPath = Join-Path $root "AppCommands.cs"
$trayPath = Join-Path $root "TrayController.cs"
$projectPath = Join-Path $root "LumaDeck.csproj"
$buildPath = Join-Path $root "build-exe.cmd"
$programPath = Join-Path $root "Program.cs"
$monitorIdentityPath = Join-Path $root "verify-monitor-row-identity.ps1"
$runtimeProbePath = Join-Path $root "verify-product-shell-runtime.ps1"
$releasePath = Join-Path $root "verify-release.ps1"
$staticRenderPath = Join-Path $root "verify-static-ui-render.ps1"
$compilerProbePaths = @(
    (Join-Path $root "verify-settings-compatibility.ps1"),
    (Join-Path $root "verify-settings-resilience.ps1"),
    (Join-Path $root "verify-tray-menu-rendering.ps1"),
    (Join-Path $root "verify-tray-toggle-lifecycle.ps1")
)

foreach ($file in @($shellPath, $pagePath, $quickPagePath)) {
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
        $failures.Add("$([IO.Path]::GetFileName($file)) is missing.")
    }
}

if (Test-Path -LiteralPath (Join-Path $root "LumaDeckWindow.cs")) {
    $failures.Add("LumaDeckWindow.cs must be removed after its behavior is extracted.")
}

foreach ($check in @(
    @($commandsPath, 'using\s+System\.Windows\s*;', "AppCommands.cs must import WPF UIElement."),
    @($commandsPath, 'interface\s+IProductPage\s*:\s*IDisposable', "IProductPage must own page disposal."),
    @($commandsPath, 'ProductPage\s+Id\s*\{\s*get\s*;\s*\}', "IProductPage must expose its ProductPage id."),
    @($commandsPath, 'UIElement\s+Element\s*\{\s*get\s*;\s*\}', "IProductPage must expose its visual element."),
    @($commandsPath, 'bool\s+IsDirty\s*\{\s*get\s*;\s*\}', "IProductPage must expose dirty state."),
    @($commandsPath, 'void\s+OnActivated\s*\(\s*\)', "IProductPage must support activation."),
    @($commandsPath, 'void\s+Save\s*\(\s*\)', "IProductPage must expose Save."),
    @($commandsPath, 'void\s+Discard\s*\(\s*\)', "IProductPage must expose Discard."),
    @($commandsPath, 'Func<bool>\s+canExecute', "AppCommand must support executable availability."),
    @($commandsPath, 'bool\s+IsEnabled', "AppCommand must expose dynamic enabled state."),
    @($commandsPath, 'bool\s+CanExecute\s*\(\s*AppCommandId', "The command registry must expose executable availability.")
)) {
    Assert-SourcePattern $check[0] $check[1] $check[2]
}

foreach ($check in @(
    @($shellPath, 'class\s+ProductShellWindow\s*:\s*Window\s*,\s*IProductNavigator', "ProductShellWindow must be the product navigator."),
    @($shellPath, 'Dictionary<ProductPage,\s*IProductPage>', "The shell must own one page dictionary."),
    @($shellPath, 'Dictionary<ProductPage,\s*Button>', "The shell must track navigation buttons."),
    @($shellPath, 'Dictionary<ProductPage,\s*TextBlock>', "The shell must track navigation labels."),
    @($shellPath, 'MinWidth\s*=\s*640\s*;', "The shell minimum width must be 640."),
    @($shellPath, 'MinHeight\s*=\s*420\s*;', "The shell minimum height must be 420."),
    @($shellPath, 'Width\s*=\s*760\s*;', "The shell default width must be 760."),
    @($shellPath, 'Height\s*=\s*460\s*;', "The shell default height must be 460."),
    @($shellPath, 'WindowStyle\s*=\s*WindowStyle\.None\s*;', "The shell must use custom window chrome."),
    @($shellPath, 'AllowsTransparency\s*=\s*false\s*;', "The shell must remain eligible for native backdrops."),
    @($shellPath, 'Height\s*=\s*new\s+GridLength\s*\(\s*40\s*\)', "The shell title bar must be 40 pixels."),
    @($shellPath, 'Width\s*=\s*new\s+GridLength\s*\(\s*154\s*\)', "The normal navigation rail must be 154 pixels."),
    @($shellPath, '(?:ActualWidth|availableWidth)\s*<\s*720', "The shell must use a reachable compact breakpoint below 720 pixels."),
    @($shellPath, 'new\s+GridLength\s*\(\s*56\s*\)', "Compact navigation must be 56 pixels."),
    @($shellPath, 'Visibility\s*=\s*compact\s*\?\s*Visibility\.Collapsed', "Compact navigation must hide labels."),
    @($shellPath, 'AttachDismissableToolTip\s*\(\s*button\s*,\s*labelText\s*\)', "Compact navigation must retain a dismissable localized tooltip."),
    @($shellPath, 'ProductPage\.Displays', "The shell must expose Displays navigation."),
    @($shellPath, 'ProductPage\.QuickBrightness', "The shell must expose Quick brightness navigation."),
    @($shellPath, 'ProductPage\.Settings', "The shell must expose Settings navigation."),
    @($shellPath, 'ProductPage\.About', "The shell must expose About navigation."),
    @($shellPath, 'button\.IsEnabled\s*=\s*true', "Lazy page destinations must remain visibly available."),
    @($shellPath, 'EnsurePage\s*\(\s*page\s*\)', "Navigation must create lazy pages before resolving their cached destination."),
    @($shellPath, 'ShowPage\s*\(\s*ProductPage\s+page\s*\)', "The shell must expose ShowPage(ProductPage)."),
    @($shellPath, 'pages\.TryGetValue\s*\(\s*page\s*,\s*out\s+target\s*\)', "ShowPage must reuse registered pages."),
    @($shellPath, 'bool\s+TryShowPage\s*\(\s*ProductPage\s+page\s*\)', "The shell must report unsupported destination results."),
    @($shellPath, 'ProductPage\s+ActivePage', "The shell runtime must expose its active page for verification."),
    @($shellPath, 'UIElement\s+ActivePageContent', "The shell runtime must expose hosted content for verification."),
    @($shellPath, 'ClearValue\s*\(\s*FrameworkElement\.WidthProperty\s*\)', "Navigation buttons must clear the fixed action-button width."),
    @($shellPath, 'HorizontalAlignment\s*=\s*HorizontalAlignment\.Stretch', "Navigation buttons must stretch across the rail."),
    @($shellPath, 'ToolTipService\.SetShowOnDisabled', "Disabled navigation must retain tooltips."),
    @($shellPath, 'backdropController\.Apply\s*\(', "The shell must call the injectable Task 2 backdrop controller."),
    @($shellPath, 'BackdropKind\.MainWindow', "The shell must request the main-window backdrop."),
    @($shellPath, 'MotionPolicy\.Current\.AnimationsEnabled', "The shell must honor live animation settings."),
    @($shellPath, 'TransparencyPolicy\.IsEnabled\s*\(\s*\)', "The shell must honor live transparency settings and the system policy."),
    @($shellPath, 'DragMove\s*\(\s*\)', "The custom title bar must support window dragging."),
    @($shellPath, 'WindowState\.Minimized', "The shell must expose minimize behavior."),
    @($shellPath, 'WindowState\.Maximized', "The shell must expose maximize and restore behavior."),
    @($shellPath, 'AutomationProperties\.SetName', "The shell must name custom navigation controls for automation."),
    @($shellPath, 'foreach\s*\(\s*var\s+page\s+in\s+pages\.Values\s*\)', "The shell must dispose all registered pages.")
)) {
    Assert-SourcePattern $check[0] $check[1] $check[2]
}

foreach ($check in @(
    @($pagePath, 'class\s+DisplaysPage\s*:\s*UserControl\s*,\s*IProductPage\s*,\s*IDisplayRefreshTarget', "DisplaysPage must implement the page and refresh contracts."),
    @($pagePath, 'MonitorSnapshotService', "DisplaysPage must own the snapshot dependency."),
    @($pagePath, 'MonitorCommandScheduler', "DisplaysPage must own the latest-value scheduler dependency."),
    @($pagePath, 'RefreshDisplays\s*\(\s*\)', "DisplaysPage must expose RefreshDisplays."),
    @($pagePath, 'UpdateSettings\s*\(\s*AppSettings\s+updatedSettings\s*\)', "DisplaysPage must accept settings updates."),
    @($pagePath, 'UpdateSnapshot\s*\(', "Display rows must reconcile snapshot updates in place."),
    @($pagePath, 'Dictionary<string,\s*MonitorControlRow>', "DisplaysPage must reconcile rows by stable dictionary key."),
    @($pagePath, 'CreateReconciliationDeviceKeys', "DisplaysPage must use stable reconciliation device keys."),
    @($pagePath, 'ReconciliationNamespace', "Ambiguous monitor identities must share the snapshot-scoped namespace across surfaces."),
    @($pagePath, 'MonitorSnapshotResult\.Failed', "Snapshot exceptions must become refresh results."),
    @($pagePath, '\.TimedOut', "DisplaysPage must preserve timeout handling."),
    @($pagePath, 'LastSuccessfulSnapshot', "DisplaysPage must preserve cached snapshot rendering."),
    @($pagePath, 'ConfigureAwait\s*\(\s*false\s*\)', "Snapshot work must stay asynchronous."),
    @($pagePath, 'IsDirty\s*\{\s*get\s*\{\s*return\s+false\s*;', "DisplaysPage must never report unsaved state."),
    @($pagePath, 'void\s+Save\s*\(\s*\)\s*\{\s*\}', "DisplaysPage Save must be a no-op."),
    @($pagePath, 'void\s+Discard\s*\(\s*\)\s*\{\s*\}', "DisplaysPage Discard must be a no-op."),
    @($pagePath, 'bool\s+HasPendingWrite', "Value controls must expose pending-write suppression."),
    @($pagePath, 'HasPendingWrite\s*\|\|', "Snapshots must not overwrite pending local values."),
    @($pagePath, 'slider\.IsMouseCaptureWithin', "Snapshots must not overwrite pointer interaction."),
    @($pagePath, 'IsKeyboardFocusWithin', "Snapshots must not overwrite keyboard or direct-input interaction."),
    @($pagePath, 'TickFrequency\s*=\s*1', "Brightness sliders must use one-point ticks."),
    @($pagePath, 'SmallChange\s*=\s*1', "Brightness sliders must use one-point keyboard changes."),
    @($pagePath, 'LargeChange\s*=\s*1', "Brightness sliders must preserve one-point large changes."),
    @($pagePath, 'IsMoveToPointEnabled\s*=\s*true', "Brightness sliders must support direct track input."),
    @($pagePath, 'PreviewMouseWheel', "Brightness sliders must preserve one-point wheel input."),
    @($pagePath, 'PreviewTextInput', "Brightness controls must preserve direct numeric entry."),
    @($pagePath, 'Key\.Up\s*\|\|\s*args\.Key\s*==\s*Key\.Down', "Direct input must preserve one-point Up and Down changes."),
    @($pagePath, 'commandScheduler\.Queue', "Value changes must go through the latest-value scheduler."),
    @($pagePath, 'generation\s*!=\s*writeGeneration', "Stale write callbacks must remain suppressed."),
    @($pagePath, 'MonitorCommandSupersededException', "Superseded write callbacks must remain non-errors."),
    @($pagePath, 'updateAction\s*\(\s*latestValue\s*\)', "Slider changes must update the local model before hardware work."),
    @($pagePath, 'BorderThickness\s*=\s*new\s+Thickness\s*\(\s*0\s*,\s*1\s*,\s*0\s*,\s*0\s*\)', "Display sections must use hairline separators."),
    @($pagePath, 'brightnessControl\.Dispose\s*\(\s*\)', "Display rows must dispose brightness controls."),
    @($pagePath, 'contrastControl\.Dispose\s*\(\s*\)', "Display rows must dispose advanced controls."),
    @($pagePath, 'Loaded\s*-=', "DisplaysPage must release its lifecycle event handlers.")
)) {
    Assert-SourcePattern $check[0] $check[1] $check[2]
}

foreach ($check in @(
    @($trayPath, 'private\s+ProductShellWindow\s+productWindow\s*;', "TrayController must own one product window."),
    @($trayPath, 'if\s*\(\s*productWindow\s*==\s*null\s*\)', "TrayController must create the shell lazily."),
    @($trayPath, 'productWindow\.RequestPage\s*\(\s*page\s*\)', "Tray commands must route through the shell dirty-page guard."),
    @($trayPath, 'productWindow\.Activate\s*\(\s*\)', "Repeated commands must activate the existing shell."),
    @($trayPath, '(?s)AppCommandId\.OpenSettings.*?ProductPage\.Settings.*?IsProductPageAvailable', "Settings command availability must follow registered product pages."),
    @($trayPath, '(?s)OpenSettingsForVerification.*?OpenProductPage\s*\(\s*ProductPage\.Settings\s*\)', "Settings preview must route through the single product shell."),
    @($projectPath, '<Compile\s+Include="ProductShellWindow\.cs"\s*/>', "The project must compile ProductShellWindow.cs."),
    @($projectPath, '<Compile\s+Include="DisplaysPage\.cs"\s*/>', "The project must compile DisplaysPage.cs."),
    @($projectPath, '<Compile\s+Include="QuickBrightnessPage\.cs"\s*/>', "The project must compile QuickBrightnessPage.cs."),
    @($buildPath, 'ProductShellWindow\.cs', "The direct compiler build must include ProductShellWindow.cs."),
    @($buildPath, 'DisplaysPage\.cs', "The direct compiler build must include DisplaysPage.cs."),
    @($buildPath, 'QuickBrightnessPage\.cs', "The direct compiler build must include QuickBrightnessPage.cs."),
    @($projectPath, '<Compile\s+Include="SettingsPage\.cs"\s*/>', "The project must compile SettingsPage.cs."),
    @($projectPath, '<Compile\s+Include="AboutPage\.cs"\s*/>', "The project must compile AboutPage.cs."),
    @($buildPath, 'SettingsPage\.cs', "The direct compiler build must include SettingsPage.cs."),
    @($buildPath, 'AboutPage\.cs', "The direct compiler build must include AboutPage.cs."),
    @($programPath, '(?s)preview\.IsPreview.*?OpenPageForVerification\s*\(\s*preview\.Page\s*,\s*preview\.ScalePercent\s*\)', "Program preview-page must route through the product shell verification entry point."),
    @($monitorIdentityPath, 'LumaDeckApp\.DisplaysPage', "Monitor identity verification must inspect DisplaysPage."),
    @($releasePath, 'verify-product-shell\.ps1', "The default release gate must run the product-shell probe."),
    @($releasePath, 'verify-product-shell-runtime\.ps1', "The default release gate must run the product-shell runtime probe."),
    @($runtimeProbePath, 'MonitorSnapshotService', "The runtime probe must execute production snapshot types."),
    @($runtimeProbePath, 'verify-product-shell-runtime\.cs', "The runtime probe must compile its production-type assertions."),
    @($staticRenderPath, 'LumaDeckApp\.ProductShellWindow', "Static rendering must instantiate ProductShellWindow."),
    @($staticRenderPath, 'LumaDeckApp\.DisplaysPage\+MonitorControlRow', "Static rendering must render an extracted display row.")
)) {
    Assert-SourcePattern $check[0] $check[1] $check[2]
}

foreach ($check in @(
    @($trayPath, 'LumaDeckWindow\s+panel', "TrayController must not retain a legacy panel field."),
    @($projectPath, 'LumaDeckWindow\.cs', "The project must not compile LumaDeckWindow.cs."),
    @($buildPath, 'LumaDeckWindow\.cs', "The direct compiler build must not compile LumaDeckWindow.cs."),
    @($staticRenderPath, 'LumaDeckApp\.LumaDeckWindow', "Static rendering must not depend on LumaDeckWindow.")
)) {
    Assert-SourceAbsent $check[0] $check[1] $check[2]
}

foreach ($compilerProbePath in $compilerProbePaths) {
    Assert-SourcePattern `
        $compilerProbePath `
        'ProductShellWindow\.cs' `
        "$([IO.Path]::GetFileName($compilerProbePath)) must compile ProductShellWindow.cs."
    Assert-SourcePattern `
        $compilerProbePath `
        'DisplaysPage\.cs' `
        "$([IO.Path]::GetFileName($compilerProbePath)) must compile DisplaysPage.cs."
    Assert-SourcePattern `
        $compilerProbePath `
        'QuickBrightnessPage\.cs' `
        "$([IO.Path]::GetFileName($compilerProbePath)) must compile QuickBrightnessPage.cs."
    Assert-SourceAbsent `
        $compilerProbePath `
        'LumaDeckWindow\.cs' `
        "$([IO.Path]::GetFileName($compilerProbePath)) must not compile LumaDeckWindow.cs."
}

if ($failures.Count -gt 0) {
    $failures | ForEach-Object { Write-Host " - $_" }
    exit 1
}

Write-Host "PASS the single product shell owns an algorithm-equivalent Displays page."

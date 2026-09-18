param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$pagePath = Join-Path $root "QuickBrightnessPage.cs"
$editorPath = Join-Path $root "QuickValueEditor.cs"

if (-not (Test-Path -LiteralPath $pagePath)) {
    Write-Error "QuickBrightnessPage.cs is missing."
    exit 1
}

$editorSource = Get-Content -LiteralPath $editorPath -Raw
$pageSource = Get-Content -LiteralPath $pagePath -Raw
foreach ($token in @(
    "AutomationEvents.LiveRegionChanged",
    "RaiseAutomationEvent",
    "AutomationProperties.SetItemStatus")) {
    if ($editorSource.IndexOf($token, [StringComparison]::Ordinal) -lt 0) {
        Write-Host "FAIL QuickValueEditor.cs must explicitly use $token for live field errors."
        exit 1
    }
}

if ($editorSource -match 'group\.Children\.Add\(label\)' -or
    $editorSource -notmatch 'Visibility\s*=\s*Visibility\.Collapsed') {
    Write-Host "FAIL quick-value ordinal labels must remain accessible but not visible."
    exit 1
}

if ($pageSource -match '\bBuildPreview\s*\(' -or
    $pageSource -match '\bpreviewRoot\b' -or
    $pageSource -match '\bpreviewLabels\b') {
    Write-Host "FAIL Quick Brightness must expose exactly four editors without a duplicate fake preview."
    exit 1
}

if ($pageSource -match '\bWidth\s*=\s*560' -or
    $pageSource -notmatch 'MaxWidth\s*=\s*640' -or
    $pageSource -notmatch 'HorizontalAlignment\s*=\s*HorizontalAlignment\.Stretch') {
    Write-Host "FAIL Quick Brightness must use the shared responsive 640-DIP maximum content track."
    exit 1
}

$diagnostics = Join-Path $root "runtime\diagnostics"
New-Item -ItemType Directory -Path $diagnostics -Force | Out-Null

$csc = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (-not (Test-Path -LiteralPath $csc)) {
    $csc = "C:\Windows\Microsoft.NET\Framework\v4.0.30319\csc.exe"
}
$wpf = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\WPF"
if (-not (Test-Path -LiteralPath (Join-Path $wpf "PresentationCore.dll"))) {
    $wpf = "C:\Windows\Microsoft.NET\Framework\v4.0.30319\WPF"
}

$probeExe = Join-Path $diagnostics "quick-brightness-page-probe.exe"
$probePdb = [IO.Path]::ChangeExtension($probeExe, ".pdb")
$probeConfig = $probeExe + ".config"

try {
Remove-Item -LiteralPath @($probeExe, $probePdb, $probeConfig) -Force -ErrorAction SilentlyContinue
& $csc /nologo /codepage:65001 /target:exe /platform:x64 `
    /main:LumaDeckApp.QuickBrightnessPageProbe /out:$probeExe `
    /reference:"$wpf\PresentationCore.dll" `
    /reference:"$wpf\PresentationFramework.dll" `
    /reference:"$wpf\WindowsBase.dll" `
    /reference:"C:\Windows\Microsoft.NET\Framework64\v4.0.30319\System.Xaml.dll" `
    /reference:"System.dll" `
    /reference:"System.Core.dll" `
    /reference:"System.Xml.dll" `
    /reference:"System.Management.dll" `
    /reference:"System.Windows.Forms.dll" `
    /reference:"System.Drawing.dll" `
    (Join-Path $root "AppCommands.cs") `
    (Join-Path $root "ProductShellWindow.cs") `
    (Join-Path $root "QuickValueEditor.cs") `
    (Join-Path $root "QuickBrightnessPage.cs") `
    (Join-Path $root "DisplaysPage.cs") `
    (Join-Path $root "TrayController.cs") `
    (Join-Path $root "TrayFlyout.cs") `
    (Join-Path $root "WindowChromeService.cs") `
    (Join-Path $root "TrayFlyoutRows.cs") `
    (Join-Path $root "BrightnessControlState.cs") `
    (Join-Path $root "OpticalSignal.cs") `
    (Join-Path $root "SegmentedBrightnessRail.cs") `
    (Join-Path $root "TrayIconStateController.cs") `
    (Join-Path $root "SettingsPage.cs") `
    (Join-Path $root "AboutPage.cs") `
    (Join-Path $root "MccsCapabilitiesParser.cs") `
    (Join-Path $root "Models.cs") `
    (Join-Path $root "MonitorServices.cs") `
    (Join-Path $root "MonitorCommandScheduler.cs") `
    (Join-Path $root "MonitorDiscoveryCoordinator.cs") `
    (Join-Path $root "MonitorSnapshotService.cs") `
    (Join-Path $root "MonitorAdvancedCapabilitiesService.cs") `
    (Join-Path $root "Theme.cs") `
    (Join-Path $root "UiMotion.cs") `
    (Join-Path $root "BackdropService.cs") `
    (Join-Path $root "Services.cs") `
    (Join-Path $root "Icons.cs") `
    (Join-Path $root "verify-quick-brightness-page-runtime.cs")

if ($LASTEXITCODE -ne 0) {
    Write-Host "FAIL quick brightness runtime probe did not compile."
    exit $LASTEXITCODE
}

& $probeExe
$exitCode = $LASTEXITCODE
exit $exitCode
}
finally {
    Remove-Item -LiteralPath @(
        $probeExe,
        $probePdb,
        $probeConfig
    ) -Force -ErrorAction SilentlyContinue
}

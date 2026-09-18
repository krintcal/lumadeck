param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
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

$probeTemplate =
    Join-Path $root "verify-product-shell-runtime.cs"
$probeSource =
    Join-Path $diagnostics "product-shell-runtime-probe.cs"
$probeExe =
    Join-Path $diagnostics "product-shell-runtime-probe.exe"
$probePdb = [IO.Path]::ChangeExtension($probeExe, ".pdb")
$probeConfig = $probeExe + ".config"
$probeExitCode = 1

try {
    Remove-Item -LiteralPath @(
        $probeSource,
        $probeExe,
        $probePdb,
        $probeConfig
    ) -Force -ErrorAction SilentlyContinue
    Copy-Item -LiteralPath $probeTemplate -Destination $probeSource

    & $csc /nologo /codepage:65001 /target:exe /platform:x64 `
        /main:LumaDeckApp.ProductShellRuntimeProbe /out:$probeExe `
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
        (Join-Path $root "Program.cs") `
        (Join-Path $root "AppCommands.cs") `
        (Join-Path $root "ProductShellWindow.cs") `
        (Join-Path $root "BrightnessControlState.cs") `
        (Join-Path $root "DisplaysPage.cs") `
        (Join-Path $root "QuickBrightnessPage.cs") `
        (Join-Path $root "QuickValueEditor.cs") `
        (Join-Path $root "TrayController.cs") `
        (Join-Path $root "TrayFlyout.cs") `
        (Join-Path $root "TrayFlyoutRows.cs") `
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
        (Join-Path $root "WindowChromeService.cs") `
        (Join-Path $root "Theme.cs") `
        (Join-Path $root "UiMotion.cs") `
        (Join-Path $root "BackdropService.cs") `
        (Join-Path $root "Services.cs") `
        (Join-Path $root "Icons.cs") `
        $probeSource

    if ($LASTEXITCODE -ne 0) {
        Write-Host "FAIL product shell runtime probe did not compile."
        $probeExitCode = $LASTEXITCODE
    }
    else {
        & $probeExe
        $probeExitCode = $LASTEXITCODE
    }
}
finally {
    Remove-Item -LiteralPath @(
        $probeSource,
        $probeExe,
        $probePdb,
        $probeConfig
    ) -Force -ErrorAction SilentlyContinue
}

if ((Test-Path -LiteralPath $probeSource) -or
    (Test-Path -LiteralPath $probeExe) -or
    (Test-Path -LiteralPath $probePdb) -or
    (Test-Path -LiteralPath $probeConfig)) {
    Write-Host "FAIL product shell runtime probe fixtures were not cleaned up."
    exit 1
}

exit $probeExitCode

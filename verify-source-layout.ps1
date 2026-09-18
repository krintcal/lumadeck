param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$commandsPath = Join-Path $root "AppCommands.cs"
$trayControllerPath = Join-Path $root "TrayController.cs"
$trayMenuPath = Join-Path $root "TrayMenu.cs"
$trayFlyoutPath = Join-Path $root "TrayFlyout.cs"
$trayFlyoutRowsPath = Join-Path $root "TrayFlyoutRows.cs"
$projectPath = Join-Path $root "LumaDeck.csproj"
$buildPath = Join-Path $root "build-exe.cmd"
$releasePath = Join-Path $root "verify-release.ps1"

$failures = New-Object System.Collections.Generic.List[string]
$productionPaths = @(
    (Join-Path $root "Program.cs"),
    $trayControllerPath,
    $trayFlyoutPath,
    $trayFlyoutRowsPath
)

foreach ($path in @($commandsPath, $trayControllerPath, $trayFlyoutPath, $trayFlyoutRowsPath, $projectPath, $buildPath, $releasePath)) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        $failures.Add("Required source is missing: $(Split-Path -Leaf $path)")
    }
}

if (Test-Path -LiteralPath $trayMenuPath) {
    $failures.Add("TrayMenu.cs must be retired after the WPF command menu replaces it.")
}

if (Test-Path -LiteralPath $commandsPath) {
    $commands = Get-Content -LiteralPath $commandsPath -Raw
    foreach ($typeName in @("ProductPage", "AppCommandId", "IProductNavigator", "IDisplayRefreshTarget", "AppCommand", "AppCommandRegistry")) {
        if ($commands -notmatch "(class|interface|enum)\s+$typeName") {
            $failures.Add("AppCommands.cs must define $typeName.")
        }
    }
}

if (Test-Path -LiteralPath $trayFlyoutPath) {
    $trayFlyout = Get-Content -LiteralPath $trayFlyoutPath -Raw
    foreach ($typeName in @("TrayFlyoutWindow", "WinTheme")) {
        if ($trayFlyout -notmatch "class\s+$typeName") {
            $failures.Add("TrayFlyout.cs must contain $typeName.")
        }
    }

    if ($trayFlyout -match 'class\s+BrightnessRow') {
        $failures.Add("TrayFlyout.cs must not define BrightnessRow after row extraction.")
    }
}

if (Test-Path -LiteralPath $trayFlyoutRowsPath) {
    $trayFlyoutRows = Get-Content -LiteralPath $trayFlyoutRowsPath -Raw
    if ($trayFlyoutRows -notmatch 'class\s+BrightnessRow') {
        $failures.Add("TrayFlyoutRows.cs must contain BrightnessRow.")
    }
}

if (Test-Path -LiteralPath $projectPath) {
    $project = Get-Content -LiteralPath $projectPath -Raw
    if ($project -notmatch '<Compile Include="AppCommands\.cs"\s*/>') {
        $failures.Add("LumaDeck.csproj must compile AppCommands.cs.")
    }
    if ($project -match 'TrayMenu\.cs') {
        $failures.Add("LumaDeck.csproj must not compile TrayMenu.cs.")
    }
}

if (Test-Path -LiteralPath $buildPath) {
    $build = Get-Content -LiteralPath $buildPath -Raw
    if ($build -notmatch 'AppCommands\.cs') {
        $failures.Add("build-exe.cmd must compile AppCommands.cs.")
    }
    if ($build -match 'TrayMenu\.cs') {
        $failures.Add("build-exe.cmd must not compile TrayMenu.cs.")
    }
    if ($build -notmatch 'TrayFlyout\.cs' -or $build -notmatch 'TrayFlyoutRows\.cs') {
        $failures.Add("build-exe.cmd must retain both WPF tray flyout source files.")
    }
}

foreach ($path in $productionPaths) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        continue
    }

    $source = Get-Content -LiteralPath $path -Raw
    foreach ($pattern in @(
        'ContextMenuStrip',
        'TrayMenuRenderer',
        'TrayMenuPalette',
        'TrayMenuColorTable',
        'ApplyNativeTrayMenuTheme',
        'ApplyRoundedMenuRegion'
    )) {
        if ($source -match $pattern) {
            $failures.Add("$(Split-Path -Leaf $path) retains prohibited native tray menu code: $pattern")
        }
    }
}

$release = if (Test-Path -LiteralPath $releasePath) {
    Get-Content -LiteralPath $releasePath -Raw
}
else {
    ""
}
foreach ($probe in @(
    "verify-source-layout.ps1",
    "verify-tray-command-routing.ps1",
    "verify-app-command-registry.ps1",
    "verify-tray-toggle-lifecycle.ps1",
    "verify-tray-behavior.ps1",
    "verify-tray-menu-rendering.ps1",
    "verify-tray-menu-invocation.ps1"
)) {
    if ($release -notmatch [regex]::Escape($probe)) {
        $failures.Add("verify-release.ps1 must include $probe.")
    }
}

if ($failures.Count -gt 0) {
    Write-Host "FAIL source layout verification failed:"
    foreach ($failure in $failures) {
        Write-Host " - $failure"
    }
    exit 1
}

Write-Host "PASS source layout uses AppCommands and the WPF tray flyout without native tray menu production code."

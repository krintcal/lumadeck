param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$solution = Join-Path $root "LumaDeck.sln"
$project = Join-Path $root "LumaDeck.csproj"
$batchBuild = Join-Path $root "build-exe.cmd"
$output = Join-Path $root "artifacts\Release"
$exe = Join-Path $output "LumaDeck.exe"

$msbuild = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\MSBuild.exe"
if (-not (Test-Path -LiteralPath $msbuild)) {
    $msbuild = "C:\Windows\Microsoft.NET\Framework\v4.0.30319\MSBuild.exe"
}

if (-not (Test-Path -LiteralPath $msbuild -PathType Leaf)) {
    Write-Host "FAIL system MSBuild was not found."
    exit 1
}

if (-not (Test-Path -LiteralPath $solution -PathType Leaf) -or
    -not (Test-Path -LiteralPath $project -PathType Leaf) -or
    -not (Test-Path -LiteralPath $batchBuild -PathType Leaf)) {
    Write-Host "FAIL LumaDeck.sln, LumaDeck.csproj, and build-exe.cmd are required for reproducible builds."
    exit 1
}

$projectText = Get-Content -LiteralPath $project -Raw
$batchBuildText = Get-Content -LiteralPath $batchBuild -Raw
$registrationFailures =
    New-Object System.Collections.Generic.List[string]
if ($projectText -notmatch '<Compile\s+Include="QuickValueEditor\.cs"\s*/>') {
    $registrationFailures.Add(
        "LumaDeck.csproj must compile QuickValueEditor.cs.")
}
if ($batchBuildText -notmatch '"%~dp0QuickValueEditor\.cs"') {
    $registrationFailures.Add(
        "build-exe.cmd must compile QuickValueEditor.cs.")
}
if ($projectText -notmatch '<Compile\s+Include="MccsCapabilitiesParser\.cs"\s*/>') {
    $registrationFailures.Add(
        "LumaDeck.csproj must compile MccsCapabilitiesParser.cs.")
}
if ($batchBuildText -notmatch '"%~dp0MccsCapabilitiesParser\.cs"') {
    $registrationFailures.Add(
        "build-exe.cmd must compile MccsCapabilitiesParser.cs.")
}
if ($projectText -notmatch '<Compile\s+Include="MonitorDiscoveryCoordinator\.cs"\s*/>') {
    $registrationFailures.Add(
        "LumaDeck.csproj must compile MonitorDiscoveryCoordinator.cs.")
}
if ($batchBuildText -notmatch '"%~dp0MonitorDiscoveryCoordinator\.cs"') {
    $registrationFailures.Add(
        "build-exe.cmd must compile MonitorDiscoveryCoordinator.cs.")
}
if ($projectText -notmatch '<Compile\s+Include="MonitorAdvancedCapabilitiesService\.cs"\s*/>') {
    $registrationFailures.Add(
        "LumaDeck.csproj must compile MonitorAdvancedCapabilitiesService.cs.")
}
if ($batchBuildText -notmatch '"%~dp0MonitorAdvancedCapabilitiesService\.cs"') {
    $registrationFailures.Add(
        "build-exe.cmd must compile MonitorAdvancedCapabilitiesService.cs.")
}
if ($projectText -notmatch '<Compile\s+Include="BrightnessControlState\.cs"\s*/>') {
    $registrationFailures.Add(
        "LumaDeck.csproj must compile BrightnessControlState.cs.")
}
if ($batchBuildText -notmatch '"%~dp0BrightnessControlState\.cs"') {
    $registrationFailures.Add(
        "build-exe.cmd must compile BrightnessControlState.cs.")
}
if ($projectText -notmatch '<Compile\s+Include="WindowChromeService\.cs"\s*/>') {
    $registrationFailures.Add(
        "LumaDeck.csproj must compile WindowChromeService.cs.")
}
if ($batchBuildText -notmatch '"%~dp0WindowChromeService\.cs"') {
    $registrationFailures.Add(
        "build-exe.cmd must compile WindowChromeService.cs.")
}
if ($registrationFailures.Count -gt 0) {
    Write-Host "FAIL MCCS parser build registration is incomplete:"
    foreach ($failure in $registrationFailures) {
        Write-Host " - $failure"
    }
    exit 1
}

New-Item -ItemType Directory -Path $output -Force | Out-Null
$buildOutput = @(& $msbuild $solution /nologo /verbosity:minimal /target:Rebuild /property:Configuration=Release /property:Platform=x64 /property:OutputPath="$output\" 2>&1)
$buildExitCode = $LASTEXITCODE
$buildOutput | ForEach-Object { Write-Host $_ }
if ($buildExitCode -ne 0) {
    Write-Host "FAIL MSBuild release compilation failed."
    exit $buildExitCode
}

if (($buildOutput -join [Environment]::NewLine) -match 'MSB3644') {
    Write-Host "FAIL MSBuild fell back to GAC assemblies because the declared targeting pack is unavailable."
    exit 1
}

if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) {
    Write-Host "FAIL MSBuild did not produce artifacts\Release\LumaDeck.exe."
    exit 1
}

$versionOutput = & $exe --version
if ($LASTEXITCODE -ne 0 -or $versionOutput -notmatch '^LumaDeck\s+\d+\.\d+\.\d+$') {
    Write-Host "FAIL MSBuild executable did not run the version support command."
    exit 1
}

$assembly = [Reflection.Assembly]::LoadFrom($exe)
$resourceNames = @($assembly.GetManifestResourceNames())
foreach ($resource in @(
    "LumaDeckApp.assets.lumen-tray.ico",
    "LumaDeckApp.assets.lumen-tray-writing.ico",
    "LumaDeckApp.assets.lumen-tray-unavailable.ico"
)) {
    if ($resource -notin $resourceNames) {
        Write-Host "FAIL MSBuild executable does not embed $resource."
        exit 1
    }
}

$iconsType = $assembly.GetType("LumaDeckApp.AppIcons", $true)
$flags = [Reflection.BindingFlags]::NonPublic -bor [Reflection.BindingFlags]::Static
$windowIcon = $iconsType.GetMethod("LoadWindowIcon", $flags).Invoke($null, @())
if ($null -eq $windowIcon) {
    Write-Host "FAIL AppIcons cannot load the embedded icon when no runtime asset is beside PowerShell."
    exit 1
}
if ($windowIcon.PixelWidth -ne 256 -or $windowIcon.PixelHeight -ne 256) {
    Write-Host "FAIL AppIcons must select the maximum-quality WPF window icon frame."
    exit 1
}

Add-Type -AssemblyName System.Drawing
$trayStateType = $assembly.GetType("LumaDeckApp.TrayIconState", $true)
$trayIconMethod = $iconsType.GetMethods($flags) |
    Where-Object {
        $_.Name -eq "LoadTrayIcon" -and
        $_.GetParameters().Count -eq 2
    } |
    Select-Object -First 1
if ($null -eq $trayIconMethod) {
    Write-Host "FAIL AppIcons lacks explicit-size tray icon loading."
    exit 1
}
foreach ($state in [Enum]::GetValues($trayStateType)) {
    foreach ($size in @(16, 20, 24, 32, 48, 64, 128, 256)) {
        $icon = $trayIconMethod.Invoke($null, @($state, $size))
        try {
            if ($null -eq $icon -or $icon.Handle -eq [IntPtr]::Zero) {
                Write-Host "FAIL release resource $state $size did not produce an HICON."
                exit 1
            }
            $clone = $icon.Clone()
        }
        finally {
            if ($null -ne $icon) { $icon.Dispose() }
        }
        try {
            $bitmap = $clone.ToBitmap()
            try {
                if ($bitmap.Width -ne $size -or
                    $bitmap.Height -ne $size) {
                    Write-Host "FAIL release resource $state $size changed dimensions through System.Drawing."
                    exit 1
                }
            }
            finally {
                $bitmap.Dispose()
            }
        }
        finally {
            $clone.Dispose()
        }
    }
}

$versionInfo = (Get-Item -LiteralPath $exe).VersionInfo
if ($versionInfo.ProductName -ne "LumaDeck" -or $versionInfo.ProductVersion -notmatch '^1\.0\.0(\.0)?$') {
    Write-Host "FAIL MSBuild executable is missing stable product/version metadata."
    exit 1
}

for ($i = 0; $i -lt 8; $i++) {
    if (@(Get-Process -Name LumaDeck -ErrorAction SilentlyContinue).Count -eq 0) {
        break
    }

    Start-Sleep -Milliseconds 250
}

if (@(Get-Process -Name LumaDeck -ErrorAction SilentlyContinue).Count -ne 0) {
    Write-Host "FAIL build verification left a LumaDeck process running."
    exit 1
}

Write-Host "PASS system MSBuild produced a runnable release layout with 24 verified named icon frames."

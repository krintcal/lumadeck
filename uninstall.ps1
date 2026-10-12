param(
    [string]$InstallDir = (Join-Path $env:LOCALAPPDATA 'LumaDeck\app'),
    [string]$SettingsDir = (Join-Path $env:LOCALAPPDATA 'LumaDeck'),
    [string]$RegistryRoot = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run',
    [switch]$PurgeSettings
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Resolve-UninstallPath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path) -or -not [IO.Path]::IsPathRooted($Path)) { throw 'Use an absolute filesystem path.' }
    $resolved = [IO.Path]::GetFullPath($Path).TrimEnd('\')
    $protected = @([IO.Path]::GetPathRoot($resolved).TrimEnd('\'), $env:USERPROFILE, $env:LOCALAPPDATA, $env:APPDATA, $env:WINDIR, $env:ProgramFiles, ${env:ProgramFiles(x86)}, [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('MyDocuments'))
    if ($resolved -in $protected -or $PSScriptRoot -eq $resolved -or $PSScriptRoot.StartsWith($resolved + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Refusing to remove a broad system, user or source directory.' }
    foreach ($systemPath in @($env:WINDIR, $env:ProgramFiles, ${env:ProgramFiles(x86)})) {
        if ($systemPath -and $resolved.StartsWith($systemPath.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Per-user uninstall cannot remove a path requiring elevation.' }
    }
    $cursor = $resolved
    while ($cursor) {
        if (Test-Path -LiteralPath $cursor) {
            if ((Get-Item -LiteralPath $cursor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw ('Reparse points are not supported: ' + $cursor) }
        }
        $cursor = Split-Path -Parent $cursor
    }
    if (Test-Path -LiteralPath $resolved -PathType Container) {
        foreach ($item in @(Get-ChildItem -LiteralPath $resolved -Recurse -Force)) {
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Refusing to remove or preserve a tree containing reparse points.' }
        }
    }
    return $resolved
}

try {
    $InstallDir = Resolve-UninstallPath $InstallDir
    $SettingsDir = Resolve-UninstallPath $SettingsDir
    $retentionPath = Resolve-UninstallPath (Join-Path $SettingsDir 'runtime\settings')
    if ($retentionPath -eq $InstallDir -or $retentionPath.StartsWith($InstallDir + '\', [StringComparison]::OrdinalIgnoreCase) -or $InstallDir.StartsWith($retentionPath + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Installation and retained settings directories must not overlap.' }
    if ($SettingsDir -eq $InstallDir -or $SettingsDir.StartsWith($InstallDir + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'SettingsDir must be outside the installation directory.' }
    if ($RegistryRoot -notmatch '^HKCU:\\Software\\.+') { throw 'RegistryRoot must be an explicit HKCU:\Software subkey.' }
    $RegistryRoot = $RegistryRoot.TrimEnd('\')
    if (Test-Path -LiteralPath $InstallDir) {
        $manifestPath = Join-Path $InstallDir 'install.json'
        if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { throw 'Refusing to delete an unmarked installation directory without install.json.' }
        $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
        if ($manifest.installDir -ne $InstallDir) { throw 'install.json does not match the requested installation directory.' }
    }
    $targetExe = Join-Path $InstallDir 'LumaDeck.exe'
    foreach ($process in @(Get-Process LumaDeck -ErrorAction SilentlyContinue)) {
        if ($process.Path -ne $targetExe) { continue }
        Write-Host ('Requesting CloseMainWindow for LumaDeck PID ' + $process.Id)
        $process.CloseMainWindow() | Out-Null
        if (-not $process.WaitForExit(5000)) {
            Write-Host ('Graceful shutdown timed out; stopping PID ' + $process.Id)
            Stop-Process -Id $process.Id -Force
            if (-not $process.WaitForExit(5000)) { throw 'Installed process did not exit after termination.' }
        }
    }
    $nativeSettings = Join-Path $InstallDir 'runtime\settings'
    if (-not $PurgeSettings -and (Test-Path -LiteralPath $nativeSettings -PathType Container)) {
        $retainedSettings = Resolve-UninstallPath (Join-Path $SettingsDir 'runtime\settings')
        New-Item -ItemType Directory -Path $retainedSettings -Force | Out-Null
        foreach ($file in @(Get-ChildItem -LiteralPath $nativeSettings -Recurse -Force -File)) {
            $relative = $file.FullName.Substring($nativeSettings.Length).TrimStart('\')
            $destination = Join-Path $retainedSettings $relative
            New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force | Out-Null
            Copy-Item -LiteralPath $file.FullName -Destination $destination -Force
            if ((Get-FileHash -LiteralPath $destination).Hash -ne (Get-FileHash -LiteralPath $file.FullName).Hash) { throw 'Retained settings failed SHA256 verification; installation has not been removed.' }
        }
        Write-Host ('Preserved native settings: ' + $retainedSettings)
    }
    if (Test-Path -LiteralPath $RegistryRoot) {
        $properties = Get-ItemProperty -LiteralPath $RegistryRoot
        if ($null -ne $properties.PSObject.Properties['LumaDeck']) { Remove-ItemProperty -LiteralPath $RegistryRoot -Name 'LumaDeck' }
    }
    # Both absolute removal targets and their trees were validated above.
    if (Test-Path -LiteralPath $InstallDir) {
        Remove-Item -LiteralPath $InstallDir -Recurse -Force
        Write-Host ('Removed installation: ' + $InstallDir)
    }
    else { Write-Host ('Installation already absent: ' + $InstallDir) }
    if ($PurgeSettings -and (Test-Path -LiteralPath $SettingsDir)) {
        Remove-Item -LiteralPath $SettingsDir -Recurse -Force
        Write-Host ('Purged settings directory: ' + $SettingsDir)
    }
    $startupPresent = $false
    if (Test-Path -LiteralPath $RegistryRoot) { $startupPresent = $null -ne (Get-ItemProperty -LiteralPath $RegistryRoot).PSObject.Properties['LumaDeck'] }
    $installPresent = Test-Path -LiteralPath $InstallDir
    $settingsPresent = Test-Path -LiteralPath $SettingsDir
    Write-Host 'Remaining items:'
    Write-Host ('  Startup value exists: ' + $startupPresent + ' (' + $RegistryRoot + '\LumaDeck)')
    Write-Host ('  Installation directory exists: ' + $installPresent + ' (' + $InstallDir + ')')
    Write-Host ('  Settings directory retained: ' + $settingsPresent + ' (' + $SettingsDir + ')')
    if ($startupPresent -or $installPresent -or ($PurgeSettings -and $settingsPresent)) { throw 'Uninstall left an item that should have been removed.' }
    Write-Host 'PASS uninstall completed.'
    exit 0
}
catch {
    Write-Host ('FAIL uninstall: ' + $_.Exception.Message)
    Write-Host 'Use a user-writable managed installation path; no elevation is requested. Settings are preserved unless -PurgeSettings is explicit.'
    exit 1
}

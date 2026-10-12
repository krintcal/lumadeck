param(
    [string]$InstallDir = (Join-Path $env:LOCALAPPDATA 'LumaDeck\app'),
    [string]$SourceDir = $PSScriptRoot,
    [string]$SettingsDir = (Join-Path $env:LOCALAPPDATA 'LumaDeck'),
    [string]$RegistryRoot = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run',
    [switch]$NoStartup
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$stage = $null
$backup = $null
$swapped = $false
$registryTouched = $false
$registryExisted = $false
$previousStartup = $null
$hadStartup = $false
$result = 1

function Resolve-LifecyclePath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path) -or -not [IO.Path]::IsPathRooted($Path)) { throw 'Use an absolute filesystem path.' }
    $resolved = [IO.Path]::GetFullPath($Path).TrimEnd('\')
    if ($resolved -eq [IO.Path]::GetPathRoot($resolved).TrimEnd('\')) { throw 'A filesystem root is not an installation or settings directory.' }
    $cursor = $resolved
    while ($cursor) {
        if (Test-Path -LiteralPath $cursor) {
            if ((Get-Item -LiteralPath $cursor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw ('Reparse points are not supported: ' + $cursor) }
        }
        $cursor = Split-Path -Parent $cursor
    }
    return $resolved
}

function Remove-TransactionDirectory {
    param([string]$Path)
    $resolved = [IO.Path]::GetFullPath($Path)
    $parentPrefix = (Split-Path -Parent $InstallDir).TrimEnd('\') + '\'
    if (-not $resolved.StartsWith($parentPrefix, [StringComparison]::OrdinalIgnoreCase) -or (Split-Path $resolved -Leaf) -notlike '.LumaDeck-*') { throw 'Unsafe transaction cleanup path.' }
    if (Test-Path -LiteralPath $resolved) { Remove-Item -LiteralPath $resolved -Recurse -Force }
}

try {
    $InstallDir = Resolve-LifecyclePath $InstallDir
    $SourceDir = Resolve-LifecyclePath $SourceDir
    $SettingsDir = Resolve-LifecyclePath $SettingsDir
    $retentionPath = Resolve-LifecyclePath (Join-Path $SettingsDir 'runtime\settings')
    if ($retentionPath -eq $InstallDir -or $retentionPath.StartsWith($InstallDir + '\', [StringComparison]::OrdinalIgnoreCase) -or $InstallDir.StartsWith($retentionPath + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Installation and retained settings directories must not overlap.' }
    foreach ($protected in @($env:WINDIR, $env:ProgramFiles, ${env:ProgramFiles(x86)})) {
        if ($protected -and ($InstallDir -eq $protected -or $InstallDir.StartsWith($protected.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase))) { throw 'This is a per-user installer. Choose a user-writable directory; paths requiring elevation are not supported.' }
    }
    if ($SourceDir -eq $InstallDir -or $SourceDir.StartsWith($InstallDir + '\', [StringComparison]::OrdinalIgnoreCase) -or $SettingsDir -eq $InstallDir -or $SettingsDir.StartsWith($InstallDir + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Installation must not contain the release source or settings root.' }
    if ($RegistryRoot -notmatch '^HKCU:\\Software\\.+') { throw 'RegistryRoot must be an explicit HKCU:\Software subkey; no administrator access is supported.' }
    $RegistryRoot = $RegistryRoot.TrimEnd('\')
    $sourceExe = Join-Path $SourceDir 'LumaDeck.exe'
    if (-not (Test-Path -LiteralPath $sourceExe -PathType Leaf)) { throw 'LumaDeck.exe is missing. Build or extract the release before installing.' }
    $version = [Diagnostics.FileVersionInfo]::GetVersionInfo($sourceExe).ProductVersion
    if ([string]::IsNullOrWhiteSpace($version)) { throw 'Release executable has no product version.' }
    $installedAtUtc = [DateTime]::UtcNow.ToString('o')
    $manifestPath = Join-Path $InstallDir 'install.json'
    if (Test-Path -LiteralPath $InstallDir) {
        if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { throw 'Existing installation directory has no install.json. Choose an empty new path; existing files will not be overwritten.' }
        $previous = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
        if ($previous.installDir -ne $InstallDir) { throw 'Existing install.json belongs to another installation path.' }
        [DateTime]::Parse($previous.installedAtUtc) | Out-Null
        $installedAtUtc = $previous.installedAtUtc
        foreach ($item in @(Get-ChildItem -LiteralPath $InstallDir -Recurse -Force)) {
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Installation contains a reparse point; refusing to copy or replace it.' }
        }
    }
    $targetExe = Join-Path $InstallDir 'LumaDeck.exe'
    foreach ($process in @(Get-Process LumaDeck -ErrorAction SilentlyContinue)) {
        if ($process.Path -eq $targetExe) { throw 'Installed LumaDeck is running. Exit it before upgrading, then run install.ps1 again.' }
    }
    # Explicit payload selection excludes runtime, artifacts, scripts and sources.
    $payload = @((Get-Item -LiteralPath $sourceExe))
    $config = Join-Path $SourceDir 'LumaDeck.exe.config'
    if (Test-Path -LiteralPath $config -PathType Leaf) { $payload += Get-Item -LiteralPath $config }
    $payload += @(Get-ChildItem -LiteralPath $SourceDir -Filter '*.dll' -File)
    $parent = Split-Path -Parent $InstallDir
    New-Item -ItemType Directory -Path $parent -Force | Out-Null
    $stage = Join-Path $parent ('.LumaDeck-stage-' + [Guid]::NewGuid().ToString('N'))
    $backup = Join-Path $parent ('.LumaDeck-backup-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $stage | Out-Null
    $hashes = [ordered]@{}
    foreach ($file in $payload) {
        if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Release payload must not contain reparse points.' }
        Copy-Item -LiteralPath $file.FullName -Destination (Join-Path $stage $file.Name)
        $hashes[$file.Name] = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
        if ((Get-FileHash -LiteralPath (Join-Path $stage $file.Name)).Hash -ne $hashes[$file.Name]) { throw ('Payload copy hash mismatch: ' + $file.Name) }
    }
    # Preserve installed runtime data on upgrades; never copy source runtime data.
    $existingRuntime = Join-Path $InstallDir 'runtime'
    if (Test-Path -LiteralPath $existingRuntime -PathType Container) {
        Copy-Item -LiteralPath $existingRuntime -Destination (Join-Path $stage 'runtime') -Recurse
    }
    $retainedSettings = Resolve-LifecyclePath (Join-Path $SettingsDir 'runtime\settings')
    if ((Test-Path -LiteralPath $retainedSettings -PathType Container) -and -not (Test-Path -LiteralPath (Join-Path $stage 'runtime\settings'))) {
        foreach ($item in @(Get-ChildItem -LiteralPath $retainedSettings -Recurse -Force)) {
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Retained settings contain a reparse point.' }
        }
        New-Item -ItemType Directory -Path (Join-Path $stage 'runtime') -Force | Out-Null
        Copy-Item -LiteralPath $retainedSettings -Destination (Join-Path $stage 'runtime\settings') -Recurse
    }
    $manifest = [ordered]@{ version = $version; installDir = $InstallDir; installedAtUtc = $installedAtUtc; startup = (-not $NoStartup.IsPresent); sha256 = $hashes }
    [IO.File]::WriteAllText((Join-Path $stage 'install.json'), ($manifest | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding($true)))
    $registryExisted = Test-Path -LiteralPath $RegistryRoot
    if ($registryExisted) {
        $properties = Get-ItemProperty -LiteralPath $RegistryRoot
        $hadStartup = $null -ne $properties.PSObject.Properties['LumaDeck']
        if ($hadStartup) { $previousStartup = $properties.LumaDeck }
    }
    if (Test-Path -LiteralPath $InstallDir) { Move-Item -LiteralPath $InstallDir -Destination $backup }
    try { Move-Item -LiteralPath $stage -Destination $InstallDir; $swapped = $true }
    catch {
        if (Test-Path -LiteralPath $backup) { Move-Item -LiteralPath $backup -Destination $InstallDir }
        throw
    }
    $registryTouched = $true
    if ($NoStartup) {
        if ($hadStartup) { Remove-ItemProperty -LiteralPath $RegistryRoot -Name 'LumaDeck' }
    }
    else {
        New-Item -Path $RegistryRoot -Force | Out-Null
        New-ItemProperty -LiteralPath $RegistryRoot -Name 'LumaDeck' -Value ('"' + $targetExe + '"') -PropertyType String -Force | Out-Null
    }
    Write-Host ('PASS installed LumaDeck ' + $version + ' to ' + $InstallDir)
    Write-Host ('Startup: ' + (-not $NoStartup.IsPresent) + ' (' + $RegistryRoot + '\LumaDeck)')
    Write-Host ('Manifest: ' + $manifestPath)
    Write-Host ('First installed UTC: ' + $installedAtUtc)
    foreach ($name in $hashes.Keys) { Write-Host ('SHA256 ' + $name + ' ' + $hashes[$name]) }
    $result = 0
}
catch {
    Write-Host ('FAIL install: ' + $_.Exception.Message)
    Write-Host 'Use a user-writable path; this installer never requests elevation.'
    try {
        if ($registryTouched) {
            if ($hadStartup) { New-ItemProperty -LiteralPath $RegistryRoot -Name 'LumaDeck' -Value $previousStartup -PropertyType String -Force | Out-Null }
            elseif (Test-Path -LiteralPath $RegistryRoot) { Remove-ItemProperty -LiteralPath $RegistryRoot -Name 'LumaDeck' -ErrorAction SilentlyContinue }
            if (-not $registryExisted -and (Test-Path -LiteralPath $RegistryRoot)) {
                $key = Get-Item -LiteralPath $RegistryRoot
                if ($key.ValueCount -eq 0 -and $key.SubKeyCount -eq 0) { Remove-Item -LiteralPath $RegistryRoot }
            }
        }
        if ($swapped) {
            # InstallDir was resolved and validated before any mutation.
            if (Test-Path -LiteralPath $InstallDir) { Remove-Item -LiteralPath $InstallDir -Recurse -Force }
            if (Test-Path -LiteralPath $backup) { Move-Item -LiteralPath $backup -Destination $InstallDir }
        }
        Write-Host 'Rollback completed.'
    }
    catch { Write-Host ('FAIL rollback: ' + $_.Exception.Message + '. Preserve the backup and repair manually.'); $backup = $null }
}
finally {
    try {
        if ($stage) { Remove-TransactionDirectory $stage }
        if ($result -eq 0 -and $backup) { Remove-TransactionDirectory $backup }
    }
    catch { Write-Host ('FAIL transaction cleanup: ' + $_.Exception.Message); $result = 1 }
}
exit $result

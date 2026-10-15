param(
    [string]$InstallDir = (Join-Path $env:LOCALAPPDATA 'LumaDeck\app'),
    [string]$SourceDir = $PSScriptRoot,
    [string]$SettingsDir = (Join-Path $env:LOCALAPPDATA 'LumaDeck'),
    [string]$RegistryRoot = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run',
    [switch]$NoStartup,
    [string]$Version,
    [switch]$Rollback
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
$requestedVersion = $Version
$restoreManifest = $null
$previous = $null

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

function Get-ReleaseVersion {
    param([string]$Value)
    if ($Value -notmatch '^\d+\.\d+(\.\d+){0,2}$') { throw 'Version must contain two to four numeric components.' }
    $parsed = [Version]::Parse($Value)
    return New-Object Version($parsed.Major, $parsed.Minor, [Math]::Max(0, $parsed.Build), [Math]::Max(0, $parsed.Revision))
}

function Get-ManagedPayload {
    param($Manifest, [string]$Directory)
    if ($Manifest.installDir -ne $InstallDir) { throw 'Backup manifest belongs to another installation path.' }
    $names = @($Manifest.sha256.PSObject.Properties | ForEach-Object { $_.Name })
    if ($names -notcontains 'LumaDeck.exe') { throw 'Manifest has no executable hash.' }
    foreach ($name in $names) {
        if ($name -notmatch '^(LumaDeck\.exe(\.config)?|[^\\/:*?"<>|]+\.dll)$' -or $name -in @('.', '..')) { throw 'Unsafe manifest payload name.' }
        $file = Resolve-LifecyclePath (Join-Path $Directory $name)
        if (-not (Test-Path -LiteralPath $file -PathType Leaf) -or (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $Manifest.sha256.$name) { throw ('Managed payload failed SHA256 verification: ' + $name) }
        Get-Item -LiteralPath $file
    }
}

try {
    if ($Rollback -and $PSBoundParameters.ContainsKey('Version')) { throw 'Rollback and Version cannot be used together.' }
    if ($PSBoundParameters.ContainsKey('Version')) { Get-ReleaseVersion $requestedVersion | Out-Null }
    $InstallDir = Resolve-LifecyclePath $InstallDir
    $SourceDir = Resolve-LifecyclePath $SourceDir
    $SettingsDir = Resolve-LifecyclePath $SettingsDir
    foreach ($path in @($InstallDir, $SettingsDir)) {
        if ($path -in @($env:USERPROFILE, $env:LOCALAPPDATA, $env:APPDATA, [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('MyDocuments')) -or $PSScriptRoot -eq $path -or $PSScriptRoot.StartsWith($path + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Refusing a broad user or source directory.' }
        foreach ($systemPath in @($env:WINDIR, $env:ProgramFiles, ${env:ProgramFiles(x86)})) {
            if ($systemPath -and ($path -eq $systemPath -or $path.StartsWith($systemPath.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase))) { throw 'Per-user installation cannot use a path requiring elevation.' }
        }
    }
    $retentionPath = Resolve-LifecyclePath (Join-Path $SettingsDir 'runtime\settings')
    if ($retentionPath -eq $InstallDir -or $retentionPath.StartsWith($InstallDir + '\', [StringComparison]::OrdinalIgnoreCase) -or $InstallDir.StartsWith($retentionPath + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Installation and retained settings directories must not overlap.' }
    foreach ($protected in @($env:WINDIR, $env:ProgramFiles, ${env:ProgramFiles(x86)})) {
        if ($protected -and ($InstallDir -eq $protected -or $InstallDir.StartsWith($protected.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase))) { throw 'This is a per-user installer. Choose a user-writable directory; paths requiring elevation are not supported.' }
    }
    if ($SourceDir -eq $InstallDir -or $SourceDir.StartsWith($InstallDir + '\', [StringComparison]::OrdinalIgnoreCase) -or $SettingsDir -eq $InstallDir -or $SettingsDir.StartsWith($InstallDir + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Installation must not contain the release source or settings root.' }
    if ($RegistryRoot -notmatch '^HKCU:\\Software\\.+') { throw 'RegistryRoot must be an explicit HKCU:\Software subkey; no administrator access is supported.' }
    $RegistryRoot = $RegistryRoot.TrimEnd('\')
    $sourceExe = Join-Path $SourceDir 'LumaDeck.exe'
    if (-not $Rollback) {
        if (-not (Test-Path -LiteralPath $sourceExe -PathType Leaf)) { throw 'LumaDeck.exe is missing. Build or extract the release before installing.' }
        $version = [Diagnostics.FileVersionInfo]::GetVersionInfo($sourceExe).ProductVersion
        if ($PSBoundParameters.ContainsKey('Version')) { $version = $requestedVersion }
        Get-ReleaseVersion $version | Out-Null
    }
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
    $history = @()
    if ($previous) {
        $history = @(Get-ChildItem -LiteralPath $InstallDir -Filter 'install.json.bak-*' -Force | Sort-Object Name -Descending)
        foreach ($entry in $history) {
            if ($entry.PSIsContainer -or $entry.Name -notmatch '^install\.json\.bak-\d{8}T\d{13}Z$') { throw 'Unexpected rollback backup name.' }
            Resolve-LifecyclePath $entry.FullName | Out-Null
        }
    }
    if ($Rollback) {
        if ($history.Count -eq 0) { throw 'No rollback backup is available.' }
        $restoreManifest = $history[0]
        $restore = Get-Content -LiteralPath $restoreManifest.FullName -Raw | ConvertFrom-Json
        $restoreDirectory = Resolve-LifecyclePath (Join-Path $InstallDir ('.LumaDeck-restore-' + $restoreManifest.Name.Substring('install.json.bak-'.Length)))
        $payload = @(Get-ManagedPayload $restore $restoreDirectory)
        $version = $restore.version
        $startup = [bool]$restore.startup
    }
    else {
        $startup = -not $NoStartup.IsPresent
        if ($previous -and (Get-ReleaseVersion $version) -lt (Get-ReleaseVersion $previous.version)) { Write-Host ('WARN downgrade ' + $previous.version + ' -> ' + $version) }
        # Explicit payload selection excludes source runtime, artifacts and scripts.
        $payload = @((Get-Item -LiteralPath $sourceExe))
        $config = Join-Path $SourceDir 'LumaDeck.exe.config'
        if (Test-Path -LiteralPath $config -PathType Leaf) { $payload += Get-Item -LiteralPath $config }
        $payload += @(Get-ChildItem -LiteralPath $SourceDir -Filter '*.dll' -File)
    }
    $targetExe = Join-Path $InstallDir 'LumaDeck.exe'
    foreach ($process in @(Get-Process LumaDeck -ErrorAction SilentlyContinue)) {
        if ($process.Path -eq $targetExe) { throw 'Installed LumaDeck is running. Exit it before upgrading, then run install.ps1 again.' }
    }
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
    # Keep history inside the managed installation so uninstall removes it as well.
    foreach ($entry in $history) {
        if ($Rollback -and $entry.FullName -eq $restoreManifest.FullName) { continue }
        $suffix = $entry.Name.Substring('install.json.bak-'.Length)
        $directory = Resolve-LifecyclePath (Join-Path $InstallDir ('.LumaDeck-restore-' + $suffix))
        if (-not (Test-Path -LiteralPath $directory -PathType Container)) { throw 'Rollback payload directory is missing.' }
        Copy-Item -LiteralPath $entry.FullName -Destination (Join-Path $stage $entry.Name)
        Copy-Item -LiteralPath $directory -Destination (Join-Path $stage (Split-Path $directory -Leaf)) -Recurse
    }
    if (-not $Rollback -and $previous -and $previous.version -ne $version) {
        $oldPayload = @(Get-ManagedPayload $previous $InstallDir)
        $stamp = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffffffZ')
        $savedPayload = Join-Path $stage ('.LumaDeck-restore-' + $stamp)
        New-Item -ItemType Directory -Path $savedPayload | Out-Null
        foreach ($file in $oldPayload) { Copy-Item -LiteralPath $file.FullName -Destination (Join-Path $savedPayload $file.Name) }
        Copy-Item -LiteralPath $manifestPath -Destination (Join-Path $stage ('install.json.bak-' + $stamp))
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
    if ($Rollback) { Copy-Item -LiteralPath $restoreManifest.FullName -Destination (Join-Path $stage 'install.json') }
    else {
        $manifest = [ordered]@{ version = $version; installDir = $InstallDir; installedAtUtc = $installedAtUtc; updatedAtUtc = [DateTime]::UtcNow.ToString('o'); startup = $startup; sha256 = $hashes }
        [IO.File]::WriteAllText((Join-Path $stage 'install.json'), ($manifest | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding($true)))
    }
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
    if (-not $startup) {
        if ($hadStartup) { Remove-ItemProperty -LiteralPath $RegistryRoot -Name 'LumaDeck' }
    }
    else {
        New-Item -Path $RegistryRoot -Force | Out-Null
        New-ItemProperty -LiteralPath $RegistryRoot -Name 'LumaDeck' -Value ('"' + $targetExe + '"') -PropertyType String -Force | Out-Null
    }
    if ($Rollback) { Write-Host ('PASS rolled back LumaDeck ' + $version + ' to ' + $InstallDir) }
    else { Write-Host ('PASS installed LumaDeck ' + $version + ' to ' + $InstallDir) }
    Write-Host ('Startup: ' + $startup + ' (' + $RegistryRoot + '\LumaDeck)')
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

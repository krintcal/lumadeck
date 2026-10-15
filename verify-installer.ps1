param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$sandbox = [IO.Path]::GetFullPath((Join-Path ([IO.Path]::GetTempPath()) ('LumaDeck-Installer-' + [Guid]::NewGuid().ToString('N'))))
$registryRoot = 'HKCU:\Software\LumaDeck\TestRun\' + [Guid]::NewGuid().ToString('N')
$result = 1

function Assert-Installer {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw $Message }
    Write-Host ('PASS ' + $Message)
}

function Invoke-Lifecycle {
    param([string]$Script, [string[]]$Extra = @())
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root $Script) -InstallDir $installDir -SettingsDir $settingsDir -RegistryRoot $registryRoot @Extra
    if ($LASTEXITCODE -ne 0) { throw ($Script + ' failed with exit code ' + $LASTEXITCODE) }
}

try {
    Assert-Installer (Test-Path -LiteralPath (Join-Path $root 'install.ps1')) 'Installer entry point exists.'
    Assert-Installer (Test-Path -LiteralPath (Join-Path $root 'uninstall.ps1')) 'Uninstaller entry point exists.'
    $sourceDir = Join-Path $sandbox 'release source'
    $settingsDir = Join-Path $sandbox 'user data'
    $installDir = Join-Path $settingsDir 'app'
    New-Item -ItemType Directory -Path $sourceDir,$settingsDir | Out-Null
    Copy-Item -LiteralPath (Join-Path $root 'LumaDeck.exe') -Destination $sourceDir
    foreach ($name in @('runtime','artifacts')) {
        New-Item -ItemType Directory -Path (Join-Path $sourceDir $name) | Out-Null
        Set-Content -LiteralPath (Join-Path $sourceDir ($name + '\private.txt')) -Value 'Do not distribute.'
    }
    foreach ($name in @('verify-private.ps1','Private.cs')) {
        Set-Content -LiteralPath (Join-Path $sourceDir $name) -Value 'Do not distribute.'
    }
    Set-Content -LiteralPath (Join-Path $sourceDir 'LumaDeck.exe.config') -Value '<configuration />'
    $settingsFile = Join-Path $settingsDir 'settings-user.xml'
    Set-Content -LiteralPath $settingsFile -Value '<settings><preset>37</preset><override>42</override></settings>'
    $settingsHash = (Get-FileHash -LiteralPath $settingsFile -Algorithm SHA256).Hash
    # An installation may not contain the destination used to retain settings.
    $overlapRoot = Join-Path $sandbox 'overlap data'
    $overlapInstall = Join-Path $overlapRoot 'runtime'
    $nestedInstall = Join-Path $overlapRoot 'runtime\settings\app'
    $rejectionOutput = @(& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'uninstall.ps1') -InstallDir $nestedInstall -SettingsDir $overlapRoot -RegistryRoot $registryRoot 2>&1)
    if ($LASTEXITCODE -ne 1) { $rejectionOutput | ForEach-Object { Write-Host $_ } }
    Assert-Installer ($LASTEXITCODE -eq 1 -and -not (Test-Path -LiteralPath $nestedInstall)) 'Uninstaller rejects an installation nested inside retained settings.'
    $rejectionOutput = @(& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'install.ps1') -SourceDir $sourceDir -InstallDir $nestedInstall -SettingsDir $overlapRoot -RegistryRoot $registryRoot 2>&1)
    if ($LASTEXITCODE -ne 1) { $rejectionOutput | ForEach-Object { Write-Host $_ } }
    Assert-Installer ($LASTEXITCODE -eq 1 -and -not (Test-Path -LiteralPath $nestedInstall)) 'Installer rejects a target nested inside retained settings before staging a release.'
    $rejectionOutput = @(& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'install.ps1') -SourceDir $sourceDir -InstallDir $overlapInstall -SettingsDir $overlapRoot -RegistryRoot $registryRoot 2>&1)
    if ($LASTEXITCODE -ne 1) { $rejectionOutput | ForEach-Object { Write-Host $_ } }
    Assert-Installer ($LASTEXITCODE -eq 1 -and -not (Test-Path -LiteralPath $overlapInstall)) 'Installer rejects a target containing retained settings before changing files.'
    $overlapNative = Join-Path $overlapInstall 'runtime\settings'
    New-Item -ItemType Directory -Path $overlapNative -Force | Out-Null
    $overlapFile = Join-Path $overlapNative 'settings.xml'
    Set-Content -LiteralPath $overlapFile -Value '<settings>must survive invalid uninstall</settings>'
    $overlapHash = (Get-FileHash -LiteralPath $overlapFile).Hash
    @{ installDir = $overlapInstall } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $overlapInstall 'install.json') -Encoding UTF8
    $rejectionOutput = @(& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'uninstall.ps1') -InstallDir $overlapInstall -SettingsDir $overlapRoot -RegistryRoot $registryRoot 2>&1)
    if ($LASTEXITCODE -ne 1) { $rejectionOutput | ForEach-Object { Write-Host $_ } }
    Assert-Installer ($LASTEXITCODE -eq 1 -and (Test-Path -LiteralPath $overlapFile) -and (Get-FileHash -LiteralPath $overlapFile).Hash -eq $overlapHash) 'Uninstaller rejects overlapping retention paths without deleting native settings.'
    Invoke-Lifecycle 'install.ps1' @('-SourceDir', $sourceDir)
    Assert-Installer (Test-Path -LiteralPath $installDir -PathType Container) 'Install directory exists.'
    $command = (Get-ItemProperty -LiteralPath $registryRoot -Name 'LumaDeck').LumaDeck
    Assert-Installer ($command -ceq ('"' + (Join-Path $installDir 'LumaDeck.exe') + '"')) 'Startup value uses the requested test key and quoted executable.'
    $first = Get-Content -LiteralPath (Join-Path $installDir 'install.json') -Raw | ConvertFrom-Json
    $sourceVersion = [Diagnostics.FileVersionInfo]::GetVersionInfo((Join-Path $sourceDir 'LumaDeck.exe')).ProductVersion
    Assert-Installer ($first.version -eq $sourceVersion -and $first.installDir -eq $installDir -and $first.startup -eq $true) 'Manifest version, directory and startup match the installation.'
    $date = [DateTime]::Parse($first.installedAtUtc).ToUniversalTime()
    Assert-Installer ([Math]::Abs(([DateTime]::UtcNow - $date).TotalMinutes) -lt 2) 'First install timestamp is current UTC.'
    $expectedNames = @('LumaDeck.exe','LumaDeck.exe.config','install.json')
    $actualNames = @(Get-ChildItem -LiteralPath $installDir -Force | ForEach-Object { $_.Name })
    Assert-Installer (@(Compare-Object $expectedNames $actualNames).Count -eq 0) 'Only runtime payload and manifest were copied; sources, scripts and private directories were excluded.'
    foreach ($name in @('LumaDeck.exe','LumaDeck.exe.config')) {
        $hash = (Get-FileHash -LiteralPath (Join-Path $sourceDir $name) -Algorithm SHA256).Hash
        Assert-Installer ($first.sha256.$name -eq $hash -and (Get-FileHash -LiteralPath (Join-Path $installDir $name) -Algorithm SHA256).Hash -eq $hash) ('Installed bytes and manifest SHA256 match: ' + $name)
    }
    $nativeSettingsDir = Join-Path $installDir 'runtime\settings'
    New-Item -ItemType Directory -Path $nativeSettingsDir -Force | Out-Null
    $nativeSettingsFile = Join-Path $nativeSettingsDir 'lumadeck-settings.xml'
    Set-Content -LiteralPath $nativeSettingsFile -Value '<settings><brightnessProfiles>native fixture</brightnessProfiles></settings>'
    $nativeHash = (Get-FileHash -LiteralPath $nativeSettingsFile -Algorithm SHA256).Hash
    # Catch silent rollback success, parameter conflicts and reinstall drift.
    $manifestFile = Join-Path $installDir 'install.json'
    $initialManifestHash = (Get-FileHash -LiteralPath $manifestFile).Hash
    $initialExeHash = (Get-FileHash -LiteralPath (Join-Path $installDir 'LumaDeck.exe')).Hash
    $rejectionOutput = @(& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'install.ps1') -InstallDir $installDir -SettingsDir $settingsDir -RegistryRoot $registryRoot -Rollback 2>&1)
    $rejectionCode = $LASTEXITCODE
    $rejectionOutput | ForEach-Object { Write-Host $_ }
    Assert-Installer ($rejectionCode -ne 0 -and ($rejectionOutput -join ' ') -match 'No rollback backup is available' -and (Get-FileHash -LiteralPath $manifestFile).Hash -eq $initialManifestHash -and (Get-FileHash -LiteralPath $nativeSettingsFile).Hash -eq $nativeHash) 'No-backup rollback fails explicitly without changing the installation.'
    $rejectionOutput = @(& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'install.ps1') -SourceDir $sourceDir -InstallDir $installDir -SettingsDir $settingsDir -RegistryRoot $registryRoot -Rollback -Version '9.8.7' 2>&1)
    Assert-Installer ($LASTEXITCODE -ne 0 -and (Get-FileHash -LiteralPath $manifestFile).Hash -eq $initialManifestHash -and @(Get-ChildItem -LiteralPath $installDir -Filter 'install.json.bak-*').Count -eq 0) 'Rollback and Version conflict fails before any write.'
    Invoke-Lifecycle 'install.ps1' @('-SourceDir', $sourceDir)
    $reinstalled = Get-Content -LiteralPath $manifestFile -Raw | ConvertFrom-Json
    Assert-Installer ($reinstalled.installedAtUtc -ceq $first.installedAtUtc -and $reinstalled.version -ceq $first.version -and $reinstalled.sha256.'LumaDeck.exe' -eq $initialExeHash -and (Get-FileHash -LiteralPath $nativeSettingsFile).Hash -eq $nativeHash) 'Idempotent same-version reinstall retains installedAtUtc, payload hashes and settings.'
    $beforeUpgradeHash = (Get-FileHash -LiteralPath $manifestFile).Hash
    $beforeUpgradeTimestamp = $reinstalled.updatedAtUtc
    # Compile a different release without launching any executable or reading hardware.
    $fixtureSource = Join-Path $sourceDir 'UpgradeFixture.cs'
    Set-Content -LiteralPath $fixtureSource -Encoding UTF8 -Value 'using System.Reflection; [assembly: AssemblyFileVersion("9.8.7.0")] [assembly: AssemblyInformationalVersion("9.8.7")] class Fixture { static void Main() {} }'
    $compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
    & $compiler /nologo /target:winexe /platform:x64 ('/out:' + (Join-Path $sourceDir 'LumaDeck.exe')) $fixtureSource
    if ($LASTEXITCODE -ne 0) { throw 'Upgrade fixture compilation failed.' }
    Invoke-Lifecycle 'install.ps1' @('-SourceDir', $sourceDir, '-Version', '9.8.7')
    $updated = Get-Content -LiteralPath (Join-Path $installDir 'install.json') -Raw | ConvertFrom-Json
    $updatedHash = (Get-FileHash -LiteralPath (Join-Path $sourceDir 'LumaDeck.exe') -Algorithm SHA256).Hash
    Assert-Installer ($updated.installedAtUtc -ceq $first.installedAtUtc) 'Upgrade retains the original installedAtUtc.'
    Assert-Installer ($updated.version -eq '9.8.7' -and $updated.version -ne $first.version) 'Upgrade updates the actual release version.'
    Assert-Installer ($updated.sha256.'LumaDeck.exe' -eq $updatedHash -and $updatedHash -ne $first.sha256.'LumaDeck.exe' -and (Get-FileHash -LiteralPath (Join-Path $installDir 'LumaDeck.exe')).Hash -eq $updatedHash) 'Upgrade updates manifest hashes and installed bytes.'
    Assert-Installer ((Get-FileHash -LiteralPath $nativeSettingsFile).Hash -eq $nativeHash) 'Upgrade preserves native runtime settings.'
    $upgradeBackups = @(Get-ChildItem -LiteralPath $installDir -Filter 'install.json.bak-*')
    Assert-Installer ($upgradeBackups.Count -eq 1 -and (Get-FileHash -LiteralPath $upgradeBackups[0].FullName).Hash -eq $beforeUpgradeHash -and [DateTime]::Parse($updated.updatedAtUtc) -gt [DateTime]::Parse($beforeUpgradeTimestamp) -and (Get-FileHash -LiteralPath $settingsFile).Hash -eq $settingsHash) 'Upgrade records updatedAtUtc and an exact previous manifest backup while preserving user settings.'
    $upgradeManifestHash = (Get-FileHash -LiteralPath $manifestFile).Hash
    # Different lower-release bytes and an extra DLL expose incomplete rollback.
    Copy-Item -LiteralPath (Join-Path $root 'LumaDeck.exe') -Destination (Join-Path $sourceDir 'LumaDeck.exe') -Force
    Set-Content -LiteralPath (Join-Path $sourceDir 'rollback-only.dll') -Value 'Lower release payload fixture.'
    $downgradeOutput = @(& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'install.ps1') -InstallDir $installDir -SettingsDir $settingsDir -RegistryRoot $registryRoot -SourceDir $sourceDir -Version '1.0.0' -NoStartup 2>&1)
    $downgradeCode = $LASTEXITCODE
    $downgradeOutput | ForEach-Object { Write-Host $_ }
    $lower = Get-Content -LiteralPath $manifestFile -Raw | ConvertFrom-Json
    $lowerHash = (Get-FileHash -LiteralPath (Join-Path $sourceDir 'LumaDeck.exe')).Hash
    $lowerBackups = @(Get-ChildItem -LiteralPath $installDir -Filter 'install.json.bak-*' | Sort-Object Name -Descending)
    Assert-Installer ($downgradeCode -eq 0 -and ($downgradeOutput -join ' ') -match 'WARN downgrade 9.8.7 -> 1.0.0' -and $lower.version -eq '1.0.0' -and $lower.installedAtUtc -ceq $first.installedAtUtc -and [DateTime]::Parse($lower.updatedAtUtc) -gt [DateTime]::Parse($updated.updatedAtUtc) -and $lower.sha256.'LumaDeck.exe' -eq $lowerHash -and (Get-FileHash -LiteralPath (Join-Path $installDir 'LumaDeck.exe')).Hash -eq $lowerHash -and $lowerBackups.Count -eq 2 -and (Get-FileHash -LiteralPath $lowerBackups[0].FullName).Hash -eq $upgradeManifestHash -and (Get-FileHash -LiteralPath $nativeSettingsFile).Hash -eq $nativeHash -and (Get-FileHash -LiteralPath $settingsFile).Hash -eq $settingsHash) 'Downgrade succeeds with warning, fresh metadata, payload, backup and preserved settings.'
    Set-Content -LiteralPath $nativeSettingsFile -Value '<settings><brightnessProfiles>edited after downgrade</brightnessProfiles></settings>'
    $nativeHash = (Get-FileHash -LiteralPath $nativeSettingsFile).Hash
    Invoke-Lifecycle 'install.ps1' @('-Rollback', '-SourceDir', (Join-Path $sandbox 'missing source'))
    $restored = Get-Content -LiteralPath $manifestFile -Raw | ConvertFrom-Json
    Assert-Installer ($restored.version -eq '9.8.7' -and (Get-FileHash -LiteralPath $manifestFile).Hash -eq $upgradeManifestHash -and (Get-FileHash -LiteralPath (Join-Path $installDir 'LumaDeck.exe')).Hash -eq $updatedHash -and -not (Test-Path -LiteralPath (Join-Path $installDir 'rollback-only.dll')) -and (Get-FileHash -LiteralPath $nativeSettingsFile).Hash -eq $nativeHash -and (Get-FileHash -LiteralPath $settingsFile).Hash -eq $settingsHash -and (Get-ItemProperty -LiteralPath $registryRoot -Name 'LumaDeck').LumaDeck -ceq ('"' + (Join-Path $installDir 'LumaDeck.exe') + '"')) 'Rollback restores the latest manifest, exact previous app payload and startup while preserving current settings.'
    Invoke-Lifecycle 'install.ps1' @('-Rollback')
    Assert-Installer ((Get-FileHash -LiteralPath $manifestFile).Hash -eq $beforeUpgradeHash -and (Get-FileHash -LiteralPath (Join-Path $installDir 'LumaDeck.exe')).Hash -eq $initialExeHash -and @(Get-ChildItem -LiteralPath $installDir -Filter 'install.json.bak-*').Count -eq 0) 'Rollback consumes backups in newest-first order without toggling versions.'
    Invoke-Lifecycle 'uninstall.ps1'
    Assert-Installer (-not (Test-Path -LiteralPath $installDir)) 'Uninstall removes the directory and manifest.'
    Assert-Installer ($null -eq (Get-ItemProperty -LiteralPath $registryRoot -Name 'LumaDeck' -ErrorAction SilentlyContinue)) 'Uninstall removes the startup value.'
    Assert-Installer ((Test-Path -LiteralPath $settingsDir) -and (Get-FileHash -LiteralPath $settingsFile).Hash -eq $settingsHash) 'Default uninstall preserves user settings byte for byte.'
    $retainedNative = Join-Path $settingsDir 'runtime\settings\lumadeck-settings.xml'
    Assert-Installer ((Get-FileHash -LiteralPath $retainedNative).Hash -eq $nativeHash) 'Default uninstall retains settings originally inside the application directory.'
    Invoke-Lifecycle 'uninstall.ps1'
    Assert-Installer ((Get-FileHash -LiteralPath $retainedNative).Hash -eq $nativeHash) 'Repeated uninstall succeeds and preserves settings.'
    Invoke-Lifecycle 'install.ps1' @('-SourceDir', $sourceDir, '-NoStartup')
    $noStartup = Get-Content -LiteralPath (Join-Path $installDir 'install.json') -Raw | ConvertFrom-Json
    Assert-Installer ($noStartup.startup -eq $false -and $null -eq (Get-ItemProperty -LiteralPath $registryRoot -Name 'LumaDeck' -ErrorAction SilentlyContinue)) 'NoStartup skips startup registration.'
    Assert-Installer ((Get-FileHash -LiteralPath $nativeSettingsFile).Hash -eq $nativeHash) 'Reinstall restores retained native settings.'
    Invoke-Lifecycle 'uninstall.ps1' @('-PurgeSettings')
    Assert-Installer (-not (Test-Path -LiteralPath $settingsDir) -and -not (Test-Path -LiteralPath $installDir)) 'PurgeSettings removes application and settings directories.'
    Assert-Installer ($null -eq (Get-ItemProperty -LiteralPath $registryRoot -Name 'LumaDeck' -ErrorAction SilentlyContinue)) 'PurgeSettings leaves no startup value.'
    Invoke-Lifecycle 'uninstall.ps1' @('-PurgeSettings')
    Write-Host 'PASS installer lifecycle verified entirely in an isolated filesystem and HKCU test key; no application was launched.'
    $result = 0
}
catch { Write-Host ('FAIL installer verification: ' + $_.Exception.Message) }
finally {
    try {
        $testPrefix = 'HKCU:\Software\LumaDeck\TestRun\'
        if (-not $registryRoot.StartsWith($testPrefix, [StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe test registry cleanup path.' }
        if (Test-Path -LiteralPath $registryRoot) { Remove-Item -LiteralPath $registryRoot -Recurse -Force }
        $tempPrefix = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
        if (-not $sandbox.StartsWith($tempPrefix, [StringComparison]::OrdinalIgnoreCase) -or (Split-Path $sandbox -Leaf) -notlike 'LumaDeck-Installer-*') { throw 'Unsafe sandbox cleanup path.' }
        if (Test-Path -LiteralPath $sandbox) { Remove-Item -LiteralPath $sandbox -Recurse -Force }
        if ((Test-Path -LiteralPath $sandbox) -or (Test-Path -LiteralPath $registryRoot)) { throw 'Sandbox cleanup was incomplete.' }
        Write-Host 'PASS sandbox and test registry key cleaned.'
    }
    catch { Write-Host ('FAIL cleanup: ' + $_.Exception.Message); $result = 1 }
}
exit $result

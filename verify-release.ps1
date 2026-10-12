param(
    [switch]$InteractiveGui,
    [switch]$CloseExistingInstance
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$exe = Join-Path $root "LumaDeck.exe"

function Invoke-Step {
    param(
        [string]$Name,
        [scriptblock]$Command
    )

    Write-Host "== $Name =="
    $global:LASTEXITCODE = 0
    & $Command
    if ($LASTEXITCODE -ne 0) {
        Write-Host "FAIL $Name failed with exit code $LASTEXITCODE."
        exit $LASTEXITCODE
    }
}

function Get-SettingsFingerprint {
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) {
        return "<missing>"
    }

    $entries = foreach ($file in @(
        Get-ChildItem -LiteralPath $Path -File -Recurse -Force |
            Sort-Object FullName
    )) {
        $relative = $file.FullName.Substring($Path.Length).TrimStart('\')
        $hash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
        "$relative|$($file.Length)|$hash"
    }
    $payload = [string]::Join("`n", @($entries))
    $bytes = [Text.Encoding]::UTF8.GetBytes($payload)
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        return [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace("-", "")
    }
    finally {
        $sha.Dispose()
    }
}

function Get-ProbeFixtureInventory {
    $diagnostics = Join-Path $root "runtime\diagnostics"
    if (-not (Test-Path -LiteralPath $diagnostics)) {
        return @()
    }

    $files = @(
        Get-ChildItem -LiteralPath $diagnostics -File -Recurse -Force |
            Where-Object {
                $_.Extension -in @(".cs", ".exe", ".pdb", ".config") -and
                $_.Name -match '(?i)probe'
            } |
            ForEach-Object { $_.FullName }
    )
    $privateDirectories = @(
        Get-ChildItem -LiteralPath $diagnostics -Directory -Recurse -Force |
            Where-Object { $_.Name -match '(?i)probe' } |
            ForEach-Object { $_.FullName }
    )
    return @($files + $privateDirectories | Sort-Object -Unique)
}

$probeFixtureInventoryBefore = @(Get-ProbeFixtureInventory)
if ($probeFixtureInventoryBefore.Count -gt 0) {
    Write-Host "FAIL Probe fixture inventory must start empty."
    foreach ($fixture in $probeFixtureInventoryBefore) {
        Write-Host " - $fixture"
    }
    exit 2
}

$previousSettingsRoot = $env:LUMADECK_SETTINGS_ROOT
$verificationSettingsRoot = Join-Path (
    [IO.Path]::GetTempPath()
) ("LumaDeck-Release-" + [Guid]::NewGuid().ToString("N"))
$realSettingsRoot = Join-Path $root "runtime\settings"
$realSettingsFingerprint = Get-SettingsFingerprint $realSettingsRoot
New-Item -ItemType Directory -Path $verificationSettingsRoot -Force | Out-Null
$env:LUMADECK_SETTINGS_ROOT = [IO.Path]::GetFullPath($verificationSettingsRoot)

try {
Invoke-Step "Close existing tray instance" {
    $existing = @(Get-Process LumaDeck -ErrorAction SilentlyContinue)
    if ($existing.Count -eq 0) {
        return
    }

    if (-not $CloseExistingInstance) {
        Write-Host "FAIL LumaDeck is already running. Re-run with -CloseExistingInstance only after resolving any unsaved edits."
        exit 2
    }

    if (-not (Test-Path $exe)) {
        Write-Host "FAIL LumaDeck is running but LumaDeck.exe was not found for graceful shutdown."
        exit 2
    }

    & $exe --exit
    for ($i = 0; $i -lt 20; $i++) {
        Start-Sleep -Milliseconds 250
        $remaining = @(Get-Process LumaDeck -ErrorAction SilentlyContinue)
        if ($remaining.Count -eq 0) {
            return
        }
    }

    Write-Host "FAIL existing LumaDeck process did not exit gracefully."
    exit 2
}

Invoke-Step "Build production executable" {
    & (Join-Path $root "build-exe.cmd")
}
Invoke-Step "Installer lifecycle" { powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root "verify-installer.ps1") }

Invoke-Step "Exit signal readiness" {
    powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root "verify-exit-signal-readiness.ps1")
}

Invoke-Step "MSBuild project" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-build-project.ps1")
}

Invoke-Step "Brightness control state" {
    powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root "verify-brightness-control-state.ps1")
}

Invoke-Step "Runtime layout" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-runtime-layout.ps1")
}

Invoke-Step "Script safety" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-script-safety.ps1")
}

Invoke-Step "Source layout" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-source-layout.ps1")
}

Invoke-Step "Luma Aperture performance budgets" {
    powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root "verify-luma-aperture-performance.ps1")
}

Invoke-Step "Luma Aperture visual system" {
    powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root "verify-task-4-visual-system.ps1")
}

Invoke-Step "Task 9 documentation and release gate" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-task-9-documentation.ps1")
}

Invoke-Step "Commercial readiness" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-commercial-readiness.ps1")
}

Invoke-Step "Self check" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-self-check.ps1")
}

Invoke-Step "Flyout surface" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-flyout-surface.ps1")
}

Invoke-Step "Monitor command scheduler" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-monitor-command-scheduler.ps1")
}

Invoke-Step "Monitor snapshot service" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-monitor-snapshot-service.ps1")
}

Invoke-Step "Product controls" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-product-controls.ps1")
}

Invoke-Step "UI consistency" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-ui-consistency.ps1")
}

Invoke-Step "Compact optical foundations" {
    powershell -STA -ExecutionPolicy Bypass -File (Join-Path $root "verify-optical-ui-foundation.ps1")
}

Invoke-Step "Optical feedback and tray states" {
    powershell -STA -ExecutionPolicy Bypass -File (Join-Path $root "verify-optical-signal.ps1")
}

Invoke-Step "Luma Precision theme" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-luma-precision.ps1")
}

Invoke-Step "Icon assets" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-icon-assets.ps1")
}

Invoke-Step "UI runtime templates" {
    powershell -STA -ExecutionPolicy Bypass -File (Join-Path $root "verify-ui-runtime.ps1")
}

Invoke-Step "Product shell accessibility" {
    powershell -STA -ExecutionPolicy Bypass -File (Join-Path $root "verify-product-shell-accessibility.ps1")
}

Invoke-Step "Static UI render" {
    powershell -STA -ExecutionPolicy Bypass -File (Join-Path $root "verify-static-ui-render.ps1")
}

Invoke-Step "Settings compatibility" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-settings-compatibility.ps1")
}

Invoke-Step "Settings resilience" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-settings-resilience.ps1")
}

Invoke-Step "Appearance settings" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-appearance-settings.ps1")
}

Invoke-Step "Monitor row identity" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-monitor-row-identity.ps1")
}

Invoke-Step "Tray command routing" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-tray-command-routing.ps1")
}

Invoke-Step "Product shell" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-product-shell.ps1")
}

Invoke-Step "Product shell runtime, responsive layout, and first-frame pixels" {
    powershell -STA -ExecutionPolicy Bypass -File (Join-Path $root "verify-product-shell-runtime.ps1")
}

Invoke-Step "Quick brightness page" {
    powershell -STA -ExecutionPolicy Bypass -File (Join-Path $root "verify-quick-brightness-page.ps1")
}

Invoke-Step "Product settings, external exit signal, and About pages" {
    powershell -NoProfile -STA -ExecutionPolicy Bypass -File (Join-Path $root "verify-product-settings-pages.ps1")
}

Invoke-Step "App command registry" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-app-command-registry.ps1")
}

Invoke-Step "Tray toggle lifecycle" {
    powershell -STA -ExecutionPolicy Bypass -File (Join-Path $root "verify-tray-toggle-lifecycle.ps1")
}

Invoke-Step "Tray behavior" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-tray-behavior.ps1")
}

Invoke-Step "Tray menu rendering" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-tray-menu-rendering.ps1")
}

Invoke-Step "Tray command invocation" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-tray-menu-invocation.ps1")
}

Invoke-Step "Monitor timeout behavior" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-monitor-timeout.ps1")
}

Invoke-Step "Non-GUI smoke test" {
    powershell -ExecutionPolicy Bypass -File (Join-Path $root "smoke-test.ps1")
}

if ($InteractiveGui) {
    Invoke-Step "GUI window placement" {
        powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-gui-window-placement.ps1")
    }

    Invoke-Step "GUI flyout close" {
        powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-gui-flyout-close.ps1")
    }

    Invoke-Step "Visual regression" {
        powershell -ExecutionPolicy Bypass -File (Join-Path $root "verify-visual-regression.ps1") -InteractiveGui
    }

    Invoke-Step "Interactive GUI smoke test" {
        powershell -ExecutionPolicy Bypass -File (Join-Path $root "smoke-test.ps1") -InteractiveGui
    }
}
else {
    Write-Host "== GUI checks skipped =="
    Write-Host "Run verify-release.ps1 -InteractiveGui to include visible tray UI checks."
}

$remaining = @(Get-Process LumaDeck -ErrorAction SilentlyContinue)
if ($remaining.Count -gt 0) {
    Write-Host "FAIL release verification left $($remaining.Count) LumaDeck process(es) running."
    exit 2
}

$probeFixtureInventoryAfter = @(Get-ProbeFixtureInventory)
if ($probeFixtureInventoryAfter.Count -gt 0) {
    Write-Host "FAIL Probe fixture inventory must end empty."
    foreach ($fixture in $probeFixtureInventoryAfter) {
        Write-Host " - $fixture"
    }
    exit 2
}

Write-Host "PASS release verification completed."
}
finally {
    $realSettingsFingerprintAfter =
        Get-SettingsFingerprint $realSettingsRoot
    if ($null -eq $previousSettingsRoot) {
        Remove-Item Env:LUMADECK_SETTINGS_ROOT -ErrorAction SilentlyContinue
    }
    else {
        $env:LUMADECK_SETTINGS_ROOT = $previousSettingsRoot
    }

    $resolvedFixture = [IO.Path]::GetFullPath($verificationSettingsRoot)
    $resolvedTemp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
    if (-not $resolvedFixture.StartsWith(
        $resolvedTemp,
        [StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing to remove a release fixture outside the temp directory."
    }
    if (Test-Path -LiteralPath $resolvedFixture) {
        Remove-Item -LiteralPath $resolvedFixture -Recurse -Force
    }
    if (Test-Path -LiteralPath $resolvedFixture) {
        throw "Release settings fixture was not deleted."
    }
    if ($realSettingsFingerprintAfter -ne $realSettingsFingerprint) {
        throw "Real runtime/settings fingerprint changed during release verification."
    }
}

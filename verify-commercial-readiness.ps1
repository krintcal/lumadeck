param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$exe = Join-Path $root "LumaDeck.exe"
$diagnosticsDirectory = Join-Path $root "runtime\diagnostics"
$versionPath = Join-Path $diagnosticsDirectory "lumadeck-version.txt"
$helpPath = Join-Path $diagnosticsDirectory "lumadeck-help.txt"
$programPath = Join-Path $root "Program.cs"
$readmePath = Join-Path $root "README.md"
$releaseScript = Join-Path $root "verify-release.ps1"
$hardwareAcceptancePath = Join-Path $root "verify-real-hardware-acceptance.ps1"
$program = Get-Content -LiteralPath $programPath -Raw
$readme = Get-Content -LiteralPath $readmePath -Raw
$release = Get-Content -LiteralPath $releaseScript -Raw
$failures = New-Object System.Collections.Generic.List[string]

function Wait-ForFile {
    param(
        [string]$Path
    )

    for ($i = 0; $i -lt 20; $i++) {
        if (Test-Path -LiteralPath $Path -PathType Leaf) {
            return $true
        }

        Start-Sleep -Milliseconds 100
    }

    return $false
}

function Get-MarkdownSection {
    param(
        [string]$Content,
        [string]$Heading
    )

    $match = [regex]::Match(
        $Content,
        "(?ms)^## " + [regex]::Escape($Heading) + "\r?$.*?(?=^## |\z)")
    return $match.Value
}

function Test-ReadmeShellDocumentation {
    param([string]$Content)

    $result = New-Object 'System.Collections.Generic.List[string]'
    $behavior = Get-MarkdownSection $Content "Behavior"
    $notes = Get-MarkdownSection $Content "Notes"
    $visualRegression = Get-MarkdownSection $Content "Visual regression"

    if ($behavior -notmatch '(?im)A single left click opens the bottom-right quick controls flyout for quick brightness; right click opens the same flyout with commands\.') {
        $result.Add("README.md must document the shared tray flyout in its Behavior section.")
    }
    if ($behavior -notmatch '(?im)Commands are supplied by `AppCommands` and include full-panel, refresh, settings, and exit actions\.') {
        $result.Add("README.md must document the AppCommands command menu in its Behavior section.")
    }
    if ($Content -match '(?im)native (Windows |tray )?menu|native tray menu path|TrayMenu\.cs') {
        $result.Add("README.md must not document the removed native tray-menu architecture.")
    }
    if ($notes -notmatch '(?im)verify-source-layout\.ps1.*?AppCommands.*?TrayFlyout\.cs') {
        $result.Add("README.md must direct source-layout verification to AppCommands and TrayFlyout.cs.")
    }
    if ($visualRegression -notmatch '(?im)verify-tray-menu-invocation\.ps1.*?hidden AppCommands command-registry compatibility probe') {
        $result.Add("README.md must describe the hidden AppCommands command-registry compatibility probe in Visual regression.")
    }

    return $result.ToArray()
}

function Assert-ReadmeMutationRejected {
    param(
        [string[]]$Failures,
        [string]$ExpectedFailure,
        [string]$Description
    )

    if (@($Failures | Where-Object { $_ -eq $ExpectedFailure }).Count -eq 0) {
        throw "FAIL commercial-readiness mutation fixture was accepted: $Description"
    }
}

function Invoke-ReadmeMutationFixtures {
    $fixtureRoot = Join-Path ([IO.Path]::GetTempPath()) (
        "LumaDeck-CommercialReadiness-" + [Guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Path $fixtureRoot -Force | Out-Null
    try {
        $nativePath = Join-Path $fixtureRoot "native-readme.md"
        [IO.File]::WriteAllText($nativePath, @'
## Behavior

A single left click opens the bottom-right quick controls flyout for quick brightness; right click opens the same flyout with commands.
Commands are supplied by `AppCommands` and include full-panel, refresh, settings, and exit actions.
The tray menu is the native Windows menu.

## Notes

Run `verify-source-layout.ps1` to confirm AppCommands and TrayFlyout.cs.

## Visual regression

Run `verify-tray-menu-invocation.ps1` for the hidden AppCommands command-registry compatibility probe.
'@)
        Assert-ReadmeMutationRejected `
            -Failures (Test-ReadmeShellDocumentation ([IO.File]::ReadAllText($nativePath))) `
            -ExpectedFailure "README.md must not document the removed native tray-menu architecture." `
            -Description "native-menu prose"

        $keywordsPath = Join-Path $fixtureRoot "isolated-keywords.md"
        [IO.File]::WriteAllText($keywordsPath, @'
## Behavior

single left click right click AppCommands full-panel refresh settings exit

## Notes

Run `verify-source-layout.ps1` to confirm AppCommands and TrayFlyout.cs.

## Visual regression

Run `verify-tray-menu-invocation.ps1` for the hidden AppCommands command-registry compatibility probe.
'@)
        Assert-ReadmeMutationRejected `
            -Failures (Test-ReadmeShellDocumentation ([IO.File]::ReadAllText($keywordsPath))) `
            -ExpectedFailure "README.md must document the shared tray flyout in its Behavior section." `
            -Description "isolated keywords"
    }
    finally {
        if (Test-Path -LiteralPath $fixtureRoot) {
            Remove-Item -LiteralPath $fixtureRoot -Recurse -Force
        }
    }
}

Invoke-ReadmeMutationFixtures

if ($program -notmatch '--version') {
    $failures.Add("Program.cs must support --version before GUI startup.")
}

if ($program -notmatch '--help') {
    $failures.Add("Program.cs must support --help before GUI startup.")
}

if ($program -notmatch 'lumen-tray\.ico') {
    $failures.Add("--self-check must validate the current simple tray icon asset.")
}

if (-not (Test-Path -LiteralPath $releaseScript -PathType Leaf)) {
    $failures.Add("verify-release.ps1 must exist as a one-command release gate.")
}

if (-not (Test-Path -LiteralPath $hardwareAcceptancePath -PathType Leaf)) {
    $failures.Add("verify-real-hardware-acceptance.ps1 must exist for explicit device acceptance.")
}
else {
    $hardwareAcceptance = Get-Content -LiteralPath $hardwareAcceptancePath -Raw
    if ($hardwareAcceptance -notmatch '(?s)finally\s*\{\s*Stop-TestProcess\s+-Process\s+\$process.*?Set-MonitorBrightnessValue.*?SetExternalContrast') {
        $failures.Add("Hardware acceptance must stop app writes before restoring brightness and contrast in finally.")
    }
    if ($hardwareAcceptance -notmatch '(?s)function\s+Stop-TestProcess.*?Stop-Process.*?-PassThru.*?WaitForExit\s*\(\s*5000\s*\).*?Get-Process.*?throw') {
        $failures.Add("Hardware acceptance must confirm forced process termination before restoring hardware.")
    }
    if ($hardwareAcceptance -notmatch '(?s)param\s*\(.*?\[switch\]\s*\$AllowPointerControl.*?if\s*\(\s*-not\s+\$AllowPointerControl\s*\)\s*\{.*?throw') {
        $failures.Add("Hardware acceptance must require explicit pointer-control authorization before doing any work.")
    }
    if ($readme -notmatch 'verify-real-hardware-acceptance\.ps1\s+-AllowPointerControl') {
        $failures.Add("README.md must show the explicit pointer-control authorization switch.")
    }
}

if ($release -match 'verify-real-hardware-acceptance\.ps1') {
    $failures.Add("The default release gate must not run hardware-changing acceptance automatically.")
}

if ($readme -notmatch '--version' -or $readme -notmatch '--help' -or $readme -notmatch 'verify-release\.ps1') {
    $failures.Add("README.md must document --version, --help, and verify-release.ps1.")
}

$requiredBehaviorDocumentation = @(
    @{ Pattern = 'four custom quick brightness'; Message = 'the configurable exact-brightness controls' },
    @{ Pattern = 'process-owned per-display command scheduler'; Message = 'the process-owned per-display command scheduler' },
    @{ Pattern = 'reconciles mounted rows in place'; Message = 'stable in-place row refresh' },
    @{ Pattern = 'full-width vertical list'; Message = 'the full-panel vertical display list' },
    @{ Pattern = 'collapsed advanced controls'; Message = 'the advanced-controls disclosure' },
    @{ Pattern = 'verify-monitor-command-scheduler\.ps1'; Message = 'the scheduler behavioral probe' },
    @{ Pattern = 'verify-monitor-snapshot-service\.ps1'; Message = 'the snapshot behavioral probe' },
    @{ Pattern = 'verify-monitor-row-identity\.ps1'; Message = 'the stable-row identity probe' },
    @{ Pattern = 'verify-settings-compatibility\.ps1'; Message = 'the settings compatibility probe' },
    @{ Pattern = 'verify-real-hardware-acceptance\.ps1'; Message = 'the explicit real-hardware acceptance command' }
)

foreach ($failure in Test-ReadmeShellDocumentation $readme) {
    $failures.Add($failure)
}

foreach ($requirement in $requiredBehaviorDocumentation) {
    if ($readme -notmatch $requirement.Pattern) {
        $failures.Add("README.md must document $($requirement.Message).")
    }
}

if ($readme -match '(?i)double[- ]?click.{0,80}(full panel|完整面板)') {
    $failures.Add('README.md must not document removed tray double-click navigation.')
}

if ($readme -match '(?i)context menu provides quick controls, the full panel, the runtime log, and exit') {
    $failures.Add('README.md must describe Open log under Diagnostics instead of as a top-level tray item.')
}

if ($failures.Count -eq 0) {
    Remove-Item -LiteralPath $versionPath -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $helpPath -Force -ErrorAction SilentlyContinue

    & $exe --version
    $version = ""
    if (Wait-ForFile -Path $versionPath) {
        $version = Get-Content -LiteralPath $versionPath -Raw
    }

    if ($version -notmatch '^LumaDeck \d+\.\d+\.\d+') {
        $failures.Add("--version must write a stable semantic version line to runtime diagnostics.")
    }

    & $exe --help
    $help = ""
    if (Wait-ForFile -Path $helpPath) {
        $help = Get-Content -LiteralPath $helpPath -Raw
    }

    if ($help -notmatch '--self-check' -or $help -notmatch '--exit') {
        $failures.Add("--help must write supported support commands to runtime diagnostics.")
    }

    Start-Sleep -Seconds 1
    $processes = @(Get-Process LumaDeck -ErrorAction SilentlyContinue)
    if ($processes.Count -gt 0) {
        $failures.Add("--version/--help must not leave a LumaDeck process running.")
    }
}

if ($failures.Count -gt 0) {
    Write-Host "FAIL commercial readiness verification failed:"
    foreach ($failure in $failures) {
        Write-Host " - $failure"
    }
    exit 1
}

Write-Host "PASS commercial readiness commands and release gate are present."

param(
    [switch]$WithoutZeroHandleGuard
)
Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Get-MethodBody {
    param([string]$Source, [string]$Signature)

    $signatureMatch = [regex]::Match($Source, $Signature)
    if (-not $signatureMatch.Success) {
        return $null
    }

    $openBrace = $Source.IndexOf('{', $signatureMatch.Index + $signatureMatch.Length)
    if ($openBrace -lt 0) {
        return $null
    }

    $depth = 0
    for ($index = $openBrace; $index -lt $Source.Length; $index++) {
        if ($Source[$index] -eq '{') {
            $depth++
        }
        elseif ($Source[$index] -eq '}') {
            $depth--
            if ($depth -eq 0) {
                return $Source.Substring($openBrace, ($index - $openBrace) + 1)
            }
        }
    }

    return $null
}

function Test-ApplyZeroHandleGuard {
    param([string]$Source)

    $applyBody = Get-MethodBody $Source 'internal\s+static\s+bool\s+Apply\s*\(\s*IntPtr\s+handle\s*,\s*BackdropKind\s+kind\s*,\s*bool\s+effectsEnabled\s*,\s*bool\s+highContrast\s*,\s*bool\s+supportsSystemBackdrops\s*,\s*IDwmBackdropAdapter\s+adapter\s*\)'
    if ([string]::IsNullOrWhiteSpace($applyBody)) {
        return $false
    }

    return $applyBody -match '(?s)if\s*\(\s*handle\s*==\s*IntPtr\.Zero.*?return\s+false\s*;.*?adapter\.SetBackdrop\s*\('
}

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$theme = Get-Content -LiteralPath (Join-Path $root "Theme.cs") -Raw
$motionPath = Join-Path $root "UiMotion.cs"
$backdropPath = Join-Path $root "BackdropService.cs"
$motion = Test-Path $motionPath
$backdrop = Test-Path $backdropPath
$backdropSource = if ($backdrop) { Get-Content $backdropPath -Raw } else { "" }
if ($WithoutZeroHandleGuard -and $backdrop) {
    $withoutGuard = [regex]::Replace(
        $backdropSource,
        'handle\s*==\s*IntPtr\.Zero\s*\|\|\s*',
        "",
        1)
    if ($withoutGuard -eq $backdropSource) {
        throw "The controlled zero-handle guard fixture could not be created."
    }
    $backdropSource = $withoutGuard
}
$services = Get-Content -LiteralPath (Join-Path $root "Services.cs") -Raw
$project = Get-Content -LiteralPath (Join-Path $root "LumaDeck.csproj") -Raw
$build = Get-Content -LiteralPath (Join-Path $root "build-exe.cmd") -Raw
$design = Get-Content -LiteralPath (Join-Path $root "DESIGN.md") -Raw
$failures = New-Object System.Collections.Generic.List[string]

if (-not $motion) { $failures.Add("UiMotion.cs is missing.") }
if (-not $backdrop) { $failures.Add("BackdropService.cs is missing.") }
if ($theme -notmatch 'ControlRadius\s*\(\s*\).*?new\s+CornerRadius\s*\(\s*6\s*\)') {
    $failures.Add("Control radius is not 6px.")
}
foreach ($token in @("PressMilliseconds = 60", "HoverMilliseconds = 80",
    "StatusMilliseconds = 120", "FlyoutMilliseconds = 120",
    "PageMilliseconds = 140",
    "SuccessHoldMilliseconds = 1200")) {
    if (-not $motion -or (Get-Content $motionPath -Raw) -notmatch [regex]::Escape($token)) {
        $failures.Add("Missing motion token: $token")
    }
}
if ($design -notmatch 'control:\s*"6px"') { $failures.Add("DESIGN.md does not document 6px controls.") }

if ($services -notmatch '(?s)OpenSubKey\s*\(\s*@?".*?Themes\\Personalize"\s*\)' -or
    $services -notmatch 'GetValue\s*\(\s*"EnableTransparency"\s*\)' -or
    $services -match '(SetValue|CreateSubKey|DeleteValue)\s*\(\s*"EnableTransparency"') {
    $failures.Add("EnableTransparency must be read through the personalization key without a registry write path.")
}

if ($project -notmatch '<Compile Include="UiMotion\.cs"\s*/>' -or
    $project -notmatch '<Compile Include="BackdropService\.cs"\s*/>' -or
    $build -notmatch '"%~dp0UiMotion\.cs"' -or
    $build -notmatch '"%~dp0BackdropService\.cs"') {
    $failures.Add("UiMotion.cs and BackdropService.cs must be included in both production build paths.")
}

if (-not $backdrop -or $backdropSource -notmatch '(?s)internal\s+static\s+bool\s+SupportsSystemBackdrops\s*\(\s*\)\s*\{.*?try\s*\{.*?RtlGetVersion.*?\}\s*catch\s*\(\s*DllNotFoundException\s*\).*?return\s+false\s*;.*?catch\s*\(\s*EntryPointNotFoundException\s*\).*?return\s+false\s*;') {
    $failures.Add("System backdrop version detection must contain missing-DLL and missing-entry-point failures.")
}

if (-not $backdrop -or $backdropSource -notmatch '(?s)class\s+NativeDwmBackdropAdapter.*?SetBackdrop.*?try\s*\{.*?DwmSetWindowAttribute.*?\}\s*catch\s*\(\s*DllNotFoundException\s*\).*?return\s+false\s*;.*?catch\s*\(\s*EntryPointNotFoundException\s*\).*?return\s+false\s*;') {
    $failures.Add("System backdrop DWM application must contain missing-DLL and missing-entry-point solid fallbacks.")
}

if (-not $backdrop -or $backdropSource -notmatch '(?s)DwmSystemBackdropType\s*=\s*38.*?version\.Major\s*>=\s*10.*?version\.Build\s*>=\s*22000') {
    $failures.Add("System backdrop support must gate DWM attributes on Windows 11 build 22000 or later.")
}

if (-not $backdrop -or -not (Test-ApplyZeroHandleGuard $backdropSource)) {
    $failures.Add("BackdropService.Apply must return false for IntPtr.Zero before DwmSetWindowAttribute.")
}

$exe = Join-Path $root "LumaDeck.exe"
if (-not (Test-Path -LiteralPath $exe)) {
    $failures.Add("LumaDeck.exe must be built before optical foundation runtime verification.")
}
else {
    Add-Type -AssemblyName PresentationFramework
    $assembly = [Reflection.Assembly]::LoadFrom($exe)
    $flags = [Reflection.BindingFlags]::NonPublic -bor [Reflection.BindingFlags]::Static
    $instanceFlags = [Reflection.BindingFlags]::NonPublic -bor [Reflection.BindingFlags]::Instance
    $motionType = $assembly.GetType("LumaDeckApp.MotionPolicy", $true)
    $transparencyType = $assembly.GetType("LumaDeckApp.TransparencyPolicy", $true)
    $settingsType = $assembly.GetType("LumaDeckApp.AppSettings", $true)
    $backdropType = $assembly.GetType("LumaDeckApp.BackdropService", $true)
    $kindType = $assembly.GetType("LumaDeckApp.BackdropKind", $true)

    $motionFor = @($motionType.GetMethods($flags) | Where-Object {
        $_.Name -eq "For" -and $_.GetParameters().Count -eq 3
    }) | Select-Object -First 1
    $transparencyFor = @($transparencyType.GetMethods($flags) | Where-Object {
        $_.Name -eq "IsEnabled" -and $_.GetParameters().Count -eq 3
    }) | Select-Object -First 1

    if ($null -eq $motionFor -or $null -eq $transparencyFor) {
        $failures.Add("Policies must expose deterministic three-argument overloads for non-visible truth-table verification.")
    }
    else {
        $motionCases = @(
            @{ Name = "default enabled"; Settings = $null; SystemEnabled = $true; HighContrast = $false; Expected = $true },
            @{ Name = "user enabled"; Settings = $true; SystemEnabled = $true; HighContrast = $false; Expected = $true },
            @{ Name = "user disabled"; Settings = $false; SystemEnabled = $true; HighContrast = $false; Expected = $false },
            @{ Name = "Windows animation disabled"; Settings = $true; SystemEnabled = $false; HighContrast = $false; Expected = $false },
            @{ Name = "high contrast"; Settings = $true; SystemEnabled = $true; HighContrast = $true; Expected = $false }
        )
        foreach ($case in $motionCases) {
            $settings = $null
            if ($null -ne $case.Settings) {
                $settings = [Activator]::CreateInstance($settingsType, $true)
                $settingsType.GetProperty("EnableMotion").SetValue($settings, [bool]$case.Settings, $null)
            }
            $policyArguments = New-Object object[] 3
            $policyArguments[0] = $settings
            $policyArguments[1] = [bool]$case.SystemEnabled
            $policyArguments[2] = [bool]$case.HighContrast
            $policy = $motionFor.Invoke($null, $policyArguments)
            $actual = [bool]$policy.GetType().GetProperty("AnimationsEnabled", $instanceFlags).GetValue($policy, $null)
            if ($actual -ne [bool]$case.Expected) {
                $failures.Add("Motion policy truth-table case '$($case.Name)' returned $actual instead of $($case.Expected).")
            }
        }

        $transparencyCases = @(
            @{ Name = "default enabled"; Settings = $null; SystemEnabled = $true; HighContrast = $false; Expected = $true },
            @{ Name = "user enabled"; Settings = $true; SystemEnabled = $true; HighContrast = $false; Expected = $true },
            @{ Name = "user disabled"; Settings = $false; SystemEnabled = $true; HighContrast = $false; Expected = $false },
            @{ Name = "Windows transparency disabled"; Settings = $true; SystemEnabled = $false; HighContrast = $false; Expected = $false },
            @{ Name = "high contrast"; Settings = $true; SystemEnabled = $true; HighContrast = $true; Expected = $false }
        )
        foreach ($case in $transparencyCases) {
            $settings = $null
            if ($null -ne $case.Settings) {
                $settings = [Activator]::CreateInstance($settingsType, $true)
                $settingsType.GetProperty("EnableTransparency").SetValue($settings, [bool]$case.Settings, $null)
            }
            $policyArguments = New-Object object[] 3
            $policyArguments[0] = $settings
            $policyArguments[1] = [bool]$case.SystemEnabled
            $policyArguments[2] = [bool]$case.HighContrast
            $actual = [bool]$transparencyFor.Invoke($null, $policyArguments)
            if ($actual -ne [bool]$case.Expected) {
                $failures.Add("Transparency policy truth-table case '$($case.Name)' returned $actual instead of $($case.Expected).")
            }
        }
    }

    $apply = $backdropType.GetMethod(
        "Apply",
        $flags,
        $null,
        [Type[]]@(
            [System.Windows.Window],
            $kindType,
            [bool]
        ),
        $null)
    $mainWindow = [Enum]::Parse($kindType, "MainWindow")
    $applyArguments = New-Object object[] 3
    $applyArguments[0] = $null
    $applyArguments[1] = $mainWindow
    $applyArguments[2] = $true
    if ([bool]$apply.Invoke($null, $applyArguments)) {
        $failures.Add("BackdropService.Apply must keep the solid fallback for a null window.")
    }

    [System.Windows.Window]$uninitializedWindow = New-Object System.Windows.Window
    try {
        $applyArguments[0] = $uninitializedWindow
        if ([bool]$apply.Invoke($null, $applyArguments)) {
            $failures.Add("BackdropService.Apply must keep the solid fallback when the window handle is zero.")
        }
    }
    finally {
        $uninitializedWindow.Close()
    }
}

if ($failures.Count -gt 0) {
    $failures | ForEach-Object { Write-Host " - $_" }
    exit 1
}
Write-Host "PASS compact optical foundations and non-visible policy/backdrop checks are present."

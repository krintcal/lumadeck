param(
    [switch]$InteractiveGui
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$exe = Join-Path $root "LumaDeck.exe"
$diagnostics = Join-Path $root "runtime\diagnostics"
$flyoutPng = Join-Path $diagnostics "visual-flyout.png"
$flyoutDarkPng = Join-Path $diagnostics "visual-flyout-dark.png"
$displaysPng = Join-Path $diagnostics "visual-displays.png"
$displaysDarkPng = Join-Path $diagnostics "visual-displays-dark.png"
$quickPng = Join-Path $diagnostics "visual-quick.png"
$quickDarkPng = Join-Path $diagnostics "visual-quick-dark.png"
$settingsPng = Join-Path $diagnostics "visual-settings.png"
$settingsDarkPng = Join-Path $diagnostics "visual-settings-dark.png"
$aboutPng = Join-Path $diagnostics "visual-about.png"
$aboutDarkPng = Join-Path $diagnostics "visual-about-dark.png"
$legacyPanelPng = Join-Path $diagnostics "visual-panel.png"
$legacyPanelDarkPng = Join-Path $diagnostics "visual-panel-dark.png"
New-Item -ItemType Directory -Path $diagnostics -Force | Out-Null

$guiArtifacts = @(
    $flyoutPng,
    $flyoutDarkPng,
    $displaysPng,
    $displaysDarkPng,
    $quickPng,
    $quickDarkPng,
    $settingsPng,
    $settingsDarkPng,
    $aboutPng,
    $aboutDarkPng,
    $legacyPanelPng,
    $legacyPanelDarkPng)
foreach ($artifact in $guiArtifacts) {
    Remove-Item -LiteralPath $artifact -Force -ErrorAction SilentlyContinue
}

if (-not $InteractiveGui) {
    Write-Host "SKIP visual regression requires explicit -InteractiveGui permission."
    return
}

$previousSettingsRoot = $env:LUMADECK_SETTINGS_ROOT
$previousPreviewSettingsParent =
    $env:LUMADECK_PREVIEW_SETTINGS_PARENT
$settingsFixture = [IO.Path]::GetFullPath((Join-Path (
    Join-Path $diagnostics "isolated-settings") "visual-regression"))
$previewSettingsParent = [IO.Path]::GetFullPath(
    ([IO.Path]::Combine(
        $diagnostics,
        "isolated-settings",
        "visual-regression-preview")))
try {
    $env:LUMADECK_SETTINGS_ROOT = $settingsFixture
    $env:LUMADECK_PREVIEW_SETTINGS_PARENT =
        $previewSettingsParent
    New-Item -ItemType Directory `
        -Path $settingsFixture `
        -Force | Out-Null
    if (Test-Path -LiteralPath $previewSettingsParent) {
        Remove-Item `
            -LiteralPath $previewSettingsParent `
            -Recurse `
            -Force
    }
    New-Item -ItemType Directory `
        -Path $previewSettingsParent `
        -Force | Out-Null

$nativeCode = @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public static class VisualRegressionProbe
{
    private delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

    [DllImport("user32.dll")]
    private static extern bool EnumWindows(EnumWindowsProc enumProc, IntPtr lParam);

    [DllImport("user32.dll")]
    private static extern bool IsWindowVisible(IntPtr hWnd);

    [DllImport("user32.dll")]
    private static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);

    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint processId);

    [DllImport("user32.dll")]
    private static extern bool PrintWindow(IntPtr hWnd, IntPtr hdcBlt, uint flags);

    [StructLayout(LayoutKind.Sequential)]
    private struct RECT
    {
        public int Left;
        public int Top;
        public int Right;
        public int Bottom;
    }

    public sealed class WindowRect
    {
        public IntPtr Handle;
        public int Left;
        public int Top;
        public int Right;
        public int Bottom;
        public int Width { get { return Right - Left; } }
        public int Height { get { return Bottom - Top; } }
    }

    public static WindowRect[] GetVisibleWindowRects(int processId)
    {
        List<WindowRect> windows = new List<WindowRect>();
        EnumWindows(delegate(IntPtr hWnd, IntPtr lParam)
        {
            uint windowProcessId;
            GetWindowThreadProcessId(hWnd, out windowProcessId);
            if (windowProcessId != (uint)processId || !IsWindowVisible(hWnd))
            {
                return true;
            }

            RECT rect;
            if (!GetWindowRect(hWnd, out rect))
            {
                return true;
            }

            int width = rect.Right - rect.Left;
            int height = rect.Bottom - rect.Top;
            if (width < 120 || height < 100)
            {
                return true;
            }

            windows.Add(new WindowRect { Handle = hWnd, Left = rect.Left, Top = rect.Top, Right = rect.Right, Bottom = rect.Bottom });
            return true;
        }, IntPtr.Zero);

        return windows.ToArray();
    }

    public static bool CaptureWindow(IntPtr hWnd, IntPtr hdc)
    {
        const uint PW_RENDERFULLCONTENT = 0x00000002;
        return PrintWindow(hWnd, hdc, PW_RENDERFULLCONTENT);
    }
}
"@

Add-Type -TypeDefinition $nativeCode
Add-Type -AssemblyName System.Drawing

function Stop-VisualProcess {
    param([System.Diagnostics.Process]$Process)

    if ($null -eq $Process) {
        return
    }

    $Process.Refresh()
    if ($Process.HasExited) {
        return
    }

    $exitRequest = Start-Process `
        -FilePath $exe `
        -ArgumentList @("--exit") `
        -WindowStyle Hidden `
        -PassThru
    try {
        if (-not $exitRequest.WaitForExit(5000)) {
            Stop-Process `
                -Id $exitRequest.Id `
                -Force `
                -ErrorAction SilentlyContinue
        }
    }
    finally {
        $exitRequest.Dispose()
    }

    if ($Process.WaitForExit(5000)) {
        return
    }

    Stop-Process `
        -Id $Process.Id `
        -Force `
        -ErrorAction SilentlyContinue
    if (-not $Process.WaitForExit(5000)) {
        throw "Visual regression process $($Process.Id) ignored graceful --exit and forced termination."
    }
}

function Wait-ForWindow {
    param([int]$ProcessId)

    for ($i = 0; $i -lt 200; $i++) {
        Start-Sleep -Milliseconds 10
        $windows = @([VisualRegressionProbe]::GetVisibleWindowRects($ProcessId))
        if ($windows.Count -gt 0) {
            return ($windows | Sort-Object Width,Height -Descending | Select-Object -First 1)
        }
    }

    return $null
}

function Assert-FirstFrameReady {
    param(
        [string]$Path,
        [string]$Name,
        [long]$VisibleMilliseconds
    )

    if ($VisibleMilliseconds -gt 200) {
        Write-Host "FAIL $Name first-frame capture exceeded 200ms after window discovery. Actual=$($VisibleMilliseconds)ms."
        exit 17
    }

    $bitmap = [System.Drawing.Bitmap]::FromFile($Path)
    try {
        $blank = 0
        $sampled = 0
        $colors = New-Object 'System.Collections.Generic.HashSet[int]'
        $stepX = [Math]::Max(1, [Math]::Floor($bitmap.Width / 80))
        $stepY = [Math]::Max(1, [Math]::Floor($bitmap.Height / 60))
        for ($x = 0; $x -lt $bitmap.Width; $x += $stepX) {
            for ($y = 0; $y -lt $bitmap.Height; $y += $stepY) {
                $pixel = $bitmap.GetPixel($x, $y)
                $sampled += 1
                $colors.Add($pixel.ToArgb()) | Out-Null
                if ($pixel.A -lt 240 -or
                    ($pixel.R -ge 250 -and
                     $pixel.G -ge 250 -and
                     $pixel.B -ge 250)) {
                    $blank += 1
                }
            }
        }

        $blankRatio = if ($sampled -eq 0) { 1.0 } else {
            [double]$blank / $sampled
        }
        if ($blankRatio -ge 0.50 -or $colors.Count -lt 4) {
            Write-Host "FAIL $Name first frame is predominantly white/transparent or visually empty. BlankRatio=$([Math]::Round($blankRatio, 3)) Colors=$($colors.Count)."
            exit 18
        }

        Write-Host "METRIC $Name first-capture=$($VisibleMilliseconds)ms blank=$([Math]::Round($blankRatio * 100, 2))%."
    }
    finally {
        $bitmap.Dispose()
    }
}

function Capture-Rect {
    param($Rect, [string]$Path)

    if ($Rect.Width -le 0 -or $Rect.Height -le 0) {
        throw "Capture-Rect received invalid window bounds for handle $($Rect.Handle): $($Rect.Width)x$($Rect.Height)."
    }

    $bitmap = New-Object System.Drawing.Bitmap($Rect.Width, $Rect.Height)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    try {
        $hdc = $graphics.GetHdc()
        try {
            if (-not [VisualRegressionProbe]::CaptureWindow($Rect.Handle, $hdc)) {
                throw "PrintWindow failed for handle $($Rect.Handle)."
            }
        }
        finally {
            $graphics.ReleaseHdc($hdc)
        }
        $bitmap.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
    }
    finally {
        $graphics.Dispose()
        $bitmap.Dispose()
    }
}

function Capture-ProcessWindow {
    param([int]$ProcessId, [string]$Path, [string]$Name)

    $lastFailureMessage = $null
    for ($i = 0; $i -lt 6; $i++) {
        $rect = Wait-ForWindow -ProcessId $ProcessId
        if ($null -eq $rect) {
            continue
        }

        try {
            Capture-Rect -Rect $rect -Path $Path
            return
        }
        catch {
            $lastFailureMessage = $_.Exception.Message
            Start-Sleep -Milliseconds 300
        }
    }

    if ([string]::IsNullOrWhiteSpace($lastFailureMessage)) {
        Write-Host "FAIL could not capture $Name window."
    }
    else {
        Write-Host "FAIL could not capture $Name window. $lastFailureMessage"
    }
    exit 7
}

function Assert-VisualSignal {
    param([string]$Path, [string]$Name, [int]$MinimumColors = 12)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        Write-Host "FAIL $Name screenshot was not created."
        exit 1
    }

    $file = Get-Item -LiteralPath $Path
    if ($file.Length -lt 4000) {
        Write-Host "FAIL $Name screenshot is too small: $($file.Length) bytes."
        exit 2
    }

    $bitmap = [System.Drawing.Bitmap]::FromFile($Path)
    try {
        $colors = New-Object 'System.Collections.Generic.HashSet[int]'
        for ($x = 0; $x -lt $bitmap.Width; $x += [Math]::Max(1, [Math]::Floor($bitmap.Width / 16))) {
            for ($y = 0; $y -lt $bitmap.Height; $y += [Math]::Max(1, [Math]::Floor($bitmap.Height / 16))) {
                $colors.Add($bitmap.GetPixel($x, $y).ToArgb()) | Out-Null
            }
        }

        if ($colors.Count -lt $MinimumColors) {
            Write-Host "FAIL $Name screenshot does not contain enough visual variation. Colors=$($colors.Count)."
            exit 3
        }
    }
    finally {
        $bitmap.Dispose()
    }
}

function Assert-ActionContrast {
    param([string]$Path, [string]$Name)

    $bitmap = [System.Drawing.Bitmap]::FromFile($Path)
    try {
        $hasBright = $false
        $hasDark = $false
        $stepX = [Math]::Max(1, [Math]::Floor($bitmap.Width / 24))
        $stepY = [Math]::Max(1, [Math]::Floor($bitmap.Height / 24))

        for ($x = 0; $x -lt $bitmap.Width; $x += $stepX) {
            for ($y = 0; $y -lt $bitmap.Height; $y += $stepY) {
                $pixel = $bitmap.GetPixel($x, $y)
                $luminance = [int][Math]::Round((0.2126 * $pixel.R) + (0.7152 * $pixel.G) + (0.0722 * $pixel.B))
                if ($luminance -gt 220) {
                    $hasBright = $true
                }

                if ($luminance -le 45) {
                    $hasDark = $true
                }

                if ($hasBright -and $hasDark) {
                    return
                }
            }
        }

        if (-not $hasBright -or -not $hasDark) {
            Write-Host "FAIL $Name screenshot is missing action contrast. BrightAbove220=$hasBright DarkBelow45=$hasDark."
            exit 8
        }
    }
    finally {
        $bitmap.Dispose()
    }
}

function Assert-PanelComposition {
    param([string]$Path, [string]$Name)

    $bitmap = [System.Drawing.Bitmap]::FromFile($Path)
    try {
        if ($bitmap.Width -lt 600 -or $bitmap.Width -gt 820) {
            Write-Host "FAIL $Name width is outside the compact full-panel range: $($bitmap.Width)px."
            exit 12
        }

        if ($bitmap.Height -lt 340 -or $bitmap.Height -gt 900) {
            Write-Host "FAIL $Name height is outside the content-driven full-panel range: $($bitmap.Height)px."
            exit 13
        }

        $lowerStart = [Math]::Floor($bitmap.Height * 0.62)
        $lowerColors = New-Object 'System.Collections.Generic.HashSet[int]'
        $stepX = [Math]::Max(1, [Math]::Floor($bitmap.Width / 40))
        $stepY = [Math]::Max(1, [Math]::Floor(($bitmap.Height - $lowerStart) / 24))
        for ($x = 0; $x -lt $bitmap.Width; $x += $stepX) {
            for ($y = $lowerStart; $y -lt $bitmap.Height; $y += $stepY) {
                $lowerColors.Add($bitmap.GetPixel($x, $y).ToArgb()) | Out-Null
            }
        }

        if ($lowerColors.Count -lt 8) {
            Write-Host "FAIL $Name lower panel is visually empty. SampledColors=$($lowerColors.Count)."
            exit 14
        }
    }
    finally {
        $bitmap.Dispose()
    }
}

function Assert-SettingsComposition {
    param([string]$Path, [string]$Name)

    $bitmap = [System.Drawing.Bitmap]::FromFile($Path)
    try {
        if ($bitmap.Width -lt 680 -or $bitmap.Width -gt 900) {
            Write-Host "FAIL $Name width is outside the compact settings range: $($bitmap.Width)px."
            exit 15
        }

        if ($bitmap.Height -lt 440 -or $bitmap.Height -gt 650) {
            Write-Host "FAIL $Name height is outside the compact settings range: $($bitmap.Height)px."
            exit 16
        }
    }
    finally {
        $bitmap.Dispose()
    }
}

function Invoke-Capture {
    param(
        [string[]]$Arguments,
        [string]$Path,
        [string]$Name,
        [string]$FailureMessage,
        [int]$FailureCode
    )

    $firstFramePath = Join-Path `
        ([IO.Path]::GetDirectoryName($Path)) `
        (([IO.Path]::GetFileNameWithoutExtension($Path)) + "-first-frame.png")
    Remove-Item -LiteralPath $firstFramePath -Force -ErrorAction SilentlyContinue
    $firstVisible = [Diagnostics.Stopwatch]::StartNew()
    $process = Start-Process -FilePath $exe -ArgumentList $Arguments -PassThru
    try {
        $rect = Wait-ForWindow -ProcessId $process.Id
        if ($null -eq $rect) {
            Write-Host "FAIL $FailureMessage"
            exit $FailureCode
        }

        $firstVisible.Restart()
        Capture-Rect -Rect $rect -Path $firstFramePath
        Assert-FirstFrameReady `
            -Path $firstFramePath `
            -Name $Name `
            -VisibleMilliseconds $firstVisible.ElapsedMilliseconds
        Start-Sleep -Milliseconds 500
        Capture-ProcessWindow -ProcessId $process.Id -Path $Path -Name $Name
    }
    finally {
        Stop-VisualProcess -Process $process
    }
}

$existing = @(Get-Process LumaDeck -ErrorAction SilentlyContinue)
if ($existing.Count -gt 0) {
    Write-Host "FAIL LumaDeck is already running. Close it first or run LumaDeck.exe --exit."
    exit 4
}

Invoke-Capture -Arguments @("--preview-flyout", "--visual-theme-light") -Path $flyoutPng -Name "tray flyout (light)" -FailureMessage "no light tray flyout preview window was available for visual regression." -FailureCode 5
Invoke-Capture -Arguments @("--preview-flyout", "--visual-theme-dark") -Path $flyoutDarkPng -Name "tray flyout (dark)" -FailureMessage "no dark tray flyout preview window was available for visual regression." -FailureCode 6
Invoke-Capture -Arguments @("--preview-page", "displays", "--visual-theme-light", "--visual-scale", "100") -Path $displaysPng -Name "displays (light)" -FailureMessage "no light displays preview window was available for visual regression." -FailureCode 7
Invoke-Capture -Arguments @("--preview-page", "displays", "--visual-theme-dark", "--visual-scale", "100") -Path $displaysDarkPng -Name "displays (dark)" -FailureMessage "no dark displays preview window was available for visual regression." -FailureCode 8
Invoke-Capture -Arguments @("--preview-page", "quick", "--visual-theme-light", "--visual-scale", "100") -Path $quickPng -Name "quick (light)" -FailureMessage "no light quick preview window was available for visual regression." -FailureCode 9
Invoke-Capture -Arguments @("--preview-page", "quick", "--visual-theme-dark", "--visual-scale", "100") -Path $quickDarkPng -Name "quick (dark)" -FailureMessage "no dark quick preview window was available for visual regression." -FailureCode 10
Invoke-Capture -Arguments @("--preview-page", "settings", "--visual-theme-light", "--visual-scale", "100") -Path $settingsPng -Name "settings (light)" -FailureMessage "no light settings preview window was available for visual regression." -FailureCode 7
Invoke-Capture -Arguments @("--preview-page", "settings", "--visual-theme-dark", "--visual-scale", "100") -Path $settingsDarkPng -Name "settings (dark)" -FailureMessage "no dark settings preview window was available for visual regression." -FailureCode 9
Invoke-Capture -Arguments @("--preview-page", "about", "--visual-theme-light", "--visual-scale", "100") -Path $aboutPng -Name "about (light)" -FailureMessage "no light about preview window was available for visual regression." -FailureCode 13
Invoke-Capture -Arguments @("--preview-page", "about", "--visual-theme-dark", "--visual-scale", "100") -Path $aboutDarkPng -Name "about (dark)" -FailureMessage "no dark about preview window was available for visual regression." -FailureCode 14

Assert-VisualSignal -Path $flyoutPng -Name "tray flyout"
Assert-ActionContrast -Path $flyoutPng -Name "tray flyout"
Assert-VisualSignal -Path $flyoutDarkPng -Name "tray flyout dark"
Assert-ActionContrast -Path $flyoutDarkPng -Name "tray flyout dark"
foreach ($pageArtifact in @(
    @{ Path = $displaysPng; Name = "displays" },
    @{ Path = $displaysDarkPng; Name = "displays dark" },
    @{ Path = $quickPng; Name = "quick" },
    @{ Path = $quickDarkPng; Name = "quick dark" },
    @{ Path = $aboutPng; Name = "about" },
    @{ Path = $aboutDarkPng; Name = "about dark" })) {
    Assert-VisualSignal -Path $pageArtifact.Path -Name $pageArtifact.Name
    Assert-ActionContrast -Path $pageArtifact.Path -Name $pageArtifact.Name
}
Assert-VisualSignal -Path $settingsPng -Name "settings" -MinimumColors 10
Assert-ActionContrast -Path $settingsPng -Name "settings"
Assert-SettingsComposition -Path $settingsPng -Name "settings"
Assert-VisualSignal -Path $settingsDarkPng -Name "settings dark" -MinimumColors 10
Assert-ActionContrast -Path $settingsDarkPng -Name "settings dark"
Assert-SettingsComposition -Path $settingsDarkPng -Name "settings dark"
Assert-PanelComposition -Path $displaysPng -Name "displays"
Assert-PanelComposition -Path $displaysDarkPng -Name "displays dark"

Write-Host "PASS visual regression captured nonblank first frames and settled light/dark views for the flyout and all product pages."
}
finally {
    if ($null -eq $previousSettingsRoot) {
        Remove-Item Env:LUMADECK_SETTINGS_ROOT -ErrorAction SilentlyContinue
    }
    else {
        $env:LUMADECK_SETTINGS_ROOT = $previousSettingsRoot
    }
    if ($null -eq $previousPreviewSettingsParent) {
        Remove-Item `
            Env:LUMADECK_PREVIEW_SETTINGS_PARENT `
            -ErrorAction SilentlyContinue
    }
    else {
        $env:LUMADECK_PREVIEW_SETTINGS_PARENT =
            $previousPreviewSettingsParent
    }
    if (Test-Path -LiteralPath $settingsFixture) {
        Remove-Item -LiteralPath $settingsFixture -Recurse -Force
    }
    if (Test-Path -LiteralPath $previewSettingsParent) {
        Remove-Item `
            -LiteralPath $previewSettingsParent `
            -Recurse `
            -Force
    }
}

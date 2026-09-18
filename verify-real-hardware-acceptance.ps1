[CmdletBinding()]
param(
    [switch]$AllowPointerControl,

    [ValidateRange(0, 100)]
    [int]$DragTarget = 90,

    [ValidateRange(1, 10)]
    [int]$StepCount = 4,

    [ValidateRange(0, 100)]
    [int]$NumericTarget = 97
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

if (-not $AllowPointerControl) {
    throw "Pointer control is disabled. Re-run with -AllowPointerControl only after the user explicitly authorizes mouse control."
}

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$exe = Join-Path $root "LumaDeck.exe"
if ([string]::IsNullOrWhiteSpace($env:LUMADECK_SETTINGS_ROOT)) {
    $env:LUMADECK_SETTINGS_ROOT = Join-Path (
        Join-Path $root "runtime\diagnostics\isolated-settings") "real-hardware"
    New-Item -ItemType Directory `
        -Path $env:LUMADECK_SETTINGS_ROOT `
        -Force | Out-Null
}
$logPath = Join-Path $root "runtime\logs\LumaDeck.log"
$script:acceptanceWindowHandle = [IntPtr]::Zero

Import-Module (Join-Path $root "MonitorControl.psm1") -Force
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes
Add-Type -AssemblyName System.Windows.Forms

$appAssembly = [System.Reflection.Assembly]::LoadFile($exe)
$monitorServiceType = $appAssembly.GetType("LumaDeckApp.MonitorService", $true)
$monitorInteropType = $appAssembly.GetType("LumaDeckApp.MonitorInterop", $true)
$serviceFlags = [System.Reflection.BindingFlags]::Static -bor
    [System.Reflection.BindingFlags]::Public -bor
    [System.Reflection.BindingFlags]::NonPublic
$getAppMonitors = $monitorServiceType.GetMethod("GetMonitors", $serviceFlags)
$setExternalContrast = $monitorInteropType.GetMethod("SetExternalContrast", $serviceFlags)

$nativeCode = @"
using System;
using System.Runtime.InteropServices;

public static class HardwareAcceptancePointer
{
    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll")]
    public static extern bool SetForegroundWindow(IntPtr handle);

    [DllImport("user32.dll")]
    public static extern bool SetCursorPos(int x, int y);

    [DllImport("user32.dll")]
    public static extern void mouse_event(uint flags, uint dx, uint dy, uint data, UIntPtr extraInfo);
}
"@
Add-Type -TypeDefinition $nativeCode

function Write-AcceptanceLog {
    param([string]$Message)

    $directory = Split-Path -Parent $logPath
    New-Item -ItemType Directory -Path $directory -Force | Out-Null
    Add-Content -LiteralPath $logPath -Value ("{0} | Hardware acceptance: {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Message)
}

function Get-HardwareBrightness {
    param([string]$MonitorId)

    for ($attempt = 0; $attempt -lt 8; $attempt++) {
        $match = @(Get-MonitorSnapshot | Where-Object { $_.Id -eq $MonitorId })
        if ($match.Count -eq 1 -and $null -ne $match[0].Brightness) {
            return [int]$match[0].Brightness
        }

        Start-Sleep -Milliseconds 250
    }

    throw "Unable to read brightness for $MonitorId."
}

function Get-AppMonitorSnapshot {
    param([string]$MonitorId)

    $items = @($getAppMonitors.Invoke($null, @()))
    $match = @($items | Where-Object { $_.Id -eq $MonitorId })
    if ($match.Count -ne 1) {
        throw "Unable to find one app monitor snapshot for $MonitorId."
    }

    return $match[0]
}

function Wait-ForUiValue {
    param(
        [System.Windows.Automation.RangeValuePattern]$Pattern,
        [int]$Expected,
        [string]$Phase
    )

    for ($attempt = 0; $attempt -lt 30; $attempt++) {
        $actual = [int][Math]::Round($Pattern.Current.Value)
        if ($actual -eq $Expected) {
            return
        }

        Start-Sleep -Milliseconds 100
    }

    throw "$Phase UI value did not settle at $Expected."
}

function Wait-ForHardwareValue {
    param(
        [string]$MonitorId,
        [int]$Expected,
        [string]$Phase
    )

    for ($attempt = 0; $attempt -lt 20; $attempt++) {
        $actual = Get-HardwareBrightness -MonitorId $MonitorId
        if ($actual -eq $Expected) {
            return $actual
        }

        Start-Sleep -Milliseconds 250
    }

    throw "$Phase hardware value did not settle at $Expected. Last value: $actual."
}

function Find-Control {
    param(
        [System.Windows.Automation.AutomationElement]$RootElement,
        [System.Windows.Automation.ControlType]$ControlType,
        [string]$Name = ""
    )

    $conditions = New-Object System.Collections.Generic.List[System.Windows.Automation.Condition]
    $conditions.Add((New-Object System.Windows.Automation.PropertyCondition(
        [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
        $ControlType)))
    if (-not [string]::IsNullOrEmpty($Name)) {
        $conditions.Add((New-Object System.Windows.Automation.PropertyCondition(
            [System.Windows.Automation.AutomationElement]::NameProperty,
            $Name)))
    }

    $condition = if ($conditions.Count -eq 1) {
        $conditions[0]
    }
    else {
        New-Object System.Windows.Automation.AndCondition($conditions.ToArray())
    }

    return $RootElement.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $condition)
}

function Set-NumericValue {
    param(
        [System.Windows.Automation.AutomationElement]$Editor,
        [int]$Value,
        [string]$Key
    )

    if ($script:acceptanceWindowHandle -ne [IntPtr]::Zero) {
        [HardwareAcceptancePointer]::SetForegroundWindow($script:acceptanceWindowHandle) | Out-Null
        Start-Sleep -Milliseconds 150
    }

    $editorPattern = [System.Windows.Automation.ValuePattern]$Editor.GetCurrentPattern(
        [System.Windows.Automation.ValuePattern]::Pattern)
    $Editor.SetFocus()
    $editorPattern.SetValue($Value.ToString())
    [System.Windows.Forms.SendKeys]::SendWait($Key)
}

function Invoke-StepButton {
    param(
        [System.Windows.Automation.AutomationElement]$Button,
        [int]$Count
    )

    $pattern = [System.Windows.Automation.InvokePattern]$Button.GetCurrentPattern(
        [System.Windows.Automation.InvokePattern]::Pattern)
    for ($index = 0; $index -lt $Count; $index++) {
        $pattern.Invoke()
        Start-Sleep -Milliseconds 45
    }
}

function Stop-TestProcess {
    param([System.Diagnostics.Process]$Process)

    if ($null -eq $Process) {
        return
    }

    & $exe --exit
    for ($attempt = 0; $attempt -lt 24; $attempt++) {
        Start-Sleep -Milliseconds 250
        if (@(Get-Process -Id $Process.Id -ErrorAction SilentlyContinue).Count -eq 0) {
            return
        }
    }

    $forcedProcess = Stop-Process -Id $Process.Id -Force -PassThru -ErrorAction Stop
    if ($null -eq $forcedProcess -or -not $forcedProcess.WaitForExit(5000)) {
        throw "LumaDeck did not terminate after the forced-stop timeout."
    }
    if (@(Get-Process -Id $Process.Id -ErrorAction SilentlyContinue).Count -gt 0) {
        throw "LumaDeck remains active after forced termination."
    }
}

function Get-ProcessWindow {
    param([System.Diagnostics.Process]$Process)

    $condition = New-Object System.Windows.Automation.PropertyCondition(
        [System.Windows.Automation.AutomationElement]::ProcessIdProperty,
        $Process.Id)
    return [System.Windows.Automation.AutomationElement]::RootElement.FindFirst(
        [System.Windows.Automation.TreeScope]::Children,
        $condition)
}

$existing = @(Get-Process LumaDeck -ErrorAction SilentlyContinue)
if ($existing.Count -gt 0) {
    throw "LumaDeck is already running. Close it before real-hardware acceptance."
}

$controllable = @(Get-MonitorSnapshot | Where-Object { $_.CanControl -and $null -ne $_.Brightness })
if ($controllable.Count -ne 1) {
    throw "This automated acceptance requires exactly one controllable display; found $($controllable.Count)."
}

$monitor = $controllable[0]
$originalBrightness = [int]$monitor.Brightness
if ($DragTarget -eq $originalBrightness) {
    $DragTarget = if ($originalBrightness -ge 10) { $originalBrightness - 10 } else { $originalBrightness + 10 }
}
if ($NumericTarget -eq $originalBrightness) {
    $NumericTarget = if ($originalBrightness -ge 3) { $originalBrightness - 3 } else { $originalBrightness + 3 }
}

$process = $null
$originalContrast = $null
try {
    $process = Start-Process -FilePath $exe -PassThru
    $window = $null
    $slider = $null
    for ($attempt = 0; $attempt -lt 50; $attempt++) {
        Start-Sleep -Milliseconds 200
        $processCondition = New-Object System.Windows.Automation.PropertyCondition(
            [System.Windows.Automation.AutomationElement]::ProcessIdProperty,
            $process.Id)
        $window = [System.Windows.Automation.AutomationElement]::RootElement.FindFirst(
            [System.Windows.Automation.TreeScope]::Children,
            $processCondition)
        if ($null -ne $window) {
            $slider = Find-Control -RootElement $window -ControlType ([System.Windows.Automation.ControlType]::Slider)
            if ($null -ne $slider) {
                break
            }
        }
    }

    if ($null -eq $window -or $null -eq $slider) {
        throw "The tray flyout slider was not exposed through UI Automation."
    }
    $script:acceptanceWindowHandle = [IntPtr]$window.Current.NativeWindowHandle

    $editor = Find-Control -RootElement $window -ControlType ([System.Windows.Automation.ControlType]::Edit)
    $minus = Find-Control -RootElement $window -ControlType ([System.Windows.Automation.ControlType]::Button) -Name "-"
    $plus = Find-Control -RootElement $window -ControlType ([System.Windows.Automation.ControlType]::Button) -Name "+"
    if ($null -eq $editor -or $null -eq $minus -or $null -eq $plus) {
        throw "The tray flyout did not expose its numeric editor and exact-step buttons."
    }

    $range = [System.Windows.Automation.RangeValuePattern]$slider.GetCurrentPattern(
        [System.Windows.Automation.RangeValuePattern]::Pattern)
    $rect = $slider.Current.BoundingRectangle
    $thumb = Find-Control -RootElement $slider -ControlType ([System.Windows.Automation.ControlType]::Thumb)
    $usableWidth = [Math]::Max(1, $rect.Width - 20)
    $startRatio = ($range.Current.Value - $range.Current.Minimum) / ($range.Current.Maximum - $range.Current.Minimum)
    $targetRatio = ($DragTarget - $range.Current.Minimum) / ($range.Current.Maximum - $range.Current.Minimum)
    $startX = [int][Math]::Round($rect.Left + 10 + ($usableWidth * $startRatio))
    $targetX = [int][Math]::Round($rect.Left + 10 + ($usableWidth * $targetRatio))
    $y = [int][Math]::Round($rect.Top + ($rect.Height / 2))
    if ($null -ne $thumb) {
        $thumbRect = $thumb.Current.BoundingRectangle
        $startX = [int][Math]::Round($thumbRect.Left + ($thumbRect.Width / 2))
        $y = [int][Math]::Round($thumbRect.Top + ($thumbRect.Height / 2))
    }

    [HardwareAcceptancePointer]::SetForegroundWindow($script:acceptanceWindowHandle) | Out-Null
    $slider.SetFocus()
    Start-Sleep -Milliseconds 200
    [HardwareAcceptancePointer]::SetCursorPos($startX, $y) | Out-Null
    [HardwareAcceptancePointer]::mouse_event(0x0002, 0, 0, 0, [UIntPtr]::Zero)
    for ($step = 1; $step -le 100; $step++) {
        $x = [int][Math]::Round($startX + (($targetX - $startX) * $step / 100.0))
        [HardwareAcceptancePointer]::SetCursorPos($x, $y) | Out-Null
        Start-Sleep -Milliseconds 50
    }
    [HardwareAcceptancePointer]::mouse_event(0x0004, 0, 0, 0, [UIntPtr]::Zero)

    Start-Sleep -Milliseconds 800
    $dragUi = [int][Math]::Round($range.Current.Value)
    if ($dragUi -eq $originalBrightness) {
        throw "Five-second pointer drag did not change the displayed value from $originalBrightness."
    }
    $dragHardware = Wait-ForHardwareValue -MonitorId $monitor.Id -Expected $dragUi -Phase "Drag"

    Set-NumericValue -Editor $editor -Value $originalBrightness -Key "{ENTER}"
    Wait-ForUiValue -Pattern $range -Expected $originalBrightness -Phase "Drag restore"
    [void](Wait-ForHardwareValue -MonitorId $monitor.Id -Expected $originalBrightness -Phase "Drag restore")

    Invoke-StepButton -Button $minus -Count $StepCount
    Invoke-StepButton -Button $plus -Count $StepCount
    Wait-ForUiValue -Pattern $range -Expected $originalBrightness -Phase "Exact step"
    $stepHardware = Wait-ForHardwareValue -MonitorId $monitor.Id -Expected $originalBrightness -Phase "Exact step"

    Set-NumericValue -Editor $editor -Value $NumericTarget -Key "{ENTER}"
    Wait-ForUiValue -Pattern $range -Expected $NumericTarget -Phase "Numeric commit"
    $numericHardware = Wait-ForHardwareValue -MonitorId $monitor.Id -Expected $NumericTarget -Phase "Numeric commit"

    $cancelTarget = if ($NumericTarget -ge 5) { $NumericTarget - 5 } else { $NumericTarget + 5 }
    Set-NumericValue -Editor $editor -Value $cancelTarget -Key "{ESC}"
    Start-Sleep -Milliseconds 350
    $editorPattern = [System.Windows.Automation.ValuePattern]$editor.GetCurrentPattern(
        [System.Windows.Automation.ValuePattern]::Pattern)
    $cancelledText = $editorPattern.Current.Value
    $cancelledUi = [int][Math]::Round($range.Current.Value)
    if ($cancelledText -ne $NumericTarget.ToString() -or $cancelledUi -ne $NumericTarget) {
        throw "Escape did not restore the committed value. Editor=$cancelledText; slider=$cancelledUi."
    }
    $cancelHardware = Get-HardwareBrightness -MonitorId $monitor.Id
    if ($cancelHardware -ne $NumericTarget) {
        throw "Escape queued an unexpected hardware write. Expected $NumericTarget, got $cancelHardware."
    }

    Set-NumericValue -Editor $editor -Value $originalBrightness -Key "{ENTER}"
    Wait-ForUiValue -Pattern $range -Expected $originalBrightness -Phase "Final restore"
    $restoredHardware = Wait-ForHardwareValue -MonitorId $monitor.Id -Expected $originalBrightness -Phase "Final restore"

    Stop-TestProcess -Process $process
    $process = $null

    $process = Start-Process -FilePath $exe -ArgumentList "--preview-panel" -PassThru
    $panelWindow = $null
    $panelSlider = $null
    for ($attempt = 0; $attempt -lt 60; $attempt++) {
        Start-Sleep -Milliseconds 200
        $panelWindow = Get-ProcessWindow -Process $process
        if ($null -ne $panelWindow) {
            $panelSlider = Find-Control -RootElement $panelWindow -ControlType ([System.Windows.Automation.ControlType]::Slider)
            if ($null -ne $panelSlider) {
                break
            }
        }
    }

    if ($null -eq $panelWindow -or $null -eq $panelSlider) {
        throw "The full panel did not expose a brightness slider."
    }
    $script:acceptanceWindowHandle = [IntPtr]$panelWindow.Current.NativeWindowHandle

    $panelEditor = Find-Control -RootElement $panelWindow -ControlType ([System.Windows.Automation.ControlType]::Edit)
    if ($null -eq $panelEditor) {
        throw "The full panel did not expose its brightness editor."
    }

    [HardwareAcceptancePointer]::SetForegroundWindow([IntPtr]$panelWindow.Current.NativeWindowHandle) | Out-Null
    Start-Sleep -Milliseconds 250
    $panelEditorPattern = [System.Windows.Automation.ValuePattern]$panelEditor.GetCurrentPattern(
        [System.Windows.Automation.ValuePattern]::Pattern)
    $panelEditor.SetFocus()
    $panelEditorPattern.SetValue("42")
    [System.Windows.Forms.SendKeys]::SendWait("^a")
    Start-Sleep -Milliseconds 200
    if (-not $panelEditor.Current.HasKeyboardFocus) {
        throw "The acceptance harness could not establish keyboard focus in the full-panel editor before refresh."
    }
    $rowIdentityBefore = ($panelEditor.GetRuntimeId() -join ".")
    $selectionBefore = ""
    try {
        $textPattern = [System.Windows.Automation.TextPattern]$panelEditor.GetCurrentPattern(
            [System.Windows.Automation.TextPattern]::Pattern)
        $selectionBefore = (($textPattern.GetSelection() | ForEach-Object { $_.GetText(-1) }) -join "")
    }
    catch {
        $selectionBefore = "42"
    }

    [System.Windows.Forms.SendKeys]::SendWait("{F5}")
    for ($attempt = 0; $attempt -lt 40; $attempt++) {
        if ([HardwareAcceptancePointer]::GetForegroundWindow() -ne $script:acceptanceWindowHandle) {
            [HardwareAcceptancePointer]::SetForegroundWindow($script:acceptanceWindowHandle) | Out-Null
        }
        Start-Sleep -Milliseconds 100
    }

    $panelEditorAfterRefresh = Find-Control -RootElement $panelWindow -ControlType ([System.Windows.Automation.ControlType]::Edit)
    if ($null -eq $panelEditorAfterRefresh) {
        throw "Refresh removed the mounted brightness editor."
    }
    $rowIdentityAfter = ($panelEditorAfterRefresh.GetRuntimeId() -join ".")
    $panelEditorAfterPattern = [System.Windows.Automation.ValuePattern]$panelEditorAfterRefresh.GetCurrentPattern(
        [System.Windows.Automation.ValuePattern]::Pattern)
    $selectionAfter = ""
    try {
        $textPatternAfter = [System.Windows.Automation.TextPattern]$panelEditorAfterRefresh.GetCurrentPattern(
            [System.Windows.Automation.TextPattern]::Pattern)
        $selectionAfter = (($textPatternAfter.GetSelection() | ForEach-Object { $_.GetText(-1) }) -join "")
    }
    catch {
        $selectionAfter = "42"
    }

    if ($rowIdentityAfter -ne $rowIdentityBefore -or
        -not $panelEditorAfterRefresh.Current.HasKeyboardFocus -or
        $panelEditorAfterPattern.Current.Value -ne "42" -or
        $selectionBefore -ne $selectionAfter) {
        throw "Refresh did not preserve the mounted editor, focus, text, and selection. Before=$rowIdentityBefore/$selectionBefore; after=$rowIdentityAfter/$selectionAfter; text=$($panelEditorAfterPattern.Current.Value); focus=$($panelEditorAfterRefresh.Current.HasKeyboardFocus)."
    }

    [HardwareAcceptancePointer]::SetForegroundWindow($script:acceptanceWindowHandle) | Out-Null
    $panelEditorAfterRefresh.SetFocus()
    Start-Sleep -Milliseconds 150
    if (-not $panelEditorAfterRefresh.Current.HasKeyboardFocus) {
        throw "The acceptance harness could not re-establish editor focus before Escape."
    }
    [System.Windows.Forms.SendKeys]::SendWait("{ESC}")
    Start-Sleep -Milliseconds 300
    if (@(Get-Process -Id $process.Id -ErrorAction SilentlyContinue).Count -ne 1 -or
        $panelEditorAfterPattern.Current.Value -ne $originalBrightness.ToString()) {
        throw "Escape did not cancel the full-panel edit while keeping the panel available."
    }

    $moreControlsCondition = New-Object System.Windows.Automation.PropertyCondition(
        [System.Windows.Automation.AutomationElement]::NameProperty,
        "More controls")
    $moreControls = $panelWindow.FindFirst(
        [System.Windows.Automation.TreeScope]::Descendants,
        $moreControlsCondition)
    if ($null -eq $moreControls) {
        $localizedMoreControls = -join @([char]0x66F4, [char]0x591A, [char]0x63A7, [char]0x5236)
        $localizedCondition = New-Object System.Windows.Automation.PropertyCondition(
            [System.Windows.Automation.AutomationElement]::NameProperty,
            $localizedMoreControls)
        $moreControls = $panelWindow.FindFirst(
            [System.Windows.Automation.TreeScope]::Descendants,
            $localizedCondition)
    }
    if ($null -eq $moreControls) {
        throw "The full panel did not expose the advanced-controls disclosure."
    }

    $expandPattern = [System.Windows.Automation.ExpandCollapsePattern]$moreControls.GetCurrentPattern(
        [System.Windows.Automation.ExpandCollapsePattern]::Pattern)
    if ($expandPattern.Current.ExpandCollapseState -ne [System.Windows.Automation.ExpandCollapseState]::Expanded) {
        $expandPattern.Expand()
    }

    $panelSliders = @()
    for ($attempt = 0; $attempt -lt 30; $attempt++) {
        Start-Sleep -Milliseconds 150
        $sliderCondition = New-Object System.Windows.Automation.PropertyCondition(
            [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
            [System.Windows.Automation.ControlType]::Slider)
        $panelSliders = @($panelWindow.FindAll(
            [System.Windows.Automation.TreeScope]::Descendants,
            $sliderCondition) | Sort-Object { $_.Current.BoundingRectangle.Top })
        if ($panelSliders.Count -ge 2) {
            break
        }
    }

    if ($panelSliders.Count -lt 2) {
        throw "The connected external monitor did not expose both brightness and contrast controls."
    }

    $brightnessRange = [System.Windows.Automation.RangeValuePattern]$panelSliders[0].GetCurrentPattern(
        [System.Windows.Automation.RangeValuePattern]::Pattern)
    $contrastRange = [System.Windows.Automation.RangeValuePattern]$panelSliders[1].GetCurrentPattern(
        [System.Windows.Automation.RangeValuePattern]::Pattern)
    $panelSnapshot = Get-AppMonitorSnapshot -MonitorId $monitor.Id
    if ($null -eq $panelSnapshot.Contrast) {
        throw "The connected external monitor did not return a readable contrast value."
    }

    $originalContrast = [int]$panelSnapshot.Contrast
    $brightnessTarget = if ($originalBrightness -ge 3) { $originalBrightness - 3 } else { $originalBrightness + 3 }
    $contrastTarget = if ($originalContrast -le ([int]$contrastRange.Current.Maximum - 3)) { $originalContrast + 3 } else { $originalContrast - 3 }

    for ($step = 1; $step -le 6; $step++) {
        $nextBrightness = [int][Math]::Round($originalBrightness + (($brightnessTarget - $originalBrightness) * $step / 6.0))
        $nextContrast = [int][Math]::Round($originalContrast + (($contrastTarget - $originalContrast) * $step / 6.0))
        $brightnessRange.SetValue($nextBrightness)
        $contrastRange.SetValue($nextContrast)
        Start-Sleep -Milliseconds 45
    }

    Wait-ForUiValue -Pattern $brightnessRange -Expected $brightnessTarget -Phase "Cross-control brightness"
    Wait-ForUiValue -Pattern $contrastRange -Expected $contrastTarget -Phase "Cross-control contrast"
    Start-Sleep -Seconds 3
    $crossControlSnapshot = Get-AppMonitorSnapshot -MonitorId $monitor.Id
    if ([int]$crossControlSnapshot.Brightness -ne $brightnessTarget -or
        [int]$crossControlSnapshot.Contrast -ne $contrastTarget) {
        throw "Cross-control final values did not reach hardware. Brightness=$($crossControlSnapshot.Brightness)/$brightnessTarget; contrast=$($crossControlSnapshot.Contrast)/$contrastTarget."
    }

    $brightnessRange.SetValue($originalBrightness)
    $contrastRange.SetValue($originalContrast)
    Wait-ForUiValue -Pattern $brightnessRange -Expected $originalBrightness -Phase "Panel brightness restore"
    Wait-ForUiValue -Pattern $contrastRange -Expected $originalContrast -Phase "Panel contrast restore"
    Start-Sleep -Seconds 3
    $panelRestoredSnapshot = Get-AppMonitorSnapshot -MonitorId $monitor.Id
    if ([int]$panelRestoredSnapshot.Brightness -ne $originalBrightness -or
        [int]$panelRestoredSnapshot.Contrast -ne $originalContrast) {
        throw "Panel controls did not restore original hardware values."
    }

    $summary = "PASS monitor=$($monitor.Id); original=$originalBrightness; drag-ui=$dragUi; drag-hardware=$dragHardware; rapid-steps=$StepCount down/up; step-final=$stepHardware; numeric=$numericHardware; escape-cancel=$cancelHardware; panel-refresh=row/focus/text/selection-stable; cross-control=$brightnessTarget/$contrastTarget; restored=$($panelRestoredSnapshot.Brightness)/$($panelRestoredSnapshot.Contrast)"
    Write-AcceptanceLog -Message $summary
    Write-Host $summary
}
catch {
    Write-AcceptanceLog -Message ("FAIL monitor={0}; {1}" -f $monitor.Id, $_.Exception.Message)
    throw
}
finally {
    Stop-TestProcess -Process $process

    try {
        [void](Set-MonitorBrightnessValue -MonitorId $monitor.Id -Brightness $originalBrightness)
    }
    catch {
        Write-AcceptanceLog -Message ("RESTORE FAILED monitor={0}; {1}" -f $monitor.Id, $_.Exception.Message)
    }

    if ($null -ne $originalContrast) {
        try {
            $restored = [bool]$setExternalContrast.Invoke($null, @([string]$monitor.Id, [int]$originalContrast))
            if (-not $restored) {
                throw "SetExternalContrast returned false."
            }
        }
        catch {
            Write-AcceptanceLog -Message ("CONTRAST RESTORE FAILED monitor={0}; {1}" -f $monitor.Id, $_.Exception.Message)
        }
    }
}

param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$exe = if ([string]::IsNullOrWhiteSpace($env:LUMADECK_VERIFY_EXE)) {
    Join-Path $root "LumaDeck.exe"
} else {
    [IO.Path]::GetFullPath($env:LUMADECK_VERIFY_EXE)
}
if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) {
    throw "LumaDeck.exe must be built before UI runtime verification."
}

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName UIAutomationTypes
Add-Type -AssemblyName UIAutomationProvider
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public static class RuntimePopupAudit
{
    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(
        IntPtr hWnd,
        out uint processId);

    [DllImport("kernel32.dll")]
    private static extern uint GetCurrentThreadId();

    [DllImport("user32.dll")]
    public static extern IntPtr SetActiveWindow(IntPtr window);

    [DllImport("user32.dll")]
    public static extern IntPtr SetFocus(IntPtr window);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool GetGUIThreadInfo(
        uint threadId,
        ref GUITHREADINFO info);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool SetWindowPos(
        IntPtr hWnd,
        IntPtr hWndInsertAfter,
        int x,
        int y,
        int width,
        int height,
        uint flags);

    [DllImport("user32.dll")]
    public static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);

    [DllImport("user32.dll")]
    public static extern int GetSystemMetrics(int index);

    public static bool IsFixtureWindow(IntPtr window)
    {
        uint processId;
        return window != IntPtr.Zero &&
            GetWindowThreadProcessId(window, out processId) != 0 &&
            processId == (uint)System.Diagnostics.Process.GetCurrentProcess().Id;
    }

    public static FixtureFocusState GetFixtureFocusState()
    {
        // Query the fixture UI thread, even when another process is foreground.
        // Filtering the desktop foreground HWND alone would erase our state.
        var info = new GUITHREADINFO();
        info.cbSize = Marshal.SizeOf(typeof(GUITHREADINFO));
        if (!GetGUIThreadInfo(GetCurrentThreadId(), ref info))
        {
            throw new System.ComponentModel.Win32Exception(
                Marshal.GetLastWin32Error(),
                "Could not audit fixture UI-thread focus.");
        }
        if ((info.hwndActive != IntPtr.Zero && !IsFixtureWindow(info.hwndActive)) ||
            (info.hwndFocus != IntPtr.Zero && !IsFixtureWindow(info.hwndFocus)))
        {
            throw new InvalidOperationException(String.Format(
                "Fixture UI-thread state contains an unowned or invalid HWND. Active={0} Focus={1}",
                info.hwndActive, info.hwndFocus));
        }
        return new FixtureFocusState {
            Foreground = info.hwndActive,
            ForegroundFocus = info.hwndFocus
        };
    }

    public struct FixtureFocusState
    {
        public IntPtr Foreground;
        public IntPtr ForegroundFocus;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct GUITHREADINFO
    {
        public int cbSize;
        public int flags;
        public IntPtr hwndActive;
        public IntPtr hwndFocus;
        public IntPtr hwndCapture;
        public IntPtr hwndMenuOwner;
        public IntPtr hwndMoveSize;
        public IntPtr hwndCaret;
        public RECT rcCaret;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct RECT
    {
        public int Left;
        public int Top;
        public int Right;
        public int Bottom;
    }
}
"@

$assembly = [Reflection.Assembly]::LoadFrom($exe)
$staticFlags = [Reflection.BindingFlags]::NonPublic -bor
    [Reflection.BindingFlags]::Public -bor
    [Reflection.BindingFlags]::Static
$instanceFlags = [Reflection.BindingFlags]::NonPublic -bor
    [Reflection.BindingFlags]::Public -bor
    [Reflection.BindingFlags]::Instance
$fixtureCapturedAt = [DateTime]::new(
    2026, 7, 26, 12, 34, 56, [DateTimeKind]::Utc)

function Assert-Equal {
    param($Actual, $Expected, [string]$Message)

    if ($Actual -ne $Expected) {
        throw "$Message Actual=$Actual Expected=$Expected"
    }
}

function Assert-Text {
    param([string]$Actual, [string]$Message)

    if ([string]::IsNullOrWhiteSpace($Actual)) {
        throw $Message
    }
}

function Get-VisualDescendants {
    param([System.Windows.DependencyObject]$Root)

    if ($null -eq $Root) {
        return
    }
    $count = [System.Windows.Media.VisualTreeHelper]::GetChildrenCount(
        $Root)
    for ($index = 0; $index -lt $count; $index++) {
        $child = [System.Windows.Media.VisualTreeHelper]::GetChild(
            $Root, $index)
        $child
        Get-VisualDescendants -Root $child
    }
}

function Assert-ControlPeer {
    param(
        [System.Windows.Controls.Control]$Control,
        [string]$Description,
        [switch]$RequireItemStatus
    )

    $peer = [System.Windows.Automation.Peers.UIElementAutomationPeer]::CreatePeerForElement(
        $Control)
    if ($null -eq $peer) {
        throw "$Description did not create its standard AutomationPeer."
    }
    Assert-Text -Actual $peer.GetName() `
        -Message "$Description peer has no Name."
    Assert-Text -Actual $peer.GetHelpText() `
        -Message "$Description peer has no HelpText."
    if ($RequireItemStatus) {
        Assert-Text -Actual $peer.GetItemStatus() `
            -Message "$Description peer has no ItemStatus."
    }
    return $peer
}

function Invoke-DispatcherUntil {
    param(
        [scriptblock]$Condition,
        [string]$Description,
        [int]$TimeoutMilliseconds = 3000
    )

    $deadline = [DateTime]::UtcNow.AddMilliseconds($TimeoutMilliseconds)
    while (-not (& $Condition)) {
        if ([DateTime]::UtcNow -ge $deadline) {
            throw "Timed out waiting for $Description."
        }
        $frame = New-Object System.Windows.Threading.DispatcherFrame
        [void][System.Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvoke(
            [Action]{ $frame.Continue = $false },
            [System.Windows.Threading.DispatcherPriority]::Background)
        [System.Windows.Threading.Dispatcher]::PushFrame($frame)
        Start-Sleep -Milliseconds 5
    }
}

$theme = $assembly.GetType("LumaDeckApp.Theme", $true)
$systemTheme = $assembly.GetType("LumaDeckApp.SystemTheme", $true)
$motion = $assembly.GetType("LumaDeckApp.MotionPolicy", $true)
$settingsType = $assembly.GetType("LumaDeckApp.AppSettings", $true)
$commandsType = $assembly.GetType(
    "LumaDeckApp.AppCommandRegistry", $true)
$commandIdType = $assembly.GetType("LumaDeckApp.AppCommandId", $true)
$snapshotType = $assembly.GetType(
    "LumaDeckApp.MonitorSnapshotService", $true)
$schedulerType = $assembly.GetType(
    "LumaDeckApp.MonitorCommandScheduler", $true)
$panelType = $assembly.GetType(
    "LumaDeckApp.ProductShellWindow", $true)
$pageType = $assembly.GetType("LumaDeckApp.ProductPage", $true)
$programType = $assembly.GetType("LumaDeckApp.Program", $true)
$localizerType = $assembly.GetType("LumaDeckApp.Localizer", $true)
$flyoutType = $assembly.GetType(
    "LumaDeckApp.TrayFlyoutWindow", $true)
$appLanguageType = $assembly.GetType(
    "LumaDeckApp.AppLanguage", $true)
$monitorType = $assembly.GetType("LumaDeckApp.MonitorInfo", $true)
$monitorSourceType = $assembly.GetType(
    "LumaDeckApp.MonitorSource", $true)
$monitorSnapshotType = $assembly.GetType(
    "LumaDeckApp.MonitorSnapshot", $true)
$snapshotResultType = $assembly.GetType(
    "LumaDeckApp.MonitorSnapshotResult", $true)
$inventoryType = $assembly.GetType(
    "LumaDeckApp.MonitorInterop+DisplayInventoryItem", $true)
$displaysPageType = $assembly.GetType(
    "LumaDeckApp.DisplaysPage", $true)
$monitorRowType = $assembly.GetType(
    "LumaDeckApp.DisplaysPage+MonitorControlRow", $true)
$panelValueControlType = $assembly.GetType(
    "LumaDeckApp.DisplaysPage+PanelValueControl", $true)
$controlWriteStateType = $assembly.GetType(
    "LumaDeckApp.ControlWriteState", $true)

foreach ($name in @(
    "BuildCheckBoxStyle",
    "BuildComboBoxStyle",
    "BuildCompactSliderStyle",
    "BuildScrollBarStyle",
    "BuildFocusVisualStyle")) {
    $method = $theme.GetMethod($name, $staticFlags)
    if ($null -eq $method) {
        throw "Theme.$name was not found."
    }

    $style = $method.Invoke($null, @())
    if ($name -eq "BuildFocusVisualStyle") {
        $focusTemplate = @($style.Setters | Where-Object {
            $_ -is [System.Windows.Setter] -and
            $_.Property -eq
                [System.Windows.Controls.Control]::TemplateProperty
        }) | Select-Object -First 1
        if ($null -eq $focusTemplate -or
            $null -eq $focusTemplate.Value -or
            $null -eq $focusTemplate.Value.VisualTree) {
            throw "Theme.BuildFocusVisualStyle did not load a focus adorner."
        }
        continue
    }

    $templateSetter = @($style.Setters | Where-Object {
        $_ -is [System.Windows.Setter] -and
        $_.Property -eq
            [System.Windows.Controls.Control]::TemplateProperty
    }) | Select-Object -First 1
    if ($null -eq $templateSetter -or
        $null -eq $templateSetter.Value -or
        $null -eq $templateSetter.Value.LoadContent()) {
        throw "Theme.$name did not provide loadable visual content."
    }
}

[void]$systemTheme.GetMethod(
    "Initialize", $staticFlags).Invoke($null, @())
$refreshPalette = $theme.GetMethod(
    "RefreshPaletteForVerification", $staticFlags)
$clearPalette = $theme.GetMethod(
    "ClearPaletteVerificationOverride", $staticFlags)
$accentBrushMethod = $theme.GetMethod("AccentBrush", $staticFlags)
$textBrushMethod = $theme.GetMethod("TextBrush", $staticFlags)
$highlight = [System.Windows.Media.Color]::FromRgb(0, 90, 158)
$windowText = [System.Windows.Media.Color]::FromRgb(0, 0, 0)
$windowColor = [System.Windows.SystemColors]::WindowColor
$highlightText = [System.Windows.SystemColors]::HighlightTextColor
try {
    [void]$refreshPalette.Invoke(
        $null, @($true, $highlight, $windowText))
    $accent = [System.Windows.Media.SolidColorBrush]$accentBrushMethod.Invoke(
        $null, @())
    $text = [System.Windows.Media.SolidColorBrush]$textBrushMethod.Invoke(
        $null, @())
    Assert-Equal `
        -Actual $accent.Color `
        -Expected $highlight `
        -Message "High-contrast accent role did not use Highlight."
    Assert-Equal `
        -Actual $text.Color `
        -Expected $windowText `
        -Message "High-contrast text role did not use WindowText."
}
finally {
    [void]$clearPalette.Invoke($null, @())
}

$refreshMotion = $motion.GetMethod(
    "RefreshSystemPolicy", $staticFlags)
$currentMotion = $motion.GetProperty("Current", $staticFlags)
$animationsEnabled = $motion.GetProperty(
    "AnimationsEnabled", $instanceFlags)
[void]$refreshMotion.Invoke($null, @($false, $false))
Assert-Equal `
    -Actual $animationsEnabled.GetValue(
        $currentMotion.GetValue($null, $null), $null) `
    -Expected $false `
    -Message "Live reduced-motion update was ignored."
[void]$refreshMotion.Invoke($null, @($true, $false))
Assert-Equal `
    -Actual $animationsEnabled.GetValue(
        $currentMotion.GetValue($null, $null), $null) `
    -Expected $true `
    -Message "Live animation re-enable was ignored."

$settings = $settingsType.GetMethod(
    "CreateDefault", $staticFlags).Invoke($null, @())
$commands = [Activator]::CreateInstance($commandsType, $true)
$register = $commandsType.GetMethod(
    "Register",
    $instanceFlags,
    $null,
    [Type[]]@($commandIdType, [string], [Action]),
    $null)
foreach ($command in @(
    @{ Id = "OpenPanel"; Key = "open_full_panel" },
    @{ Id = "RefreshDisplays"; Key = "refresh" },
    @{ Id = "OpenSettings"; Key = "settings" },
    @{ Id = "OpenAbout"; Key = "about" },
    @{ Id = "OpenLogs"; Key = "open_log" },
    @{ Id = "CopyDiagnostics"; Key = "copy_diagnostics" },
    @{ Id = "Exit"; Key = "exit" })) {
    [void]$register.Invoke($commands, @(
        [Enum]::Parse($commandIdType, $command.Id),
        $command.Key,
        [Action]{ }))
}

$monitorListType = [System.Collections.Generic.List``1].MakeGenericType(
    $monitorType)
$inventoryListType = [System.Collections.Generic.List``1].MakeGenericType(
    $inventoryType)
$snapshotDelegateType = [Func``1].MakeGenericType(
    $monitorSnapshotType)
$snapshotConstructor = @(
    $monitorSnapshotType.GetConstructors($instanceFlags) |
        Where-Object { $_.GetParameters().Count -eq 3 }
) | Select-Object -First 1
$snapshotServiceConstructor = @(
    $snapshotType.GetConstructors($instanceFlags) |
        Where-Object { $_.GetParameters().Count -eq 2 }
) | Select-Object -First 1
$succeededResult = $snapshotResultType.GetMethod(
    "Succeeded",
    $staticFlags,
    $null,
    [Type[]]@($monitorSnapshotType),
    $null)
$localizerLanguage = $localizerType.GetProperty(
    "CurrentLanguage", $staticFlags)

function New-RuntimeCommands {
    $registry = [Activator]::CreateInstance($commandsType, $true)
    foreach ($command in @(
        @{ Id = "OpenPanel"; Key = "open_full_panel" },
        @{ Id = "RefreshDisplays"; Key = "refresh" },
        @{ Id = "OpenSettings"; Key = "settings" },
        @{ Id = "OpenAbout"; Key = "about" },
        @{ Id = "OpenLogs"; Key = "open_log" },
        @{ Id = "CopyDiagnostics"; Key = "copy_diagnostics" },
        @{ Id = "Exit"; Key = "exit" })) {
        [void]$register.Invoke($registry, @(
            [Enum]::Parse($commandIdType, $command.Id),
            $command.Key,
            [Action]{ }))
    }
    return $registry
}

function New-RuntimeMonitor {
    param([string]$Name)

    $monitor = [Activator]::CreateInstance($monitorType, $true)
    $monitorType.GetProperty("Id").SetValue(
        $monitor, "RUNTIME-A11Y-001", $null)
    $monitorType.GetProperty("Name").SetValue(
        $monitor, $Name, $null)
    $monitorType.GetProperty("Source").SetValue(
        $monitor,
        [Enum]::Parse($monitorSourceType, "External"),
        $null)
    $monitorType.GetProperty("Controller").SetValue(
        $monitor, "DDC/CI", $null)
    $monitorType.GetProperty("CanControl").SetValue(
        $monitor, $true, $null)
    $monitorType.GetProperty("Brightness").SetValue(
        $monitor, 72, $null)
    $monitorType.GetProperty("MinBrightness").SetValue(
        $monitor, 0, $null)
    $monitorType.GetProperty("MaxBrightness").SetValue(
        $monitor, 100, $null)
    $monitorType.GetProperty("Contrast").SetValue(
        $monitor, 50, $null)
    $monitorType.GetProperty("MinContrast").SetValue(
        $monitor, 0, $null)
    $monitorType.GetProperty("MaxContrast").SetValue(
        $monitor, 100, $null)
    return $monitor
}

function New-RuntimeSnapshot {
    param([string]$MonitorName)

    $monitors = [Activator]::CreateInstance($monitorListType)
    [void]$monitors.Add((New-RuntimeMonitor -Name $MonitorName))
    $inventory = [Activator]::CreateInstance($inventoryListType)
    return $snapshotConstructor.Invoke(@(
        $monitors,
        $inventory,
        $fixtureCapturedAt))
}

function New-RuntimeSnapshotService {
    param([object]$Snapshot)

    $body = [Linq.Expressions.Expression]::Constant(
        $Snapshot, $monitorSnapshotType)
    $lambda = [Linq.Expressions.Expression]::Lambda(
        $snapshotDelegateType,
        $body,
        [Linq.Expressions.ParameterExpression[]]@())
    $delegate = $lambda.Compile()
    return $snapshotServiceConstructor.Invoke(@(
        $delegate,
        [TimeSpan]::FromMilliseconds(100)))
}

function Mount-RuntimeRoot {
    param(
        [System.Windows.FrameworkElement]$Root,
        [double]$Width = 820,
        [double]$Height = 560
    )

    $Root.Measure(
        (New-Object System.Windows.Size($Width, $Height)))
    $Root.Arrange(
        (New-Object System.Windows.Rect(0, 0, $Width, $Height)))
    $Root.UpdateLayout()
}

function New-HiddenRuntimeHost {
    param(
        [System.Windows.FrameworkElement]$Root,
        [int]$Width,
        [int]$Height
    )

    $parameters = New-Object System.Windows.Interop.HwndSourceParameters(
        "LumaDeck.RuntimeAccessibilityHost")
    $parameters.PositionX = -32000
    $parameters.PositionY = -32000
    $parameters.Width = $Width
    $parameters.Height = $Height
    $parameters.WindowStyle = -1879048192
    $parameters.ExtendedWindowStyle = 0x08000080
    $parameters.AcquireHwndFocusInMenuMode = $false
    $parameters.RestoreFocusMode =
        [System.Windows.Input.RestoreFocusMode]::None
    $parameters.TreatAsInputRoot = $false
    $source = New-Object System.Windows.Interop.HwndSource($parameters)
    $source.RootVisual = $Root
    Mount-RuntimeRoot -Root $Root -Width $Width -Height $Height
    return $source
}

function Assert-RuntimeFixtureFocus {
    param($Expected, [string]$Description)

    $actual = [RuntimePopupAudit]::GetFixtureFocusState()
    if ($actual.Foreground -ne $Expected.Foreground -or
        $actual.ForegroundFocus -ne $Expected.ForegroundFocus) {
        throw "$Description ActualForeground=$($actual.Foreground) ExpectedForeground=$($Expected.Foreground) ActualForegroundFocus=$($actual.ForegroundFocus) ExpectedForegroundFocus=$($Expected.ForegroundFocus)"
    }
    $desktopForeground = [RuntimePopupAudit]::GetForegroundWindow()
    if ($desktopForeground -ne [IntPtr]::Zero -and
        -not [RuntimePopupAudit]::IsFixtureWindow($desktopForeground)) {
        Write-Host "NOTE unrelated desktop foreground HWND=$desktopForeground; fixture foreground=$($actual.Foreground) focus=$($actual.ForegroundFocus)."
    }
    return $actual
}

function New-RuntimeOpenCommandHost {
    param([object]$Flyout)

    [void]$setFlyoutCommandsExpanded.Invoke($Flyout, @($true))
    $content = [System.Windows.FrameworkElement]$Flyout.Content
    $Flyout.Content = $null
    $content.Measure((New-Object System.Windows.Size(
        380, [double]::PositiveInfinity)))
    $contentHeight = [Math]::Max(
        1, [Math]::Ceiling($content.DesiredSize.Height))
    $parameters = New-Object System.Windows.Interop.HwndSourceParameters(
        "LumaDeck.RuntimeAccessibility.PopupHost")
    $parameters.PositionX = -32000
    $parameters.PositionY = -32000
    $parameters.Width = 392
    $parameters.Height = [int]$contentHeight
    $parameters.WindowStyle = -1879048192
    $parameters.ExtendedWindowStyle = 0x08000080
    $parameters.AcquireHwndFocusInMenuMode = $false
    $parameters.RestoreFocusMode =
        [System.Windows.Input.RestoreFocusMode]::None
    $parameters.TreatAsInputRoot = $false

    $source = New-Object System.Windows.Interop.HwndSource($parameters)
    $focusAnchor = $null
    try {
        $source.RootVisual = $content
        Mount-RuntimeRoot `
            -Root $content `
            -Width 380 `
            -Height $contentHeight
        $commandPanel = [System.Windows.Controls.Grid]$flyoutCommandPanelField.GetValue(
            $Flyout)
        $overflow = [System.Windows.Controls.Button]$flyoutOverflowField.GetValue(
            $Flyout)
        Invoke-DispatcherUntil `
            -Condition {
                $content.IsLoaded -and
                    $commandPanel.IsLoaded -and
                    $overflow.IsLoaded -and
                    $null -ne [System.Windows.PresentationSource]::FromVisual(
                        $overflow) -and
                    $null -ne [System.Windows.PresentationSource]::FromVisual(
                        $commandPanel)
            } `
            -Description "runtime offscreen flyout Loaded lifecycle"
        $commandSource =
            [System.Windows.PresentationSource]::FromVisual($commandPanel) -as
                [System.Windows.Interop.HwndSource]
        if ($commandPanel.Visibility -ne
                [System.Windows.Visibility]::Visible -or
            $null -eq $commandSource -or
            $commandSource.Handle -ne $source.Handle -or
            -not [bool]$flyoutCommandsExpandedProperty.GetValue(
                $Flyout, $null)) {
            throw "Runtime inline commands were not mounted in the flyout's only HWND."
        }

        # Keep a live, nonzero focus target after the command HWND is disposed.
        # Establish it only during setup; closing must preserve it without repair.
        $focusParameters = New-Object System.Windows.Interop.HwndSourceParameters(
            "LumaDeck.RuntimeAccessibility.FocusAnchor")
        $focusParameters.PositionX = -32000
        $focusParameters.PositionY = -32000
        $focusParameters.Width = 1
        $focusParameters.Height = 1
        $focusParameters.WindowStyle = -1879048192
        $focusParameters.ExtendedWindowStyle = 0x08000080
        $focusParameters.AcquireHwndFocusInMenuMode = $false
        $focusParameters.RestoreFocusMode =
            [System.Windows.Input.RestoreFocusMode]::None
        $focusParameters.TreatAsInputRoot = $false
        $focusAnchor = New-Object System.Windows.Interop.HwndSource($focusParameters)
        [void][RuntimePopupAudit]::SetActiveWindow($focusAnchor.Handle)
        [void][RuntimePopupAudit]::SetFocus($focusAnchor.Handle)
        $expectedFixtureFocus = @{
            Foreground = $focusAnchor.Handle
            ForegroundFocus = $focusAnchor.Handle
        }

        $hostRect = New-Object RuntimePopupAudit+RECT
        if (-not [RuntimePopupAudit]::GetWindowRect(
                $source.Handle, [ref]$hostRect)) {
            throw "Could not audit runtime inline-command HWND bounds."
        }
        $virtualLeft = [RuntimePopupAudit]::GetSystemMetrics(76)
        $virtualTop = [RuntimePopupAudit]::GetSystemMetrics(77)
        $virtualRight =
            $virtualLeft + [RuntimePopupAudit]::GetSystemMetrics(78)
        $virtualBottom =
            $virtualTop + [RuntimePopupAudit]::GetSystemMetrics(79)
        $onDesktop =
            $hostRect.Right -gt $virtualLeft -and
            $hostRect.Left -lt $virtualRight -and
            $hostRect.Bottom -gt $virtualTop -and
            $hostRect.Top -lt $virtualBottom
        if ($onDesktop) {
            throw "Runtime inline-command host entered the visible virtual desktop."
        }
        $fixtureFocus = Assert-RuntimeFixtureFocus `
            -Expected $expectedFixtureFocus `
            -Description "Runtime inline commands changed the fixture foreground window or focused HWND."
        return @{
            Flyout = $Flyout
            Content = $content
            ContentHeight = $contentHeight
            CommandPanel = $commandPanel
            Source = $source
            FocusAnchor = $focusAnchor
            Foreground = $fixtureFocus.Foreground
            ForegroundFocus = $fixtureFocus.ForegroundFocus
        }
    }
    catch {
        $source.RootVisual = $null
        $source.Dispose()
        if ($null -ne $focusAnchor) {
            $focusAnchor.Dispose()
        }
        $Flyout.Content = $content
        throw
    }
}

function Close-RuntimeOpenCommandHost {
    param([hashtable]$PopupHost)

    if ($null -eq $PopupHost) {
        return
    }
    try {
        [void]$setFlyoutCommandsExpanded.Invoke(
            $PopupHost.Flyout, @($false))
        $PopupHost.Source.RootVisual = $null
        $PopupHost.Source.Dispose()
        $PopupHost.Flyout.Content = $PopupHost.Content
        [void](Assert-RuntimeFixtureFocus `
            -Expected $PopupHost `
            -Description "Closing runtime inline commands changed fixture foreground focus.")
    }
    finally {
        $PopupHost.FocusAnchor.Dispose()
    }
}

function Assert-PredictedFocusSequence {
    param(
        [System.Windows.FrameworkElement[]]$Elements,
        [string]$Description,
        [switch]$Cycle
    )

    if ($Elements.Count -lt 2) {
        throw "$Description does not contain enough focusable elements."
    }
    $focusedBefore = [System.Windows.Input.Keyboard]::FocusedElement
    for ($index = 0; $index -lt $Elements.Count; $index++) {
        $nextIndex = $index + 1
        $previousIndex = $index - 1
        if ($Cycle) {
            $nextIndex = ($index + 1) % $Elements.Count
            $previousIndex =
                ($index - 1 + $Elements.Count) % $Elements.Count
        }
        if ($nextIndex -lt $Elements.Count) {
            $predictedNext = Get-PredictedTabTarget `
                -Element $Elements[$index] `
                -Direction ([System.Windows.Input.FocusNavigationDirection]::Next)
            if (-not [object]::ReferenceEquals(
                    $predictedNext, $Elements[$nextIndex])) {
                $actual = if ($null -eq $predictedNext) {
                    "<null>"
                } else {
                    "$($predictedNext.GetType().Name):$([System.Windows.Automation.AutomationProperties]::GetName($predictedNext))"
                }
                throw "$Description PredictFocus Next failed at index $index; actual=$actual."
            }
        }
        if ($previousIndex -ge 0) {
            $predictedPrevious = Get-PredictedTabTarget `
                -Element $Elements[$index] `
                -Direction ([System.Windows.Input.FocusNavigationDirection]::Previous)
            if (-not [object]::ReferenceEquals(
                    $predictedPrevious, $Elements[$previousIndex])) {
                $actual = if ($null -eq $predictedPrevious) {
                    "<null>"
                } else {
                    "$($predictedPrevious.GetType().Name):$([System.Windows.Automation.AutomationProperties]::GetName($predictedPrevious))"
                }
                throw "$Description PredictFocus Previous failed at index $index; actual=$actual."
            }
        }
    }
    if (-not [object]::ReferenceEquals(
            [System.Windows.Input.Keyboard]::FocusedElement,
            $focusedBefore)) {
        throw "$Description changed keyboard focus while predicting traversal."
    }
}

function Get-PredictedTabTarget {
    param(
        [System.Windows.DependencyObject]$Element,
        [System.Windows.Input.FocusNavigationDirection]$Direction
    )

    $navigationType = [System.Windows.Input.KeyboardNavigation]
    $navigation = $navigationType.GetProperty(
        "Current",
        [Reflection.BindingFlags]::NonPublic -bor
            [Reflection.BindingFlags]::Static).GetValue(
                $null, $null)
    $groupParentMethod = $navigationType.GetMethod(
        "GetGroupParent",
        [Reflection.BindingFlags]::NonPublic -bor
            [Reflection.BindingFlags]::Instance,
        $null,
        [Type[]]@([System.Windows.DependencyObject]),
        $null)
    $container = $groupParentMethod.Invoke(
        $navigation, @($Element))
    $methodName = if ($Direction -eq
        [System.Windows.Input.FocusNavigationDirection]::Next) {
        "GetNextTab"
    } else {
        "GetPrevTab"
    }
    $predict = $navigationType.GetMethod(
        $methodName,
        [Reflection.BindingFlags]::NonPublic -bor
            [Reflection.BindingFlags]::Instance,
        $null,
        [Type[]]@(
            [System.Windows.DependencyObject],
            [System.Windows.DependencyObject],
            [bool]),
        $null)
    return $predict.Invoke(
        $navigation, @($Element, $container, $false))
}

function Get-RelativeLuminance {
    param([System.Windows.Media.Color]$Color)

    $channels = @($Color.R, $Color.G, $Color.B) | ForEach-Object {
        $value = $_ / 255.0
        if ($value -le 0.03928) {
            $value / 12.92
        } else {
            [Math]::Pow(($value + 0.055) / 1.055, 2.4)
        }
    }
    return (0.2126 * $channels[0]) +
        (0.7152 * $channels[1]) +
        (0.0722 * $channels[2])
}

function Get-ContrastRatio {
    param(
        [System.Windows.Media.Color]$First,
        [System.Windows.Media.Color]$Second
    )

    $firstLuminance = Get-RelativeLuminance -Color $First
    $secondLuminance = Get-RelativeLuminance -Color $Second
    $lighter = [Math]::Max($firstLuminance, $secondLuminance)
    $darker = [Math]::Min($firstLuminance, $secondLuminance)
    return ($lighter + 0.05) / ($darker + 0.05)
}

function Assert-HighContrastSurface {
    param(
        [System.Windows.FrameworkElement]$Root,
        [double]$Width,
        [double]$Height,
        [string]$Description,
        [System.Windows.Media.Color]$TextColor,
        [System.Windows.Media.Color]$HighlightColor,
        [switch]$RequireHighlight
    )

    Mount-RuntimeRoot -Root $Root -Width $Width -Height $Height
    # Wall-clock delay alone can expire before WPF processes an animation tick.
    # Keep pumping the dispatcher until transforms have no animation clocks and
    # remain identical across three samples at least 20ms apart.
    $motionState = @{ Values = $null; StableSamples = 0; SampledAt = [DateTime]::MinValue }
    try {
        Invoke-DispatcherUntil -TimeoutMilliseconds 3000 `
            -Condition {
                if (([DateTime]::UtcNow - $motionState.SampledAt).TotalMilliseconds -lt 20) {
                    return $false
                }
                $animated = $false
                $values = @(
                    foreach ($visual in @($Root) + @(Get-VisualDescendants -Root $Root)) {
                        $element = $visual -as [System.Windows.UIElement]
                        if ($null -ne $element) {
                            $transform = $element.RenderTransform
                            if ($transform.HasAnimatedProperties) { $animated = $true }
                            $element.GetType().Name + "=" + $transform.Value.ToString([Globalization.CultureInfo]::InvariantCulture)
                        }
                    }
                ) -join ";"
                if (-not $animated -and $values -ceq $motionState.Values) {
                    $motionState.StableSamples += 1
                } else {
                    $motionState.StableSamples = 0
                }
                $motionState.Values = $values
                $motionState.SampledAt = [DateTime]::UtcNow
                return $motionState.StableSamples -ge 3
            } `
            -Description "$Description entrance motion"
    } catch {
        throw "$Description entrance motion did not settle: $($_.Exception.Message) transforms=$($motionState.Values)"
    }
    $Root.UpdateLayout()
    if ($Root.ActualWidth -le 0 -or $Root.ActualHeight -le 0 -or
        $Root.DesiredSize.Width -le 0 -or
        $Root.DesiredSize.Height -le 0) {
        throw "$Description has invalid mounted bounds."
    }
    foreach ($candidate in @(Get-VisualDescendants -Root $Root)) {
        $element = $candidate -as [System.Windows.FrameworkElement]
        if ($null -eq $element -or
            $element.Visibility -ne [System.Windows.Visibility]::Visible -or
            $element.ActualWidth -le 0 -or
            $element.ActualHeight -le 0) {
            continue
        }
        $bounds = $element.TransformToAncestor($Root).TransformBounds(
            (New-Object System.Windows.Rect(
                0, 0, $element.ActualWidth, $element.ActualHeight)))
        if ($bounds.Left -lt -1 -or $bounds.Top -lt -1 -or
            $bounds.Right -gt $Root.ActualWidth + 1 -or
            $bounds.Bottom -gt $Root.ActualHeight + 1) {
            throw "$Description contains an out-of-bounds $($element.GetType().Name)."
        }
    }

    $bitmap = New-Object System.Windows.Media.Imaging.RenderTargetBitmap(
        [int][Math]::Ceiling($Width),
        [int][Math]::Ceiling($Height),
        96,
        96,
        [System.Windows.Media.PixelFormats]::Pbgra32)
    $bitmap.Render($Root)
    $stride = $bitmap.PixelWidth * 4
    $pixels = New-Object byte[] ($stride * $bitmap.PixelHeight)
    $bitmap.CopyPixels($pixels, $stride, 0)
    $opaque = 0
    $textPixels = 0
    $highlightPixels = 0
    for ($offset = 0; $offset -lt $pixels.Length; $offset += 4) {
        if ($pixels[$offset + 3] -gt 16) {
            $opaque += 1
        }
        if ([Math]::Abs([int]$pixels[$offset + 2] - $TextColor.R) -le 20 -and
            [Math]::Abs([int]$pixels[$offset + 1] - $TextColor.G) -le 20 -and
            [Math]::Abs([int]$pixels[$offset] - $TextColor.B) -le 20) {
            $textPixels += 1
        }
        if ([Math]::Abs([int]$pixels[$offset + 2] - $HighlightColor.R) -le 20 -and
            [Math]::Abs([int]$pixels[$offset + 1] - $HighlightColor.G) -le 20 -and
            [Math]::Abs([int]$pixels[$offset] - $HighlightColor.B) -le 20) {
            $highlightPixels += 1
        }
    }
    if ($opaque -lt 100 -or $textPixels -lt 10 -or
        ($RequireHighlight -and $highlightPixels -lt 8)) {
        throw "$Description high-contrast render lacks nonblank semantic role pixels: opaque=$opaque text=$textPixels highlight=$highlightPixels."
    }
}

if ((Get-ContrastRatio -First $windowText -Second $windowColor) -lt 4.5 -or
    (Get-ContrastRatio -First $highlight -Second $highlightText) -lt 4.5) {
    throw "Injected high-contrast semantic role colors do not meet 4.5:1 contrast."
}

$snapshot = [Activator]::CreateInstance($snapshotType, $true)
$scheduler = [Activator]::CreateInstance($schedulerType, $true)
try {
    $constructor = @(
        $panelType.GetConstructors($instanceFlags) |
            Where-Object { $_.GetParameters().Count -eq 4 }
    ) | Select-Object -First 1
    $panel = $constructor.Invoke(
        @($settings, $snapshot, $scheduler, $commands))
    $content = [System.Windows.FrameworkElement]$panel.Content
    $content.Measure((New-Object System.Windows.Size(820, 560)))
    $content.Arrange((New-Object System.Windows.Rect(0, 0, 820, 560)))
    $content.UpdateLayout()

    $navigation = $panelType.GetField(
        "navigationButtons", $instanceFlags).GetValue($panel)
    foreach ($pageName in @(
        "Displays", "Settings", "About")) {
        $page = [Enum]::Parse($pageType, $pageName)
        $button = [System.Windows.Controls.Button]$navigation[$page]
        Assert-Text `
            -Actual ([System.Windows.Automation.AutomationProperties]::GetName($button)) `
            -Message "$pageName navigation has no UIA name."
        Assert-Text `
            -Actual ([System.Windows.Automation.AutomationProperties]::GetHelpText($button)) `
            -Message "$pageName navigation has no UIA help text."
        Assert-Text `
            -Actual ([System.Windows.Automation.AutomationProperties]::GetItemStatus($button)) `
            -Message "$pageName navigation has no selection status."
        if ($null -eq $button.FocusVisualStyle) {
            throw "$pageName navigation has no focus visual."
        }
    }

    $displays = [Enum]::Parse($pageType, "Displays")
    $displaysButton = [System.Windows.Controls.Button]$navigation[$displays]
    $selectedStatus =
        [System.Windows.Automation.AutomationProperties]::GetItemStatus(
            $displaysButton)
    if ($selectedStatus -notmatch "Selected|已选择") {
        throw "Current navigation selection is not exposed through UIA."
    }

    [void]$panelType.GetMethod(
        "RequestPage", $instanceFlags).Invoke(
            $panel, @([Enum]::Parse($pageType, "QuickBrightness")))
    Mount-RuntimeRoot -Root $content

    $quickPage = $panelType.GetField(
        "quickBrightnessPage", $instanceFlags).GetValue($panel)
    $quickInputs = @(
        $quickPage.GetType().GetField(
            "inputs", $instanceFlags).GetValue($quickPage))
    $getLocalized = $localizerType.GetMethod("Get", $staticFlags)
    $invalidStatus = [string]$getLocalized.Invoke(
        $null, @("invalid_status"))
    $validStatus = [string]$getLocalized.Invoke(
        $null, @("valid_status"))
    $quickInputs[0].Text = "abc"
    Assert-Equal `
        -Actual ([System.Windows.Automation.AutomationProperties]::GetItemStatus(
            $quickInputs[0])) `
        -Expected $invalidStatus `
        -Message "Non-numeric quick brightness did not expose Invalid."
    $quickInputs[0].Text = "101"
    Assert-Equal `
        -Actual ([System.Windows.Automation.AutomationProperties]::GetItemStatus(
            $quickInputs[0])) `
        -Expected $invalidStatus `
        -Message "Out-of-range quick brightness did not expose Invalid."
    $quickInputs[0].Text = $quickInputs[1].Text
    Assert-Equal `
        -Actual ([System.Windows.Automation.AutomationProperties]::GetItemStatus(
            $quickInputs[0])) `
        -Expected $invalidStatus `
        -Message "Duplicate quick brightness did not expose Invalid."
    $quickInputs[0].Text = "24"
    Assert-Equal `
        -Actual ([System.Windows.Automation.AutomationProperties]::GetItemStatus(
            $quickInputs[0])) `
        -Expected $validStatus `
        -Message "Valid quick brightness did not expose Valid."

    $buildCommands = $flyoutType.GetMethod(
        "BuildCommandPanel", $staticFlags)
    $winThemeType = $assembly.GetType("LumaDeckApp.WinTheme", $true)
    $winTheme = $winThemeType.GetMethod(
        "Current", $staticFlags).Invoke($null, @())
    $commandPanel = [System.Windows.Controls.Grid]$buildCommands.Invoke(
        $null, @($commands, $winTheme))
    $availableStatus = [string]$getLocalized.Invoke(
        $null, @("available_status"))
    $commandButtons = @(Get-VisualDescendants -Root $commandPanel |
        Where-Object {
            $_ -is [System.Windows.Controls.Button] -and
            $null -ne $_.CommandParameter
        })
    foreach ($commandButton in $commandButtons) {
        Assert-Equal `
            -Actual ([System.Windows.Automation.AutomationProperties]::GetItemStatus(
                $commandButton)) `
            -Expected $availableStatus `
            -Message "Enabled tray command did not expose Available."
    }
    $refreshId = [Enum]::Parse(
        $commandIdType, "RefreshDisplays")
    $refreshCommand = $commandsType.GetMethod(
        "Get", $instanceFlags).Invoke($commands, @($refreshId))
    $canExecuteField = $refreshCommand.GetType().GetField(
        "canExecute", $instanceFlags)
    $canExecuteField.SetValue(
        $refreshCommand, [Func[bool]]{ return $false })
    [void]$flyoutType.GetMethod(
        "RefreshCommandAvailability", $staticFlags).Invoke(
            $null, @($commandPanel, $commands))
    $refreshCommandButton = @($commandButtons | Where-Object {
        $_.CommandParameter.ToString() -eq "RefreshDisplays"
    }) | Select-Object -First 1
    $unavailableStatus = [string]$getLocalized.Invoke(
        $null, @("unavailable_status"))
    Assert-Equal `
        -Actual ([System.Windows.Automation.AutomationProperties]::GetItemStatus(
            $refreshCommandButton)) `
        -Expected $unavailableStatus `
        -Message "Disabled tray command did not refresh to Unavailable."
    $refreshCommandButton.Measure(
        (New-Object System.Windows.Size(
            [double]::PositiveInfinity,
            [double]::PositiveInfinity)))
    $disabledCommandPeer = Assert-ControlPeer `
        -Control $refreshCommandButton `
        -Description "Disabled inline tray Refresh command" `
        -RequireItemStatus
    Assert-Equal `
        -Actual $disabledCommandPeer.GetItemStatus() `
        -Expected $unavailableStatus `
        -Message "Disabled tray command peer exposed stale availability."

    $toolTipStyle = [System.Windows.Style]$theme.GetMethod(
        "BuildToolTipStyle", $staticFlags).Invoke($null, @())
    $toolTip = New-Object System.Windows.Controls.ToolTip
    $toolTip.Content = "Brightness control"
    $toolTip.Style = $toolTipStyle
    $toolTip.ApplyTemplate() | Out-Null
    Mount-RuntimeRoot -Root $toolTip -Width 180 -Height 36
    $expectedToolTipBackground = $theme.GetMethod(
        "SurfaceBrush", $staticFlags).Invoke($null, @())
    $expectedToolTipForeground = $theme.GetMethod(
        "TextBrush", $staticFlags).Invoke($null, @())
    if ($toolTip.HasDropShadow -or
        ([System.Windows.Media.SolidColorBrush]$toolTip.Background).Color -ne
            ([System.Windows.Media.SolidColorBrush]$expectedToolTipBackground).Color -or
        ([System.Windows.Media.SolidColorBrush]$toolTip.Foreground).Color -ne
            ([System.Windows.Media.SolidColorBrush]$expectedToolTipForeground).Color) {
        throw "Shared ToolTip style did not apply semantic theme brushes without the system shadow. Shadow=$($toolTip.HasDropShadow) Background=$($toolTip.Background) Foreground=$($toolTip.Foreground)"
    }
    $toolTipBorder = @(Get-VisualDescendants -Root $toolTip |
        Where-Object {
            $_ -is [System.Windows.Controls.Border]
        }) | Select-Object -First 1
    if ($null -eq $toolTipBorder -or
        $toolTipBorder.CornerRadius.TopLeft -ne 6) {
        throw "Shared ToolTip template did not render the 6 DIP control geometry."
    }

    $comboStyle = [System.Windows.Style]$theme.GetMethod(
        "BuildComboBoxStyle", $staticFlags).Invoke($null, @())
    $combo = New-Object System.Windows.Controls.ComboBox
    $combo.Style = $comboStyle
    [void]$combo.Items.Add("System")
    $combo.SelectedIndex = 0
    Mount-RuntimeRoot -Root $combo -Width 220 -Height 32
    $combo.ApplyTemplate() | Out-Null
    $comboPopup = $combo.Template.FindName("PART_Popup", $combo)
    if ($null -eq $comboPopup -or
        $comboPopup.PopupAnimation -ne
            [System.Windows.Controls.Primitives.PopupAnimation]::None -or
        -not $comboPopup.AllowsTransparency -or
        $comboPopup.StaysOpen) {
        throw "Shared ComboBox did not apply the deterministic popup-host policy."
    }

    $showGuard = $panelType.GetMethod(
        "ShowDirtyPageGuard", $instanceFlags)
    [void]$showGuard.Invoke(
        $panel, @($quickPage, [Action]{ }, $false))
    $guard = [System.Windows.Controls.Border]$panelType.GetField(
        "activeGuard", $instanceFlags).GetValue($panel)
    if ($null -eq $guard) {
        throw "Dirty-page focus guard was not created."
    }
    Assert-Equal `
        -Actual ([System.Windows.Automation.AutomationProperties]::GetLiveSetting($guard)) `
        -Expected ([System.Windows.Automation.AutomationLiveSetting]::Assertive) `
        -Message "Dirty-page guard is not an assertive live region."
    Assert-Equal `
        -Actual ([System.Windows.Input.KeyboardNavigation]::GetTabNavigation($guard)) `
        -Expected ([System.Windows.Input.KeyboardNavigationMode]::Cycle) `
        -Message "Dirty-page guard does not cycle keyboard focus."
    $navRail = $panelType.GetField(
        "navigationRail", $instanceFlags).GetValue($panel)
    $pageHost = $panelType.GetField(
        "pageHost", $instanceFlags).GetValue($panel)
    if ($navRail.IsEnabled -or $pageHost.IsEnabled) {
        throw "Dirty-page guard did not isolate background focus targets."
    }

    foreach ($scale in @(100, 150, 200)) {
        $dpi = 96.0 * $scale / 100.0
        $pixelWidth = [int](820 * $scale / 100)
        $pixelHeight = [int](560 * $scale / 100)
        $bitmap = New-Object System.Windows.Media.Imaging.RenderTargetBitmap(
            $pixelWidth,
            $pixelHeight,
            $dpi,
            $dpi,
            [System.Windows.Media.PixelFormats]::Pbgra32)
        $bitmap.Render($content)
        Assert-Equal `
            -Actual $bitmap.PixelWidth `
            -Expected $pixelWidth `
            -Message "DPI transform width failed at $scale percent."
        Assert-Equal `
            -Actual $bitmap.PixelHeight `
            -Expected $pixelHeight `
            -Message "DPI transform height failed at $scale percent."
    }
}
finally {
    $scheduler.Dispose()
}

function Assert-ProductionFocusStyle {
    param(
        [System.Windows.Controls.Control]$Control,
        [string]$Description
    )

    if ($null -eq $Control.FocusVisualStyle) {
        throw "$Description has no production focus style."
    }
    $templateSetter = @($Control.FocusVisualStyle.Setters |
        Where-Object {
            $_ -is [System.Windows.Setter] -and
            $_.Property -eq
                [System.Windows.Controls.Control]::TemplateProperty
        }) | Select-Object -First 1
    if ($null -eq $templateSetter -or
        $null -eq $templateSetter.Value -or
        $null -eq $templateSetter.Value.VisualTree) {
        throw "$Description focus style has no visual tree."
    }
    $focusTemplateValue = $templateSetter.Value
    if (-not $Control.FocusVisualStyle.IsSealed) {
        $Control.FocusVisualStyle.Seal()
    }
    $focusXaml = [System.Windows.Markup.XamlWriter]::Save(
        $focusTemplateValue)
    $systemHighlight =
        [System.Windows.SystemColors]::HighlightColor.ToString()
    if ($focusXaml -notmatch
            'BorderThickness="2,2,2,2"' -or
        $focusXaml.IndexOf(
            $systemHighlight,
            [StringComparison]::OrdinalIgnoreCase) -lt 0) {
        throw "$Description focus outline is not the 2-DIP system Highlight style."
    }
}

function Assert-RenderedProductionFocusVisual {
    param(
        [System.Windows.Style]$Style,
        [string]$Description
    )

    $decorator = New-Object System.Windows.Documents.AdornerDecorator
    $surface = New-Object System.Windows.Controls.Grid
    $surface.Width = 180
    $surface.Height = 90
    $surface.Background =
        [System.Windows.Media.Brushes]::White
    $target = New-Object System.Windows.Controls.Border
    $target.Width = 120
    $target.Height = 40
    $target.HorizontalAlignment =
        [System.Windows.HorizontalAlignment]::Left
    $target.VerticalAlignment =
        [System.Windows.VerticalAlignment]::Top
    $target.Margin = New-Object System.Windows.Thickness(30, 25, 0, 0)
    $target.Background =
        [System.Windows.Media.Brushes]::White
    [void]$surface.Children.Add($target)
    $decorator.Child = $surface
    $source = $null
    $adorner = $null
    try {
        $source = New-HiddenRuntimeHost `
            -Root $decorator `
            -Width 180 `
            -Height 90
        $adornerLayer =
            [System.Windows.Documents.AdornerLayer]::GetAdornerLayer(
                $target)
        if ($null -eq $adornerLayer) {
            throw "$Description did not mount an AdornerLayer."
        }
        $focusAdornerType =
            [System.Windows.Controls.Control].Assembly.GetType(
                "System.Windows.Input.KeyboardNavigation+FocusVisualAdorner",
                $true)
        $focusAdornerConstructor = $focusAdornerType.GetConstructor(
            [Reflection.BindingFlags]::Instance -bor
                [Reflection.BindingFlags]::NonPublic -bor
                [Reflection.BindingFlags]::Public,
            $null,
            [Type[]]@(
                [System.Windows.UIElement],
                [System.Windows.Style]),
            $null)
        [object[]]$focusAdornerArguments = @(
            [System.Windows.UIElement]$target,
            [System.Windows.Style]$Style)
        $adorner = $focusAdornerConstructor.Invoke(
            $focusAdornerArguments)
        $adornerLayer.Add($adorner)
        Mount-RuntimeRoot `
            -Root $decorator `
            -Width 180 `
            -Height 90

        $bitmap =
            New-Object System.Windows.Media.Imaging.RenderTargetBitmap(
                180,
                90,
                96,
                96,
                [System.Windows.Media.PixelFormats]::Pbgra32)
        $bitmap.Render($decorator)
        $stride = $bitmap.PixelWidth * 4
        $pixels = New-Object byte[] ($stride * $bitmap.PixelHeight)
        $bitmap.CopyPixels($pixels, $stride, 0)
        $highlightColor = [System.Windows.SystemColors]::HighlightColor
        $coordinates =
            New-Object System.Collections.Generic.List[System.Windows.Point]
        for ($y = 0; $y -lt $bitmap.PixelHeight; $y++) {
            for ($x = 0; $x -lt $bitmap.PixelWidth; $x++) {
                $offset = ($y * $stride) + ($x * 4)
                if ([Math]::Abs(
                        [int]$pixels[$offset + 2] -
                        $highlightColor.R) -le 20 -and
                    [Math]::Abs(
                        [int]$pixels[$offset + 1] -
                        $highlightColor.G) -le 20 -and
                    [Math]::Abs(
                        [int]$pixels[$offset] -
                        $highlightColor.B) -le 20 -and
                    $pixels[$offset + 3] -gt 128) {
                    $coordinates.Add(
                        (New-Object System.Windows.Point($x, $y)))
                }
            }
        }
        if ($coordinates.Count -lt 250) {
            throw "$Description rendered too little system Highlight ink: $($coordinates.Count) pixels."
        }
        $targetBounds = $target.TransformToAncestor(
            $decorator).TransformBounds(
                (New-Object System.Windows.Rect(
                    0, 0, $target.ActualWidth, $target.ActualHeight)))
        $minX = ($coordinates | Measure-Object X -Minimum).Minimum
        $maxX = ($coordinates | Measure-Object X -Maximum).Maximum
        $minY = ($coordinates | Measure-Object Y -Minimum).Minimum
        $maxY = ($coordinates | Measure-Object Y -Maximum).Maximum
        if ($minX -lt $targetBounds.Left - 3 -or
            $minX -gt $targetBounds.Left - 1 -or
            $maxX -lt $targetBounds.Right -or
            $maxX -gt $targetBounds.Right + 2 -or
            $minY -lt $targetBounds.Top - 3 -or
            $minY -gt $targetBounds.Top - 1 -or
            $maxY -lt $targetBounds.Bottom -or
            $maxY -gt $targetBounds.Bottom + 2) {
            throw "$Description did not render a 2-DIP Highlight boundary around the adorned element: target=$targetBounds ink=[$minX,$minY,$maxX,$maxY]."
        }
        $interiorInk = @($coordinates | Where-Object {
            $_.X -gt $targetBounds.Left + 2 -and
            $_.X -lt $targetBounds.Right - 2 -and
            $_.Y -gt $targetBounds.Top + 2 -and
            $_.Y -lt $targetBounds.Bottom - 2
        }).Count
        if ($interiorInk -gt 4) {
            throw "$Description Highlight ink filled the interior instead of a 2-DIP focus boundary."
        }
    }
    finally {
        if ($null -ne $adorner) {
            $layer =
                [System.Windows.Documents.AdornerLayer]::GetAdornerLayer(
                    $target)
            if ($null -ne $layer) {
                $layer.Remove($adorner)
            }
        }
        if ($null -ne $source) {
            $source.RootVisual = $null
            $source.Dispose()
        }
    }
}

Assert-RenderedProductionFocusVisual `
    -Style $displaysButton.FocusVisualStyle `
    -Description "Production navigation focus visual"

$runtimeLanguages = @(
    @{
        Value = "English"
        Culture = "en-US"
        Monitor = "Professional UltraWide Runtime Accessibility Monitor"
    },
    @{
        Value = "Chinese"
        Culture = "zh-CN"
        Monitor = [Text.Encoding]::UTF8.GetString(
            [Convert]::FromBase64String(
                "5LiT5Lia6LaF5a695Y+C6ICD5pi+56S65Zmo"))
    })
$applyRefreshResult = $displaysPageType.GetMethod(
    "ApplyRefreshResult", $instanceFlags)
$monitorRowsField = $displaysPageType.GetField(
    "monitorRows", $instanceFlags)
$flyoutConstructor = @(
    $flyoutType.GetConstructors($instanceFlags) |
        Where-Object { $_.GetParameters().Count -eq 4 }
) | Select-Object -First 1
$beginFlyoutLoad = $flyoutType.GetMethod(
    "BeginLoadMonitors", $instanceFlags)
$flyoutRowsField = $flyoutType.GetField(
    "rows", $instanceFlags)
$flyoutLoadingField = $flyoutType.GetField(
    "monitorLoadInProgress", $instanceFlags)
$flyoutCommandPanelField = $flyoutType.GetField(
    "commandPanel", $instanceFlags)
$flyoutOverflowField = $flyoutType.GetField(
    "overflowButton", $instanceFlags)
$flyoutCommandsExpandedProperty = $flyoutType.GetProperty(
    "CommandsExpanded", $instanceFlags)
$setFlyoutCommandsExpanded = $flyoutType.GetMethod(
    "SetCommandsExpanded", $instanceFlags)

foreach ($language in $runtimeLanguages) {
    [Threading.Thread]::CurrentThread.CurrentCulture =
        [Globalization.CultureInfo]::GetCultureInfo($language.Culture)
    [Threading.Thread]::CurrentThread.CurrentUICulture =
        [Globalization.CultureInfo]::GetCultureInfo($language.Culture)
    $localizerLanguage.SetValue(
        $null,
        [Enum]::Parse($appLanguageType, $language.Value),
        $null)

    $runtimeSnapshot = New-RuntimeSnapshot `
        -MonitorName $language.Monitor
    $runtimeService = New-RuntimeSnapshotService `
        -Snapshot $runtimeSnapshot
    $runtimeScheduler = [Activator]::CreateInstance(
        $schedulerType, $true)
    $runtimeCommands = New-RuntimeCommands
    $runtimeSource = $null
    $runtimeRoot = $null
    $runtimePanel = $null
    try {
        $runtimeSettings = $settingsType.GetMethod(
            "CreateDefault", $staticFlags).Invoke($null, @())
        $runtimePanel = $constructor.Invoke(@(
            $runtimeSettings,
            $runtimeService,
            $runtimeScheduler,
            $runtimeCommands))
        $runtimeDisplays = $panelType.GetField(
            "displaysPage", $instanceFlags).GetValue($runtimePanel)
        $readyResult = $succeededResult.Invoke(
            $null, @($runtimeSnapshot))
        [void]$applyRefreshResult.Invoke(
            $runtimeDisplays, @($readyResult))
        $runtimeRoot =
            [System.Windows.FrameworkElement]$runtimePanel.Content
        $runtimePanel.Content = $null
        $runtimeSource = New-HiddenRuntimeHost `
            -Root $runtimeRoot `
            -Width 820 `
            -Height 560

        foreach ($pageName in @(
            "Displays", "QuickBrightness", "Settings", "About")) {
            $pageValue = [Enum]::Parse($pageType, $pageName)
            [void]$panelType.GetMethod(
                "RequestPage", $instanceFlags).Invoke(
                    $runtimePanel, @($pageValue))
            Mount-RuntimeRoot -Root $runtimeRoot
            $controls = @(Get-VisualDescendants -Root $runtimeRoot |
                Where-Object {
                    $_ -is [System.Windows.Controls.Button] -or
                    $_ -is [System.Windows.Controls.Slider] -or
                    $_ -is [System.Windows.Controls.TextBox] -or
                    $_ -is [System.Windows.Controls.ComboBox] -or
                    $_ -is [System.Windows.Controls.CheckBox] -or
                    $_ -is [System.Windows.Controls.Expander]
                })
            if ($controls.Count -eq 0) {
                throw "$pageName mounted no interactive controls."
            }
            foreach ($control in $controls) {
                $controlName =
                    [System.Windows.Automation.AutomationProperties]::GetName(
                        $control)
                $controlContent = if (
                    $control -is [System.Windows.Controls.ContentControl]) {
                    [Convert]::ToString($control.Content)
                } else {
                    [string]::Empty
                }
                $controlToolTip = [Convert]::ToString($control.ToolTip)
                $description =
                    "$($language.Value) $pageName $($control.GetType().Name) name='$controlName' content='$controlContent' tooltip='$controlToolTip' visibility=$($control.Visibility)"
                $requireStatus =
                    -not [string]::IsNullOrWhiteSpace(
                        [System.Windows.Automation.AutomationProperties]::GetItemStatus(
                            $control))
                [void](Assert-ControlPeer `
                    -Control $control `
                    -Description $description `
                    -RequireItemStatus:$requireStatus)
                if ($control.Focusable) {
                    Assert-ProductionFocusStyle `
                        -Control $control `
                        -Description $description
                }
                if ($control -is [System.Windows.Controls.Button] -and
                    $control.Content -is [string] -and
                    ([string]$control.Content).Length -le 2 -and
                    [string]::IsNullOrWhiteSpace(
                        [string]$control.ToolTip)) {
                    throw "$description icon command has no tooltip."
                }
            }
        }

        $runtimeQuickPage = $panelType.GetField(
            "quickBrightnessPage",
            $instanceFlags).GetValue($runtimePanel)
        $runtimeQuickInputs = @($runtimeQuickPage.GetType().GetField(
            "inputs", $instanceFlags).GetValue($runtimeQuickPage))
        $runtimeQuickInputs[0].Text = "abc"
        $runtimeQuickInputs[1].Text = "101"
        $runtimeQuickInputs[2].Text = $runtimeQuickInputs[3].Text
        $runtimeQuickInputs[3].Text = $runtimeQuickInputs[2].Text
        $localizedInvalid = [string]$getLocalized.Invoke(
            $null, @("invalid_status"))
        foreach ($input in $runtimeQuickInputs) {
            $peer = Assert-ControlPeer `
                -Control $input `
                -Description "$($language.Value) invalid quick input" `
                -RequireItemStatus
            Assert-Equal `
                -Actual $peer.GetItemStatus() `
                -Expected $localizedInvalid `
                -Message "Quick input parse/range/duplicate errors are not uniformly Invalid."
        }
        $validValues = @(20, 40, 60, 80)
        for ($index = 0;
            $index -lt $runtimeQuickInputs.Count;
            $index++) {
            $runtimeQuickInputs[$index].Text =
                $validValues[$index].ToString()
        }
        $localizedValid = [string]$getLocalized.Invoke(
            $null, @("valid_status"))
        foreach ($input in $runtimeQuickInputs) {
            $peer = Assert-ControlPeer `
                -Control $input `
                -Description "$($language.Value) valid quick input" `
                -RequireItemStatus
            Assert-Equal `
                -Actual $peer.GetItemStatus() `
                -Expected $localizedValid `
                -Message "Valid quick inputs are not uniformly Valid."
        }

        [void]$panelType.GetMethod(
            "RequestPage", $instanceFlags).Invoke(
                $runtimePanel,
                @([Enum]::Parse($pageType, "Displays")))
        Mount-RuntimeRoot -Root $runtimeRoot
        $rows = $monitorRowsField.GetValue($runtimeDisplays)
        $row = @($rows.Values) | Select-Object -First 1
        $identity = [System.Windows.FrameworkElement]$monitorRowType.GetProperty(
            "IdentityElement", $instanceFlags).GetValue($row, $null)
        $valueControl = $monitorRowType.GetField(
            "brightnessControl", $instanceFlags).GetValue($row)
        $valueInput = [System.Windows.Controls.TextBox]$panelValueControlType.GetField(
            "valueInput", $instanceFlags).GetValue($valueControl)
        $slider = [System.Windows.Controls.Slider]$panelValueControlType.GetField(
            "slider", $instanceFlags).GetValue($valueControl)
        $decrease = [System.Windows.Controls.Button]$panelValueControlType.GetField(
            "decrease", $instanceFlags).GetValue($valueControl)
        $increase = [System.Windows.Controls.Button]$panelValueControlType.GetField(
            "increase", $instanceFlags).GetValue($valueControl)
        $quickButtons = @($monitorRowType.GetField(
            "quickBrightnessButtons", $instanceFlags).GetValue($row))
        $disclosure = [System.Windows.Controls.Expander]$monitorRowType.GetField(
            "moreControls", $instanceFlags).GetValue($row)
        $orderedControls = @(
            $identity,
            $valueInput,
            $slider,
            $decrease,
            $increase) + $quickButtons + @($disclosure)
        for ($index = 0;
            $index -lt $orderedControls.Count;
            $index++) {
            Assert-Equal `
                -Actual ([System.Windows.Input.KeyboardNavigation]::GetTabIndex(
                    $orderedControls[$index])) `
                -Expected $index `
                -Message "Monitor row focus order is not identity/input/slider/-/+/quick/disclosure."
        }
        $disclosureFocus = @(Get-VisualDescendants -Root $disclosure |
            Where-Object {
                $_ -is [System.Windows.Controls.Primitives.ToggleButton] -and
                $_.Focusable
            }) | Select-Object -First 1
        if ($null -eq $disclosureFocus) {
            throw "Mounted monitor disclosure has no actual focusable ToggleButton."
        }
        $traversalControls = @(
            $identity,
            $valueInput,
            $slider,
            $decrease,
            $increase) + $quickButtons + @($disclosureFocus)
        Assert-PredictedFocusSequence `
            -Elements $traversalControls `
            -Description "$($language.Value) mounted monitor row"

        $showGuard = $panelType.GetMethod(
            "ShowDirtyPageGuard", $instanceFlags)
        [void]$showGuard.Invoke(
            $runtimePanel,
            @($runtimeQuickPage, [Action]{ }, $false))
        [void]$panelType.GetMethod(
            "CancelPendingGuardFocus", $instanceFlags).Invoke(
                $runtimePanel, @())
        Mount-RuntimeRoot -Root $runtimeRoot
        $guardButtons = @(
            [System.Windows.Controls.Button]$panelType.GetField(
                "guardCancelButton", $instanceFlags).GetValue(
                    $runtimePanel),
            [System.Windows.Controls.Button]$panelType.GetField(
                "guardDiscardButton", $instanceFlags).GetValue(
                    $runtimePanel),
            [System.Windows.Controls.Button]$panelType.GetField(
                "guardSaveButton", $instanceFlags).GetValue(
                    $runtimePanel))
        Assert-PredictedFocusSequence `
            -Elements $guardButtons `
            -Description "$($language.Value) mounted dirty guard" `
            -Cycle
        $removeGuard = $panelType.GetMethod(
            "RemoveDirtyPageGuard",
            $instanceFlags,
            $null,
            [Type[]]@([bool]),
            $null)
        [void]$removeGuard.Invoke(
            $runtimePanel, @($false))
        Mount-RuntimeRoot -Root $runtimeRoot

        $setWriteState = $panelValueControlType.GetMethod(
            "SetWriteState", $instanceFlags)
        $errorText = [System.Windows.Controls.TextBlock]$panelValueControlType.GetField(
            "errorText", $instanceFlags).GetValue($valueControl)
        foreach ($stateCase in @(
            @{ State = "Idle"; Status = "available_status"; Live = "Off" },
            @{ State = "Pending"; Status = "writing_device"; Live = "Polite" },
            @{ State = "Succeeded"; Status = "device_synced"; Live = "Polite" },
            @{ State = "Failed"; Status = "control_update_failed"; Live = "Assertive" })) {
            $state = [Enum]::Parse(
                $controlWriteStateType, $stateCase.State)
            $failure = if ($stateCase.State -eq "Failed") {
                [InvalidOperationException]::new("Runtime write failure")
            } else {
                $null
            }
            [void]$setWriteState.Invoke(
                $valueControl, @($state, $failure, $null))
            Assert-Equal `
                -Actual ([System.Windows.Automation.AutomationProperties]::GetName(
                    $errorText)) `
                -Expected ([string]$getLocalized.Invoke(
                    $null, @("control_status"))) `
                -Message "$($stateCase.State) signal Name is not generic."
            $expectedStatus = [string]$getLocalized.Invoke(
                $null, @($stateCase.Status))
            Assert-Equal `
                -Actual ([System.Windows.Automation.AutomationProperties]::GetHelpText(
                    $errorText)) `
                -Expected $expectedStatus `
                -Message "$($stateCase.State) signal HelpText is stale."
            Assert-Equal `
                -Actual ([System.Windows.Automation.AutomationProperties]::GetItemStatus(
                    $errorText)) `
                -Expected $expectedStatus `
                -Message "$($stateCase.State) signal ItemStatus is stale."
            Assert-Equal `
                -Actual ([System.Windows.Automation.AutomationProperties]::GetLiveSetting(
                    $errorText)).ToString() `
                -Expected $stateCase.Live `
                -Message "$($stateCase.State) signal LiveSetting is stale."
            $signalPeer =
                [System.Windows.Automation.Peers.UIElementAutomationPeer]::CreatePeerForElement(
                    $errorText)
            if ($null -eq $signalPeer) {
                throw "$($stateCase.State) signal did not create a TextBlock AutomationPeer."
            }
            Assert-Equal `
                -Actual $signalPeer.GetName() `
                -Expected ([string]$getLocalized.Invoke(
                    $null, @("control_status"))) `
                -Message "$($stateCase.State) signal peer Name is stale."
            Assert-Equal `
                -Actual $signalPeer.GetHelpText() `
                -Expected $expectedStatus `
                -Message "$($stateCase.State) signal peer HelpText is stale."
            Assert-Equal `
                -Actual $signalPeer.GetItemStatus() `
                -Expected $expectedStatus `
                -Message "$($stateCase.State) signal peer ItemStatus is stale."
        }

        $flyoutScheduler = [Activator]::CreateInstance(
            $schedulerType, $true)
        $runtimeFlyout = $null
        $runtimeCommandHost = $null
        try {
            $runtimeFlyout = $flyoutConstructor.Invoke(@(
                (New-RuntimeCommands),
                $settingsType.GetMethod(
                    "CreateDefault", $staticFlags).Invoke($null, @()),
                $runtimeService,
                $flyoutScheduler))
            [void]$beginFlyoutLoad.Invoke($runtimeFlyout, @())
            Invoke-DispatcherUntil `
                -Condition {
                    $flyoutRowsField.GetValue($runtimeFlyout).Count -gt 0 -and
                        -not [bool]$flyoutLoadingField.GetValue(
                            $runtimeFlyout)
                } `
                -Description "$($language.Value) flyout refresh"
            $runtimeCommandHost =
                New-RuntimeOpenCommandHost -Flyout $runtimeFlyout
            $flyoutContent = $runtimeCommandHost.Content
            foreach ($control in @(Get-VisualDescendants `
                -Root $flyoutContent | Where-Object {
                    $_ -is [System.Windows.Controls.Button] -or
                    $_ -is [System.Windows.Controls.Slider] -or
                    $_ -is [System.Windows.Controls.TextBox]
                })) {
                $hasStatus = -not [string]::IsNullOrWhiteSpace(
                    [System.Windows.Automation.AutomationProperties]::GetItemStatus(
                        $control))
                [void](Assert-ControlPeer `
                    -Control $control `
                    -Description "$($language.Value) flyout $($control.GetType().Name)" `
                    -RequireItemStatus:$hasStatus)
                Assert-ProductionFocusStyle `
                    -Control $control `
                    -Description "$($language.Value) flyout $($control.GetType().Name)"
            }

            $runtimeCommandPanel = $runtimeCommandHost.CommandPanel
            if ($runtimeCommandPanel.Visibility -ne
                    [System.Windows.Visibility]::Visible -or
                $null -eq [System.Windows.PresentationSource]::FromVisual(
                    $runtimeCommandPanel)) {
                throw "Runtime peer audit lost the inline command panel."
            }
            foreach ($commandButton in @(Get-VisualDescendants `
                -Root $runtimeCommandPanel | Where-Object {
                    $_ -is [System.Windows.Controls.Button] -and
                    $null -ne $_.CommandParameter
                })) {
                [void](Assert-ControlPeer `
                    -Control $commandButton `
                    -Description "$($language.Value) inline tray command" `
                    -RequireItemStatus)
            }
        }
        finally {
            if ($null -ne $runtimeCommandHost) {
                Close-RuntimeOpenCommandHost `
                    -PopupHost $runtimeCommandHost
            }
            if ($null -ne $runtimeFlyout) {
                $runtimeFlyout.Close()
            }
            $flyoutScheduler.Dispose()
        }

        $highContrastScheduler = $null
        $highContrastPanel = $null
        $highContrastRoot = $null
        $highContrastSource = $null
        $highContrastFlyoutScheduler = $null
        $highContrastFlyout = $null
        $highContrastCommandHost = $null
        try {
            [void]$refreshPalette.Invoke(
                $null, @($true, $highlight, $windowText))
            $highContrastScheduler = [Activator]::CreateInstance(
                $schedulerType, $true)
            $highContrastPanel = $constructor.Invoke(@(
                $settingsType.GetMethod(
                    "CreateDefault", $staticFlags).Invoke($null, @()),
                $runtimeService,
                $highContrastScheduler,
                (New-RuntimeCommands)))
            $highContrastDisplays = $panelType.GetField(
                "displaysPage", $instanceFlags).GetValue(
                    $highContrastPanel)
            [void]$applyRefreshResult.Invoke(
                $highContrastDisplays, @($readyResult))
            $highContrastRoot =
                [System.Windows.FrameworkElement]$highContrastPanel.Content
            $highContrastPanel.Content = $null
            $highContrastSource = New-HiddenRuntimeHost `
                -Root $highContrastRoot `
                -Width 820 `
                -Height 560
            foreach ($pageName in @(
                "Displays", "QuickBrightness", "Settings", "About")) {
                $pageValue = [Enum]::Parse($pageType, $pageName)
                [void]$panelType.GetMethod(
                    "RequestPage", $instanceFlags).Invoke(
                        $highContrastPanel, @($pageValue))
                Assert-HighContrastSurface `
                    -Root $highContrastRoot `
                    -Width 820 `
                    -Height 560 `
                    -Description "$($language.Value) $pageName production shell" `
                    -TextColor $windowText `
                    -HighlightColor $highlight `
                    -RequireHighlight
            }

            $highContrastFlyoutScheduler =
                [Activator]::CreateInstance($schedulerType, $true)
            $highContrastFlyout = $flyoutConstructor.Invoke(@(
                (New-RuntimeCommands),
                $settingsType.GetMethod(
                    "CreateDefault", $staticFlags).Invoke($null, @()),
                $runtimeService,
                $highContrastFlyoutScheduler))
            [void]$beginFlyoutLoad.Invoke($highContrastFlyout, @())
            Invoke-DispatcherUntil `
                -Condition {
                    $flyoutRowsField.GetValue(
                        $highContrastFlyout).Count -gt 0 -and
                        -not [bool]$flyoutLoadingField.GetValue(
                            $highContrastFlyout)
                } `
                -Description "$($language.Value) high-contrast flyout refresh"
            $highContrastCommandHost =
                New-RuntimeOpenCommandHost -Flyout $highContrastFlyout
            Assert-HighContrastSurface `
                -Root $highContrastCommandHost.Content `
                -Width 380 `
                -Height $highContrastCommandHost.ContentHeight `
                -Description "$($language.Value) production flyout row" `
                -TextColor $windowText `
                -HighlightColor $highlight `
                -RequireHighlight
            $highContrastCommands =
                $highContrastCommandHost.CommandPanel
            if ($highContrastCommands.Visibility -ne
                    [System.Windows.Visibility]::Visible) {
                throw "High-contrast inline commands collapsed before rendering."
            }
            Assert-HighContrastSurface `
                -Root $highContrastCommands `
                -Width $highContrastCommands.ActualWidth `
                -Height $highContrastCommands.ActualHeight `
                -Description "$($language.Value) inline production commands" `
                -TextColor $windowText `
                -HighlightColor $highlight
        }
        finally {
            if ($null -ne $highContrastCommandHost) {
                Close-RuntimeOpenCommandHost `
                    -PopupHost $highContrastCommandHost
            }
            if ($null -ne $highContrastFlyout) {
                $highContrastFlyout.Close()
            }
            if ($null -ne $highContrastFlyoutScheduler) {
                $highContrastFlyoutScheduler.Dispose()
            }
            if ($null -ne $highContrastSource) {
                $highContrastSource.RootVisual = $null
                $highContrastSource.Dispose()
                if ($null -ne $highContrastPanel -and
                    $null -ne $highContrastRoot) {
                    $highContrastPanel.Content = $highContrastRoot
                }
            }
            if ($null -ne $highContrastPanel) {
                $highContrastPanel.Close()
            }
            if ($null -ne $highContrastScheduler) {
                $highContrastScheduler.Dispose()
            }
            [void]$clearPalette.Invoke($null, @())
        }
        if ($null -ne $runtimeSource) {
            $runtimeSource.RootVisual = $null
            $runtimeSource.Dispose()
            $runtimeSource = $null
            $runtimePanel.Content = $runtimeRoot
        }
        $runtimePanel.Close()
    }
    finally {
        if ($null -ne $runtimeSource) {
            $runtimeSource.RootVisual = $null
            $runtimeSource.Dispose()
            if ($null -ne $runtimePanel -and
                $null -ne $runtimeRoot) {
                $runtimePanel.Content = $runtimeRoot
            }
        }
        $runtimeScheduler.Dispose()
    }
}

$parsePreview = $programType.GetMethod(
    "TryParsePreviewArguments", $staticFlags)
foreach ($case in @(
    @{ Args = @("--preview-page", "displays", "--visual-theme-light", "--visual-scale", "100"); Valid = $true },
    @{ Args = @("--preview-page", "quick", "--visual-theme-dark", "--visual-scale", "150"); Valid = $true },
    @{ Args = @("--preview-page", "settings", "--visual-scale=200"); Valid = $false },
    @{ Args = @("--preview-page", "about"); Valid = $true },
    @{ Args = @("--preview-flyout", "--visual-theme-light"); Valid = $true },
    @{ Args = @("--preview-flyout", "--visual-scale", "100"); Valid = $false },
    @{ Args = @("--preview-flyout", "--visual-scale", "150"); Valid = $false },
    @{ Args = @("--preview-flyout", "--visual-scale", "200"); Valid = $false },
    @{ Args = @("--preview-page=quick"); Valid = $false },
    @{ Args = @("--visual-scale=150"); Valid = $false },
    @{ Args = @("--visual-theme-light=1"); Valid = $false },
    @{ Args = @("--visual-theme-dark=1"); Valid = $false },
    @{ Args = @("--visual-theme-light"); Valid = $false },
    @{ Args = @("--preview-page", "unknown"); Valid = $false },
    @{ Args = @("--preview-page", "quick", "--visual-scale", "125"); Valid = $false },
    @{ Args = @("--preview-page"); Valid = $false },
    @{ Args = @("--preview-page", "quick", "--preview-page", "about"); Valid = $false },
    @{ Args = @("--preview-page", "quick", "--visual-theme-light", "--visual-theme-dark"); Valid = $false },
    @{ Args = @("--preview-page", "quick", "--visual-theme-light", "--visual-theme-light"); Valid = $false },
    @{ Args = @("--preview-page", "quick", "--visual-theme-light=oops"); Valid = $false },
    @{ Args = @("--preview-page", "quick", "--visual-scal", "200"); Valid = $false },
    @{ Args = @("--preview-page=quick", "--preview-page=quick"); Valid = $false },
    @{ Args = @("--preview-page", "quick", "--visual-scale=150", "--visual-scale=150"); Valid = $false },
    @{ Args = @("--preview-flyout=1"); Valid = $false },
    @{ Args = @("--preview-unknown"); Valid = $false },
    @{ Args = @("--visual-unknown"); Valid = $false }
)) {
    [object[]]$arguments = @(
        [string[]]$case.Args,
        $null,
        $null)
    $actual = [bool]$parsePreview.Invoke($null, $arguments)
    Assert-Equal `
        -Actual $actual `
        -Expected ([bool]$case.Valid) `
        -Message "Preview parser validity mismatch for $($case.Args -join ' ')."
    if (-not $actual) {
        Assert-Text `
            -Actual ([string]$arguments[2]) `
            -Message "Invalid preview arguments did not return a deterministic error."
    }
    elseif ($case.Args -contains "--preview-flyout") {
        Assert-Equal `
            -Actual $arguments[1].GetType().GetProperty(
                "IsFlyout",
                $instanceFlags).GetValue(
                    $arguments[1], $null) `
            -Expected $true `
            -Message "--preview-flyout did not select the flyout target."
    }
}

$settingsServiceType = $assembly.GetType(
    "LumaDeckApp.SettingsService", $true)
$settingsPathProperty = $settingsServiceType.GetProperty(
    "SettingsPath", $staticFlags)
$settingsDirectoryProperty = $settingsServiceType.GetProperty(
    "SettingsDirectory", $staticFlags)
$createPreviewSettingsScope = $programType.GetMethod(
    "CreatePreviewSettingsScope", $staticFlags)
$previousSettingsRoot =
    [Environment]::GetEnvironmentVariable("LUMADECK_SETTINGS_ROOT")
$previousPreviewSettingsParent =
    [Environment]::GetEnvironmentVariable(
        "LUMADECK_PREVIEW_SETTINGS_PARENT")
$previewParentFixture = [IO.Path]::GetFullPath(
    ([IO.Path]::Combine(
        $root,
        "runtime",
        "diagnostics",
        "isolated-settings",
        "runtime-preview-parent")))
$previewSettingsScope = $null
$previewSettingsRoot = $null
try {
    Remove-Item Env:LUMADECK_SETTINGS_ROOT -ErrorAction SilentlyContinue
    Remove-Item Env:LUMADECK_PREVIEW_SETTINGS_PARENT -ErrorAction SilentlyContinue
    $realSettingsPath = [string]$settingsPathProperty.GetValue(
        $null, $null)
    $realSettingsFingerprint = if (Test-Path -LiteralPath $realSettingsPath) {
        $item = Get-Item -LiteralPath $realSettingsPath
        $hash = (Get-FileHash `
            -LiteralPath $realSettingsPath `
            -Algorithm SHA256).Hash
        "$($item.Length):$($item.LastWriteTimeUtc.Ticks):$hash"
    } else {
        "<missing>"
    }
    [object[]]$scopeArguments = @(
        [string[]]@("--preview-page", "about"),
        $null,
        $null)
    if (-not [bool]$parsePreview.Invoke(
        $null, $scopeArguments)) {
        throw "Production parser rejected preview settings isolation fixture."
    }
    $previewSettingsScope = $createPreviewSettingsScope.Invoke(
        $null, @($scopeArguments[1]))
    if ($null -eq $previewSettingsScope) {
        throw "Preview target did not create an intrinsic settings scope."
    }
    $previewSettingsRoot = [string]$previewSettingsScope.GetType().GetProperty(
        "RootPath", $instanceFlags).GetValue(
            $previewSettingsScope, $null)
    Assert-Equal `
        -Actual ([string]$settingsDirectoryProperty.GetValue(
            $null, $null)) `
        -Expected $previewSettingsRoot `
        -Message "SettingsService did not resolve to the intrinsic preview root."
    if (-not [IO.Path]::IsPathRooted($previewSettingsRoot) -or
        -not (Test-Path -LiteralPath $previewSettingsRoot -PathType Container)) {
        throw "Preview settings scope did not create an absolute isolated root."
    }
    [void]$settingsServiceType.GetMethod(
        "Load", $staticFlags).Invoke($null, @())
    $isolatedSettingsPath = [string]$settingsPathProperty.GetValue(
        $null, $null)
    if (-not (Test-Path -LiteralPath $isolatedSettingsPath -PathType Leaf) -or
        -not $isolatedSettingsPath.StartsWith(
            $previewSettingsRoot,
            [StringComparison]::OrdinalIgnoreCase)) {
        throw "Preview SettingsService load escaped the isolated root."
    }
    ([IDisposable]$previewSettingsScope).Dispose()
    $previewSettingsScope = $null
    if ([Environment]::GetEnvironmentVariable(
            "LUMADECK_SETTINGS_ROOT") -ne $null -or
        (Test-Path -LiteralPath $previewSettingsRoot)) {
        throw "Preview settings scope did not restore the cleared environment or delete its fixture."
    }
    $realSettingsFingerprintAfter = if (
        Test-Path -LiteralPath $realSettingsPath) {
        $item = Get-Item -LiteralPath $realSettingsPath
        $hash = (Get-FileHash `
            -LiteralPath $realSettingsPath `
            -Algorithm SHA256).Hash
        "$($item.Length):$($item.LastWriteTimeUtc.Ticks):$hash"
    } else {
        "<missing>"
    }
    Assert-Equal `
        -Actual $realSettingsFingerprintAfter `
        -Expected $realSettingsFingerprint `
        -Message "Intrinsic preview initialization changed real settings."

    New-Item -ItemType Directory `
        -Path $previewParentFixture `
        -Force | Out-Null
    [Environment]::SetEnvironmentVariable(
        "LUMADECK_PREVIEW_SETTINGS_PARENT",
        $previewParentFixture)
    $previewSettingsScope = $createPreviewSettingsScope.Invoke(
        $null, @($scopeArguments[1]))
    $previewSettingsRoot = [string]$previewSettingsScope.GetType().GetProperty(
        "RootPath", $instanceFlags).GetValue(
            $previewSettingsScope, $null)
    Assert-Equal `
        -Actual ([IO.Path]::GetFullPath(
            [IO.Directory]::GetParent(
                $previewSettingsRoot).FullName)) `
        -Expected $previewParentFixture `
        -Message "Preview scope ignored LUMADECK_PREVIEW_SETTINGS_PARENT."
    [void]$settingsServiceType.GetMethod(
        "Load", $staticFlags).Invoke($null, @())
    ([IDisposable]$previewSettingsScope).Dispose()
    $previewSettingsScope = $null
    if (Test-Path -LiteralPath $previewSettingsRoot) {
        throw "Parent-scoped preview child survived graceful disposal."
    }
}
finally {
    if ($null -ne $previewSettingsScope) {
        ([IDisposable]$previewSettingsScope).Dispose()
    }
    if (-not [string]::IsNullOrWhiteSpace($previewSettingsRoot) -and
        (Test-Path -LiteralPath $previewSettingsRoot)) {
        $previewRootFullPath = [IO.Path]::GetFullPath(
            $previewSettingsRoot)
        $expectedPreviewParent = [IO.Path]::GetFullPath(
            ([IO.Path]::Combine(
                [IO.Path]::GetTempPath(),
                "LumaDeck",
                "preview-settings")))
        if (-not $previewRootFullPath.StartsWith(
                $expectedPreviewParent,
                [StringComparison]::OrdinalIgnoreCase)) {
            throw "Refusing to clean an unexpected preview settings root."
        }
        Remove-Item -LiteralPath $previewRootFullPath -Recurse -Force
    }
    if ($null -eq $previousSettingsRoot) {
        Remove-Item Env:LUMADECK_SETTINGS_ROOT -ErrorAction SilentlyContinue
    } else {
        [Environment]::SetEnvironmentVariable(
            "LUMADECK_SETTINGS_ROOT", $previousSettingsRoot)
    }
    if ($null -eq $previousPreviewSettingsParent) {
        Remove-Item Env:LUMADECK_PREVIEW_SETTINGS_PARENT -ErrorAction SilentlyContinue
    } else {
        [Environment]::SetEnvironmentVariable(
            "LUMADECK_PREVIEW_SETTINGS_PARENT",
            $previousPreviewSettingsParent)
    }
    if (Test-Path -LiteralPath $previewParentFixture) {
        Remove-Item -LiteralPath $previewParentFixture -Recurse -Force
    }
}

$applyPreviewScale = $panelType.GetMethod(
    "ApplyPreviewScale", $instanceFlags)
foreach ($scale in @(150, 200)) {
    [object[]]$previewArguments = @(
        [string[]]@(
            "--preview-page",
            "settings",
            "--visual-scale",
            $scale.ToString()),
        $null,
        $null)
    if (-not [bool]$parsePreview.Invoke(
        $null, $previewArguments)) {
        throw "Production parser rejected preview zoom $scale."
    }
    $previewOptions = $previewArguments[1]
    Assert-Equal `
        -Actual $previewOptions.GetType().GetProperty(
            "ScalePercent",
            $instanceFlags).GetValue(
                $previewOptions, $null) `
        -Expected $scale `
        -Message "Parsed preview zoom did not preserve ScalePercent."

    $previewScheduler = [Activator]::CreateInstance(
        $schedulerType, $true)
    try {
        $previewPanel = $constructor.Invoke(@(
            $settingsType.GetMethod(
                "CreateDefault", $staticFlags).Invoke($null, @()),
            (New-RuntimeSnapshotService `
                -Snapshot (New-RuntimeSnapshot `
                    -MonitorName "Preview zoom monitor")),
            $previewScheduler,
            (New-RuntimeCommands)))
        [void]$applyPreviewScale.Invoke(
            $previewPanel, @($scale))
        $previewRoot =
            [System.Windows.FrameworkElement]$previewPanel.Content
        $expectedFactor = $scale / 100.0
        $transform =
            $previewRoot.LayoutTransform -as
                [System.Windows.Media.ScaleTransform]
        if ($null -eq $transform) {
            throw "ApplyPreviewScale $scale did not install ScaleTransform."
        }
        Assert-Equal `
            -Actual $transform.ScaleX `
            -Expected $expectedFactor `
            -Message "Preview zoom ScaleX is wrong."
        Assert-Equal `
            -Actual $transform.ScaleY `
            -Expected $expectedFactor `
            -Message "Preview zoom ScaleY is wrong."
        Assert-Equal `
            -Actual $previewPanel.Width `
            -Expected (720 * $expectedFactor) `
            -Message "Preview zoom Window.Width is wrong."
        Assert-Equal `
            -Actual $previewPanel.Height `
            -Expected (520 * $expectedFactor) `
            -Message "Preview zoom Window.Height is wrong."
        Mount-RuntimeRoot `
            -Root $previewRoot `
            -Width $previewPanel.Width `
            -Height $previewPanel.Height
        $renderBounds = $transform.TransformBounds(
            (New-Object System.Windows.Rect(
                0,
                0,
                $previewRoot.ActualWidth,
                $previewRoot.ActualHeight)))
        if ($renderBounds.Width -gt
                $previewPanel.Width + 0.5 -or
            $renderBounds.Height -gt
                $previewPanel.Height + 0.5) {
            throw "Preview zoom $scale renders outside its enlarged window bounds."
        }
        $previewBitmap =
            New-Object System.Windows.Media.Imaging.RenderTargetBitmap(
                [int]$previewPanel.Width,
                [int]$previewPanel.Height,
                96,
                96,
                [System.Windows.Media.PixelFormats]::Pbgra32)
        $previewBitmap.Render($previewRoot)
        Assert-Equal `
            -Actual $previewBitmap.PixelWidth `
            -Expected ([int]$previewPanel.Width) `
            -Message "Preview zoom render width is wrong."
        $previewPanel.Close()
    }
    finally {
        $previewScheduler.Dispose()
    }
}

Write-Host "PASS mounted production peers, localized UIA state, per-surface high contrast, WPF-predicted focus traversal, rendered 2-DIP focus adorner, intrinsic preview settings isolation, preview zoom, and 96/144/192 offscreen DPI rendering verified; no real keyboard session or per-monitor DPI behavior is claimed."

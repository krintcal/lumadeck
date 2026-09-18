param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$exe = if ([string]::IsNullOrWhiteSpace($env:LUMADECK_VERIFY_EXE)) {
    Join-Path $root "LumaDeck.exe"
} else {
    [IO.Path]::GetFullPath($env:LUMADECK_VERIFY_EXE)
}
$diagnostics = Join-Path $root "runtime\diagnostics"
$matrixDirectory = Join-Path $diagnostics "static-matrix"
$manifestPath = Join-Path $matrixDirectory "static-matrix.sha256"
$fixtureCapturedAt = [DateTime]::new(
    2026, 7, 26, 12, 34, 56, [DateTimeKind]::Utc)

if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) {
    throw "LumaDeck.exe must be built before static rendering."
}

New-Item -ItemType Directory -Path $matrixDirectory -Force | Out-Null
Get-ChildItem -LiteralPath $matrixDirectory -Filter "*.png" -File |
    Remove-Item -Force
Remove-Item -LiteralPath $manifestPath -Force -ErrorAction SilentlyContinue

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName UIAutomationTypes
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Runtime.Remoting.Messaging;
using System.Runtime.Remoting.Proxies;
using System.Threading;

public sealed class StaticMatrixWriterProxy : RealProxy
{
    public readonly ManualResetEventSlim Started =
        new ManualResetEventSlim(false);
    public readonly ManualResetEventSlim Release =
        new ManualResetEventSlim(false);
    public Exception Failure;

    public StaticMatrixWriterProxy(Type interfaceType)
        : base(interfaceType)
    {
    }

    public override IMessage Invoke(IMessage message)
    {
        var call = (IMethodCallMessage)message;
        if (call.MethodName.StartsWith("Set", StringComparison.Ordinal))
        {
            Started.Set();
            Release.Wait();
            if (Failure != null)
            {
                return new ReturnMessage(Failure, call);
            }
        }

        return new ReturnMessage(
            null, null, 0, call.LogicalCallContext, call);
    }
}

public static class StaticMatrixWindowAudit
{
    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll")]
    public static extern IntPtr GetActiveWindow();

    [DllImport("user32.dll")]
    public static extern IntPtr GetFocus();

    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(
        IntPtr hWnd,
        IntPtr processId);

    [DllImport("user32.dll")]
    private static extern bool GetGUIThreadInfo(
        uint threadId,
        ref GUITHREADINFO info);

    [DllImport("user32.dll")]
    public static extern bool IsWindowVisible(IntPtr hWnd);

    [DllImport("user32.dll")]
    public static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);

    [DllImport("user32.dll")]
    public static extern int GetSystemMetrics(int index);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool SetWindowPos(
        IntPtr hWnd,
        IntPtr hWndInsertAfter,
        int x,
        int y,
        int width,
        int height,
        uint flags);

    public static IntPtr GetForegroundFocusWindow()
    {
        var foreground = GetForegroundWindow();
        if (foreground == IntPtr.Zero)
        {
            return IntPtr.Zero;
        }

        var info = new GUITHREADINFO();
        info.cbSize = Marshal.SizeOf(typeof(GUITHREADINFO));
        var threadId = GetWindowThreadProcessId(
            foreground,
            IntPtr.Zero);
        return GetGUIThreadInfo(threadId, ref info)
            ? info.hwndFocus
            : IntPtr.Zero;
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
$geometryBaselines = @{}
$rendered = New-Object 'System.Collections.Generic.List[string]'
$disposables = New-Object 'System.Collections.Generic.List[IDisposable]'
$cornerSamples = New-Object 'System.Collections.Generic.List[string]'
$flyoutSource = Get-Content -LiteralPath (Join-Path $root 'TrayFlyout.cs') -Raw
function Test-ProductionFlyoutChromeIntegration {
    param([string]$Source)
    return $Source -match 'roundedWindowController\.Apply\s*\('
}
if (-not (Test-ProductionFlyoutChromeIntegration -Source $flyoutSource)) {
    throw 'Static flyout contract requires the production RoundedWindowController.Apply integration.'
}
$mutatedFlyoutSource = [Regex]::Replace(
    $flyoutSource,
    'roundedWindowController\.Apply\s*\(',
    'removedWindowControllerApply(',
    1)
if (Test-ProductionFlyoutChromeIntegration -Source $mutatedFlyoutSource) {
    throw 'Static flyout mutation accepted removal of the production RoundedWindowController.Apply integration.'
}

function Get-VisualDescendants {
    param([System.Windows.DependencyObject]$Root)

    if ($null -eq $Root) {
        return
    }

    $count = [System.Windows.Media.VisualTreeHelper]::GetChildrenCount($Root)
    for ($index = 0; $index -lt $count; $index++) {
        $child = [System.Windows.Media.VisualTreeHelper]::GetChild($Root, $index)
        $child
        Get-VisualDescendants -Root $child
    }
}

function Get-LogicalDescendants {
    param([System.Windows.DependencyObject]$Root)

    if ($null -eq $Root) {
        return
    }

    foreach ($child in [System.Windows.LogicalTreeHelper]::GetChildren($Root)) {
        if ($child -isnot [System.Windows.DependencyObject]) {
            continue
        }

        $child
        Get-LogicalDescendants -Root $child
    }
}

function Get-ElementBounds {
    param(
        [System.Windows.FrameworkElement]$Element,
        [System.Windows.FrameworkElement]$Root
    )

    return $Element.TransformToAncestor($Root).TransformBounds(
        (New-Object System.Windows.Rect(
            0,
            0,
            $Element.ActualWidth,
            $Element.ActualHeight)))
}

function Get-TooltipText {
    param(
        [System.Windows.DependencyObject]$Element,
        [System.Windows.FrameworkElement]$Root
    )

    $current = $Element
    while ($null -ne $current) {
        $framework = $current -as [System.Windows.FrameworkElement]
        if ($null -ne $framework -and
            -not [string]::IsNullOrWhiteSpace([string]$framework.ToolTip)) {
            return [string]$framework.ToolTip
        }

        if ([object]::ReferenceEquals($current, $Root)) {
            break
        }
        $current = [System.Windows.Media.VisualTreeHelper]::GetParent($current)
    }
    return [string]::Empty
}

function Test-IsEffectivelyVisible {
    param(
        [System.Windows.FrameworkElement]$Element,
        [System.Windows.FrameworkElement]$Root
    )

    $current = [System.Windows.DependencyObject]$Element
    while ($null -ne $current) {
        $framework = $current -as [System.Windows.FrameworkElement]
        if ($null -ne $framework -and
            $framework.Visibility -ne [System.Windows.Visibility]::Visible) {
            return $false
        }
        if ([object]::ReferenceEquals($current, $Root)) {
            return $true
        }
        $parent = [System.Windows.Media.VisualTreeHelper]::GetParent($current)
        if ($null -eq $parent) {
            $parent = [System.Windows.LogicalTreeHelper]::GetParent($current)
        }
        $current = $parent
    }
    return $false
}

function Assert-Layout {
    param(
        [System.Windows.FrameworkElement]$Root,
        [string]$Name,
        [int]$AllowedBroadShadows
    )

    if ($Root.ActualWidth -le 0 -or $Root.ActualHeight -le 0 -or
        $Root.DesiredSize.Width -le 0 -or $Root.DesiredSize.Height -le 0) {
        throw "$Name root has invalid actual or desired size."
    }

    $broadShadows = 0
    $broadSurfaces = New-Object 'System.Collections.Generic.List[object]'
    foreach ($candidate in @($Root) + @(Get-VisualDescendants -Root $Root)) {
        $element = $candidate -as [System.Windows.FrameworkElement]
        if ($null -eq $element -or
            -not (Test-IsEffectivelyVisible -Element $element -Root $Root)) {
            continue
        }

        if ($element.DesiredSize.Width -lt 0 -or
            $element.DesiredSize.Height -lt 0) {
            throw "$Name has a negative desired size on $($element.GetType().Name)."
        }

        if ($element.ActualWidth -le 0 -or $element.ActualHeight -le 0) {
            if ($element.Visibility -eq
                    [System.Windows.Visibility]::Visible -and
                (($element -is [System.Windows.Controls.Control] -and
                    $element.Focusable) -or
                    ($element -is [System.Windows.Controls.TextBlock] -and
                        -not [string]::IsNullOrWhiteSpace(
                            [string]$element.Text)) -or
                    $element -is [System.Windows.Controls.Panel])) {
                throw "$Name has zero-size visible $($element.GetType().Name)."
            }
            continue
        }

        $bounds = Get-ElementBounds -Element $element -Root $Root
        if ($bounds.Left -lt -0.75 -or $bounds.Top -lt -0.75 -or
            $bounds.Right -gt $Root.ActualWidth + 0.75 -or
            $bounds.Bottom -gt $Root.ActualHeight + 0.75) {
            throw "$Name contains out-of-bounds $($element.GetType().Name): $bounds."
        }

        if ($element.Effect -is
            [System.Windows.Media.Effects.DropShadowEffect]) {
            $shadow = [System.Windows.Media.Effects.DropShadowEffect]$element.Effect
            if ($shadow.BlurRadius -ge 12) {
                $broadShadows++
            }
        }

        $surface = $element -as [System.Windows.Controls.Border]
        if ($null -ne $surface -and
            $surface.ActualWidth -ge 120 -and
            $surface.ActualHeight -ge 50 -and
            $null -ne $surface.Background -and
            ($surface.BorderThickness.Left +
                $surface.BorderThickness.Top +
                $surface.BorderThickness.Right +
                $surface.BorderThickness.Bottom) -gt 0) {
            $broadSurfaces.Add($surface)
        }

        $text = $element -as [System.Windows.Controls.TextBlock]
        if ($null -eq $text -or [string]::IsNullOrWhiteSpace($text.Text)) {
            continue
        }

        $typeface = New-Object System.Windows.Media.Typeface(
            $text.FontFamily,
            $text.FontStyle,
            $text.FontWeight,
            $text.FontStretch)
        $formatted = New-Object System.Windows.Media.FormattedText(
            $text.Text,
            [Globalization.CultureInfo]::CurrentUICulture,
            $text.FlowDirection,
            $typeface,
            $text.FontSize,
            [System.Windows.Media.Brushes]::Black,
            1.0)
        if ($text.TextWrapping -eq
            [System.Windows.TextWrapping]::NoWrap) {
            $formatted.MaxTextWidth = 1000000
        }
        else {
            $formatted.MaxTextWidth = [Math]::Max(
                1, $text.ActualWidth)
            $formatted.MaxTextHeight = [double]::PositiveInfinity
        }

        $heightClipped = if ($text.TextWrapping -eq
            [System.Windows.TextWrapping]::NoWrap) {
            $formatted.Height -gt $text.ActualHeight + 1.5
        } else {
            ($text.DesiredSize.Height -
                $text.Margin.Top -
                $text.Margin.Bottom) -gt
                    $text.ActualHeight + 2.5
        }
        if ($heightClipped) {
            throw "$Name clips text vertically: '$($text.Text)' desired=$($text.DesiredSize.Height) actual=$($text.ActualHeight)."
        }

        if ($text.TextWrapping -eq
                [System.Windows.TextWrapping]::NoWrap) {
            $formatted.MaxTextWidth = 1000000
            if ($formatted.WidthIncludingTrailingWhitespace -gt
                $text.ActualWidth + 1.5) {
                if ($text.TextTrimming -ne
                    [System.Windows.TextTrimming]::CharacterEllipsis) {
                    throw "$Name clips non-ellipsized text: '$($text.Text)'."
                }

                $tooltip = Get-TooltipText -Element $text -Root $Root
                if ([string]::IsNullOrWhiteSpace($tooltip)) {
                    throw "$Name ellipsizes '$($text.Text)' without a tooltip."
                }
            }
        }
        if ($text.TextTrimming -ne
            [System.Windows.TextTrimming]::None) {
            $tooltip = Get-TooltipText -Element $text -Root $Root
            if (-not [string]::Equals(
                $tooltip,
                $text.Text,
                [StringComparison]::Ordinal)) {
                throw "$Name uses ellipsis outside a monitor name with an exact tooltip: '$($text.Text)'."
            }
        }
    }

    if ($broadShadows -gt $AllowedBroadShadows) {
        throw "$Name has $broadShadows broad shadows; allowed $AllowedBroadShadows."
    }

    foreach ($surface in $broadSurfaces) {
        $depth = 1
        $ancestor = [System.Windows.Media.VisualTreeHelper]::GetParent(
            $surface)
        while ($null -ne $ancestor) {
            if ($broadSurfaces.Contains($ancestor)) {
                $depth += 1
            }
            if ([object]::ReferenceEquals($ancestor, $Root)) {
                break
            }
            $ancestor =
                [System.Windows.Media.VisualTreeHelper]::GetParent($ancestor)
        }
        if ($depth -gt 2) {
            throw "$Name has nested bordered-surface depth $depth."
        }
    }

    foreach ($panel in @($Root) + @(Get-VisualDescendants -Root $Root |
        Where-Object { $_ -is [System.Windows.Controls.Panel] })) {
        if ($panel -isnot [System.Windows.Controls.Panel]) {
            continue
        }
        $siblings = @($panel.Children | Where-Object {
            $_ -is [System.Windows.FrameworkElement] -and
            (Test-IsEffectivelyVisible -Element $_ -Root $Root) -and
            ($_.GetType().IsSubclassOf(
                [System.Windows.Controls.Control]) -or
                $_ -is [System.Windows.Controls.TextBlock])
        })
        for ($leftIndex = 0;
            $leftIndex -lt $siblings.Count;
            $leftIndex++) {
            for ($rightIndex = $leftIndex + 1;
                $rightIndex -lt $siblings.Count;
                $rightIndex++) {
                $left = [System.Windows.FrameworkElement]$siblings[$leftIndex]
                $right = [System.Windows.FrameworkElement]$siblings[$rightIndex]
                if ([System.Windows.Controls.Panel]::GetZIndex($left) -ne
                    [System.Windows.Controls.Panel]::GetZIndex($right)) {
                    continue
                }
                $leftBounds = Get-ElementBounds -Element $left -Root $Root
                $rightBounds = Get-ElementBounds -Element $right -Root $Root
                $intersection = [System.Windows.Rect]::Intersect(
                    $leftBounds, $rightBounds)
                if (-not $intersection.IsEmpty -and
                    $intersection.Width -gt 1 -and
                    $intersection.Height -gt 1) {
                    throw "$Name overlaps sibling controls $($left.GetType().Name) and $($right.GetType().Name)."
                }
            }
        }
    }
}

function Assert-StableGeometry {
    param(
        [System.Windows.FrameworkElement]$Root,
        [string]$Key,
        [int]$Scale
    )

    $parts = New-Object 'System.Collections.Generic.List[string]'
    foreach ($candidate in @(Get-VisualDescendants -Root $Root)) {
        $element = $candidate -as [System.Windows.FrameworkElement]
        if ($null -eq $element -or
            -not (Test-IsEffectivelyVisible -Element $element -Root $Root) -or
            $element.ActualWidth -le 0 -or
            $element.ActualHeight -le 0) {
            continue
        }

        if ($element -is [System.Windows.Controls.Button]) {
            Assert-StepButtonTarget `
                -Button ([System.Windows.Controls.Button]$element) `
                -Key $Key
            $minimumHeight = if ($element.DataContext -is [int]) {
                28
            } else {
                26
            }
            if ($element.ActualWidth -lt 26 -or
                $element.ActualHeight -lt $minimumHeight) {
                throw "$Key has a button below the stable 30-DIP target: $($element.ActualWidth)x$($element.ActualHeight)."
            }
            $parts.Add(
                ("B:{0:F1}x{1:F1}" -f
                    $element.ActualWidth,
                    $element.ActualHeight))
        }
        elseif ($element -is [System.Windows.Controls.Border] -and
            [Math]::Abs($element.Height - 30) -lt 0.1) {
            $parts.Add(
                ("R:{0:F1}x{1:F1}" -f
                    $element.ActualWidth,
                    $element.ActualHeight))
        }
    }

    $signature = [string]::Join("|", $parts)
    if ($Scale -eq 100) {
        $geometryBaselines[$Key] = $signature
    }
    elseif (-not $geometryBaselines.ContainsKey($Key) -or
        $geometryBaselines[$Key] -ne $signature) {
        throw "$Key changed button or rail geometry at $Scale percent."
    }
}

function Assert-StepButtonTarget {
    param(
        [System.Windows.Controls.Button]$Button,
        [string]$Key
    )

    if ($Button.Content -isnot [string] -or
        ([string]$Button.Content -ne "+" -and
        [string]$Button.Content -ne "-")) {
        return
    }
    if ($Button.ActualWidth -lt 30 -or
        $Button.ActualHeight -lt 30) {
        throw "$Key has a step button below 30x30 DIP: $($Button.ActualWidth)x$($Button.ActualHeight)."
    }
}

function Assert-StepButtonMutationProbe {
    $mutation = New-Object System.Windows.Controls.Button
    $mutation.Content = "+"
    $mutation.Width = 29
    $mutation.Height = 30
    $mutation.Measure((New-Object System.Windows.Size(29, 30)))
    $mutation.Arrange((New-Object System.Windows.Rect(0, 0, 29, 30)))
    $rejected = $false
    try {
        Assert-StepButtonTarget `
            -Button $mutation `
            -Key "29-DIP-step-mutation"
    }
    catch {
        $rejected = $true
    }
    if (-not $rejected) {
        throw "Step-button mutation probe accepted a 29-DIP hit target."
    }

    $control = New-Object System.Windows.Controls.Button
    $control.Content = "-"
    $control.Width = 30
    $control.Height = 30
    $control.Measure((New-Object System.Windows.Size(30, 30)))
    $control.Arrange((New-Object System.Windows.Rect(0, 0, 30, 30)))
    Assert-StepButtonTarget `
        -Button $control `
        -Key "30-DIP-step-control"
}

Assert-StepButtonMutationProbe

function Assert-VisualSignal {
    param(
        [System.Windows.Media.Imaging.RenderTargetBitmap]$Bitmap,
        [string]$Name
    )

    $stride = $Bitmap.PixelWidth * 4
    $pixels = New-Object byte[] ($stride * $Bitmap.PixelHeight)
    $Bitmap.CopyPixels($pixels, $stride, 0)
    $first =
        ($pixels[3] -shl 24) -bor
        ($pixels[2] -shl 16) -bor
        ($pixels[1] -shl 8) -bor
        $pixels[0]
    $different = 0
    $stepX = [Math]::Max(1, [Math]::Floor($Bitmap.PixelWidth / 40))
    $stepY = [Math]::Max(1, [Math]::Floor($Bitmap.PixelHeight / 40))
    for ($y = 0; $y -lt $Bitmap.PixelHeight; $y += $stepY) {
        for ($x = 0; $x -lt $Bitmap.PixelWidth; $x += $stepX) {
            $offset = ($y * $stride) + ($x * 4)
            $pixel =
                ($pixels[$offset + 3] -shl 24) -bor
                ($pixels[$offset + 2] -shl 16) -bor
                ($pixels[$offset + 1] -shl 8) -bor
                $pixels[$offset]
            if ($pixel -ne $first) {
                $different++
            }
        }
    }

    if ($different -lt 40) {
        throw "$Name is blank or background-only. DifferentSamples=$different."
    }
}

function Get-BitmapHash {
    param(
        [System.Windows.Media.Imaging.BitmapSource]$Bitmap
    )

    $encoder = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
    $encoder.Frames.Add(
        [System.Windows.Media.Imaging.BitmapFrame]::Create($Bitmap))
    $stream = New-Object System.IO.MemoryStream
    try {
        $encoder.Save($stream)
        $stream.Position = 0
        $algorithm =
            [System.Security.Cryptography.SHA256]::Create()
        try {
            return [BitConverter]::ToString(
                $algorithm.ComputeHash($stream)).Replace("-", "")
        }
        finally {
            $algorithm.Dispose()
        }
    }
    finally {
        $stream.Dispose()
    }
}

function Assert-TextInk {
    param(
        [System.Windows.Media.Imaging.RenderTargetBitmap]$Bitmap,
        [System.Windows.FrameworkElement]$Root,
        [System.Windows.DependencyObject]$TextScope,
        [int]$Scale,
        [string]$Name,
        [int]$MinimumTextRegions = 2
    )

    $textRecords = New-Object System.Collections.Generic.List[object]
    $texts = @($TextScope) + @(Get-VisualDescendants -Root $TextScope)
    foreach ($candidate in $texts) {
        $text = $candidate -as [System.Windows.Controls.TextBlock]
        if ($null -eq $text -or
            -not (Test-IsEffectivelyVisible -Element $text -Root $Root) -or
            [string]::IsNullOrWhiteSpace($text.Text) -or
            $text.ActualWidth -le 0 -or
            $text.ActualHeight -le 0) {
            continue
        }

        $foreground = $text.Foreground
        if ($null -eq $foreground -or
            $foreground.Opacity -le 0 -or
            ($foreground -is [System.Windows.Media.SolidColorBrush] -and
                $foreground.Color.A -eq 0) -or
            $text.Opacity -le 0) {
            throw "$Name renders visible text '$($text.Text)' with a transparent foreground."
        }
        $effectiveOpacity = $foreground.Opacity
        $opacityNode = [System.Windows.DependencyObject]$text
        while ($null -ne $opacityNode) {
            $opacityElement =
                $opacityNode -as [System.Windows.UIElement]
            if ($null -ne $opacityElement) {
                $effectiveOpacity *= $opacityElement.Opacity
            }
            if ([object]::ReferenceEquals($opacityNode, $Root)) {
                break
            }
            $opacityNode =
                [System.Windows.Media.VisualTreeHelper]::GetParent(
                    $opacityNode)
        }
        if ($effectiveOpacity -le 0.01) {
            throw "$Name renders visible text '$($text.Text)' through a zero-opacity visual."
        }

        $bounds = Get-ElementBounds -Element $text -Root $Root
        $left = [Math]::Max(
            0, [int][Math]::Floor($bounds.Left * $Scale / 100.0))
        $top = [Math]::Max(
            0, [int][Math]::Floor($bounds.Top * $Scale / 100.0))
        $right = [Math]::Min(
            $Bitmap.PixelWidth,
            [int][Math]::Ceiling($bounds.Right * $Scale / 100.0))
        $bottom = [Math]::Min(
            $Bitmap.PixelHeight,
            [int][Math]::Ceiling($bounds.Bottom * $Scale / 100.0))
        if ($right -le $left -or $bottom -le $top) {
            throw "$Name text '$($text.Text)' has no final bitmap bounds."
        }
        $textRecords.Add(@{
            TextBlock = $text
            Text = $text.Text
            Opacity = $text.Opacity
            Bounds = $bounds
            Left = $left
            Top = $top
            Right = $right
            Bottom = $bottom
        })
    }

    if ($textRecords.Count -lt $MinimumTextRegions) {
        throw "$Name has only $($textRecords.Count) visible text region(s); expected at least $MinimumTextRegions."
    }

    $baseline = New-Object System.Windows.Media.Imaging.RenderTargetBitmap(
        $Bitmap.PixelWidth,
        $Bitmap.PixelHeight,
        $Bitmap.DpiX,
        $Bitmap.DpiY,
        [System.Windows.Media.PixelFormats]::Pbgra32)
    try {
        foreach ($record in $textRecords) {
            $record.TextBlock.Opacity = 0
        }
        $Root.UpdateLayout()
        $baseline.Render($Root)
    }
    finally {
        foreach ($record in $textRecords) {
            $record.TextBlock.Opacity = $record.Opacity
        }
        $Root.UpdateLayout()
    }

    $stride = $Bitmap.PixelWidth * 4
    $pixels = New-Object byte[] ($stride * $Bitmap.PixelHeight)
    $baselinePixels =
        New-Object byte[] ($stride * $baseline.PixelHeight)
    $Bitmap.CopyPixels($pixels, $stride, 0)
    $baseline.CopyPixels($baselinePixels, $stride, 0)
    $inkRegions = 0
    foreach ($record in $textRecords) {
        $changedPixels = 0
        $totalDelta = 0
        for ($y = $record.Top; $y -lt $record.Bottom; $y++) {
            for ($x = $record.Left; $x -lt $record.Right; $x++) {
                $offset = ($y * $stride) + ($x * 4)
                $blueDelta = [Math]::Abs(
                    [int]$pixels[$offset] -
                    [int]$baselinePixels[$offset])
                $greenDelta = [Math]::Abs(
                    [int]$pixels[$offset + 1] -
                    [int]$baselinePixels[$offset + 1])
                $redDelta = [Math]::Abs(
                    [int]$pixels[$offset + 2] -
                    [int]$baselinePixels[$offset + 2])
                $alphaDelta = [Math]::Abs(
                    [int]$pixels[$offset + 3] -
                    [int]$baselinePixels[$offset + 3])
                $pixelDelta =
                    $blueDelta + $greenDelta + $redDelta + $alphaDelta
                if ([Math]::Max(
                        [Math]::Max($blueDelta, $greenDelta),
                        [Math]::Max($redDelta, $alphaDelta)) -ge 6 -and
                    $pixelDelta -ge 10) {
                    $changedPixels += 1
                    $totalDelta += $pixelDelta
                }
            }
        }

        $requiredPixels = [Math]::Max(
            3,
            [Math]::Min(
                12,
                [int][Math]::Ceiling($record.Text.Length * 0.25)))
        $requiredDelta = $requiredPixels * 12
        if ($changedPixels -lt $requiredPixels -or
            $totalDelta -lt $requiredDelta) {
            throw "$Name has no rendered glyph delta for '$($record.Text)': ChangedPixels=$changedPixels RequiredPixels=$requiredPixels TotalDelta=$totalDelta RequiredDelta=$requiredDelta Bounds=$($record.Bounds)."
        }
        $inkRegions += 1
    }

    if ($inkRegions -lt $MinimumTextRegions) {
        throw "$Name has only $inkRegions verified text ink region(s); expected at least $MinimumTextRegions."
    }
}

function Assert-FlyoutCornerPixels {
    param(
        [System.Windows.Media.Imaging.BitmapSource]$Bitmap,
        [string]$Name
    )

    $stride = $Bitmap.PixelWidth * 4
    $pixels = New-Object byte[] ($stride * $Bitmap.PixelHeight)
    $Bitmap.CopyPixels($pixels, $stride, 0)
    $cornerOffsets = @(
        0,
        (($Bitmap.PixelWidth - 1) * 4),
        (($Bitmap.PixelHeight - 1) * $stride),
        ((($Bitmap.PixelHeight - 1) * $stride) +
            (($Bitmap.PixelWidth - 1) * 4)))
    $samples = New-Object 'System.Collections.Generic.List[string]'
    foreach ($offset in $cornerOffsets) {
        $blue = [int]$pixels[$offset]
        $green = [int]$pixels[$offset + 1]
        $red = [int]$pixels[$offset + 2]
        $alpha = [int]$pixels[$offset + 3]
        if ($alpha -ge 250 -and $red -le 3 -and
            $green -le 3 -and $blue -le 3) {
            throw "$Name has an opaque black outer corner."
        }
        $samples.Add(('#{0:X2}{1:X2}{2:X2}{3:X2}' -f
            $alpha, $red, $green, $blue))
    }
    return [string]::Join(',', $samples.ToArray())
}

function Render-Case {
    param(
        [System.Windows.FrameworkElement]$Content,
        [double]$Width,
        [double]$Height,
        [int]$Scale,
        [string]$Name,
        [string]$GeometryKey,
        [int]$AllowedBroadShadows = 0,
        [System.Windows.DependencyObject]$TextScope = $Content,
        [int]$MinimumTextRegions = 2
    )

    $Content.Measure((New-Object System.Windows.Size($Width, $Height)))
    $Content.Arrange((New-Object System.Windows.Rect(0, 0, $Width, $Height)))
    $Content.UpdateLayout()
    Assert-Layout `
        -Root $Content `
        -Name $Name `
        -AllowedBroadShadows $AllowedBroadShadows
    Assert-StableGeometry `
        -Root $Content `
        -Key $GeometryKey `
        -Scale $Scale

    $pixelWidth = [int][Math]::Round($Width * $Scale / 100.0)
    $pixelHeight = [int][Math]::Round($Height * $Scale / 100.0)
    $dpi = 96.0 * $Scale / 100.0
    $bitmap = New-Object System.Windows.Media.Imaging.RenderTargetBitmap(
        $pixelWidth,
        $pixelHeight,
        $dpi,
        $dpi,
        [System.Windows.Media.PixelFormats]::Pbgra32)
    $bitmap.Render($Content)
    if ($bitmap.PixelWidth -ne $pixelWidth -or
        $bitmap.PixelHeight -ne $pixelHeight) {
        throw "$Name has incorrect pixel dimensions."
    }
    Assert-VisualSignal -Bitmap $bitmap -Name $Name
    if ($Name -like "flyout-normal-*") {
        $sample = Assert-FlyoutCornerPixels -Bitmap $bitmap -Name $Name
        $cornerSamples.Add("$Name=$sample")
    }
    Assert-TextInk `
        -Bitmap $bitmap `
        -Root $Content `
        -TextScope $TextScope `
        -Scale $Scale `
        -Name $Name `
        -MinimumTextRegions $MinimumTextRegions
    if ($Name -eq "page-displays-ready-en-light-100") {
        $repeat = New-Object System.Windows.Media.Imaging.RenderTargetBitmap(
            $pixelWidth,
            $pixelHeight,
            $dpi,
            $dpi,
            [System.Windows.Media.PixelFormats]::Pbgra32)
        $repeat.Render($Content)
        if ((Get-BitmapHash -Bitmap $bitmap) -ne
            (Get-BitmapHash -Bitmap $repeat)) {
            throw "$Name is not deterministic across representative double rendering."
        }
    }

    $path = Join-Path $matrixDirectory ($Name + ".png")
    $encoder = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
    $encoder.Frames.Add(
        [System.Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
    $stream = [System.IO.File]::Create($path)
    try {
        $encoder.Save($stream)
    }
    finally {
        $stream.Dispose()
    }
    $rendered.Add($path)
}

function Assert-TextInkMutationProbe {
    $surface = New-Object System.Windows.Controls.Grid
    $surface.Width = 220
    $surface.Height = 60
    $surface.Background = [System.Windows.Media.Brushes]::White
    $missing = New-Object System.Windows.Controls.TextBlock
    $missing.Text = "MISSING GLYPH INK"
    $missing.FontSize = 18
    $missing.Foreground = New-Object System.Windows.Media.SolidColorBrush(
        [System.Windows.Media.Color]::FromRgb(116, 124, 131))
    $missing.OpacityMask =
        [System.Windows.Media.Brushes]::Transparent
    $missing.VerticalAlignment =
        [System.Windows.VerticalAlignment]::Center
    $surface.Children.Add($missing) | Out-Null
    $surface.Measure((New-Object System.Windows.Size(220, 60)))
    $surface.Arrange((New-Object System.Windows.Rect(0, 0, 220, 60)))
    $surface.UpdateLayout()
    $bitmap = New-Object System.Windows.Media.Imaging.RenderTargetBitmap(
        220,
        60,
        96,
        96,
        [System.Windows.Media.PixelFormats]::Pbgra32)
    $bitmap.Render($surface)
    $rejected = $false
    try {
        Assert-TextInk `
            -Bitmap $bitmap `
            -Root $surface `
            -TextScope $surface `
            -Scale 100 `
            -Name "opacity-mask-text-mutation" `
            -MinimumTextRegions 1
    }
    catch {
        $rejected = $_.Exception.Message -match
            "no rendered glyph delta"
    }
    if (-not $rejected) {
        throw "Text ink mutation probe did not RED for a nontransparent foreground hidden by a transparent OpacityMask."
    }

    $missing.OpacityMask = $null
    $surface.UpdateLayout()
    $visibleBitmap =
        New-Object System.Windows.Media.Imaging.RenderTargetBitmap(
            220,
            60,
            96,
            96,
            [System.Windows.Media.PixelFormats]::Pbgra32)
    $visibleBitmap.Render($surface)
    Assert-TextInk `
        -Bitmap $visibleBitmap `
        -Root $surface `
        -TextScope $surface `
        -Scale 100 `
        -Name "visible-text-mutation-control" `
        -MinimumTextRegions 1
}

Assert-TextInkMutationProbe

function New-Commands {
    $commands = [Activator]::CreateInstance($commandRegistryType, $true)
    foreach ($command in @(
        @{ Id = "OpenPanel"; Key = "open_full_panel" },
        @{ Id = "RefreshDisplays"; Key = "refresh" },
        @{ Id = "OpenSettings"; Key = "settings" },
        @{ Id = "OpenAbout"; Key = "about" },
        @{ Id = "OpenDataLocation"; Key = "open_data_location" },
        @{ Id = "ResetSettings"; Key = "restore_defaults" },
        @{ Id = "OpenLogs"; Key = "open_log" },
        @{ Id = "CopyDiagnostics"; Key = "copy_diagnostics" },
        @{ Id = "Exit"; Key = "exit" })) {
        [void]$registerCommand.Invoke($commands, @(
            [Enum]::Parse($commandIdType, $command.Id),
            $command.Key,
            [Action]{ }))
    }
    return $commands
}

function New-StaticSettings {
    $settings = $createSettings.Invoke($null, @())
    $appSettingsType.GetProperty(
        "EnableMotion").SetValue(
            $settings, $false, $null)
    [void]$applyMotionSettings.Invoke(
        $null, @($settings))
    return $settings
}

function New-Monitor {
    param(
        [bool]$CanControl,
        [string]$LanguageName
    )

    $monitor = [Activator]::CreateInstance($monitorType, $true)
    $monitorType.GetProperty("Id").SetValue(
        $monitor, "STATIC-A11Y-DISPLAY-001", $null)
    $monitorType.GetProperty("Name").SetValue(
        $monitor, $LanguageName, $null)
    $monitorType.GetProperty("Source").SetValue(
        $monitor, [Enum]::Parse($monitorSourceType, "External"), $null)
    $hardwareDescription =
        "DDC/CI Display Data Channel Command Interface " +
        ("MCCS-CAPABILITY-DESCRIPTOR " * 5)
    $hardwareDescription = $hardwareDescription.Substring(0, 120)
    $monitorType.GetProperty("Controller").SetValue(
        $monitor, $hardwareDescription, $null)
    $monitorType.GetProperty("CanControl").SetValue(
        $monitor, $CanControl, $null)
    $monitorType.GetProperty("Brightness").SetValue($monitor, 72, $null)
    $monitorType.GetProperty("MinBrightness").SetValue($monitor, 0, $null)
    $monitorType.GetProperty("MaxBrightness").SetValue($monitor, 100, $null)
    $monitorType.GetProperty("Contrast").SetValue($monitor, 50, $null)
    $monitorType.GetProperty("MinContrast").SetValue($monitor, 0, $null)
    $monitorType.GetProperty("MaxContrast").SetValue($monitor, 100, $null)
    return $monitor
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

function New-Snapshot {
    param([object[]]$Monitors)

    $monitorList = [Activator]::CreateInstance($monitorListType)
    foreach ($monitor in @($Monitors)) {
        if ($null -ne $monitor) {
            [void]$monitorList.Add($monitor)
        }
    }
    $inventory = [Activator]::CreateInstance($inventoryListType)
    return $snapshotConstructor.Invoke(
        @($monitorList, $inventory, $fixtureCapturedAt))
}

function New-SnapshotDelegate {
    param(
        [object]$Snapshot,
        [Threading.ManualResetEventSlim]$Gate,
        [Exception]$Failure
    )

    if ($null -ne $Failure) {
        $body = [Linq.Expressions.Expression]::Throw(
            [Linq.Expressions.Expression]::Constant($Failure),
            $monitorSnapshotType)
    }
    elseif ($null -ne $Gate) {
        $wait = $Gate.GetType().GetMethod("Wait", [Type[]]@())
        $body = [Linq.Expressions.Expression]::Block(
            [Linq.Expressions.Expression]::Call(
                [Linq.Expressions.Expression]::Constant($Gate),
                $wait),
            [Linq.Expressions.Expression]::Constant(
                $Snapshot, $monitorSnapshotType))
    }
    else {
        $body = [Linq.Expressions.Expression]::Constant(
            $Snapshot, $monitorSnapshotType)
    }
    $lambda = [Linq.Expressions.Expression]::Lambda(
        $snapshotDelegateType,
        $body,
        [Linq.Expressions.ParameterExpression[]]@())
    return $lambda.Compile()
}

function New-SnapshotService {
    param(
        [object]$Snapshot,
        [Threading.ManualResetEventSlim]$Gate,
        [Exception]$Failure,
        [int]$TimeoutMilliseconds = 40
    )

    $delegate = New-SnapshotDelegate `
        -Snapshot $Snapshot `
        -Gate $Gate `
        -Failure $Failure
    return $snapshotServiceConstructor.Invoke(@(
        $delegate,
        [TimeSpan]::FromMilliseconds($TimeoutMilliseconds)))
}

function New-WriterProxy {
    $proxy = [StaticMatrixWriterProxy]::new($monitorWriterType)
    return @{
        Controller = $proxy
        Writer = $proxy.GetTransparentProxy()
    }
}

function New-PanelCase {
    param(
        [string]$StateName,
        [string]$MonitorName
    )

    $emptySnapshot = New-Snapshot -Monitors @()
    $gate = $null
    if ($StateName -eq "loading") {
        $gate = New-Object Threading.ManualResetEventSlim($false)
        $service = New-SnapshotService `
            -Snapshot $emptySnapshot `
            -Gate $gate `
            -Failure $null `
            -TimeoutMilliseconds 60000
    }
    else {
        $service = New-SnapshotService `
            -Snapshot $emptySnapshot `
            -Gate $null `
            -Failure $null
    }

    $writerProxy = if ($StateName -eq "pending" -or
        $StateName -eq "write-failure") {
        New-WriterProxy
    } else {
        $null
    }
    $scheduler = [Activator]::CreateInstance($schedulerType, $true)
    $settings = New-StaticSettings
    $commands = New-Commands
    $panel = if ($null -ne $writerProxy) {
        $panelWriterConstructor.Invoke(@(
            $settings,
            $service,
            $scheduler,
            $commands,
            $null,
            $writerProxy.Writer))
    }
    else {
        $panelConstructor.Invoke(@(
            $settings, $service, $scheduler, $commands))
    }

    return @{
        Panel = $panel
        Scheduler = $scheduler
        Gate = $gate
        WriterProxy = $writerProxy
        MonitorName = $MonitorName
    }
}

function Apply-DisplaysState {
    param(
        [hashtable]$Context,
        [object]$DisplaysPage,
        [string]$StateName
    )

    if ($StateName -eq "loading") {
        [void]$refreshDisplays.Invoke($DisplaysPage, @())
        Invoke-DispatcherUntil `
            -Condition {
                [bool]$isRefreshPending.GetValue(
                    $DisplaysPage, $null)
            } `
            -Description "blocked Displays enumeration"
        Assert-DisplaysState `
            -DisplaysPage $DisplaysPage `
            -StateName $StateName
        return
    }

    $snapshot = switch ($StateName) {
        "no-display" {
            New-Snapshot -Monitors @()
        }
        "unavailable" {
            New-Snapshot -Monitors @(
                (New-Monitor `
                    -CanControl $false `
                    -LanguageName $Context.MonitorName))
        }
        default {
            New-Snapshot -Monitors @(
                (New-Monitor `
                    -CanControl $true `
                    -LanguageName $Context.MonitorName))
        }
    }
    $result = switch ($StateName) {
        "timeout" {
            $timedOutResult.Invoke($null, @($null))
        }
        "failure" {
            $failedResult.Invoke($null, @(
                [InvalidOperationException]::new(
                    "Static enumeration failure"),
                $null))
        }
        default {
            $succeededResult.Invoke($null, @($snapshot))
        }
    }
    [void]$applyRefreshResult.Invoke($DisplaysPage, @($result))

    if ($StateName -eq "pending" -or
        $StateName -eq "write-failure") {
        $rows = $monitorRowsField.GetValue($DisplaysPage)
        $row = @($rows.Values) | Select-Object -First 1
        $quickButtons = @($monitorRowType.GetField(
            "quickBrightnessButtons", $instanceFlags).GetValue($row))
        $button = @($quickButtons | Where-Object {
            [int]$_.DataContext -ne 72
        }) | Select-Object -First 1
        $button.RaiseEvent(
            [System.Windows.RoutedEventArgs]::new(
                [System.Windows.Controls.Button]::ClickEvent))
        if (-not $Context.WriterProxy.Controller.Started.Wait(2000)) {
            throw "$StateName did not reach the production monitor writer."
        }
        if ($StateName -eq "write-failure") {
            $Context.WriterProxy.Controller.Failure =
                [InvalidOperationException]::new(
                    "Static write failure")
            $Context.WriterProxy.Controller.Release.Set()
            $valueControl = $monitorRowType.GetField(
                "brightnessControl", $instanceFlags).GetValue($row)
            Invoke-DispatcherUntil `
                -Condition {
                    -not [bool]$panelValueControlType.GetProperty(
                        "HasPendingWrite",
                        $instanceFlags).GetValue(
                            $valueControl, $null)
                } `
                -Description "matching failed write completion"
        }
    }

    Assert-DisplaysState `
        -DisplaysPage $DisplaysPage `
        -StateName $StateName
}

function Apply-QuickBrightnessState {
    param(
        [object]$QuickPage,
        [string]$StateName
    )

    $inputs = @($quickInputsField.GetValue($QuickPage))
    $values = switch ($StateName) {
        "clean" { @("25", "50", "75", "100") }
        "dirty" { @("26", "50", "75", "100") }
        "range-error" { @("101", "50", "75", "100") }
        "duplicate-error" { @("20", "20", "70", "90") }
        "sorted-confirmation" { @("25", "50", "75", "100") }
        default { throw "Unknown Quick Brightness state '$StateName'." }
    }
    for ($index = 0; $index -lt $inputs.Count; $index++) {
        $inputs[$index].Text = $values[$index]
    }

    if ($StateName -eq "sorted-confirmation") {
        $message = [string]$localizerGet.Invoke(
            $null, @("quick_brightness_sorted_saved"))
        $success = [Enum]::Parse($themeStatusKindType, "Success")
        [void]$quickSetStatus.Invoke($QuickPage, @($message, $success))
    }

    Assert-QuickBrightnessState `
        -QuickPage $QuickPage `
        -StateName $StateName
}

function Assert-QuickBrightnessState {
    param(
        [object]$QuickPage,
        [string]$StateName
    )

    $inputs = @($quickInputsField.GetValue($QuickPage))
    $editor = $quickEditorField.GetValue($QuickPage)
    $labels = @($quickEditorLabelsField.GetValue($editor))
    $suffixes = @($quickEditorSuffixesField.GetValue($editor))
    $errors = @($quickEditorErrorsField.GetValue($editor))
    $save = [System.Windows.Controls.Button]$quickSaveField.GetValue(
        $QuickPage)
    $discard = [System.Windows.Controls.Button]$quickDiscardField.GetValue(
        $QuickPage)
    $status = [System.Windows.Controls.TextBlock]$quickStatusField.GetValue(
        $QuickPage)

    if ($inputs.Count -ne 4 -or $labels.Count -ne 4 -or
        $suffixes.Count -ne 4 -or $errors.Count -ne 4) {
        throw "$StateName Quick Brightness fixture does not contain four complete field groups."
    }
    for ($index = 0; $index -lt 4; $index++) {
        $expectedLabel = [string]$localizerFormat.Invoke(
            $null, @("quick_value_label", [object[]]@($index + 1)))
        if ($labels[$index].Text -ne $expectedLabel -or
            $suffixes[$index].Text -ne "%" -or
            (Test-IsEffectivelyVisible `
                -Element $labels[$index] `
                -Root $QuickPage) -or
            -not (Test-IsEffectivelyVisible `
                -Element $suffixes[$index] `
                -Root $QuickPage)) {
            throw "$StateName Quick Brightness field $($index + 1) lost its hidden accessible label or visible percent suffix."
        }
    }

    $visibleErrors = @($errors | Where-Object {
        $_.Visibility -eq [System.Windows.Visibility]::Visible
    })
    switch ($StateName) {
        "clean" {
            if ($visibleErrors.Count -ne 0 -or
                $save.Visibility -ne [System.Windows.Visibility]::Collapsed -or
                $discard.Visibility -ne [System.Windows.Visibility]::Collapsed) {
                throw "Clean Quick Brightness fixture exposes errors or dirty actions."
            }
        }
        "dirty" {
            if ($visibleErrors.Count -ne 0 -or
                $save.Visibility -ne [System.Windows.Visibility]::Visible -or
                -not $save.IsEnabled -or
                $discard.Visibility -ne [System.Windows.Visibility]::Visible -or
                -not $discard.IsEnabled) {
                throw "Dirty Quick Brightness fixture does not expose enabled Save and Discard."
            }
        }
        "range-error" {
            $expected = [string]$localizerGet.Invoke(
                $null, @("quick_value_range_error"))
            if ($visibleErrors.Count -ne 1 -or
                $errors[0].Text -ne $expected -or
                $save.IsEnabled -or -not $discard.IsEnabled) {
                throw "Range-error Quick Brightness fixture is not field-local or still allows Save."
            }
        }
        "duplicate-error" {
            $expected = [string]$localizerGet.Invoke(
                $null, @("quick_value_duplicate_error"))
            if ($visibleErrors.Count -ne 2 -or
                $errors[0].Text -ne $expected -or
                $errors[1].Text -ne $expected -or
                $errors[2].Visibility -ne [System.Windows.Visibility]::Collapsed -or
                $errors[3].Visibility -ne [System.Windows.Visibility]::Collapsed -or
                $save.IsEnabled -or -not $discard.IsEnabled) {
                throw "Duplicate-error Quick Brightness fixture does not mark every duplicate only."
            }
        }
        "sorted-confirmation" {
            $expectedStatus = [string]$localizerGet.Invoke(
                $null, @("quick_brightness_sorted_saved"))
            $expectedValues = @("25", "50", "75", "100")
            for ($index = 0; $index -lt 4; $index++) {
                if ($inputs[$index].Text -ne $expectedValues[$index]) {
                    throw "Sorted confirmation does not expose normalized fields."
                }
            }
            if ($status.Text -ne $expectedStatus -or
                $status.Visibility -ne [System.Windows.Visibility]::Visible -or
                $save.Visibility -ne [System.Windows.Visibility]::Collapsed -or
                $discard.Visibility -ne [System.Windows.Visibility]::Collapsed) {
                throw "Sorted confirmation does not expose the localized clean success state."
            }
        }
    }
}

function Assert-DisplaysState {
    param(
        [object]$DisplaysPage,
        [string]$StateName
    )

    $status = [System.Windows.Controls.TextBlock]$statusTextField.GetValue(
        $DisplaysPage)
    $summary = [System.Windows.Controls.TextBlock]$summaryTextField.GetValue(
        $DisplaysPage)
    $metadata = [System.Windows.Controls.TextBlock]$collectionMetadataTextField.GetValue(
        $DisplaysPage)
    $refresh = [System.Windows.Controls.Button]$refreshButtonField.GetValue(
        $DisplaysPage)
    $scanning = [string]$localizerGet.Invoke($null, @("scanning"))
    $refreshing = [string]$localizerGet.Invoke(
        $null, @("refreshing_displays"))

    if ($StateName -eq "loading") {
        if ($refresh.IsEnabled -or
            -not [string]::IsNullOrWhiteSpace($status.Text) -or
            $status.Visibility -ne [System.Windows.Visibility]::Collapsed -or
            $summary.Text -ne $scanning -or
            -not [string]::IsNullOrWhiteSpace($metadata.Text) -or
            $metadata.Visibility -ne [System.Windows.Visibility]::Collapsed) {
            throw "Loading state must use only the scanning summary with collapsed status and metadata."
        }
        return
    }

    if (-not $refresh.IsEnabled -or
        $summary.Text -eq $scanning -or
        $status.Text -eq $refreshing) {
        throw "$StateName retained an impossible scanning header state."
    }
    if ([bool]$isRefreshPending.GetValue(
        $DisplaysPage, $null)) {
        throw "$StateName retained refreshPending after settling."
    }
    $contentOwnsFailure = $StateName -in @("timeout", "failure")
    if ($contentOwnsFailure) {
        if (-not [string]::IsNullOrWhiteSpace($summary.Text) -or
            $summary.Visibility -ne [System.Windows.Visibility]::Collapsed) {
            throw "$StateName must clear the unknown count summary."
        }
    } elseif ([string]::IsNullOrWhiteSpace($summary.Text) -or
        $summary.Visibility -ne [System.Windows.Visibility]::Visible) {
        throw "$StateName has an empty or collapsed settled summary."
    }

    $expectedStatus = switch ($StateName) {
        "no-display" { "" }
        "unavailable" {
            [string]$localizerFormat.Invoke(
                $null, @("no_control_status", [object[]]@(1)))
        }
        "timeout" { $null }
        "failure" { $null }
        default {
            $null
        }
    }
    if ($null -ne $expectedStatus -and
        $status.Text -ne $expectedStatus) {
        throw "$StateName header status is '$($status.Text)'; expected '$expectedStatus'."
    }
    if (-not [string]::IsNullOrWhiteSpace($expectedStatus)) {
        $expectedAutomationName = [string]$localizerFormat.Invoke(
            $null, @("current_status", [object[]]@($expectedStatus)))
        $actualAutomationName =
            [System.Windows.Automation.AutomationProperties]::GetName($status)
        if ($actualAutomationName -ne $expectedAutomationName -or
            $actualAutomationName.Contains("{0}") -or
            -not $actualAutomationName.Contains($expectedStatus) -or
            [System.Windows.Automation.AutomationProperties]::GetHelpText(
                $status) -ne $expectedStatus -or
            [System.Windows.Automation.AutomationProperties]::GetItemStatus(
                $status) -ne $expectedStatus -or
            [System.Windows.Automation.AutomationProperties]::GetLiveSetting(
                $status) -ne
                [System.Windows.Automation.AutomationLiveSetting]::Polite) {
            throw "$StateName exceptional status automation metadata is incomplete or contains a placeholder."
        }
    }
    if ($contentOwnsFailure) {
        $diagnosis = if ($StateName -eq "timeout") {
            [string]$localizerGet.Invoke($null, @("monitor_load_timeout"))
        } else {
            [string]$localizerGet.Invoke($null, @("enumeration_failed"))
        }
        $diagnosisCount = @(
            @($DisplaysPage) + @(Get-LogicalDescendants -Root $DisplaysPage) |
                Where-Object {
                    $_ -is [System.Windows.Controls.TextBlock] -and
                    $_.Text -eq $diagnosis
                }).Count
        if (-not [string]::IsNullOrWhiteSpace($status.Text) -or
            $diagnosisCount -ne 1) {
            throw "$StateName must expose one content diagnosis without a duplicate header status (status='$($status.Text)', count=$diagnosisCount)."
        }
    }
    $normalReadyState = $StateName -in @(
        "ready", "pending", "write-failure")
    if (($normalReadyState -or $StateName -eq "no-display") -and
        (-not [string]::IsNullOrWhiteSpace($status.Text) -or
            $status.Visibility -ne [System.Windows.Visibility]::Collapsed)) {
        throw "$StateName must not expose permanent normal-state status prose."
    }
    $hasSuccessfulSnapshot = $StateName -in @(
        "ready", "pending", "write-failure", "no-display", "unavailable")
    if ($hasSuccessfulSnapshot) {
        if ([string]::IsNullOrWhiteSpace($metadata.Text) -or
            $metadata.Visibility -ne [System.Windows.Visibility]::Visible -or
            $metadata.Focusable -or
            [System.Windows.Automation.AutomationProperties]::GetLiveSetting(
                $metadata) -ne
                [System.Windows.Automation.AutomationLiveSetting]::Off) {
            throw "$StateName must expose one nonfocusable, non-live last-refresh metadata line."
        }
    } elseif (-not [string]::IsNullOrWhiteSpace($metadata.Text) -or
        $metadata.Visibility -ne [System.Windows.Visibility]::Collapsed) {
        throw "$StateName must not invent last-refresh metadata without a successful snapshot."
    }
    $expectedSummary = if ($contentOwnsFailure) {
        ""
    } elseif ($StateName -eq "unavailable") {
        [string]$localizerFormat.Invoke(
            $null, @("summary_controllable", [object[]]@(0, 1)))
    } elseif ($StateName -eq "ready" -or
        $StateName -eq "pending" -or
        $StateName -eq "write-failure") {
        [string]$localizerFormat.Invoke(
            $null, @("summary_controllable", [object[]]@(1, 1)))
    } else {
        [string]$localizerGet.Invoke(
            $null, @("summary_no_displays"))
    }
    if ($summary.Text -ne $expectedSummary) {
        throw "$StateName summary is '$($summary.Text)'; expected '$expectedSummary'."
    }
}

function New-LoadedFlyout {
    param([string]$MonitorName)

    $snapshot = New-Snapshot -Monitors @(
        (New-Monitor `
            -CanControl $true `
            -LanguageName $MonitorName))
    $service = New-SnapshotService `
        -Snapshot $snapshot `
        -Gate $null `
        -Failure $null
    $scheduler = [Activator]::CreateInstance($schedulerType, $true)
    $flyout = $flyoutConstructor.Invoke(@(
        (New-Commands),
        (New-StaticSettings),
        $service,
        $scheduler))
    [void]$beginFlyoutLoad.Invoke($flyout, @())
    Invoke-DispatcherUntil `
        -Condition {
            $rows = $flyoutRowsField.GetValue($flyout)
            $rows.Count -gt 0 -and
                -not [bool]$flyoutLoadingField.GetValue($flyout)
        } `
        -Description "production flyout monitor refresh"

    $rows = $flyoutRowsField.GetValue($flyout)
    $row = @($rows.Values) | Select-Object -First 1
    $quickButtons = @($row.GetType().GetField(
        "quickBrightnessButtons", $instanceFlags).GetValue($row))
    $monitorNameText = [System.Windows.Controls.TextBlock]$row.GetType().GetField(
        "monitorNameText", $instanceFlags).GetValue($row)
    $status = [System.Windows.Controls.TextBlock]$flyoutStatusField.GetValue(
        $flyout)
    if ($quickButtons.Count -lt 4 -or
        $monitorNameText.Text -ne $MonitorName -or
        [string]::IsNullOrWhiteSpace($status.Text)) {
        throw "Production flyout did not load its long-name row, quick rail, and settled status."
    }

    return @{
        Flyout = $flyout
        Scheduler = $scheduler
    }
}

function Apply-SettingsState {
    param(
        [object]$SettingsPage,
        [string]$StateName
    )

    $type = $SettingsPage.GetType()
    $motion = [System.Windows.Controls.CheckBox]$type.GetField(
        "interfaceMotion", $instanceFlags).GetValue($SettingsPage)
    $material = [System.Windows.Controls.CheckBox]$type.GetField(
        "windowMaterial", $instanceFlags).GetValue($SettingsPage)
    $startup = [System.Windows.Controls.CheckBox]$type.GetField(
        "startupFlyout", $instanceFlags).GetValue($SettingsPage)
    $save = [System.Windows.Controls.Button]$type.GetField(
        "saveButton", $instanceFlags).GetValue($SettingsPage)
    $discard = [System.Windows.Controls.Button]$type.GetField(
        "discardButton", $instanceFlags).GetValue($SettingsPage)

    switch ($StateName) {
        "default" { }
        "dirty" { $startup.IsChecked = -not [bool]$startup.IsChecked }
        "motion-on-material-off" {
            $motion.IsChecked = $true
            $material.IsChecked = $false
        }
        default { throw "Unknown Settings state '$StateName'." }
    }

    $expectedMotionName = [string]$localizerGet.Invoke(
        $null, @("interface_motion_setting"))
    $expectedMaterialName = [string]$localizerGet.Invoke(
        $null, @("window_material_setting"))
    if ([System.Windows.Automation.AutomationProperties]::GetName($motion) -ne
            $expectedMotionName -or
        [System.Windows.Automation.AutomationProperties]::GetName($material) -ne
            $expectedMaterialName -or
        $expectedMotionName -eq $expectedMaterialName -or
        [string]::IsNullOrWhiteSpace(
            [System.Windows.Automation.AutomationProperties]::GetHelpText($motion)) -or
        [string]::IsNullOrWhiteSpace(
            [System.Windows.Automation.AutomationProperties]::GetHelpText($material))) {
        throw "$StateName Settings fixture lost distinct motion/material accessibility."
    }

    $dirty = $StateName -ne "default"
    $expectedVisibility = if ($dirty) {
        [System.Windows.Visibility]::Visible
    } else {
        [System.Windows.Visibility]::Collapsed
    }
    if ($save.Visibility -ne $expectedVisibility -or
        $discard.Visibility -ne $expectedVisibility) {
        throw "$StateName Settings fixture has the wrong action visibility."
    }
}

function New-OffscreenFlyoutCommandHost {
    param([object]$Flyout)

    [void]$setFlyoutCommandsExpanded.Invoke($Flyout, @($true))
    $content = [System.Windows.FrameworkElement]$Flyout.Content
    $Flyout.Content = $null
    $content.Measure((New-Object System.Windows.Size(
        380, [double]::PositiveInfinity)))
    $contentHeight = [Math]::Max(
        1, [Math]::Ceiling($content.DesiredSize.Height))

    $parameters = New-Object System.Windows.Interop.HwndSourceParameters(
        "LumaDeck.StaticMatrix.PopupHost")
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

    $foreground = [StaticMatrixWindowAudit]::GetForegroundWindow()
    $foregroundFocus =
        [StaticMatrixWindowAudit]::GetForegroundFocusWindow()
    $source = New-Object System.Windows.Interop.HwndSource($parameters)
    try {
        $source.RootVisual = $content
        $content.Measure((New-Object System.Windows.Size(
            380, $contentHeight)))
        $content.Arrange(
            (New-Object System.Windows.Rect(
                0, 0, 380, $contentHeight)))
        $content.UpdateLayout()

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
            -Description "offscreen flyout content Loaded lifecycle"
        $commandSource =
            [System.Windows.PresentationSource]::FromVisual($commandPanel) -as
                [System.Windows.Interop.HwndSource]
        if ($commandPanel.Visibility -ne
                [System.Windows.Visibility]::Visible -or
            $null -eq $commandSource -or
            $commandSource.Handle -ne $source.Handle -or
            -not [bool]$flyoutCommandsExpandedProperty.GetValue(
                $Flyout, $null)) {
            throw "Inline command panel must be visible inside the flyout's only HWND before capture."
        }

        $commandButtons = @(Get-VisualDescendants -Root $commandPanel |
            Where-Object {
                $_ -is [System.Windows.Controls.Button] -and
                $null -ne $_.CommandParameter
            })
        if ($commandButtons.Count -ne 5) {
            throw "Inline command panel must expose five command buttons."
        }
        foreach ($item in $commandButtons) {
            $itemSource =
                [System.Windows.PresentationSource]::FromVisual($item) -as
                    [System.Windows.Interop.HwndSource]
            if ($null -eq $itemSource -or
                $itemSource.Handle -ne $source.Handle) {
                throw "Inline command button escaped the flyout HWND."
            }
            $expectedStatus = if ($item.IsEnabled) {
                [string]$localizerGet.Invoke(
                    $null, @("available_status"))
            } else {
                [string]$localizerGet.Invoke(
                    $null, @("unavailable_status"))
            }
            $actualStatus =
                [System.Windows.Automation.AutomationProperties]::GetItemStatus(
                    $item)
            if ($actualStatus -ne $expectedStatus) {
                throw "Inline command availability was not refreshed before display."
            }
        }

        $hostRect = New-Object StaticMatrixWindowAudit+RECT
        if (-not [StaticMatrixWindowAudit]::GetWindowRect(
                $source.Handle, [ref]$hostRect)) {
            throw "Unable to audit the offscreen flyout host bounds."
        }
        $virtualLeft = [StaticMatrixWindowAudit]::GetSystemMetrics(76)
        $virtualTop = [StaticMatrixWindowAudit]::GetSystemMetrics(77)
        $virtualRight =
            $virtualLeft + [StaticMatrixWindowAudit]::GetSystemMetrics(78)
        $virtualBottom =
            $virtualTop + [StaticMatrixWindowAudit]::GetSystemMetrics(79)
        $hostOnDesktop =
            $hostRect.Right -gt $virtualLeft -and
            $hostRect.Left -lt $virtualRight -and
            $hostRect.Bottom -gt $virtualTop -and
            $hostRect.Top -lt $virtualBottom
        if ($hostOnDesktop) {
            throw "The offscreen inline-command host entered the visible virtual desktop: host=[$($hostRect.Left),$($hostRect.Top),$($hostRect.Right),$($hostRect.Bottom)] virtual=[$virtualLeft,$virtualTop,$virtualRight,$virtualBottom]."
        }
        if ([StaticMatrixWindowAudit]::GetForegroundWindow() -ne
                $foreground -or
            [StaticMatrixWindowAudit]::GetForegroundFocusWindow() -ne
                $foregroundFocus) {
            throw "Mounting the offscreen inline commands changed the foreground window or its focused HWND."
        }

        return @{
            Flyout = $Flyout
            Content = $content
            ContentHeight = $contentHeight
            CommandPanel = $commandPanel
            Overflow = $overflow
            Source = $source
            Foreground = $foreground
            ForegroundFocus = $foregroundFocus
        }
    }
    catch {
        $source.RootVisual = $null
        $source.Dispose()
        $Flyout.Content = $content
        throw
    }
}

function New-ElementBitmap {
    param(
        [System.Windows.Media.Visual]$Visual,
        [double]$Width,
        [double]$Height,
        [int]$Scale
    )

    $dpi = 96.0 * $Scale / 100.0
    $bitmap = New-Object System.Windows.Media.Imaging.RenderTargetBitmap(
        [int][Math]::Ceiling($Width * $Scale / 100.0),
        [int][Math]::Ceiling($Height * $Scale / 100.0),
        $dpi,
        $dpi,
        [System.Windows.Media.PixelFormats]::Pbgra32)
    $bitmap.Render($Visual)
    return $bitmap
}

function Render-OpenFlyoutCase {
    param(
        [hashtable]$PopupHost,
        [int]$Scale,
        [string]$Name,
        [string]$GeometryKey
    )

    $PopupHost.Content.UpdateLayout()
    $PopupHost.CommandPanel.UpdateLayout()
    Assert-Layout `
        -Root $PopupHost.Content `
        -Name "$Name-flyout" `
        -AllowedBroadShadows 1
    Assert-Layout `
        -Root $PopupHost.CommandPanel `
        -Name "$Name-commands" `
        -AllowedBroadShadows 1
    Assert-StableGeometry `
        -Root $PopupHost.Content `
        -Key "$GeometryKey-flyout" `
        -Scale $Scale
    Assert-StableGeometry `
        -Root $PopupHost.CommandPanel `
        -Key "$GeometryKey-commands" `
        -Scale $Scale

    $width = [Math]::Ceiling($PopupHost.Content.ActualWidth)
    $height = [Math]::Ceiling($PopupHost.Content.ActualHeight)
    if ($width -le 0 -or $height -le 0 -or
        $width -gt 800 -or $height -gt 800) {
        throw "$Name has invalid inline-command flyout bounds ${width}x${height}."
    }

    $contentBitmap = New-ElementBitmap `
        -Visual $PopupHost.Content `
        -Width $PopupHost.Content.ActualWidth `
        -Height $PopupHost.Content.ActualHeight `
        -Scale $Scale
    Assert-TextInk `
        -Bitmap $contentBitmap `
        -Root $PopupHost.Content `
        -TextScope $PopupHost.Content `
        -Scale $Scale `
        -Name "$Name-flyout" `
        -MinimumTextRegions 7
    Assert-VisualSignal -Bitmap $contentBitmap -Name $Name
    if ([StaticMatrixWindowAudit]::GetForegroundWindow() -ne
            $PopupHost.Foreground -or
        [StaticMatrixWindowAudit]::GetForegroundFocusWindow() -ne
            $PopupHost.ForegroundFocus) {
        throw "$Name did not preserve the inline-command focus audit through capture."
    }

    $path = Join-Path $matrixDirectory ($Name + ".png")
    $encoder = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
    $encoder.Frames.Add(
        [System.Windows.Media.Imaging.BitmapFrame]::Create($contentBitmap))
    $stream = [System.IO.File]::Create($path)
    try {
        $encoder.Save($stream)
    }
    finally {
        $stream.Dispose()
    }
    $rendered.Add($path)
}

function Close-OffscreenFlyoutCommandHost {
    param([hashtable]$PopupHost)

    if ($null -eq $PopupHost) {
        return
    }
    [void]$setFlyoutCommandsExpanded.Invoke(
        $PopupHost.Flyout, @($false))
    $PopupHost.Source.RootVisual = $null
    $PopupHost.Source.Dispose()
    $PopupHost.Flyout.Content = $PopupHost.Content
}

function Assert-ShellRegions {
    param(
        [object]$Panel,
        [System.Windows.FrameworkElement]$Root,
        [double]$ExpectedNavigationWidth,
        [string]$Name
    )

    $title = [System.Windows.FrameworkElement]$panelType.GetField(
        "titleBar", $instanceFlags).GetValue($Panel)
    $navigation = [System.Windows.FrameworkElement]$panelType.GetField(
        "navigationRail", $instanceFlags).GetValue($Panel)
    $page = [System.Windows.FrameworkElement]$panelType.GetField(
        "pageHost", $instanceFlags).GetValue($Panel)
    $titleBounds = Get-ElementBounds -Element $title -Root $Root
    $navigationBounds = Get-ElementBounds -Element $navigation -Root $Root
    $pageBounds = Get-ElementBounds -Element $page -Root $Root
    if ($titleBounds.Bottom -gt $navigationBounds.Top + 0.5 -or
        $titleBounds.Bottom -gt $pageBounds.Top + 0.5) {
        throw "$Name title bar overlaps navigation or page."
    }
    if ($navigationBounds.Right -gt $pageBounds.Left + 0.5) {
        throw "$Name navigation overlaps page."
    }
    if ([Math]::Abs(
        $navigation.ActualWidth - $ExpectedNavigationWidth) -gt 0.5) {
        throw "$Name navigation width is $($navigation.ActualWidth); expected $ExpectedNavigationWidth."
    }
}

function Assert-PrimaryMonitorPresentation {
    param(
        [System.Windows.FrameworkElement]$Root,
        [string]$MonitorName,
        [string]$Name
    )

    $texts = @(
        @($Root) + @(Get-VisualDescendants -Root $Root) |
            Where-Object {
                $_ -is [System.Windows.Controls.TextBlock]
            })
    foreach ($text in $texts) {
        if ($text.Text -match
            'DDC/CI|Display Data Channel Command Interface|MCCS-CAPABILITY') {
            throw "$Name exposes raw hardware capability text on a primary surface: '$($text.Text)'."
        }
    }

    $nameBlocks = @($texts | Where-Object {
        [string]::Equals(
            $_.Text,
            $MonitorName,
            [StringComparison]::Ordinal)
    })
    if ($nameBlocks.Count -eq 0) {
        throw "$Name does not expose the friendly monitor identity."
    }
    foreach ($nameBlock in $nameBlocks) {
        if ($nameBlock.TextWrapping -ne
                [System.Windows.TextWrapping]::NoWrap -or
            $nameBlock.TextTrimming -ne
                [System.Windows.TextTrimming]::CharacterEllipsis -or
            $nameBlock.ActualHeight -gt 26) {
            throw "$Name does not keep the friendly monitor name on one ellipsized line."
        }
    }
}

$systemThemeType = $assembly.GetType("LumaDeckApp.SystemTheme", $true)
$themeType = $assembly.GetType("LumaDeckApp.Theme", $true)
$appSettingsType = $assembly.GetType("LumaDeckApp.AppSettings", $true)
$appLanguageType = $assembly.GetType("LumaDeckApp.AppLanguage", $true)
$localizerType = $assembly.GetType("LumaDeckApp.Localizer", $true)
$commandRegistryType = $assembly.GetType(
    "LumaDeckApp.AppCommandRegistry", $true)
$commandIdType = $assembly.GetType("LumaDeckApp.AppCommandId", $true)
$snapshotType = $assembly.GetType(
    "LumaDeckApp.MonitorSnapshotService", $true)
$monitorSnapshotType = $assembly.GetType(
    "LumaDeckApp.MonitorSnapshot", $true)
$snapshotResultType = $assembly.GetType(
    "LumaDeckApp.MonitorSnapshotResult", $true)
$inventoryType = $assembly.GetType(
    "LumaDeckApp.MonitorInterop+DisplayInventoryItem", $true)
$schedulerType = $assembly.GetType(
    "LumaDeckApp.MonitorCommandScheduler", $true)
$flyoutType = $assembly.GetType("LumaDeckApp.TrayFlyoutWindow", $true)
$winThemeType = $assembly.GetType("LumaDeckApp.WinTheme", $true)
$panelType = $assembly.GetType("LumaDeckApp.ProductShellWindow", $true)
$productPageType = $assembly.GetType("LumaDeckApp.ProductPage", $true)
$displaysPageType = $assembly.GetType("LumaDeckApp.DisplaysPage", $true)
$quickPageType = $assembly.GetType(
    "LumaDeckApp.QuickBrightnessPage", $true)
$quickEditorType = $assembly.GetType(
    "LumaDeckApp.QuickValueEditor", $true)
$themeStatusKindType = $assembly.GetType(
    "LumaDeckApp.ThemeStatusKind", $true)
$monitorRowType = $assembly.GetType(
    "LumaDeckApp.DisplaysPage+MonitorControlRow", $true)
$panelValueControlType = $assembly.GetType(
    "LumaDeckApp.DisplaysPage+PanelValueControl", $true)
$motionPolicyType = $assembly.GetType(
    "LumaDeckApp.MotionPolicy", $true)
$monitorType = $assembly.GetType("LumaDeckApp.MonitorInfo", $true)
$monitorSourceType = $assembly.GetType("LumaDeckApp.MonitorSource", $true)
$monitorWriterType = $assembly.GetType(
    "LumaDeckApp.IMonitorControlWriter", $true)
$monitorListType = [System.Collections.Generic.List``1].MakeGenericType(
    $monitorType)
$inventoryListType = [System.Collections.Generic.List``1].MakeGenericType(
    $inventoryType)
$snapshotDelegateType = [Func``1].MakeGenericType($monitorSnapshotType)

$initializeTheme = $systemThemeType.GetMethod("Initialize", $staticFlags)
$setTheme = $systemThemeType.GetMethod(
    "SetVisualModeOverride", $staticFlags)
$notifyTheme = $themeType.GetMethod("NotifyThemeChanged", $staticFlags)
$createSettings = $appSettingsType.GetMethod(
    "CreateDefault", $staticFlags)
$applyMotionSettings = $motionPolicyType.GetMethod(
    "ApplySettings", $staticFlags)
$registerCommand = $commandRegistryType.GetMethod(
    "Register",
    $instanceFlags,
    $null,
    [Type[]]@($commandIdType, [string], [Action]),
    $null)
$flyoutConstructor = @(
    $flyoutType.GetConstructors($instanceFlags) |
        Where-Object { $_.GetParameters().Count -eq 4 }
) | Select-Object -First 1
$panelConstructor = @(
    $panelType.GetConstructors($instanceFlags) |
        Where-Object { $_.GetParameters().Count -eq 4 }
) | Select-Object -First 1
$panelWriterConstructor = @(
    $panelType.GetConstructors($instanceFlags) |
        Where-Object { $_.GetParameters().Count -eq 6 }
) | Select-Object -First 1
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
$timedOutResult = $snapshotResultType.GetMethod(
    "TimedOutWith",
    $staticFlags,
    $null,
    [Type[]]@($monitorSnapshotType),
    $null)
$failedResult = $snapshotResultType.GetMethod(
    "Failed",
    $staticFlags,
    $null,
    [Type[]]@([Exception], $monitorSnapshotType),
    $null)
$requestPage = $panelType.GetMethod("RequestPage", $instanceFlags)
$updateNavigationLayout = $panelType.GetMethod(
    "UpdateNavigationLayout", $instanceFlags)
$refreshDisplays = $displaysPageType.GetMethod(
    "RefreshDisplays", $instanceFlags)
$applyRefreshResult = $displaysPageType.GetMethod(
    "ApplyRefreshResult", $instanceFlags)
$isRefreshPending = $displaysPageType.GetProperty(
    "IsMonitorRefreshPending", $instanceFlags)
$monitorRowsField = $displaysPageType.GetField(
    "monitorRows", $instanceFlags)
$statusTextField = $displaysPageType.GetField(
    "statusText", $instanceFlags)
$summaryTextField = $displaysPageType.GetField(
    "summaryText", $instanceFlags)
$collectionMetadataTextField = $displaysPageType.GetField(
    "collectionMetadataText", $instanceFlags)
$refreshButtonField = $displaysPageType.GetField(
    "refreshButton", $instanceFlags)
if ($null -eq $collectionMetadataTextField) {
    throw "DisplaysPage must expose dedicated collectionMetadataText."
}
$quickInputsField = $quickPageType.GetField("inputs", $instanceFlags)
$quickEditorField = $quickPageType.GetField("valueEditor", $instanceFlags)
$quickSaveField = $quickPageType.GetField("saveButton", $instanceFlags)
$quickDiscardField = $quickPageType.GetField(
    "discardButton", $instanceFlags)
$quickStatusField = $quickPageType.GetField("statusText", $instanceFlags)
$quickSetStatus = $quickPageType.GetMethod("SetStatus", $instanceFlags)
$quickEditorLabelsField = $quickEditorType.GetField(
    "labels", $instanceFlags)
$quickEditorSuffixesField = $quickEditorType.GetField(
    "suffixes", $instanceFlags)
$quickEditorErrorsField = $quickEditorType.GetField(
    "errors", $instanceFlags)
$localizerGet = $localizerType.GetMethod("Get", $staticFlags)
$localizerFormat = $localizerType.GetMethod(
    "Format", $staticFlags)
$beginFlyoutLoad = $flyoutType.GetMethod(
    "BeginLoadMonitors", $instanceFlags)
$flyoutRowsField = $flyoutType.GetField("rows", $instanceFlags)
$flyoutLoadingField = $flyoutType.GetField(
    "monitorLoadInProgress", $instanceFlags)
$flyoutCommandPanelField = $flyoutType.GetField(
    "commandPanel", $instanceFlags)
$flyoutCommandsExpandedProperty = $flyoutType.GetProperty(
    "CommandsExpanded", $instanceFlags)
$setFlyoutCommandsExpanded = $flyoutType.GetMethod(
    "SetCommandsExpanded", $instanceFlags)
$flyoutOverflowField = $flyoutType.GetField(
    "overflowButton", $instanceFlags)
$flyoutStatusField = $flyoutType.GetField(
    "statusText", $instanceFlags)
$localizerLanguage = $localizerType.GetProperty(
    "CurrentLanguage", $staticFlags)

[void]$initializeTheme.Invoke($null, @())
$longZhMonitor = [Text.Encoding]::UTF8.GetString(
    [Convert]::FromBase64String(
        "5LiT5Lia6LaF5a695Y+C6ICD5pi+56S65Zmo77yM55So5LqO6aqM6K+B6auY57yp5pS+5ZKM5pyA6ZW/6L6F5Yqp5Yqf6IO95qCH562+"))

$languages = @(
    @{
        Code = "en"
        Value = "English"
        Culture = "en-US"
        Monitor = "Professional UltraWide Reference Monitor with Extended Accessibility Label"
    },
    @{
        Code = "zh"
        Value = "Chinese"
        Culture = "zh-CN"
        Monitor = $longZhMonitor
    })
$themes = @(
    @{ Code = "light"; Dark = $false },
    @{ Code = "dark"; Dark = $true })
$scales = @(100, 125, 150, 200)
$pages = @(
    @{ Code = "displays"; Value = "Displays" },
    @{ Code = "quick"; Value = "QuickBrightness" },
    @{ Code = "settings"; Value = "Settings" },
    @{ Code = "about"; Value = "About" })
$displayStates = @(
    "ready",
    "loading",
    "no-display",
    "unavailable",
    "timeout",
    "pending",
    "write-failure",
    "failure")
$quickStates = @(
    "clean",
    "dirty",
    "range-error",
    "duplicate-error",
    "sorted-confirmation")
$settingsStates = @(
    "default",
    "dirty",
    "motion-on-material-off")

try {
    foreach ($language in $languages) {
        [Threading.Thread]::CurrentThread.CurrentCulture =
            [Globalization.CultureInfo]::GetCultureInfo($language.Culture)
        [Threading.Thread]::CurrentThread.CurrentUICulture =
            [Globalization.CultureInfo]::GetCultureInfo($language.Culture)
        $localizerLanguage.SetValue(
            $null,
            [Enum]::Parse($appLanguageType, $language.Value),
            $null)

        foreach ($theme in $themes) {
            [void]$setTheme.Invoke($null, @([bool]$theme.Dark))
            [void]$notifyTheme.Invoke($null, @())
            foreach ($scale in $scales) {
                $flyoutCase = New-LoadedFlyout `
                    -MonitorName $language.Monitor
                try {
                    $flyout = $flyoutCase.Flyout
                    $content =
                        [System.Windows.FrameworkElement]$flyout.Content
                    $available = New-Object System.Windows.Size(
                        392, [double]::PositiveInfinity)
                    $content.Measure($available)
                    $height = [Math]::Max(
                        1, [Math]::Ceiling($content.DesiredSize.Height))
                    $name = "flyout-normal-$($language.Code)-$($theme.Code)-$scale"
                    Render-Case `
                        -Content $content `
                        -Width 392 `
                        -Height $height `
                        -Scale $scale `
                        -Name $name `
                        -GeometryKey "flyout-normal-$($language.Code)-$($theme.Code)" `
                        -AllowedBroadShadows 1
                    Assert-PrimaryMonitorPresentation `
                        -Root $content `
                        -MonitorName $language.Monitor `
                        -Name $name

                    $commandHost = New-OffscreenFlyoutCommandHost `
                        -Flyout $flyout
                    try {
                        $name = "flyout-commands-$($language.Code)-$($theme.Code)-$scale"
                        Render-OpenFlyoutCase `
                            -PopupHost $commandHost `
                            -Scale $scale `
                            -Name $name `
                            -GeometryKey "flyout-commands-$($language.Code)-$($theme.Code)"
                    }
                    finally {
                        Close-OffscreenFlyoutCommandHost `
                            -PopupHost $commandHost
                    }
                }
                finally {
                    $flyoutCase.Flyout.Close()
                    $flyoutCase.Scheduler.Dispose()
                }

                foreach ($page in $pages) {
                    $states = if ($page.Code -eq "displays") {
                        $displayStates
                    } elseif ($page.Code -eq "quick") {
                        $quickStates
                    } elseif ($page.Code -eq "settings") {
                        $settingsStates
                    } else {
                        @("default")
                    }
                    foreach ($displayState in $states) {
                        $context = New-PanelCase `
                            -StateName $displayState `
                            -MonitorName $language.Monitor
                        try {
                            $panel = $context.Panel
                            $pageValue = [Enum]::Parse(
                                $productPageType, $page.Value)
                            [void]$requestPage.Invoke(
                                $panel, @($pageValue))
                            if ($page.Code -eq "displays") {
                                $displaysPage = $panelType.GetField(
                                    "displaysPage",
                                    $instanceFlags).GetValue($panel)
                                Apply-DisplaysState `
                                    -Context $context `
                                    -DisplaysPage $displaysPage `
                                    -StateName $displayState
                            }
                            elseif ($page.Code -eq "quick") {
                                $quickPage = $panelType.GetField(
                                    "quickBrightnessPage",
                                    $instanceFlags).GetValue($panel)
                                Apply-QuickBrightnessState `
                                    -QuickPage $quickPage `
                                    -StateName $displayState
                            }
                            elseif ($page.Code -eq "settings") {
                                $settingsPage = $panelType.GetField(
                                    "settingsPage",
                                    $instanceFlags).GetValue($panel)
                                Apply-SettingsState `
                                    -SettingsPage $settingsPage `
                                    -StateName $displayState
                            }

                            $content =
                                [System.Windows.FrameworkElement]$panel.Content
                            $textScope =
                                [System.Windows.FrameworkElement]$panelType.GetField(
                                    "pageHost",
                                    $instanceFlags).GetValue($panel)
                            [void]$updateNavigationLayout.Invoke(
                                $panel, @(820.0))
                            $name = "page-$($page.Code)-$displayState-$($language.Code)-$($theme.Code)-$scale"
                            Render-Case `
                                -Content $content `
                                -Width 820 `
                                -Height 560 `
                                -Scale $scale `
                                -Name $name `
                                -GeometryKey "page-$($page.Code)-$displayState-$($language.Code)-$($theme.Code)-large" `
                                -TextScope $textScope `
                                -MinimumTextRegions 3
                            if ($page.Code -eq "displays" -and
                                $displayState -in @("ready", "pending", "write-failure")) {
                                Assert-PrimaryMonitorPresentation `
                                    -Root $textScope `
                                    -MonitorName $language.Monitor `
                                    -Name $name
                            }
                            Assert-ShellRegions `
                                -Panel $panel `
                                -Root $content `
                                -ExpectedNavigationWidth 154 `
                                -Name $name

                            $renderCompact =
                                $scale -eq 100 -and
                                ($page.Code -ne "displays" -or
                                    $displayState -eq "ready")
                            if ($renderCompact) {
                                [void]$updateNavigationLayout.Invoke(
                                    $panel, @(700.0))
                                $compactName = "page-$($page.Code)-$displayState-$($language.Code)-$($theme.Code)-compact-100"
                                Render-Case `
                                    -Content $content `
                                    -Width 700 `
                                    -Height 460 `
                                    -Scale 100 `
                                    -Name $compactName `
                                    -GeometryKey "page-$($page.Code)-$displayState-$($language.Code)-$($theme.Code)-compact" `
                                    -TextScope $textScope `
                                    -MinimumTextRegions 3
                                Assert-ShellRegions `
                                    -Panel $panel `
                                    -Root $content `
                                    -ExpectedNavigationWidth 56 `
                                    -Name $compactName
                                foreach ($scroll in @(
                                    Get-VisualDescendants -Root $content |
                                        Where-Object {
                                            $_ -is [System.Windows.Controls.ScrollViewer]
                                        })) {
                                    if ($scroll.ExtentHeight -gt
                                        $scroll.ViewportHeight + 0.5 -and
                                        $scroll.ScrollableHeight -le 0) {
                                        throw "$compactName has unreachable overflow."
                                    }
                                }
                            }
                        }
                        finally {
                            if ($null -ne $context.Gate) {
                                $context.Gate.Set()
                            }
                            if ($null -ne $context.WriterProxy) {
                                $context.WriterProxy.Controller.Release.Set()
                            }
                            $context.Panel.Close()
                            $context.Scheduler.Dispose()
                        }
                    }
                }
            }
        }
    }
}
finally {
    foreach ($item in $disposables) {
        $item.Dispose()
    }
}

$lightArtifacts = @(
    Get-ChildItem -LiteralPath $matrixDirectory -Filter "*-light-*.png")
foreach ($lightArtifact in $lightArtifacts) {
    $darkName = $lightArtifact.Name -replace "-light-", "-dark-"
    $darkPath = Join-Path $matrixDirectory $darkName
    if (-not (Test-Path -LiteralPath $darkPath)) {
        throw "Missing dark-theme counterpart for $($lightArtifact.Name)."
    }
    $lightHash = (
        Get-FileHash -LiteralPath $lightArtifact.FullName -Algorithm SHA256
    ).Hash
    $darkHash = (
        Get-FileHash -LiteralPath $darkPath -Algorithm SHA256
    ).Hash
    if ($lightHash -eq $darkHash) {
        throw "Light and dark renders are pixel-identical for $($lightArtifact.Name)."
    }
}

$quickFixtureRecords = @(
    Get-ChildItem -LiteralPath $matrixDirectory -Filter "page-quick-*.png" |
        ForEach-Object {
            if ($_.Name -notmatch
                '^page-quick-(clean|dirty|range-error|duplicate-error|sorted-confirmation)-(en|zh)-(light|dark)-(compact-100|100|125|150|200)\.png$') {
                throw "Unexpected Quick Brightness render name '$($_.Name)'."
            }
            [PSCustomObject]@{
                Path = $_.FullName
                State = $Matches[1]
                Key = "$($Matches[2])-$($Matches[3])-$($Matches[4])"
            }
        })
foreach ($group in @($quickFixtureRecords | Group-Object Key)) {
    if ($group.Count -ne 5) {
        throw "Quick Brightness render group '$($group.Name)' has $($group.Count) states; expected 5."
    }
    $states = @($group.Group.State | Sort-Object -Unique)
    $hashes = @($group.Group | ForEach-Object {
        (Get-FileHash -LiteralPath $_.Path -Algorithm SHA256).Hash
    } | Sort-Object -Unique)
    if ($states.Count -ne 5 -or $hashes.Count -ne 5) {
        throw "Quick Brightness render group '$($group.Name)' does not contain five visually distinct states."
    }
}

$representatives = @{
    "flyout-normal-en-light-100.png" = "visual-flyout-static.png"
    "flyout-normal-en-dark-100.png" = "visual-flyout-static-dark.png"
    "page-settings-default-en-light-100.png" = "visual-settings-static.png"
    "page-settings-default-en-dark-100.png" = "visual-settings-static-dark.png"
    "page-displays-ready-en-light-100.png" = "visual-panel-static.png"
    "page-displays-ready-en-dark-100.png" = "visual-panel-static-dark.png"
}
foreach ($entry in $representatives.GetEnumerator()) {
    Copy-Item `
        -LiteralPath (Join-Path $matrixDirectory $entry.Key) `
        -Destination (Join-Path $diagnostics $entry.Value) `
        -Force
}

$manifestLines = @(
    Get-ChildItem -LiteralPath $matrixDirectory -Filter "*.png" -File |
        Sort-Object Name |
        ForEach-Object {
            $hash = (
                Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256
            ).Hash
            "$hash  $($_.Name)"
        })
[System.IO.File]::WriteAllLines(
    $manifestPath,
    $manifestLines,
    (New-Object System.Text.UTF8Encoding($false)))
$matrixBytes = (
    Get-ChildItem -LiteralPath $matrixDirectory -Filter "*.png" -File |
        Measure-Object Length -Sum).Sum
$manifestHash = (
    Get-FileHash -LiteralPath $manifestPath -Algorithm SHA256).Hash
Write-Host "PASS static production-control matrix rendered $($rendered.Count) cases ($matrixBytes bytes; manifest $manifestHash) to $matrixDirectory without entering the visible virtual desktop, changing foreground focus, injecting input, or reading monitor hardware."
Write-Host "METRIC static-flyout-corners samples=$($cornerSamples.Count) production-contract=required first=$($cornerSamples[0])"

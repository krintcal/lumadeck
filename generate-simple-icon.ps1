param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$assetDir = Join-Path $root "assets"
$iconPath = Join-Path $assetDir "lumen-tray.ico"

Add-Type -AssemblyName System.Drawing

$bitmap = New-Object System.Drawing.Bitmap 64, 64, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$graphics = [System.Drawing.Graphics]::FromImage($bitmap)
$graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$graphics.Clear([System.Drawing.Color]::Transparent)

$backgroundRect = New-Object System.Drawing.Rectangle 6, 6, 52, 52

$accent = [System.Drawing.Color]::FromArgb(255, 0, 120, 212)
$accentDark = [System.Drawing.Color]::FromArgb(255, 0, 88, 160)
$white = [System.Drawing.Color]::FromArgb(255, 255, 255, 255)
$softWhite = [System.Drawing.Color]::FromArgb(210, 255, 255, 255)

$path = New-Object System.Drawing.Drawing2D.GraphicsPath
$path.AddEllipse($backgroundRect)
$brush = New-Object System.Drawing.Drawing2D.LinearGradientBrush $backgroundRect, $accent, $accentDark, 45
$graphics.FillPath($brush, $path)
$brush.Dispose()
$path.Dispose()

$pen = New-Object System.Drawing.Pen $softWhite, 3
$pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$graphics.DrawLine($pen, 17, 45, 47, 45)
$pen.Dispose()

$sunBrush = New-Object System.Drawing.SolidBrush $white
$graphics.FillEllipse($sunBrush, 25, 18, 14, 14)
$sunBrush.Dispose()

$rayPen = New-Object System.Drawing.Pen $white, 3
$rayPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$rayPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$graphics.DrawLine($rayPen, 32, 11, 32, 14)
$graphics.DrawLine($rayPen, 32, 36, 32, 39)
$graphics.DrawLine($rayPen, 19, 25, 22, 25)
$graphics.DrawLine($rayPen, 42, 25, 45, 25)
$graphics.DrawLine($rayPen, 23, 16, 25, 18)
$graphics.DrawLine($rayPen, 41, 16, 39, 18)
$graphics.DrawLine($rayPen, 23, 34, 25, 32)
$graphics.DrawLine($rayPen, 41, 34, 39, 32)
$rayPen.Dispose()

$knobBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 255, 255, 255))
$graphics.FillEllipse($knobBrush, 35, 40, 10, 10)
$knobBrush.Dispose()

$graphics.Dispose()

$handle = $bitmap.GetHicon()
try {
    $icon = [System.Drawing.Icon]::FromHandle($handle)
    $stream = New-Object System.IO.FileStream $iconPath, ([System.IO.FileMode]::Create), ([System.IO.FileAccess]::Write)
    try {
        $icon.Save($stream)
    }
    finally {
        $stream.Dispose()
        $icon.Dispose()
    }
}
finally {
    $bitmap.Dispose()
}

Write-Host "Generated simple icon: $iconPath"

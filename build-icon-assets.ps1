param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$assetRoot = Join-Path $root "assets"
$generatedRoot = Join-Path $assetRoot "generated"
$sizes = @(16, 20, 24, 32, 48, 64, 128, 256)
$states = @(
    @{ Name = "Idle"; Prefix = "lumen-tray"; File = "lumen-tray.ico" },
    @{ Name = "Writing"; Prefix = "lumen-tray-writing"; File = "lumen-tray-writing.ico" },
    @{ Name = "Unavailable"; Prefix = "lumen-tray-unavailable"; File = "lumen-tray-unavailable.ico" }
)

Add-Type -AssemblyName System.Drawing
New-Item -ItemType Directory -Path $generatedRoot -Force | Out-Null

function New-RoundedPath {
    param(
        [float]$X,
        [float]$Y,
        [float]$Width,
        [float]$Height,
        [float]$Radius
    )

    $path = New-Object Drawing.Drawing2D.GraphicsPath
    $diameter = [Math]::Max(1, $Radius * 2)
    $path.AddArc($X, $Y, $diameter, $diameter, 180, 90)
    $path.AddArc($X + $Width - $diameter, $Y, $diameter, $diameter, 270, 90)
    $path.AddArc($X + $Width - $diameter, $Y + $Height - $diameter, $diameter, $diameter, 0, 90)
    $path.AddArc($X, $Y + $Height - $diameter, $diameter, $diameter, 90, 90)
    $path.CloseFigure()
    return $path
}

function New-IconFrame {
    param(
        [string]$State,
        [string]$Prefix,
        [int]$Size
    )

    $bitmap = New-Object Drawing.Bitmap(
        $Size,
        $Size,
        [Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [Drawing.Graphics]::FromImage($bitmap)
    try {
        $graphics.Clear([Drawing.Color]::Transparent)
        $graphics.SmoothingMode = [Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $graphics.PixelOffsetMode = [Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $graphics.CompositingQuality = [Drawing.Drawing2D.CompositingQuality]::HighQuality
        $graphics.ScaleTransform($Size / 64.0, $Size / 64.0)

        $muted = $State -eq "Unavailable"
        $outlineColor = if ($muted) {
            [Drawing.Color]::FromArgb(255, 91, 101, 106)
        } else {
            [Drawing.Color]::FromArgb(255, 20, 48, 58)
        }
        $lightColor = if ($muted) {
            [Drawing.Color]::FromArgb(255, 139, 150, 154)
        } else {
            [Drawing.Color]::FromArgb(255, 0, 145, 170)
        }

        $outlinePen = New-Object Drawing.Pen(
            $outlineColor,
            $(if ($Size -le 24) { 5.2 } else { 4.2 }))
        $outlinePen.StartCap = [Drawing.Drawing2D.LineCap]::Round
        $outlinePen.EndCap = [Drawing.Drawing2D.LineCap]::Round
        $lightPen = New-Object Drawing.Pen(
            $lightColor,
            $(if ($Size -le 24) { 4.4 } else { 3.4 }))
        $lightPen.StartCap = [Drawing.Drawing2D.LineCap]::Round
        $lightPen.EndCap = [Drawing.Drawing2D.LineCap]::Round
        $lightBrush = New-Object Drawing.SolidBrush($lightColor)
        $monitor = New-RoundedPath 7 8 50 38 6
        try {
            $graphics.DrawPath($outlinePen, $monitor)
            $graphics.DrawLine($outlinePen, 27, 48, 37, 48)
            $graphics.DrawLine($outlinePen, 32, 47, 32, 54)
            $graphics.DrawLine($outlinePen, 22, 56, 42, 56)
            $graphics.DrawArc($lightPen, 19, 16, 26, 22, 205, 130)
            $graphics.FillEllipse($lightBrush, 28.5, 25, 7, 7)

            if ($State -eq "Writing") {
                $writingPen = New-Object Drawing.Pen(
                    [Drawing.Color]::FromArgb(255, 0, 120, 212),
                    $(if ($Size -le 24) { 4.6 } else { 3.6 }))
                try {
                    $writingPen.StartCap = [Drawing.Drawing2D.LineCap]::Round
                    $writingPen.EndCap = [Drawing.Drawing2D.LineCap]::Round
                    $graphics.DrawArc($writingPen, 40, 4, 17, 17, 205, 245)
                    $graphics.DrawLine($writingPen, 52, 8, 58, 4)
                    $graphics.DrawLine($writingPen, 54, 17, 60, 20)
                    $graphics.FillEllipse($lightBrush, 46, 11, 7, 7)
                }
                finally {
                    $writingPen.Dispose()
                }
            }
            elseif ($State -eq "Unavailable") {
                $breakPen = New-Object Drawing.Pen(
                    [Drawing.Color]::FromArgb(255, 166, 75, 69),
                    $(if ($Size -le 24) { 5.2 } else { 4.0 }))
                try {
                    $breakPen.StartCap = [Drawing.Drawing2D.LineCap]::Round
                    $breakPen.EndCap = [Drawing.Drawing2D.LineCap]::Round
                    $graphics.DrawLine($breakPen, 45, 34, 56, 45)
                    $graphics.DrawLine($breakPen, 56, 34, 45, 45)
                }
                finally {
                    $breakPen.Dispose()
                }
            }
        }
        finally {
            $monitor.Dispose()
            $outlinePen.Dispose()
            $lightPen.Dispose()
            $lightBrush.Dispose()
        }

        $memory = New-Object IO.MemoryStream
        try {
            $bitmap.Save($memory, [Drawing.Imaging.ImageFormat]::Png)
            $pngBytes = $memory.ToArray()
            [IO.File]::WriteAllBytes(
                (Join-Path $generatedRoot ("{0}-{1}.png" -f $Prefix, $Size)),
                $pngBytes)

            $dibStream = New-Object IO.MemoryStream
            $dibWriter = New-Object IO.BinaryWriter($dibStream)
            try {
                $xorSize = $Size * $Size * 4
                $maskStride = [int]([Math]::Floor(($Size + 31) / 32.0)) * 4
                $maskSize = $maskStride * $Size

                $dibWriter.Write([UInt32]40)
                $dibWriter.Write([Int32]$Size)
                $dibWriter.Write([Int32]($Size * 2))
                $dibWriter.Write([UInt16]1)
                $dibWriter.Write([UInt16]32)
                $dibWriter.Write([UInt32]0)
                $dibWriter.Write([UInt32]$xorSize)
                $dibWriter.Write([Int32]0)
                $dibWriter.Write([Int32]0)
                $dibWriter.Write([UInt32]0)
                $dibWriter.Write([UInt32]0)

                for ($y = $Size - 1; $y -ge 0; $y -= 1) {
                    for ($x = 0; $x -lt $Size; $x += 1) {
                        $pixel = $bitmap.GetPixel($x, $y)
                        $dibWriter.Write([byte]$pixel.B)
                        $dibWriter.Write([byte]$pixel.G)
                        $dibWriter.Write([byte]$pixel.R)
                        $dibWriter.Write([byte]$pixel.A)
                    }
                }

                for ($y = $Size - 1; $y -ge 0; $y -= 1) {
                    $maskRow = New-Object byte[] $maskStride
                    for ($x = 0; $x -lt $Size; $x += 1) {
                        if ($bitmap.GetPixel($x, $y).A -eq 0) {
                            $byteIndex = [int][Math]::Floor($x / 8.0)
                            $bit = 7 - ($x % 8)
                            $maskRow[$byteIndex] = $maskRow[$byteIndex] -bor
                                [byte](1 -shl $bit)
                        }
                    }
                    $dibWriter.Write($maskRow)
                }

                $dibWriter.Flush()
                $dibBytes = $dibStream.ToArray()
            }
            finally {
                $dibWriter.Dispose()
                $dibStream.Dispose()
            }

            return [PSCustomObject]@{
                Size = $Size
                Bytes = $dibBytes
            }
        }
        finally {
            $memory.Dispose()
        }
    }
    finally {
        $graphics.Dispose()
        $bitmap.Dispose()
    }
}

function Write-MultiFrameIcon {
    param(
        [string]$Path,
        [object[]]$Frames
    )

    $stream = [IO.File]::Create($Path)
    $writer = New-Object IO.BinaryWriter($stream)
    try {
        $writer.Write([UInt16]0)
        $writer.Write([UInt16]1)
        $writer.Write([UInt16]$Frames.Count)
        $imageOffset = 6 + (16 * $Frames.Count)

        foreach ($frame in $Frames) {
            $dimension = if ($frame.Size -eq 256) { 0 } else { $frame.Size }
            $writer.Write([byte]$dimension)
            $writer.Write([byte]$dimension)
            $writer.Write([byte]0)
            $writer.Write([byte]0)
            $writer.Write([UInt16]1)
            $writer.Write([UInt16]32)
            $writer.Write([UInt32]$frame.Bytes.Length)
            $writer.Write([UInt32]$imageOffset)
            $imageOffset += $frame.Bytes.Length
        }

        foreach ($frame in $Frames) {
            $writer.Write([byte[]]$frame.Bytes)
        }
    }
    finally {
        $writer.Dispose()
        $stream.Dispose()
    }
}

foreach ($state in $states) {
    $frames = @($sizes | ForEach-Object {
        New-IconFrame $state.Name $state.Prefix $_
    })
    Write-MultiFrameIcon `
        (Join-Path $assetRoot $state.File) `
        $frames
}

Write-Host "PASS generated three LumaDeck optical tray states with eight explicit frames each."

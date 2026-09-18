param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$requiredSizes = @(16, 20, 24, 32, 48, 64, 128, 256)
$states = @(
    @{ File = "lumen-tray.ico"; Prefix = "lumen-tray" },
    @{ File = "lumen-tray-writing.ico"; Prefix = "lumen-tray-writing" },
    @{ File = "lumen-tray-unavailable.ico"; Prefix = "lumen-tray-unavailable" }
)
$smallStateHashes = New-Object Collections.Generic.List[string]

Add-Type -AssemblyName System.Drawing
foreach ($state in $states) {
    $iconPath = Join-Path $root ("assets\" + $state.File)
    if (-not (Test-Path -LiteralPath $iconPath -PathType Leaf)) {
        Write-Host "FAIL missing assets\$($state.File)."
        exit 1
    }

    $bytes = [IO.File]::ReadAllBytes($iconPath)
    if ($bytes.Length -lt 6 -or
        [BitConverter]::ToUInt16($bytes, 0) -ne 0 -or
        [BitConverter]::ToUInt16($bytes, 2) -ne 1) {
        Write-Host "FAIL $($state.File) has an invalid ICO header."
        exit 1
    }

    $count = [BitConverter]::ToUInt16($bytes, 4)
    if ($count -ne $requiredSizes.Count) {
        Write-Host "FAIL $($state.File) must have exactly 8 frames."
        exit 1
    }

    $sizes = @()
    for ($index = 0; $index -lt $count; $index += 1) {
        $offset = 6 + ($index * 16)
        if ($offset + 16 -gt $bytes.Length) {
            Write-Host "FAIL $($state.File) has a truncated directory."
            exit 1
        }
        $width = if ($bytes[$offset] -eq 0) { 256 } else { [int]$bytes[$offset] }
        $height = if ($bytes[$offset + 1] -eq 0) { 256 } else { [int]$bytes[$offset + 1] }
        if ($width -ne $height) {
            Write-Host "FAIL $($state.File) contains a non-square frame."
            exit 1
        }
        $payloadLength = [BitConverter]::ToUInt32($bytes, $offset + 8)
        $payloadOffset = [BitConverter]::ToUInt32($bytes, $offset + 12)
        if ($payloadOffset + $payloadLength -gt $bytes.Length -or
            $payloadLength -lt 40) {
            Write-Host "FAIL $($state.File) frame $width has invalid payload bounds."
            exit 1
        }
        if ([BitConverter]::ToUInt32($bytes, $payloadOffset) -ne 40 -or
            [BitConverter]::ToInt32($bytes, $payloadOffset + 4) -ne $width -or
            [BitConverter]::ToInt32($bytes, $payloadOffset + 8) -ne ($height * 2) -or
            [BitConverter]::ToUInt16($bytes, $payloadOffset + 12) -ne 1 -or
            [BitConverter]::ToUInt16($bytes, $payloadOffset + 14) -ne 32) {
            Write-Host "FAIL $($state.File) frame $width is not a standard 32-bit ICO DIB."
            exit 1
        }

        $singleStream = New-Object IO.MemoryStream
        $writer = New-Object IO.BinaryWriter($singleStream)
        try {
            $writer.Write([UInt16]0)
            $writer.Write([UInt16]1)
            $writer.Write([UInt16]1)
            $writer.Write($bytes, $offset, 12)
            $writer.Write([UInt32]22)
            $writer.Write($bytes, $payloadOffset, $payloadLength)
            $writer.Flush()
            $singleStream.Position = 0
            $original = New-Object Drawing.Icon($singleStream, $width, $height)
            $clone = $null
            try {
                if ($original.Handle -eq [IntPtr]::Zero) {
                    Write-Host "FAIL $($state.File) frame $width has no HICON."
                    exit 1
                }
                $clone = $original.Clone()
            }
            finally {
                $original.Dispose()
            }

            try {
                if ($clone.Handle -eq [IntPtr]::Zero) {
                    Write-Host "FAIL $($state.File) frame $width clone lost its HICON."
                    exit 1
                }
                $runtimeBitmap = $clone.ToBitmap()
                try {
                    if ($runtimeBitmap.Width -ne $width -or
                        $runtimeBitmap.Height -ne $height) {
                        Write-Host "FAIL $($state.File) frame $width changed dimensions through System.Drawing."
                        exit 1
                    }
                }
                finally {
                    $runtimeBitmap.Dispose()
                }
            }
            finally {
                $clone.Dispose()
            }
        }
        finally {
            $writer.Dispose()
            $singleStream.Dispose()
        }
        $sizes += $width
    }

    if (@(Compare-Object $requiredSizes ($sizes | Sort-Object)).Count -ne 0) {
        Write-Host "FAIL $($state.File) dimensions are $($sizes -join ', ')."
        exit 1
    }

    $smallHashes = @()
    foreach ($size in $requiredSizes) {
        $pngPath = Join-Path $root (
            "assets\generated\{0}-{1}.png" -f $state.Prefix, $size)
        if (-not (Test-Path -LiteralPath $pngPath -PathType Leaf)) {
            Write-Host "FAIL missing generated icon frame $pngPath."
            exit 1
        }

        $bitmap = New-Object Drawing.Bitmap($pngPath)
        try {
            if ($bitmap.Width -ne $size -or $bitmap.Height -ne $size) {
                Write-Host "FAIL $pngPath has incorrect dimensions."
                exit 1
            }
            if ($bitmap.GetPixel(0, 0).A -ne 0 -or
                $bitmap.GetPixel($size - 1, 0).A -ne 0 -or
                $bitmap.GetPixel(0, $size - 1).A -ne 0 -or
                $bitmap.GetPixel($size - 1, $size - 1).A -ne 0) {
                Write-Host "FAIL $pngPath must keep transparent corners."
                exit 1
            }

            $visible = 0
            $partial = 0
            for ($y = 0; $y -lt $size; $y += 1) {
                for ($x = 0; $x -lt $size; $x += 1) {
                    $alpha = $bitmap.GetPixel($x, $y).A
                    if ($alpha -gt 0) { $visible += 1 }
                    if ($alpha -gt 0 -and $alpha -lt 255) { $partial += 1 }
                }
            }
            if ($visible -lt [Math]::Max(12, [int]($size * $size * 0.08)) -or
                $visible -gt [int]($size * $size * 0.82) -or
                $partial -eq 0) {
                Write-Host "FAIL $pngPath must be nonblank, antialiased, and not a filled square."
                exit 1
            }
        }
        finally {
            $bitmap.Dispose()
        }

        if ($size -le 24) {
            $smallHashes += (Get-FileHash -LiteralPath $pngPath -Algorithm SHA256).Hash
        }
    }
    $smallStateHashes.Add($smallHashes -join "|")
}

if (@($smallStateHashes | Select-Object -Unique).Count -ne 3) {
    Write-Host "FAIL idle, writing, and unavailable must differ at small sizes."
    exit 1
}

$idle16 = New-Object Drawing.Bitmap(
    (Join-Path $root "assets\generated\lumen-tray-16.png"))
$writing16 = New-Object Drawing.Bitmap(
    (Join-Path $root "assets\generated\lumen-tray-writing-16.png"))
try {
    $different = 0
    $points = New-Object Collections.Generic.List[Drawing.Point]
    for ($y = 0; $y -lt 16; $y += 1) {
        for ($x = 0; $x -lt 16; $x += 1) {
            if ($idle16.GetPixel($x, $y).ToArgb() -ne
                $writing16.GetPixel($x, $y).ToArgb()) {
                $different += 1
                $points.Add((New-Object Drawing.Point($x, $y)))
            }
        }
    }
    $width = ($points | Measure-Object X -Maximum -Minimum)
    $height = ($points | Measure-Object Y -Maximum -Minimum)
    if ($different -lt 24 -or
        ($width.Maximum - $width.Minimum + 1) -lt 5 -or
        ($height.Maximum - $height.Minimum + 1) -lt 5) {
        Write-Host "FAIL 16px Writing state lacks a perceptible activity mark."
        exit 1
    }
}
finally {
    $idle16.Dispose()
    $writing16.Dispose()
}

Write-Host "PASS three tray states contain System.Drawing-compatible distinct transparent 16-256px DIB frames."

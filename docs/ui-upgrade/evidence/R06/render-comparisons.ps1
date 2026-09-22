Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
foreach ($language in @('en','zh')) {
    foreach ($theme in @('light','dark')) {
        $sheet = [Drawing.Bitmap]::new(1300,1150)
        $graphics = [Drawing.Graphics]::FromImage($sheet)
        $graphics.Clear([Drawing.Color]::White)
        $font = [Drawing.Font]::new('Segoe UI',12)
        $row = 0
        foreach ($scale in @('100','125','150','200','compact-100')) {
            $name = "page-displays-write-failure-$language-$theme-$scale.png"
            $column = 0
            foreach ($phase in @('before','after')) {
                $source = [Drawing.Image]::FromFile((Join-Path $PSScriptRoot "$phase/$name"))
                $factor = if ($scale -eq 'compact-100') { 1.0 } else { [double]$scale/100 }
                $x = if ($scale -eq 'compact-100') { 60 } else { 158 }
                $target = [Drawing.RectangleF]::new($column*650,$row*230+24,640,206)
                $crop = [Drawing.RectangleF]::new($x*$factor,190*$factor,640*$factor,206*$factor)
                $graphics.DrawImage($source,$target,$crop,[Drawing.GraphicsUnit]::Pixel)
                $graphics.DrawString("$phase $language $theme $scale",$font,[Drawing.Brushes]::Black,$column*650,$row*230)
                $source.Dispose()
                $column++
            }
            $row++
        }
        $sheet.Save((Join-Path $PSScriptRoot "compare-$language-$theme.png"),[Drawing.Imaging.ImageFormat]::Png)
        $font.Dispose()
        $graphics.Dispose()
        $sheet.Dispose()
    }
}
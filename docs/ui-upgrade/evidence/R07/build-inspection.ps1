param([ValidateSet('before','after')][string]$Phase='before')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$source = Join-Path $PSScriptRoot $Phase
$destination = Join-Path $PSScriptRoot ('inspection-' + $Phase)
New-Item -ItemType Directory -Force $destination | Out-Null
$groups = @(Get-ChildItem $source -Filter '*.png' | Group-Object { $_.Name -replace '-(en|zh)-(light|dark)-.*$', '' } | Sort-Object Name)
$selected = @()
foreach ($group in $groups) {
    $bitmap = New-Object Drawing.Bitmap(1640,1200)
    $graphics = [Drawing.Graphics]::FromImage($bitmap)
    $graphics.Clear([Drawing.Color]::White)
    $font = New-Object Drawing.Font('Segoe UI',12)
    $variants = @('en-light-100','en-dark-125','zh-light-150','zh-dark-200')
    for ($i=0;$i -lt 4;$i++) {
        $name = $group.Name + '-' + $variants[$i] + '.png'
        $path = Join-Path $source $name
        if (-not (Test-Path $path)) { throw "Missing $name" }
        $selected += $name
        $image = [Drawing.Image]::FromFile($path)
        $x = ($i % 2)*820
        $y = [Math]::Floor($i/2)*600
        $graphics.DrawString($name,$font,[Drawing.Brushes]::Black,$x+8,$y+5)
        $ratio = [Math]::Min(820.0/$image.Width,560.0/$image.Height)
        $graphics.DrawImage($image,[int]$x,[int]($y+35),[int]($image.Width*$ratio),[int]($image.Height*$ratio))
        $image.Dispose()
    }
    $bitmap.Save((Join-Path $destination ($group.Name+'.png')),[Drawing.Imaging.ImageFormat]::Png)
    $font.Dispose(); $graphics.Dispose(); $bitmap.Dispose()
}
$selected | Set-Content -Encoding UTF8 (Join-Path $destination 'sources.txt')
Write-Output "PASS $($groups.Count) inspection plates. Reduced previews only; originals retained."

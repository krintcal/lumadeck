param()
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$before = Join-Path $PSScriptRoot 'before'
$after = Join-Path $PSScriptRoot 'after'
$wall = Join-Path $PSScriptRoot 'wall'
$baseline = @{}
foreach ($line in [IO.File]::ReadAllLines((Join-Path $PSScriptRoot 'before.sha256'))) {
    if ($line -notmatch '^([A-Fa-f0-9]{64})\s+(.+)$') { throw 'Invalid baseline manifest' }
    $baseline[$matches[2]] = $matches[1]
}
$files = @(Get-ChildItem $after -Filter '*.png' -File)
foreach ($directory in @($before,$after,$wall)) {
    if (@(Get-ChildItem $directory -Filter '*.png' -File).Count -ne 348) { throw "Wrong image count: $directory" }
}
$compact = @()
foreach ($file in $files) {
    $paths = @((Join-Path $before $file.Name),$file.FullName,(Join-Path $wall $file.Name))
    $hashes = @($paths | ForEach-Object { (Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash })
    if (@($hashes | Select-Object -Unique).Count -ne 1) { throw "Different image bytes: $($file.Name)" }
    if ($baseline.ContainsKey($file.Name) -and $hashes[0] -ne $baseline[$file.Name]) { throw "Baseline provenance mismatch: $($file.Name)" }
    $dimensions = @($paths | ForEach-Object {
        $img = [Drawing.Image]::FromFile($_)
        try { '{0}x{1}' -f $img.Width,$img.Height } finally { $img.Dispose() }
    })
    if (@($dimensions | Select-Object -Unique).Count -ne 1) { throw "Different dimensions: $($file.Name)" }
    if ($file.Name -like '*-compact-100.png' -and $dimensions[0] -ne '700x460') { throw 'Wrong compact size' }
    if (-not $baseline.ContainsKey($file.Name)) {
        $compact += [pscustomobject]@{ file=$file.Name; before=$hashes[0]; after=$hashes[1]; size=$dimensions[0]; changed=$false }
    }
}
if ($compact.Count -ne 4) { throw 'Expected four supplemental compact fixtures' }
$compact | ConvertTo-Json -Depth 4 | Set-Content -Encoding UTF8 (Join-Path $PSScriptRoot 'compact-comparison.json')
$index = [IO.File]::ReadAllText((Join-Path $wall 'wall.md'))
foreach ($file in $files) {
    if (-not $index.Contains(']('+$file.Name+')')) { throw "Missing wall link: $($file.Name)" }
}
Write-Output 'PASS 348 before/after/wall image triples: identical SHA256 and dimensions; 344 baseline provenance hashes; 4 supplemental compact pairs; all wall links present.'

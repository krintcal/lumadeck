Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
function Read-Manifest([string]$Path) {
    $map = @{}
    foreach ($line in Get-Content $Path) {
        if ($line -notmatch '^([A-Fa-f0-9]{64})  (.+)$') { throw "Malformed manifest line: $line" }
        if ($map.ContainsKey($Matches[2])) { throw "Duplicate file: $($Matches[2])" }
        $map[$Matches[2]] = $Matches[1]
    }
    return $map
}
$before = Read-Manifest (Join-Path $PSScriptRoot 'before/static-matrix.sha256')
$after = Read-Manifest (Join-Path $PSScriptRoot 'after/static-matrix.sha256')
if ($before.Count -ne 344 -or $after.Count -ne 344) { throw 'Expected 344 cases on each side' }
$changed = @()
foreach ($name in $before.Keys | Sort-Object) {
    if (-not $after.ContainsKey($name)) { throw "Missing after file: $name" }
    if ($before[$name] -ne $after[$name]) { $changed += $name }
}
$changed | Set-Content -Encoding UTF8 (Join-Path $PSScriptRoot 'changed-files.txt')
if (@($changed | Where-Object { $_ -notlike 'page-displays-write-failure-*' }).Count -ne 0) { throw 'Unexpected change outside display write-failure state' }
Write-Output "PASS filename-paired SHA256 comparison: 344 pairs, $($changed.Count) changed, $(344-$changed.Count) unchanged, no missing or added cases."
$changed
Add-Type -AssemblyName System.Drawing
$images = @(Get-ChildItem (Join-Path $PSScriptRoot 'before') -Filter 'page-displays-write-failure-*.png')
if ($images.Count -ne 20) { throw 'Expected 20 before/after evidence pairs' }
foreach ($file in $images) {
    $a = [Drawing.Image]::FromFile($file.FullName)
    $b = [Drawing.Image]::FromFile((Join-Path $PSScriptRoot "after/$($file.Name)"))
    try { if ($a.Width -ne $b.Width -or $a.Height -ne $b.Height) { throw "Dimension mismatch: $($file.Name)" } }
    finally { $a.Dispose(); $b.Dispose() }
}
Write-Output 'PASS 20 evidence pairs have identical pixel dimensions.'
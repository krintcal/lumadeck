param([Parameter(Mandatory=$true)][ValidateSet('before','after')][string]$Phase)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '../../../..')).Path
$matrix = Join-Path $root 'runtime/diagnostics/static-matrix'
$destination = Join-Path $PSScriptRoot $Phase
New-Item -ItemType Directory -Force $destination | Out-Null
$images = @(Get-ChildItem -LiteralPath $matrix -Filter '*.png' -File)
if ($images.Count -ne 344) { throw 'Expected complete 344-image matrix.' }
$images | Copy-Item -Destination $destination
Copy-Item -LiteralPath (Join-Path $matrix 'static-matrix.sha256') -Destination (Join-Path $PSScriptRoot ($Phase + '.sha256'))
function Read-Manifest($path) {
    $map = @{}
    foreach ($line in [IO.File]::ReadAllLines($path)) {
        if ($line -notmatch '^([A-Fa-f0-9]{64})\s+\*?(.+)$') { throw "Invalid manifest line: $line" }
        if ($map.ContainsKey($matches[2])) { throw 'Duplicate filename' }
        $map[$matches[2]] = $matches[1]
    }
    return $map
}
$current = Read-Manifest (Join-Path $PSScriptRoot ($Phase + '.sha256'))
foreach ($name in $current.Keys) {
    if ((Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $destination $name)).Hash -ne $current[$name]) { throw "Hash mismatch: $name" }
}
if ($Phase -eq 'after') {
    $before = Read-Manifest (Join-Path $PSScriptRoot 'before.sha256')
    # R06's original compact helper removed all compact PNGs from the archive.
    # Recover only byte-identical files proven by the independently captured baseline manifest.
    $recovered = @()
    foreach ($name in $before.Keys) {
        $baselinePath = Join-Path (Join-Path $PSScriptRoot 'before') $name
        if (-not (Test-Path -LiteralPath $baselinePath)) {
            if ($name -notlike '*-compact-100.png' -or $current[$name] -ne $before[$name]) { throw "Cannot recover baseline image: $name" }
            Copy-Item -LiteralPath (Join-Path $destination $name) -Destination $baselinePath
            $recovered += $name
        }
        if ((Get-FileHash -Algorithm SHA256 -LiteralPath $baselinePath).Hash -ne $before[$name]) { throw "Baseline hash mismatch: $name" }
    }
    $recovered | Sort-Object | Set-Content -Encoding UTF8 (Join-Path $PSScriptRoot 'baseline-archive-recovered.txt')
    $changed = @($before.Keys | Where-Object { $current.ContainsKey($_) -and $before[$_] -ne $current[$_] } | Sort-Object)
    $missing = @($before.Keys | Where-Object { -not $current.ContainsKey($_) })
    $added = @($current.Keys | Where-Object { -not $before.ContainsKey($_) })
    [ordered]@{ before=$before.Count; after=$current.Count; paired=$before.Count-$missing.Count; unchanged=$before.Count-$missing.Count-$changed.Count; changed=$changed; missing=$missing; added=$added } | ConvertTo-Json -Depth 4 | Set-Content -Encoding UTF8 (Join-Path $PSScriptRoot 'comparison.json')
    if ($before.Count -ne 344 -or $current.Count -ne 344 -or $missing.Count -or $added.Count) { throw 'Incomplete pairing' }
    Write-Output "PASS 344 filename pairs; changed=$($changed.Count)."
}
Write-Output "PASS $Phase archive: 344 original PNGs verified against SHA256."

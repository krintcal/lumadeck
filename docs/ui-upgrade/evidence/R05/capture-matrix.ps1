param([ValidateSet('before','after')][string]$Phase)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$matrix = Join-Path $PSScriptRoot '../../../../runtime/diagnostics/static-matrix'
$destination = Join-Path $PSScriptRoot $Phase
New-Item -ItemType Directory -Force $destination | Out-Null
Copy-Item -LiteralPath (Join-Path $matrix 'static-matrix.sha256') -Destination (Join-Path $PSScriptRoot ($Phase + '.sha256'))
foreach ($surface in @('flyout-normal','page-settings-default','page-displays-ready','page-displays-write-failure')) {
    foreach ($theme in @('light','dark')) {
        Copy-Item -LiteralPath (Join-Path $matrix ($surface + '-en-' + $theme + '-100.png')) -Destination $destination
    }
}
if ($Phase -eq 'after') {
    function Read-Manifest($path) {
        $map = @{}
        foreach ($line in [IO.File]::ReadAllLines($path)) {
            if ($line -match '^([A-Fa-f0-9]{64})\s+\*?(.+)$') { $map[$matches[2]] = $matches[1] }
            else { throw "Invalid manifest line: $line" }
        }
        return $map
    }
    $before = Read-Manifest (Join-Path $PSScriptRoot 'before.sha256')
    $after = Read-Manifest (Join-Path $PSScriptRoot 'after.sha256')
    $changed = @($before.Keys | Where-Object { $after.ContainsKey($_) -and $before[$_] -ne $after[$_] } | Sort-Object)
    $missing = @($before.Keys | Where-Object { -not $after.ContainsKey($_) })
    $added = @($after.Keys | Where-Object { -not $before.ContainsKey($_) })
    $result = [ordered]@{ before=$before.Count; after=$after.Count; paired=$before.Count-$missing.Count; unchanged=$before.Count-$missing.Count-$changed.Count; changed=$changed; missing=$missing; added=$added }
    $result | ConvertTo-Json -Depth 4 | Set-Content -Encoding UTF8 (Join-Path $PSScriptRoot 'comparison.json')
    if ($before.Count -ne 344 -or $after.Count -ne 344 -or $missing.Count -or $added.Count -or $changed.Count) { throw 'Expected 344 identical filename-paired cases.' }
    Write-Host 'PASS 344 filename-paired SHA256 cases; 0 changed, 0 missing, 0 added.'
}

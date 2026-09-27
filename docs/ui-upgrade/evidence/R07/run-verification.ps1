param()
$ErrorActionPreference = 'Continue'
$root = (Resolve-Path (Join-Path $PSScriptRoot '../../../..')).Path
$logRoot = Join-Path $PSScriptRoot 'run-20260927'
New-Item -ItemType Directory -Force $logRoot | Out-Null
$results = @()
foreach ($script in @(Get-ChildItem -LiteralPath $root -Filter 'verify-*.ps1' -File | Sort-Object Name) + @(Get-Item (Join-Path $root 'smoke-test.ps1'))) {
    $started = Get-Date
    $log = Join-Path $logRoot ($script.BaseName + '.log')
    & powershell -NoProfile -ExecutionPolicy Bypass -File $script.FullName *> $log
    $code = $LASTEXITCODE
    $status = if ($code -ne 0) { 'FAIL' } elseif ($script.Name -eq 'verify-visual-regression.ps1') { 'SKIP' } else { 'PASS' }
    $results += [pscustomobject]@{ script=$script.Name; status=$status; exitCode=$code; started=$started.ToString('o'); seconds=[math]::Round(((Get-Date)-$started).TotalSeconds,2); log=('run-20260927/' + $script.BaseName + '.log') }
    $results | ConvertTo-Json -Depth 4 | Set-Content -Encoding UTF8 (Join-Path $PSScriptRoot 'verification-results.json')
    Write-Output "$status $($script.Name) exit=$code"
}

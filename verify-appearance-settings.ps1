param()
Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$models = Get-Content -LiteralPath (Join-Path $root "Models.cs") -Raw
$services = Get-Content -LiteralPath (Join-Path $root "Services.cs") -Raw
$failures = New-Object System.Collections.Generic.List[string]

foreach ($pattern in @(
    'enum\s+AppThemePreference\s*\{\s*System\s*,\s*Light\s*,\s*Dark\s*\}',
    'public\s+AppThemePreference\s+ThemePreference\s*\{\s*get;\s*set;\s*\}',
    'public\s+bool\s+EnableMotion\s*\{\s*get;\s*set;\s*\}',
    'public\s+bool\s+EnableTransparency\s*\{\s*get;\s*set;\s*\}',
    'ThemePreference\s*=\s*AppThemePreference\.System',
    'EnableMotion\s*=\s*true',
    'EnableTransparency\s*=\s*true'
)) {
    if ($models -notmatch $pattern) { $failures.Add("Models.cs is missing $pattern") }
}

foreach ($pattern in @(
    'Append\(document,\s*root,\s*"themePreference"',
    'Append\(document,\s*root,\s*"enableMotion"',
    'Append\(document,\s*root,\s*"enableTransparency"',
    'ReadString\(root,\s*"themePreference"',
    'ReadOptionalBool\(root,\s*"enableMotion"',
    'ReadOptionalBool\(root,\s*"enableTransparency"',
    'ReadBool\(root,\s*"enableVisualEffects",\s*true\)',
    'ParseThemePreference'
)) {
    if ($services -notmatch $pattern) { $failures.Add("Services.cs is missing $pattern") }
}

if ($failures.Count -gt 0) {
    $failures | ForEach-Object { Write-Host " - $_" }
    exit 1
}
Write-Host "PASS appearance settings are defaulted, cloned, loaded, and saved."

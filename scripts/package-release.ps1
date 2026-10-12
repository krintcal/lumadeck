[CmdletBinding()]
param(
    [ValidatePattern('^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$')]
    [string]$Version = '1.0.0',
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[A-Fa-f0-9]{64}$')]
    [string]$ExpectedExecutableSha256,
    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$exe = Join-Path $root 'artifacts\Release\LumaDeck.exe'
if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) {
    throw 'Verified artifacts\Release\LumaDeck.exe is required. Run verify-release.ps1 first.'
}
$actualHash = (Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash
if ($actualHash -ne $ExpectedExecutableSha256) {
    throw 'Executable SHA256 differs from the verified release record. Re-run the release gates.'
}
$assemblyVersion = [Reflection.AssemblyName]::GetAssemblyName($exe).Version.ToString()
$fileVersion = (Get-Item -LiteralPath $exe).VersionInfo
if ($assemblyVersion -ne ($Version + '.0') -or
    $fileVersion.FileVersion -ne ($Version + '.0') -or
    $fileVersion.ProductVersion -ne $Version) {
    throw 'Package version must match assembly, file, and informational versions.'
}
$changelog = Get-Content -LiteralPath (Join-Path $root 'CHANGELOG.md') -Encoding UTF8 -Raw
if ($changelog -notmatch ('(?m)^## \[' + [regex]::Escape($Version) + '\] - \d{4}-\d{2}-\d{2}\r?$')) {
    throw 'CHANGELOG must contain a dated entry for the package version.'
}

# Explicit payload: no settings, logs, diagnostics, probes, or build intermediates.
$payload = @(
    @{ Source = 'artifacts\Release\LumaDeck.exe'; Entry = 'LumaDeck.exe' },
    @{ Source = 'artifacts\Release\LumaDeck.pdb'; Entry = 'LumaDeck.pdb' },
    @{ Source = 'LICENSE'; Entry = 'LICENSE' },
    @{ Source = 'CHANGELOG.md'; Entry = 'CHANGELOG.md' },
    @{ Source = 'README.md'; Entry = 'README.md' },
    @{ Source = 'SUPPORT.md'; Entry = 'SUPPORT.md' },
    @{ Source = 'SECURITY.md'; Entry = 'SECURITY.md' },
    @{ Source = 'docs\BUILD.md'; Entry = 'docs/BUILD.md' },
    @{ Source = 'docs\RELEASE.md'; Entry = 'docs/RELEASE.md' },
    @{ Source = 'docs\VERSIONING.md'; Entry = 'docs/VERSIONING.md' },
    @{ Source = 'diagnose-lumadeck.ps1'; Entry = 'diagnose-lumadeck.ps1' },
    @{ Source = 'MonitorControl.psm1'; Entry = 'MonitorControl.psm1' }
)
$assets = @(Get-ChildItem -LiteralPath (Join-Path $root 'assets') -File -Recurse | Sort-Object FullName)
if ($assets.Count -eq 0) { throw 'Release assets are missing.' }
foreach ($asset in $assets) {
    $relative = $asset.FullName.Substring($root.Length + 1)
    $payload += @{ Source = $relative; Entry = $relative.Replace('\', '/') }
}
foreach ($item in $payload) {
    if (-not (Test-Path -LiteralPath (Join-Path $root $item.Source) -PathType Leaf)) {
        throw ('Required payload file is missing: ' + $item.Source)
    }
}

$output = Join-Path $root 'artifacts\release'
New-Item -ItemType Directory -Path $output -Force | Out-Null
$zipName = 'lumadeck-' + $Version + '.zip'
$zipPath = Join-Path $output $zipName
$hashPath = $zipPath + '.sha256'
if (-not $Force -and ((Test-Path -LiteralPath $zipPath) -or (Test-Path -LiteralPath $hashPath))) {
    throw 'Package already exists. Use -Force only for an unpublished local candidate.'
}
$tempZip = Join-Path $output ([Guid]::NewGuid().ToString('N') + '.zip')
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
try {
    $archive = [IO.Compression.ZipFile]::Open($tempZip, [IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($item in $payload) {
            [IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                $archive, (Join-Path $root $item.Source), $item.Entry,
                [IO.Compression.CompressionLevel]::Optimal) | Out-Null
        }
    }
    finally { $archive.Dispose() }
    Move-Item -LiteralPath $tempZip -Destination $zipPath -Force:$Force
    $zipHash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash
    [IO.File]::WriteAllText($hashPath, ($zipHash + '  ' + $zipName + "`r`n"), [Text.Encoding]::ASCII)
    Write-Host ('PASS package: ' + $zipPath + ' (' + (Get-Item -LiteralPath $zipPath).Length + ' bytes)')
    Write-Host ('SHA256 ' + $zipHash)
    Write-Host ('Checksum: ' + $hashPath)
}
finally {
    if (Test-Path -LiteralPath $tempZip) { Remove-Item -LiteralPath $tempZip -Force }
}

param()
$ErrorActionPreference = 'Stop'
$wall = Join-Path $PSScriptRoot 'wall'
New-Item -ItemType Directory -Force $wall | Out-Null
$files = @(Get-ChildItem (Join-Path $PSScriptRoot 'after') -Filter '*.png' -File | Sort-Object Name)
if ($files.Count -ne 348) { throw 'Expected 344 matrix images plus 4 compact recovery images.' }
$files | Copy-Item -Destination $wall
$lines = @('# R07 静态截图墙', '', '来源：本轮重新执行的生产控件离屏渲染。344 例主矩阵 + 4 例 700×460 失败恢复补充，共 348 张原尺寸 PNG。', '', '100/125/150/200 是 RenderTargetBitmap 缩放档位；不是物理显示器跨屏测试。compact-100 是 700×460 DIP，其余页面为 820×560 DIP；托盘保留各自既有尺寸。', '', '[终局报告](../../../rounds/R07-report.md) · [SHA256 配对](../comparison.json) · [前后证据](../before/) · [后测原图](../after/)', '')
foreach ($group in @($files | Group-Object { $_.Name -replace '-(en|zh)-(light|dark)-.*$', '' } | Sort-Object Name)) {
    $lines += ('## ' + $group.Name)
    $lines += @('', '| 档位 | en light | en dark | zh light | zh dark |', '|---|---|---|---|---|')
    foreach ($scale in @('100','125','150','200','compact-100')) {
        $cells = @($scale)
        $present = $false
        foreach ($variant in @('en-light','en-dark','zh-light','zh-dark')) {
            $name = $group.Name + '-' + $variant + '-' + $scale + '.png'
            if (Test-Path -LiteralPath (Join-Path $wall $name)) {
                $cells += ('[![' + $name + '](' + $name + ')](' + $name + ')')
                $present = $true
            } else { $cells += '—' }
        }
        if ($present) { $lines += '| ' + ($cells -join ' | ') + ' |' }
    }
    $lines += ''
}
[IO.File]::WriteAllLines((Join-Path $wall 'wall.md'), $lines, (New-Object Text.UTF8Encoding($false)))
$hashes = $files | ForEach-Object { (Get-FileHash (Join-Path $wall $_.Name) -Algorithm SHA256).Hash + '  ' + $_.Name }
[IO.File]::WriteAllLines((Join-Path $PSScriptRoot 'wall.sha256'), $hashes, (New-Object Text.UTF8Encoding($false)))
Write-Output "PASS wall: $($files.Count) original images, $(@($files | Group-Object { $_.Name -replace '-(en|zh)-(light|dark)-.*$', '' }).Count) surface/state groups."

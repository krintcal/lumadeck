# 发布流程

本轮交付的是可验证的项目外壳和便携 ZIP 候选包。CI 和默认门禁通过不等于完成 GUI 与真实硬件验收；仅在下面三个门禁依次通过并留下记录后，才分发正式版本。

## 1. 准备与构建

核对 [VERSIONING](VERSIONING.md) 中的程序集字段、CHANGELOG 版本和日期，确认只包含本轮授权的源代码变更。在用户可写目录构建；先处理未保存编辑，再执行：

```powershell
Stop-Process -Name LumaDeck -ErrorAction SilentlyContinue
cmd /c build-exe.cmd
if ($LASTEXITCODE -ne 0) { throw 'Build failed' }
```

工具链、另一条构建路径和产物清单见 [BUILD](BUILD.md)。不要并行运行会编译或加载同一个 exe 的脚本。

## 2. 按顺序通过门禁

1. 默认门禁：`powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-release.ps1`。它会重新编译根目录 exe，并通过系统 MSBuild 生成 `artifacts/Release`；要检查退出码 0 和 `PASS release verification completed.`，保留完整输出。它将设置隔离到临时目录，并核对真实设置未变化。
2. 交互 GUI：在操作者允许显示测试窗口时运行 `powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-release.ps1 -InteractiveGui`。该模式还检查真实托盘/窗口、关闭、亮暗截图及交互冒烟。保留截图、日志、窗口尺寸和缩放信息。
3. 真实硬件：操作者明确同意临时鼠标控制及亮度/对比度改变后，运行 `powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-real-hardware-acceptance.ps1 -AllowPointerControl`。现有脚本要求恰好一个可控显示器，并在 finally 中恢复原值。多屏或不匹配的拓扑必须另外记录人工验收，不能把脚本不适用写成通过。

任何命令非零退出即停止发布，保留失败输出。缺少交互环境、硬件、授权或适配拓扑时记录“未验收”，不打正式发布 tag。不得修改既有 verify 脚本或降低断言来通过门禁。

门禁之后串行运行 `powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-static-ui-render.ps1`。逐条对照 `runtime/diagnostics/static-matrix/static-matrix.sha256` 和 PNG 的 `Get-FileHash -Algorithm SHA256`，确认清单覆盖全部 PNG。CI 已包含这一核对；静态渲染不替代交互或硬件验收。

## 3. 冻结产物并打包

所有验收结束后记录 `artifacts/Release/LumaDeck.exe` 的哈希，并保证此后不重新编译或更换文件。打包脚本本身不会运行验收；它核对你提供的已验收 exe 哈希、版本元数据和 CHANGELOG，并严格按清单归档：

```powershell
$verifiedHash = (Get-FileHash -LiteralPath .\artifacts\Release\LumaDeck.exe -Algorithm SHA256).Hash
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\package-release.ps1 -Version 1.0.0 -ExpectedExecutableSha256 $verifiedHash
if ($LASTEXITCODE -ne 0) { throw 'Packaging failed' }
Get-FileHash -LiteralPath .\artifacts\release\lumadeck-1.0.0.zip -Algorithm SHA256
Get-Content -LiteralPath .\artifacts\release\lumadeck-1.0.0.zip.sha256
```

两处 ZIP 哈希必须一致；解压后核对 exe 与验收记录一致，并执行 `--version`、`--self-check` 验证包内程序。包包含 exe、PDB、全部 assets、LICENSE、CHANGELOG、README、SUPPORT、SECURITY、BUILD、RELEASE、VERSIONING 和既有 diagnose-lumadeck.ps1 及其依赖 MonitorControl.psm1；排除 runtime、个人设置、日志、诊断、探针和其他构建中间文件。

输出为 `artifacts/release/lumadeck-<version>.zip` 与同目录 `<zip文件名>.sha256`。已有文件时默认拒绝覆盖；`-Force` 只用于尚未发布的本地候选包。脚本依赖 Windows PowerShell 5.1 和系统 ZIP API，不给应用引入依赖。整个解压目录应置于用户可写位置，运行时首次建立 runtime。

## 4. 记录与发布

每次发布记录至少包含：

| 记录项 | 必须写下的内容 |
| --- | --- |
| 源码与版本 | commit 完整 hash、tag、三个程序集字段、CHANGELOG 版本与日期 |
| Windows | 版本、OS build、进程架构、实际 .NET/PowerShell 版本 |
| 显示拓扑 | 内外屏数量、型号、分辨率、主屏、每屏缩放、接口/扩展坞、是否远程 |
| 验收 | 三个门禁的命令、退出码、日志/截图、静态清单哈希、人工验收范围 |
| 产物 | exe/PDB/ZIP 的文件名、字节数、SHA256 和 ZIP 清单 |
| 签名 | Authenticode 检查的实际状态、若签名则签名者/时间戳；未签名明确写 NotSigned |
| 已知问题 | 限制、未验收配置、风险、支持与安全上报渠道是否可用 |

当前没有代码签名，不应宣称“已签名”。如后续增加签名，签名会改变字节；最终签名产物应重新完成必要验证、哈希和打包，不沿用签名前记录。确认记录与工作区一致后创建 annotated tag，再按已授权的分发渠道发布。打包脚本不创建 tag，不上传或发布。本地 R01 试包也不自动成为正式发布。

## 失败与回滚

失败时停止分发、保存证据，区分环境问题、既有脚本问题和产品问题；限定后续修复轮的范围，重新走门禁。Windows CI 使用 `windows-latest`，环境会变化；日志明确记录失败步骤，不能把其未通过等同于本地通过。CI 显式跳过交互 GUI 和真实硬件。

已分发版本出现问题时暂停该包入口，恢复上一份已验收且校验和匹配的完整便携包。先退出运行中的 LumaDeck，并备份 `runtime/settings`；保留故障版本日志与诊断，勿覆盖用户设置。跨版本设置兼容性未经验证时，不应直接把新设置交给旧程序，先用备份在隔离目录验证恢复。不要覆盖旧正式版本包或移动旧 tag；修复版本增加 PATCH。首个版本没有既有正式包可回滚时，停止分发并保留设置，等待修复版本。

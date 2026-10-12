# 贡献说明

开始前必须阅读并遵守 [AGENTS.md](AGENTS.md)。用户当次指令和专门任务书明确规定的范围优先；其他情况下不得绕过仓库硬约束。

## 构建与验证

在 Windows、PowerShell 5.1 环境下，从仓库根目录执行：

```powershell
Stop-Process -Name LumaDeck -ErrorAction SilentlyContinue
cmd /c build-exe.cmd
if ($LASTEXITCODE -ne 0) { throw 'Build failed' }
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-release.ps1
if ($LASTEXITCODE -ne 0) { throw 'Release verification failed' }
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-static-ui-render.ps1
if ($LASTEXITCODE -ne 0) { throw 'Static render failed' }
```

构建路径和输出见 [BUILD](docs/BUILD.md)，完整发布验收见 [RELEASE](docs/RELEASE.md)。上述验证须串行执行：静态渲染会加载生产 exe，不能同时重建它。交互验证需显式使用 `-InteractiveGui`；真实硬件脚本会移动鼠标和改变亮度/对比度，须获得操作者明确授权。

## 硬约束

- C# 5 / .NET Framework 4.0 / x64；禁止字符串插值、`nameof`、表达式体成员、`out var`、模式匹配、元组、局部函数和 `??=`。
- 所有 UI 在 C# 中构建，不新增 `.xaml` 或资源字典；保留 Theme.cs 既有的 `XamlReader.Parse` 模板机制。
- 不引入第三方依赖或 NuGet，不改成 SDK-style，不擅改构建方式。
- UI 工作不改变 MonitorServices、MonitorCommandScheduler、MonitorDiscoveryCoordinator、MccsCapabilitiesParser、MonitorSnapshotService 的硬件控制语义、调用时机、节流、超时和重试策略。
- 不顺手重构、重排或改公共名称，不改 `.gitignore`，不加 TODO 占位。
- 新增 PowerShell 脚本使用 ASCII 字面量，兼容中文宿主机的 PowerShell 5.1。

## 一轮一个 commit

每轮只处理一个表面或一组强相关文件，并只创建一个 commit。UI 默认信息格式为 `ui: <范围> - <做了什么>`；项目完整性等专门任务按任务书指定格式提交。本轮指定为 `docs: R01 - project shell (license, changelog, CI, release docs)`。

UI 改动必须按本仓库 impeccable 流程先给分级证据，再改；构建通过、相关 verify 通过并提供同尺寸亮/暗前后截图。报告通常写到 `docs/ui-upgrade/rounds`，专门任务书指定的报告位置优先。记录命令、结果、证据、遗留、风险和提交标识，不能通过削弱验证掩盖失败。

# R02 任务书 · 令牌与共享模板（Theme.cs）

**给 Codex（GPT-6 Astra / 轻度）**｜R01 的 O1 对策轮｜**只动 `Theme.cs` 与令牌文档**

## 本轮唯一目标

把 R01 的 F02/F03/F04/F07 收口，**不碰任何页面文件**（`DisplaysPage.cs` 留给 R06，`TrayFlyout.cs`/`SegmentedBrightnessRail.cs` 留给 R03）。

| 编号 | 问题（证据见 `docs/ui-upgrade/rounds/R01-audit.md`） | 本轮要做的 |
|---|---|---|
| F02 | 共享按钮模板未兑现调用端 `Padding`（`Theme.cs:1648-1659` 的 Border/ContentPresenter 未绑 Padding；`AboutPage.cs:264` 设了 14 却没用上） | 让共享模板**兑现** Padding；靠模板修正，**不要**去改各处硬编码宽度 |
| F03 | 亮暗共用同一个 `#C42B1C`，暗色小字对比度 3.09:1 / 2.56:1（<4.5:1） | 新增**明/暗各自的错误文字语义令牌**（不是替换既有 error 常量），按 4.5:1 目标定值；保留文字/图标不只靠颜色 |
| F04 | `Theme.cs` 与 `.impeccable/design.json` 的中性色、圆角分叉（`:176/:188/:192/:278` vs json 的 `#F3F3F3/#1A1A1A/#202020/8`） | **以代码与 `DESIGN.md` 主文档为准**（`#F4F6F7/#171A1C/#171A1C`、6/8/12）同步 sidecar 元数据；**不要**为迁就旧 sidecar 改代码 |
| F07 | 间距尺度存在未说明例外（`Theme.cs:359/425/453/488` 的 10/14/3/10） | 保持数值，给确有必要的例外**命名**并加注释说明用途；**不做**无差别替换 |

## 必须先做

1. `.agents\skills\impeccable\scripts\impeccable.cmd context`
2. **编辑前必读** `.agents/skills/impeccable/reference/craft-floor.md`（v4 要求），并读 `reference/polish.md`
3. 读 `docs/ui-upgrade/rounds/R01-audit.md` 的"问题清单"与"设计令牌差异账本"
4. 读 `AGENTS.md`（硬约束）与 `docs/UI-UPGRADE-PLAN.md`

## 硬约束

- C# 5 / .NET Framework 4.0 语法；不加依赖；不新增 .xaml；不改构建方式；不动硬件控制与调度（`Monitor*` 系列零 diff）。
- 动效契约以 `UiMotion.cs` 的 `MotionPolicy` 为准（0/60/80/120/140ms），本轮原则上不新增动效。
- 一轮一 commit：`ui: R02 - theme tokens and shared templates`。

## 验收（缺一不可）

1. `cmd /c build-exe.cmd` 通过（先 `Stop-Process -Name LumaDeck`，编完再启动）。
2. 跑并记录：`verify-static-ui-render.ps1`、`verify-ui-consistency.ps1`、`verify-static-ui-render.ps1` 的配对检查、`smoke-test.ps1`；与主题/令牌相关的其它 `verify-*.ps1` 也跑（把你跑了哪些、结果如何写进报告）。若某项失败，先判断是否本轮引入。
3. 亮/暗同尺寸**前后对照**：从 `runtime/diagnostics/static-matrix/` 取同状态图（按钮相关：`page-about-*`、`page-settings-*`、`flyout-*`），说明变化点；**不要**声称跑了 `-InteractiveGui`。
4. 对比度：给出新错误文字令牌在**实际着色背景**上的计算值（写明公式与背景色），达到 ≥4.5:1。
5. 产出 `docs/ui-upgrade/rounds/R02-report.md`：目标 / 改动文件 / F02-F03-F04-F07 逐条处置（改了 or 为什么不改）/ 跑过的 verify 与结果 / 前后对照图名 / 遗留风险 / commit hash。
6. 更新 `docs/UI-UPGRADE-PLAN.md` 的轮次状态（R02 完成）。

## 禁止

- 改任何页面文件、重命名公共成员、顺手重构、批量替换数值、引入新颜色体系（只在既有体系里补语义角色）。
- 跑需要抢焦点的 `-InteractiveGui` 验证。

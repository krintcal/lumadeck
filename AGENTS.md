# AGENTS.md — LumaDeck 自动化编码约束

> 本文件是 Codex / 任何自动化代理在本仓库工作的**硬约束**。
> **优先级：用户当次指令 > 本文件 > 其他文档。** 与 `PRODUCT.md` / `DESIGN.md` 冲突时，先问用户。

## 项目事实（别猜）

- 原生 **Windows WPF** 托盘工具：调内置屏与外部显示器亮度（DDC/CI + WMI）。
- **纯代码 UI，没有任何 XAML**。所有界面在 C# 里手工构建与绘制。
- 工具链：`csc.exe` 直接编译，**.NET Framework 4.0 / LangVersion 5 / x64**；构建入口是 `build-exe.cmd`（不是 msbuild、不是 SDK-style）。
- 关键文件：`Theme.cs`（令牌/画笔）、`UiMotion.cs`（动效）、`ProductShellWindow.cs`（外壳/导航）、`TrayFlyout.cs` + `SegmentedBrightnessRail.cs`（托盘弹窗）、`DisplaysPage.cs`（显示页，最大）、`SettingsPage.cs`、`AboutPage.cs`、`BackdropService.cs`（材质）、`WindowChromeService.cs`（无边框/拖拽）。
- 既有设计资产：`PRODUCT.md`（Register: product，Platform: windows）、`DESIGN.md`（令牌表）、`.impeccable/design.json`（v2，含色彩与字体元信息）。
- 既有验收资产：约 50 个 `verify-*.ps1`，其中 `verify-visual-regression.ps1`（各表面 × 亮/暗截图，落到 `runtime/diagnostics/visual-*.png`）与 `verify-static-ui-render.ps1`（静态渲染矩阵 + sha256 清单）是视觉回归主力。

## 硬约束（违反即回滚该轮）

1. **保持 C# 5 / .NET 4.0 语法**：不要用字符串插值 `$"..."`、`nameof`、表达式体成员 `=>`、`out var`、模式匹配、元组、局部函数、`??=`。写之前想一下能不能编过，写完必须编一次。
2. **不新增 XAML 文件或资源字典**——`Theme.cs` 里既有的 `XamlReader.Parse` 字符串模板机制**沿用不改**（"零 XAML"指没有 .xaml 文件，不是禁用这套模板）。不引入任何第三方依赖/NuGet、不更换构建方式（不许改造成 SDK-style 工程）。
3. **不动硬件控制语义**：`MonitorServices` / `MonitorCommandScheduler` / `MonitorDiscoveryCoordinator` / `MccsCapabilitiesParser` / `MonitorSnapshotService` 的对外行为、节流与超时策略保持不变；UI 改造不得改变 DDC 调用时机与重试策略。
4. **一轮只做一个表面**（一个文件或一组强相关文件）。**一轮一个 commit**，信息格式 `ui: <范围> - <做了什么>`。做不完就停下报告，不要跨轮蔓延。
5. **每轮必须**：`cmd /c build-exe.cmd` 通过 + 跑通与本轮相关的 `verify-*.ps1` + 产出前后对比截图（同一窗口尺寸、亮/暗各一）。任何一项缺失都算未完成。
6. **视觉方向以既有文档为准**：`PRODUCT.md`（Quiet / precise / reliable；反参考＝功能堆砌的显示器管理器、卡片堆叠的 SaaS 面板、RGB 电竞控制中心；避免过度圆角、装饰性辉光、无意义动画）+ `DESIGN.md` + `.impeccable/design.json`。新颜色/新字体/新圆角必须先进令牌，再使用。
7. **不许"顺手重构"**：不重命名公共类型/成员，不重排文件，不动 `.gitignore`，不加 TODO 占位。发现的问题写进报告，不改。

## 设计流程（必须走）

- 前端风格化统一使用**本仓库已装好的 `impeccable` 技能**（`.agents/skills/impeccable/`，**v4.3.1**，来自 github.com/pbakaus/impeccable）：
  1. 每会话先跑一次 `scripts\impeccable.cmd context`（Windows；其余平台用 `scripts/impeccable context`）。它自带二进制、**不需要 Node**；命令统一是 `scripts\impeccable.cmd <verb>`。
  2. 再读对应 playbook：显式子命令读 `reference/<command>.md`（本项目 native 变体：`audit.native.md`、`adapt.native.md`）；新表面/换视觉世界读 `reference/new-work.md`；命令路由见 `reference/routing.md`。
  3. **任何 UI 编辑前**必须读 `reference/craft-floor.md`（质量底线＋绝对禁令＋检测器抓不到的反模式）；纯规划轮不用读。
  4. `live` 相关（`live-setup.md`、浏览器注入）是 **web 专用**，本项目 Platform 是 `windows`，不要用。
  5. 本项目的 register 是 **product**（设计服务于产品，不是营销页）。`PRODUCT.md` 的 `Platform: windows` 是对技能平台词汇的**有意扩展**，任何升级都不得丢失它。
- 每轮先给**证据**（截图 / 度量 / 问题清单，按 P0/P1/P2 分级），再改；改完给**前后对照**。
- 动效契约**以项目现有实现为准，不要另立一套**：时长 = `UiMotion.cs` 的 `MotionPolicy`（连续输入 0 / 按压 60 / 悬停 80 / 状态与弹窗 120 / 页面 140ms；成功停留 1200ms 是展示时长，别当转场档位用）。缓动走 ease-out 家族（QuinticEase/EaseOut），不用回弹/弹性。
- **禁止动画化布局属性**（Width/Height/Margin/Padding/位置重排）；`opacity`/`translate`/`scale`/颜色与背景/阴影与模糊都允许——悬停用 `ColorAnimation` 是既有做法，保留。
- 必须尊重"减少动画"：`SystemParameters.ClientAreaAnimation`、`MenuAnimation`、高对比三者都要看；禁用时直接落到终态（现有实现已如此，别退化）。

## 交付物（每轮都写）

`docs/ui-upgrade/rounds/R<NN>-<主题>.md`，含：目标 / 改动文件 / 证据（before-after 图路径）/ 跑过的 verify 及结果 / 遗留与风险 / commit hash。

## 常用命令

```bat
cmd /c build-exe.cmd                                  :: 构建（必须先停掉正在跑的 LumaDeck.exe，否则 CS0016 写不进去）
powershell -File verify-visual-regression.ps1          :: 各表面亮/暗截图
powershell -File verify-visual-regression.ps1 -InteractiveGui   :: 真实窗口截图
powershell -File verify-static-ui-render.ps1           :: 静态渲染矩阵 + sha256
powershell -File smoke-test.ps1                        :: 冒烟
```

> 构建前请先 `Stop-Process -Name LumaDeck`，构建后再启动；否则输出文件被占用会直接 CS0016 失败。

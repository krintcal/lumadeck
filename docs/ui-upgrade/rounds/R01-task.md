# R01 任务书 · 只读诊断（$impeccable audit · native）

**给 Codex（GPT-6 Astra / 轻度）**｜**本轮禁止修改任何代码**｜目标：产出一份可执行的 UI 问题清单

## 背景

LumaDeck 是原生 Windows WPF 托盘工具（**纯代码 UI，零 XAML**，C# 5 / .NET Framework 4.0，`csc.exe` 编译）。本轮是 UI 升级施工的**第一轮**：只诊断，不改代码。规则见仓库根 `AGENTS.md`，规划见 `docs/UI-UPGRADE-PLAN.md`。

## 必须先做的

1. `.agents\skills\impeccable\scripts\impeccable.cmd context`（v4.3.1，自带二进制、不需要 Node；读 PRODUCT.md / DESIGN.md 的既有约束）。
2. 读 `.agents/skills/impeccable/reference/audit.native.md`（**native 变体**；本项目 Platform 是 `windows`）＋ `reference/routing.md`（命令路由）。本轮只诊断不编辑，**不需要**读 `craft-floor.md`。
3. 读至少一个真实实现文件再下判断：`Theme.cs`、`ProductShellWindow.cs`、`TrayFlyout.cs`、`SegmentedBrightnessRail.cs`、`DisplaysPage.cs`（选读，别全读完）。
4. 看现成的渲染证据，**不要自己启动 GUI**：
   - `runtime/diagnostics/static-matrix/`（236 张：zh/en × 亮/暗 × **100/125/150/200% DPI**）
   - `docs/ui-upgrade/baseline/`（留档的 4 张 + `static-matrix.sha256` 清单）
   - 需要真实窗口截图时**不要自己跑**，写进"待人工执行"清单交给用户。

## 诊断范围（四个表面）

A. 托盘弹窗 `TrayFlyout.cs` + `SegmentedBrightnessRail.cs`
B. 外壳与导航 `ProductShellWindow.cs`
C. 显示页 `DisplaysPage.cs`
D. 设置页 `SettingsPage.cs` / 关于页 `AboutPage.cs`

## 输出要求（写到 `docs/ui-upgrade/rounds/R01-audit.md`）

1. **问题清单**：每条一行，格式
   `[P0|P1|P2] <表面> · <问题> — 证据：<文件:行 或 基线图文件名> — 建议：<命令或做法>`
   - P0 = 功能/可用性受损（截断、遮挡、点不到、闪、卡）；P1 = 明显不专业或不一致；P2 = 打磨项。
   - 证据必须落在**具体文件行**或**具体基线图**上，不接受"感觉有点挤"这类判断。
2. **跨表面一致性问题**（控件形状/圆角/间距/字号/命名/焦点态）。
3. **高 DPI 专项**：对比同一表面 100% 与 150%/200% 的渲染，列出所有截断、挤压、对齐漂移、模糊。
4. **设计令牌缺口**：`Theme.cs` 的硬编码值 vs `DESIGN.md` / `.impeccable/design.json` 的差异清单（只列，不改）。
5. **动效现状盘点**：`UiMotion.cs` 现在有什么、缺什么、是否尊重系统"减少动画"（`SystemParameters.ClientAreaAnimation`）。
6. **后续轮次建议**：把清单映射成 R02–R06 的范围，指出哪些必须在动 `DisplaysPage.cs` 之前完成。
7. **待人工执行清单**：需要真实窗口截图 / 独占全屏 / 多显示器 / 特定 DPI 的验证项。

## 禁止事项

- 不改任何 `.cs`；不新建 XAML；不加依赖；不动构建脚本；不整理/重命名既有代码。
- 不要跑需要抢焦点的 GUI 脚本（`verify-visual-regression.ps1 -InteractiveGui`）。
- 不要顺手修问题——发现问题写进清单，改动留给后续轮次。

## 完成后

- 只产出 `docs/ui-upgrade/rounds/R01-audit.md` 一个文件。
- commit：`ui: R01 - native audit report (read-only)`
- 汇报：P0/P1 各几条、最该先动的三个点、以及有没有需要用户拍板的取舍。

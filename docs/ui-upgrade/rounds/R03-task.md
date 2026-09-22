# R03 任务书 · 托盘弹窗与亮度轨道（layout）

**给 Codex（GPT-6 Astra / 轻度）**｜按施工计划的 R03｜**只动 `TrayFlyout.cs` + `SegmentedBrightnessRail.cs`**

## 本轮唯一目标

按 impeccable 的 **layout** 流程审视托盘弹窗（`TrayFlyout.cs`）与亮度轨道（`SegmentedBrightnessRail.cs`），**先出证据、再改**：

1. 给出这两个表面的**度量与问题清单（P0/P1/P2)**（间距、对齐、层级、可读性、窄宽度表现）。
2. 只修**证据支撑**的问题；**没有证据就不改**。

## 重要前提（R01 的既有结论，不要推翻）

- 长名称**省略号是刻意设计**（`flyout-commands-*` 三档都带省略号），**不是缺陷**；不得为它扩大窗口或强行换行。
- **已有截图未证明必须扩大窗口或重新布局** → 本轮**不预设**大改，默认是"收敛对齐/留白/一致性"级别的小改动。
- R02 已建立的令牌（`Theme.cs`）与 R04 建立的六个排版角色（`PageTitle 22 / BrightnessValue 18 / SectionTitleCompact 13 / ActionLabel 13 / Body 13 / Caption 12`）**必须复用**，不得再写裸字面量、不得新造字号。
- 动效契约以 `UiMotion.cs` 的 `MotionPolicy` 为准（0/60/80/120/140ms）；**本轮不加动效**。

## 建议的检查方向（有证据才动手）

| 方向 | 要看的证据 |
|---|---|
| 目标屏身份与数值在同一视线内 | 弹窗内"显示器名 / 当前亮度 / 轨道"三者的对齐与主次（100/125/150/200% 各一张） |
| 对齐基线 | 名称、数值、单位、轨道刻度的左/右基线是否成体系 |
| 留白尺度 | 是否落在 `DESIGN.md` 的 4/8/12/16/20/24 尺度上；例外要命名并说明 |
| 窄宽度 | 命令态（`flyout-commands-*`）与正常态的宽度差异是否导致控件跳动 |
| 键盘/拖动 | Tab 顺序、焦点框、拖动时是否有重排（**只看代码与静态渲染，不做真实输入注入**） |
| 紧凑壳 | 700×460 下是否挤压、是否与主壳规则一致 |

## 必须先做

1. `.agents\skills\impeccable\scripts\impeccable.cmd context`
2. **编辑前必读** `.agents/skills/impeccable/reference/craft-floor.md`，并读 `reference/layout.md`（native 变体按 `reference/routing.md` 选）
3. 读 `docs/ui-upgrade/rounds/R01-audit.md`（跨表面一致性、高 DPI 专项两节）、`docs/UI-UPGRADE-PLAN.md`、`AGENTS.md`
4. 读 `docs/ui-upgrade/rounds/R02-report.md`、`R04-report.md`、`R06-report.md`，了解已建立的契约

## 硬约束

- C# 5 / .NET Framework 4.0；不加依赖；不新增 .xaml；不改构建方式；`Monitor*` 系列**零 diff**（DDC 调用时机、节流、重试策略一律不动）。
- 不新增颜色/圆角/字体（要新令牌必须先说明理由并只加语义角色）。
- **一轮一 commit**：`ui: R03 - tray flyout and brightness rail layout`。做不完就停下报告。

## 验收（缺一不可）

1. `cmd /c build-exe.cmd` 通过（先 `Stop-Process -Name LumaDeck`；smoke 也在停机后跑，或加 `-AllowCloseExisting`）。
2. 跑并记录：`verify-static-ui-render.ps1`、`verify-ui-consistency.ps1`、`smoke-test.ps1`；与弹窗/轨道相关的其它 `verify-*.ps1` 也跑（列清跑了哪些、结果如何）。
3. **344 例前后配对**（**按文件名配对** sha256，不要对整行排序 diff）。本轮预期**只影响 `flyout-*` 相关图**；把变化图名全部列出并逐组解释；**出现其它表面变化要说明理由或撤回**。
4. **同尺寸前后对照**：`flyout-normal`、`flyout-commands`、亮度轨道相关表面 × {en, zh} × {light, dark} × {100, 125, 150, 200}，**外加 700×460 紧凑壳**（放 `docs/ui-upgrade/evidence/R03/before|after/`）。
5. **可访问性**：说明 Tab 顺序与焦点框未退化；能跑 `verify-product-shell-accessibility.ps1` 就跑。
6. 产出 `docs/ui-upgrade/rounds/R03-report.md`：目标 / 证据清单（P0-P2）/ 改动文件与行范围 / 每条问题处置（改了 or 为什么不改）/ 跑过的 verify 与结果 / 对照图名 / 遗留风险 / commit hash。
7. 更新 `docs/UI-UPGRADE-PLAN.md` 的轮次状态（R03 完成）。

## 禁止

- 扩大窗口尺寸、砍掉省略号、重排导航、顺手重构、重命名公共成员、加动画、改硬件语义、改文案/本地化键。
- 跑需要抢焦点的 `verify-visual-regression.ps1 -InteractiveGui`。
- 声称做了未做的验证（跑不了的写"未执行"并说明原因）。

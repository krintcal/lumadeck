# R05 任务书 · 动效层收敛（animate）

**给 Codex（GPT-6 Astra / 轻度）**｜对应 R01 的 F05｜**主要动 `UiMotion.cs`，必要时只碰强相关适配点**

## 背景：契约冲突已在 R02 解掉

- 动效契约**以 `UiMotion.cs` 的 `MotionPolicy` 为准**：连续输入 0 / 按压 60 / 悬停 80 / 状态与弹窗 120 / 页面 140 ms（成功停留 1200 ms 是**展示时长**，不是转场档位）。
- 缓动走 ease-out 家族（QuinticEase / EaseOut），**不用回弹/弹性**。
- `AGENTS.md` 已按此修订；`PRODUCT.md` / `DESIGN.md` 与本契约一致。**不要再另立一套**。

## 本轮唯一目标

把动效执行**收敛到一套可验收的层**，补齐减少动画的覆盖缺口，并把契约写清楚：

1. **减少动画覆盖补全**：现在只监听 `SystemParameters.ClientAreaAnimation`（`UiMotion.cs:23/:74`、`Theme.cs:525/:527`）。补上 `SystemParameters.MenuAnimation` 与高对比的判定；**禁用时一律直接落到终态**（现有实现已如此，别让它退化）。
2. **收敛散落的执行点**：R01 指出按压/状态反馈实际分布在 `Theme.cs:562/:577/:611`，`SuccessHold` 用在 `OpticalSignal.cs:112`。把这部分收敛/文档化——**但只做低风险、可逐条说明的移动**；判断某项迁移有风险的就**保留原位并在报告里写清**，不许"顺手重构"。
3. **契约落文档**：把档位表、允许的动画属性、减少动画的判定链写进 `DESIGN.md`（新增一节"动效契约"）。

## 硬约束（违反即回滚）

- **禁止动画化布局属性**：`Width/Height/Margin/Padding` 与任何位置重排。允许：`opacity` / `translate` / `scale` / 颜色与背景 / 阴影与模糊（悬停用 `ColorAnimation` 是既有做法，保留）。
- **不新增档位、不加回弹/弹性、不为"更炫"加动画**。产品取向是 quiet / precise / reliable。
- C# 5 / .NET Framework 4.0；不加依赖；不新增 .xaml；不改构建方式；`Monitor*` 系列零 diff（DDC 调用时机、节流、重试策略一律不动）。
- **一轮一 commit**：`ui: R05 - motion layer consolidation`。

## 必须先做

1. `.agents\skills\impeccable\scripts\impeccable.cmd context`
2. **编辑前必读** `.agents/skills/impeccable/reference/craft-floor.md`，并读 `reference/animate.md`
3. 读 `docs/ui-upgrade/rounds/R01-audit.md` 的「动效盘点」与 F05，读 `R02-report.md`、`R04-report.md`、`R06-report.md`

## 验收（缺一不可）

1. `cmd /c build-exe.cmd` 通过（先 `Stop-Process -Name LumaDeck`；smoke 停机后跑或加 `-AllowCloseExisting`）。
2. 跑并记录：`verify-static-ui-render.ps1`、`verify-ui-consistency.ps1`、`smoke-test.ps1`。
3. **344 例前后配对**（按文件名配对 sha256）。**本轮预期变化应接近 0**（动效是运行时行为，静态渲染不该变）——若出现较多变化，说明改动影响到了静态布局或默认状态，必须逐张解释或撤回。
4. **减少动画的代码证据**：列出判定链与"禁用即落终态"的代码位置（文件:行）；说明三种开关（ClientAreaAnimation / MenuAnimation / 高对比）各自的行为。
5. **真实交互/帧率实测写"未执行"并说明原因**（本机抓不到分层窗口像素、`-InteractiveGui` 首帧空白）——不许用静态图冒充交互验证。
6. 产出 `docs/ui-upgrade/rounds/R05-report.md`：目标 / 改动文件与行范围 / 三项任务逐条处置（做了 or 为什么不改）/ 跑过的 verify 与结果 / 契约表 / 遗留风险 / commit hash。
7. 更新 `docs/UI-UPGRADE-PLAN.md` 的轮次状态（R05 完成）。

## 禁止

- 改页面布局、改硬件语义、改文案、顺手重构、重命名公共成员。
- 跑 `verify-visual-regression.ps1 -InteractiveGui`（会抢焦点且本机抓不到）。
- 声称做了未做的验证。

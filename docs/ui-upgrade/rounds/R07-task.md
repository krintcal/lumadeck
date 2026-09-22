# R07 任务书 · 全表面收口（polish · 终局轮）

**给 Codex（GPT-6 Astra / 轻度）**｜施工计划的最后一轮｜**只做收口级修正，不新增大改**

## 本轮唯一目标

在 R02 / R04 / R06 / R03 / R05 已建立的令牌、排版、布局、动效契约之上，做**全表面最终收口**：

1. 跑一次终局 `impeccable audit`（native），确认 R01 的 P0/P1 全部关闭、无新增 P0/P1。
2. 只做**收口级**修正：对齐、留白一致性、状态一致性、细节打磨。**任何超出单点打磨的改动都不做**，写进报告的"遗留"。
3. 产出**截图墙**与终局报告。

## 硬约束

- 全部既有硬约束不变：C# 5 / .NET 4.0、不加依赖、不新增 .xaml、不改构建方式、`Monitor*` 零 diff、不重命名公共成员、不顺手重构。
- 动效契约以 `UiMotion.cs` 的 `MotionPolicy` 为准；排版角色用 R04 建立的六个；颜色/间距/圆角一律走既有令牌。
- **一轮一 commit**：`ui: R07 - final polish and evidence wall`。
- 若发现需要跨表面改造的问题：**不做**，写进报告的「遗留与建议」。

## 必须先做

1. `.agents\skills\impeccable\scripts\impeccable.cmd context`
2. **编辑前必读** `.agents/skills/impeccable/reference/craft-floor.md`，并读 `reference/polish.md`、`reference/audit.native.md`
3. 读全部轮次报告：`R01-audit.md`、`R02-report.md`、`R04-report.md`、`R06-report.md`、`R03-report.md`、`R05-report.md`
4. 读 `PRODUCT.md`、`DESIGN.md`、`.impeccable/design.json`、`AGENTS.md`、`docs/UI-UPGRADE-PLAN.md`

## 验收（缺一不可）

1. `cmd /c build-exe.cmd` 通过（先 `Stop-Process -Name LumaDeck`）。
2. **全量 verify**：把仓库根目录下所有 `verify-*.ps1` 跑一遍（含 `verify-static-ui-render.ps1`、`verify-ui-consistency.ps1`、`verify-product-shell-accessibility.ps1`、`smoke-test.ps1` 及 R06 新增的 `verify-compact.ps1`），逐条列出结果；失败的写明是否本轮引入。
3. **344 例前后配对**（按文件名配对 sha256）：列出变化图名并逐组解释；不允许出现与收口范围无关的变化。
4. **截图墙**：`docs/ui-upgrade/evidence/R07/wall/`，覆盖各表面 × {en, zh} × {light, dark} × {100, 125, 150, 200}（+ 700×460 紧凑壳），文件名自解释；并给出一份 `wall.md` 索引。
5. 产出 `docs/ui-upgrade/rounds/R07-report.md`：终局 audit 结论（P0/P1/P2 计数与关闭情况）/ 本轮改动文件与行范围 / 全量 verify 结果 / 变化图清单 / 截图墙索引 / **遗留与建议**（含"必须由人做的验证"清单）/ commit hash。
6. 更新 `docs/UI-UPGRADE-PLAN.md`：R07 完成 + 整个施工的收尾结论。

## 禁止

- 新增大改、跨表面改造、改硬件语义、改文案/本地化键、顺手重构。
- 跑 `verify-visual-regression.ps1 -InteractiveGui`。
- 声称做了未做的验证（跑不了的写"未执行"并说明原因）。

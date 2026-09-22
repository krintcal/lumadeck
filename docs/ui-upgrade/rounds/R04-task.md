# R04 任务书 · 排版角色契约（typeset）

**给 Codex（GPT-6 Astra / 轻度）**｜对应 R01 的 F06｜**只动 `Theme.cs` 与排版相关文档**

## 本轮唯一目标

把现在**散落在各处的字号/字重字面量**，收敛成一套**命名清晰的语义角色表**（放进 `Theme.cs` 既有令牌体系），并把 `DESIGN.md` / `.impeccable/design.json` 的排版描述**改成与实际一致**。

**本轮只"立契约"，不做跨页面应用。** 页面文件（`DisplaysPage.cs` / `SettingsPage.cs` / `TrayFlyout.cs` / `AboutPage.cs` / `SegmentedBrightnessRail.cs`）**一律不动**——逐处套用留到后续独立轮。

## 要收口的问题（证据见 `docs/ui-upgrade/rounds/R01-audit.md` 的 F06）

| 证据 | 现状 | 本轮要做的 |
|---|---|---|
| `Theme.cs:1216` 按钮字号 13 / Medium | `DESIGN.md:49` 把 label 写作 12 | 把按钮实际用法**命名**为一个角色；同步文档取值到实际（**不要**反过来把按钮改成 12） |
| `DisplaysPage.cs:1225` 显示器名 13 / SemiBold | 文档称 headline 18 | 显示器名属**紧凑标题**，不是 18 的 page headline → 在角色表里给它一个明确身份（例如 `SectionTitleCompact` 13/SemiBold），并写明 page headline 18 的**真实用途**（现在哪个表面在用） |
| `SettingsPage.cs:79` 副说明 13 vs `DisplaysPage.cs:327` 12 | 同类"说明文字"两个值 | 定义两个**互不混淆**的角色并写清判据（例如 body 与 caption 的**使用规则**：整句说明 vs 行内补充），**不要**靠改页面代码去统一 |

## 必须先做

1. `.agents\skills\impeccable\scripts\impeccable.cmd context`
2. **编辑前必读** `.agents/skills/impeccable/reference/craft-floor.md`，并读 `reference/typeset.md`
3. 读 `docs/ui-upgrade/rounds/R01-audit.md` 的 F06、设计令牌差异账本「button type / monitor identity」两行
4. 读 `AGENTS.md`（硬约束）、`docs/UI-UPGRADE-PLAN.md`（轮次表与验收清单）

## 硬约束

- C# 5 / .NET Framework 4.0 语法（**不许**字符串插值、`nameof`、表达式体成员、`out var`、模式匹配、元组、局部函数、`??=`）。写完先编一次。
- 不新增 .xaml / 资源字典；不加依赖；不改构建方式；`Monitor*` 系列零 diff。
- 动效契约以 `UiMotion.cs` 的 `MotionPolicy` 为准（0/60/80/120/140ms），本轮**不新增动效**。
- **一轮一 commit**：`ui: R04 - type scale roles`。做不完就停下报告，不要跨轮蔓延。

## 验收（缺一不可）

1. `cmd /c build-exe.cmd` 通过（先 `Stop-Process -Name LumaDeck`，编完再启动）。
2. 跑并记录：`verify-static-ui-render.ps1`、`verify-ui-consistency.ps1`、`smoke-test.ps1`；把你跑了哪些、结果如何写进报告。若某项失败，先判断是否本轮引入。
3. **344 例静态矩阵前后配对**（**按文件名配对** sha256，不要对整行排序做 diff）——说明变化张数；**本轮预期变化应为 0**（若不为 0，说明你不只是加常量，要解释每一处）。
4. **三档字号落地证据**：列出你定义的每个角色（名称 / 字号 / 字重 / 用途 / 现在何处使用），说明与 `DESIGN.md` 的一致性。
5. **DPI 检查**：在 `runtime/diagnostics/static-matrix/` 取中文/英文 × 亮/暗 × 125%/150% 的文本密集图（`page-settings-*`、`page-displays-ready-*`），确认**无截断、无半像素模糊、无控件挤压**；写明你实际看了哪些图。
6. 产出 `docs/ui-upgrade/rounds/R04-report.md`：目标 / 改动文件 / F06 逐条处置（改了 or 为什么不改）/ 跑过的 verify 与结果 / 角色表 / 遗留风险 / commit hash。
7. 更新 `docs/UI-UPGRADE-PLAN.md` 的轮次状态（R04 完成）。

## 禁止

- 改任何页面文件、重命名公共成员、顺手重构、批量替换字号、把显示器名放大到 18。
- 跑需要抢焦点的 `verify-visual-regression.ps1 -InteractiveGui`。
- 声称做了未做的验证；跑不了的项直接写"未执行"并说明原因。

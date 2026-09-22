# R06 任务书 · 显示页写入失败恢复区（修 P0 · F01）

**给 Codex（GPT-6 Astra / 轻度）**｜对应 R01 的 **P0 · F01**｜**只动 `DisplaysPage.cs` 的错误恢复区**

## 本轮唯一目标

修掉 R01 唯一的 P0：**显示页「写入失败」时，恢复行的 `Restore` 按钮右边界被裁切**，恢复操作在界面上不完整。

允许改动范围：`DisplaysPage.cs` 里**写入失败/重试/恢复那一行**的布局构造（约 `:2261`–`:2290`）。**其他任何地方一律不动。**

| 证据（R01） | 现状 | 本轮要做 |
|---|---|---|
| `DisplaysPage.cs:2261` | 横向 `StackPanel` 把错误文本和两个按钮**挤在同一行** | 把错误说明与恢复动作**分行**，或改用**受约束的 `Grid`**——目标是窄窗口下也不裁切 |
| `DisplaysPage.cs:2264` | 固定左缩进 **74**，与文本换行宽度耦合 | 去掉这个固定耦合；缩进若确实需要，改为不依赖文本长度的结构（受约束列/对齐） |
| `DisplaysPage.cs:2287/:2288` | 再叠加间距，进一步压缩可用宽度 | 随新结构重排；数值可保留原体系 |
| 证据图 | `page-displays-write-failure-{en-light-100, en-light-200, en-dark-150}.png`：Restore 右侧圆角/边框消失在内容边界 | 修完后这些图**必须**能看到完整按钮（右圆角与边框都在） |

**不建议**：把窗口加宽、改按钮文字、砍掉任何一个按钮、缩小字号来"塞进去"。

## 绝不能动（违反即回滚）

- **重试/恢复的处理函数与调用时机**：`Monitor*` 系列、`MonitorCommandScheduler`、写入/重试策略、超时——对 `Monitor*` 系列文件应**零 diff**。
- 错误文本内容与本地化键；任何控件的事件语义与命令绑定。

## 必须先做

1. `.agents\skills\impeccable\scripts\impeccable.cmd context`
2. **编辑前必读** `.agents/skills/impeccable/reference/craft-floor.md`，并读 `reference/adapt.native.md`
3. 读 `docs/ui-upgrade/rounds/R01-audit.md` 的 F01 条目与「高 DPI 专项」里失败态几行
4. 读 `AGENTS.md`、`docs/UI-UPGRADE-PLAN.md`；R02/R04 已完成的令牌与排版角色（`Theme.cs` 顶部六个角色常量）**优先复用**，不要再写裸字面量

## 硬约束

- C# 5 / .NET Framework 4.0（不许字符串插值、`nameof`、表达式体成员、`out var`、模式匹配、元组、局部函数、`??=`）。写完先编一次。
- 不新增 .xaml / 资源字典；不加依赖；不改构建方式；动效契约不变（本轮不新增动效）。
- **一轮一 commit**：`ui: R06 - displays write-failure recovery row`。做不完就停下报告。

## 验收（缺一不可）

1. `cmd /c build-exe.cmd` 通过（先 `Stop-Process -Name LumaDeck`）。
2. 跑并记录：`verify-static-ui-render.ps1`、`verify-ui-consistency.ps1`、`smoke-test.ps1`（跑 smoke 前先停掉 LumaDeck，或加 `-AllowCloseExisting`）。若某项失败，先判断是否本轮引入。
3. **344 例静态矩阵前后配对**（**按文件名配对** sha256，不要对整行排序做 diff）。本轮**预期只有失败态相关的少数几张变化**；把所有变化的图名列出来并逐组解释；**不应出现与失败态无关的表面变化**（若出现，说明你改宽了范围，要说明理由或撤回）。
4. **同尺寸前后对照图**（放 `docs/ui-upgrade/evidence/R06/before|after/`）：失败态 × {en, zh} × {light, dark} × {100, 125, 150, 200}，**外加紧凑壳 700×460（`-compact-100`）**。每组说明前后差异。
5. **可达性**：说明两个按钮（Retry / Restore）在窄窗口下仍可 Tab 到达、焦点框完整；若能用 `verify-product-shell-accessibility.ps1` 给证据就跑一次（跑不了写"未执行"并说明原因）。
6. 产出 `docs/ui-upgrade/rounds/R06-report.md`：目标 / 改动文件与行范围 / F01 处置 / 跑过的 verify 与结果 / 前后对照图名 / 遗留风险 / commit hash。
7. 更新 `docs/UI-UPGRADE-PLAN.md` 的轮次状态（R06 完成）。

## 禁止

- 顺手重构、重命名公共成员、改其它表面、砍控件、动硬件语义、改错误文案。
- 跑需要抢焦点的 `verify-visual-regression.ps1 -InteractiveGui`。
- 声称做了未做的验证（跑不了的项写"未执行"并说明原因）。

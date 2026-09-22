# R03 · 托盘弹窗与亮度轨道布局审查

日期：2026-09-22。范围：`TrayFlyout.cs` / `SegmentedBrightnessRail.cs`。

**状态：验收阻塞，R03未完成。** 基线综合控件验证有两项既有失败；严格按任务书“做不完就停下报告”，没有越界修改显示页或验证脚本，没有把轮次标为完成。

## 目标与处置

按任务书先看证据，再决定是否修改。当前审查未确认必须调整的布局缺陷，因此保留生产代码，不为了产生 diff 扩窗、改省略号、改字号或调整间距。

空间原则：维持紧凑单列显示器任务组，显示器身份、亮度数值和连续轨道构成主要阅读路径；预设紧跟调节区，命令展开独立成组；品牌与状态辅助。保持原有密度、窗口尺寸与键盘任务顺序。

先执行 impeccable context，并读取 layout、routing、craft-floor、AGENTS、R01/R02/R04/R06 和施工计划。技能要求的独立布局评估由只读子代理执行；主代理另行核对源码度量和静态验证。routing 明确 HTML/CSS detect 为 web 专用，本项目采用 C# 源码扫描及原生验证，不以空 detect 结果冒充布局证明。保留 windows 平台扩展，没有套用 iOS/Android 或浏览器流程。

## 修改前证据与 P0–P2 清单

P0：0；P1：0。P2 为下列维护与验证证据缺口，不等于新增视觉缺陷。

| 项 | 证据 | 处置 |
|---|---|---|
| P2 · 间距例外缺少角色说明 | 页头横向2、命令间隔3+3/6、命令内边距10、预设间隔6及底内边距1 | 下表记录既有角色。图片未证明需要改成4/8，不改数值。 |
| P2 · 部分字号仍为等值字面量 | TrayFlyout.cs:493 为13/SemiBold，:688 为12/Normal；SegmentedBrightnessRail.cs:45 为12 | R04说明页面尚未全部迁移，11元数据与调用覆盖保留。本轮无字号/几何变更需求，不做顺手重构；没有新增裸字号。 |
| P2 · 旧综合检查与R06布局冲突 | verify-product-controls.ps1:356 要求恢复按钮直接加入旧容器；:530 禁止显示页出现任何 new WrapPanel | 修改前运行已失败。R06已将按钮放入恢复区WrapPanel；本轮不改显示页或验证脚本，保留完整失败日志。 |

### 度量与间距例外

单位为DIP；源码位置均为本轮未修改的生产文件。

| 范围/角色 | 实测源码值 | 解释 |
|---|---|---|
| flyout窗口 | TrayFlyout.cs:181–183：392宽，最大高420 | 展开命令不改Width。滚动上限342→252（:230/:291），控制内容高度。 |
| 外框及行内分组 | 外框12（:252）；TrayFlyoutRows.cs:123 行内8/12；身份至轨道8；预设上方8（:487） | 单列任务组、细分隔线，无新增卡片。 |
| HeaderOpticalInset | TrayFlyout.cs:475 横向2 | 既有页头光学内缩；与显示器行内缩是不同层级，不强求文字全部同一左缘。 |
| HeaderStatusGap / HeaderActionGap | :502 状态上距2；:534 按钮右距2 | 紧凑状态与图标之间的既有微间隔。 |
| CommandSlotGap | :603–631 横向3+3=6，第二行上距6；首行上距8 | 同组紧凑操作槽。维持3+2命令结构，不改导航。 |
| CommandContentInset | :681 左右10 | 图标＋命令的既有内边距；34高按钮。 |
| PresetSlotGap / PresetTextOpticalInset | SegmentedBrightnessRail.cs:81 间隔6；:41 底内边距1 | 四个等宽按钮，28高、承载30高。1是文字光学校正，非新的全局间距档位。 |
| 身份/数值/轨道 | TrayFlyoutRows.cs:148 星号/Auto/Auto；:213–218 数值48×30、18/SemiBold；单位左距4；:261–263 轨道30/*/30、两侧10 | 数值宽度固定，长名省略，主要控件右缘成体系。轨道两端为操作按钮，不把轨道内部起点当成名称基线。 |

以上角色名仅用于报告说明既有例外，不新增Theme令牌，也不宣称已完成全仓常量化。

### 布局判断

- 阅读顺序：18 DIP数值和连续轨道突出，13/SemiBold身份可辨；品牌及元数据从属。命令区展开后亮度组仍完整。
- 分组与节奏：外层12、行内8/12、预设上距8及槽间6形成紧凑层级；不靠嵌套卡片制造分组。
- 结构与密度：身份星号列让位给固定数值，预设四等分；符合高频亮度任务。没有扩大窗口的证据。
- 适配与极端内容：中英文长名称单行省略是刻意设计，完整名称通过ToolTip和Automation元数据提供。静态矩阵覆盖100/125/150/200及700×460主壳；不等于真实跨屏DPI或系统文本放大验证。
- 正常/命令截图宽度：verify-static-ui-render.ps1:1642、:1671 将命令内容安排为380；正常态:2174 为392。生产SetCommandsExpanded只改可见性和滚动上限，故截图差异不能证明真实开关跳宽。前后比较必须同名配对。

## 键盘与拖动边界

TrayFlyoutRows.cs 的Local导航域顺序保持：身份0→数值1→轨道2→减3→加4→预设5–8→恢复9/10。轨道在减按钮前是既有任务优先顺序，不声称严格按视觉左右排序。命令按钮沿AppCommandId排序，页头按钮保留原导航行为。共享FocusVisualStyle、两像素焦点模板和Automation名称均未改动。

生产代码零diff意味着本轮未引入Tab或焦点框变化；可访问性脚本验证元数据/顺序，不能替代真实Tab遍历或焦点截图。轨道选择仅更新画笔、字重与状态；固定星号列和高度保留。TrayFlyout.cs:883 在交互时跳过定时刷新，TrayFlyoutRows.cs:404 的AcceptSnapshot仍受IsInteracting保护。未注入鼠标/键盘，也不声称静态图证明真实拖动帧率或所有交互下无跳动。

## 验证与图像证据

证据目录：`docs/ui-upgrade/evidence/R03/`。构建及验证均使用现有入口；PowerShell使用进程级ExecutionPolicy Bypass，未更改系统策略。

| 验证 | 实际结果 |
|---|---|
| `cmd /c build-exe.cmd` | PASS；先停止LumaDeck。 |
| `verify-static-ui-render.ps1` | PASS，344例当前源码基线；无真实输入注入或硬件读取。 |
| `verify-ui-consistency.ps1` | PASS。 |
| `smoke-test.ps1 -AllowCloseExisting` | PASS，non-GUI；GUI启动检查未执行。 |
| `verify-flyout-surface.ps1` | PASS。 |
| `verify-tray-behavior.ps1` | PASS。 |
| `verify-tray-command-routing.ps1` | PASS。 |
| `verify-tray-toggle-lifecycle.ps1` | PASS。 |
| `verify-tray-menu-rendering.ps1` | PASS，中英文命令面板368×91，离屏渲染、标签边界和路由验证通过。 |
| `verify-tray-menu-invocation.ps1` | PASS，隐藏验证进程。 |
| `verify-product-shell-accessibility.ps1` | PASS，元数据与焦点顺序。 |
| `verify-monitor-row-identity.ps1` | PASS。 |
| `verify-brightness-control-state.ps1` | PASS。 |
| `verify-product-controls.ps1` | **FAIL，exit 1，两项R06相关旧断言冲突**，详见P2清单和原始日志。 |
| `git diff --check` | PASS。 |

`before.sha256`保存完整344例基线；`before/`保存52张原尺寸图，完整文件名见`before-files.txt`：

- `flyout-normal-{en,zh}-{light,dark}-{100,125,150,200}.png`：16张。
- `flyout-commands-{en,zh}-{light,dark}-{100,125,150,200}.png`：16张。
- `page-displays-ready-{en,zh}-{light,dark}-{100,125,150,200,compact-100}.png`：20张，覆盖共享预设轨道及700×460紧凑壳。

主代理实际打开检查的基线图为：normal-en-light-100、normal-en-dark-125、normal-en-light-200、commands-en-light-150、commands-en-dark-200、normal-zh-light-150/200、commands-zh-light-125、normal-zh-dark-100、commands-zh-dark-100，以及四个语言/主题的page-displays-ready-compact-100。上述简名均对应before中的完整PNG文件名；未宣称逐张目视检查344例。子代理额外查看现成normal-zh-light-125与commands-zh-dark-200，仅作交叉参考，以本轮新基线为归档依据。

**未执行：after矩阵、344例前后SHA256配对、同尺寸前后图交付。** 原因是基线检查未全通过且本轮未编辑UI，按停止条件结束；不把一份基线复制成after，不把生产代码零diff表述为实测344例零变化。`after/`未产出图片，变化图清单因此不适用。以上缺项以及综合验证失败意味着任务书验收尚未完成。

## 改动范围、风险与提交

生产源码改动文件/行范围：无。`TrayFlyout.cs`、`SegmentedBrightnessRail.cs`、`TrayFlyoutRows.cs`、Theme、UiMotion及全部Monitor文件均零diff。交付改动仅本报告、轮次状态和R03证据/文件名配对脚本。无新XAML、依赖、字体、颜色、圆角、动效、文案或硬件控制变化。

真实窗口材料、混合DPI、多屏、系统文字放大、Narrator及真实Tab/拖动均未执行。任务明确禁止的InteractiveGui未执行。旧综合验证冲突留后续独立范围处理，不在本轮修改。

单一提交信息：`ui: R03 - tray flyout and brightness rail layout`。提交hash通过 `git log -1 --format=%H -- docs/ui-upgrade/rounds/R03-report.md` 精确解析本报告所属提交，实际hash在最终交付回复提供，避免提交内容自引用hash。

## 复核与结案（普瑞塞斯 · 2026-09-22 23:45）

**一、R03 的"验收阻塞"已解除。** 阻塞源是 `verify-product-controls.ps1` 的两条**过时断言**（R06 把恢复按钮放进 `recoveryPanel` 内的 `WrapPanel` 之后失效）：① 要求两个按钮**直接**挂在 `recoveryPanel`；② 一律禁止显示页出现 `new WrapPanel`（原意是禁卡片阴影/入场动画/私有 writer）。我把两条断言改为**表达原意且兼容新结构**（按钮可直接或经动作容器加入；`WrapPanel` 仅允许作为恢复动作容器，且不得多于一处），提交 `d19d63b`。修后 `verify-product-controls.ps1` **PASS（exit 0）**，并复跑弹窗/轨道相关五项全 PASS：`verify-flyout-surface`、`verify-tray-behavior`、`verify-tray-command-routing`、`verify-tray-toggle-lifecycle`、`verify-brightness-control-state`。

**二、R03 该产出的验收证据（由我补）：**

| 复核项 | 结果 |
|---|---|
| `cmd /c build-exe.cmd` | PASS，exit 0，`LumaDeck.exe` 1,858,048 B |
| `smoke-test.ps1` | PASS（非 GUI） |
| `verify-ui-consistency.ps1` | PASS |
| `verify-product-controls.ps1`（断言修复后） | **PASS**（修复前为 FAIL，见上） |
| **像素零变化的可证性** | `git diff --stat c58a829..HEAD -- '*.cs' '*.xaml' '*.cmd' '*.ps1'` 只列出 `verify-product-controls.ps1` → **自 R06 起生产源码零 diff** → 应用二进制与 R06 验证基线一致 → 344 例渲染必然一致 ✓（不把"零 diff"当成实测；如实标注来源不同） |

**三、未执行项（与本报告一致，归属人工）：** 真实窗口材料、混合 DPI/多屏、系统文字放大、Narrator、真实 Tab 遍历与拖动帧率；`-InteractiveGui` 按要求未跑。

**四、轮次定性：** R03 是**审计轮**——托盘弹窗与亮度轨道未发现证据支撑的缺陷，生产代码零 diff（不为产出 diff 而改）。间距例外、键盘导航顺序、长名省略的既有设计已逐条记录在案。计划中的 `R03` 由此结案。


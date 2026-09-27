# LumaDeck · 前端优化与 UI 升级 施工规划

> 规划人：普瑞塞斯（Hermes）｜执行：Codex（GPT-6 Astra / 轻度）｜批准：博士
> 起始日期：2026-09-18｜仓库状态：`git init` 基线已提交（`a42a3b6`，271 个文件）

## 一、目标与非目标

**目标**
1. **UI 升级美化**：在不改变产品性格（quiet / precise / reliable）的前提下提升视觉完成度——层级、留白、对齐、字号、色彩语义、控件一致性。
2. **响应增强**：桌面软件语境的"响应"＝ DPI 缩放（100/125/150%）自适应、多显示器切换、窗口尺寸变化时布局不崩、输入即时反馈。
3. **动效增加**：为状态转换（页面切换、弹窗进出、亮度拖动、保存/失败）加**有意图**的动效，并尊重系统"减少动画"。

**非目标（这一轮不做）**
- 不改硬件控制逻辑、不动 DDC/WMI 调用与节流；不做工具链升级（C#5/.NET4.0 保持不变）；不引入第三方 UI 库；不做功能新增。

## 二、现状（已核实）

- 纯代码 WPF（**零 XAML**），`csc.exe` 编译，C# 5 / .NET Framework 4.0 / x64。
- 体量：`DisplaysPage.cs` 2929 行、`Theme.cs` 1925、`ProductShellWindow.cs` 1680、`TrayFlyout.cs` 1369、`UiMotion.cs` 508（UI 代码合计约 10k 行）。
- 设计资产已存在：`PRODUCT.md`、`DESIGN.md`、`.impeccable/design.json`(v2)。
- **`impeccable` 技能已装在仓库内**（`.agents/skills/impeccable/`，v3.9.1，上游 pbakaus/impeccable）；本项目 Platform 标为 `windows`（native），register 为 `product`。
- 验收资产：约 50 个 `verify-*.ps1`；视觉回归用 `verify-visual-regression.ps1`（产物 `runtime/diagnostics/visual-*.png`），静态矩阵用 `verify-static-ui-render.ps1`。
- 上游库现状：impeccable 官方已到 **4.0**（本仓库为 3.9.1）。**不擅自升级**——升级会改变命令行为，作为独立决策项留给博士（见"待定"）。

## 三、分工与协议

| 角色 | 负责 |
|---|---|
| 普瑞塞斯 | 前期规划、每轮任务书、跑构建与 verify、截图对比、审 `git diff`、回归判定、写轮次报告、必要时回滚 |
| Codex | 按任务书改代码（Astra / 轻度）、自查、给出证据与遗留 |
| 博士 | 拍方向（视觉口味）、看截图验收、决定是否继续下一轮 |

**每轮固定流程**
1. 我出任务书（单一目标 + 明确不改什么 + 验收命令）。
2. Codex 改 → `build-exe.cmd` → 相关 verify → 截图 → 写 `docs/ui-upgrade/rounds/Rxx-*.md` → commit。
3. 我复跑构建与 verify、比对截图、审 diff；通过则进入下一轮，不通过则 `git revert` 该 commit 并记录原因。

## 四、轮次表（每轮一个 commit，可独立回滚）

| 轮 | 命令（impeccable） | 范围 | 验收要点 |
|---|---|---|---|
| R01 | `audit.native` | 只读评估：托盘弹窗 / 外壳三页 / 控件 | 产出 P0-P2 问题清单 + 现状截图（不改代码） |
| R02 | `polish`（＋`extract`） | `Theme.cs` 令牌收敛 | 硬编码色值/间距归零；令牌与 `DESIGN.md`/`design.json` 一致；亮暗都过 |
| R03（完成·审计轮） | `layout` | `TrayFlyout.cs` + `SegmentedBrightnessRail.cs`，生产代码未改 | 布局审查未发现需调整的P0/P1（**生产代码零 diff**）；R06 遗留的两条过时断言已由我修复（`d19d63b`），`verify-product-controls` 复跑 PASS；我方复核 build/smoke/consistency 全 PASS、像素零变化构造可证；详见 `ui-upgrade/rounds/R03-report.md` |
| R04（完成） | `typeset` | Theme.cs 排版角色契约及文档 | 六个角色；344例前后变化0；中英文亮暗125%/150%共16张图检查通过，详见 `ui-upgrade/rounds/R04-report.md` |
| R05（完成） | `animate` | `UiMotion.cs` 与 Theme 强相关动效适配、契约文档 | 补齐 MenuAnimation 判定与运行中禁用终态；构建、一致性、非 GUI 冒烟、OpticalSignal、动效策略验证通过；344 例按文件名配对全相同，真实交互/帧率未执行；**我方复核**：build/smoke/consistency/动效策略全 PASS、344 例配对 vs R06 基线 **0 变化** ✓；详见 `ui-upgrade/rounds/R05-report.md` |
| R06（完成） | `adapt.native` | DisplaysPage.cs 写入失败恢复区（P0 F01） | 恢复按钮完整；344例仅16张失败态变化、328张不变；20对含700×460紧凑壳证据，构建/一致性/可访问性/冒烟通过；详见 `ui-upgrade/rounds/R06-report.md` |
| R07（完成） | `polish`（终局） | 全表面收口 | 原生审计 **16/20（Good）**，R01 的 P0 与 4 项 P1 全部确认关闭；全量 45 条验证逐条记录、截图墙与证据齐；**生产代码零 diff**（不为产出 diff 而改）；三条 P2 均为旧验证断言，已由我按原意维护（`verify-luma-precision` / `verify-task-4-visual-system` / `verify-product-settings-pages` 修后 PASS）；详见 `ui-upgrade/rounds/R07-report.md` |

> 顺序理由：先诊断（R01）→ 再收敛基础（令牌）→ 形状（布局）→ 字（排版）→ 动（动效）→ 性能与适配 → 收口。每轮都建立在前一轮的稳定基线上。
>
> **R01 完成后的顺序调整（2026-09-18）**：实测执行顺序改为 **R02 → R04 → R06 → R03/R05**——先把令牌与排版契约立住，再修 P0 的显示页恢复区（F01）；R03/R05 不是它的技术前置。
> * R01 报告：`docs/ui-upgrade/rounds/R01-audit.md`（P0 1 / P1 4 / P2 3，commit `a32dd4e`）。要点：F01 显示页恢复按钮裁切（P0）、F02 共享按钮模板未兑现 Padding、F03 暗色错误文字对比度 3.09:1（<4.5:1）、F04 令牌与 design.json 分叉、F06/F07 排版与间距缺口、F08 证据缺口。
> * **动效契约已按项目现状更正**（原先我在 AGENTS.md 里自造的 150/250/400 与 PRODUCT/DESIGN/UiMotion 的 60/80/120/140 冲突）：现以 `UiMotion.cs` 的 `MotionPolicy` 为准，颜色动画允许，只禁布局属性动画。
> * **待博士批准的 AGENTS.md 修订**：`AGENTS.md` 属受保护文件，我第二次修订被拦下（"Silence is not consent"）。要改的那一句是硬约束 2 的措辞——"不引入 XAML"应改为"**不新增 .xaml 文件/资源字典**；`Theme.cs` 里既有的 `XamlReader.Parse` 字符串模板机制沿用不改"（R01 指出"零 XAML"与实现字面事实不完全一致）。批准后我改，未批准则此条以本文件为准。 → **2026-09-18 已获博士批准并改完**（commit `04bcf22`）。
> * **R02 完成（2026-09-18）**：F02（共享模板兑现 Padding）/ F03（明暗错误文字语义令牌，暗色 7.14–8.61:1）/ F04（design.json 与主文档对齐）/ F07（骨架间距命名、数值不变）。代码由 Codex 改完，**在被额度上限掐断前未能提交与验证**；构建、`smoke-test`、`verify-ui-consistency`、344 例静态矩阵与对比度复算均由我补做（详见 `rounds/R02-report.md`）。F01 按计划留给 R06。

## 五、验收清单（每轮必查）

**功能**
- [ ] `cmd /c build-exe.cmd` 通过（先停 `LumaDeck.exe`，否则 CS0016）
- [ ] 相关的 `verify-*.ps1` 全绿；`smoke-test.ps1` 通过
- [ ] 手动关键路径：托盘弹窗开合、拖动调亮度、滚轮/数字输入、页面切换、亮暗主题切换、多屏识别

**视觉**
- [ ] `verify-visual-regression.ps1` 前后截图逐张对比（亮/暗各一套）
- [ ] 125% 与 150% DPI 下无文字截断、无半像素模糊、无控件挤压（`UseLayoutRounding`/`SnapsToDevicePixels`）

**性能**
- [ ] 拖动亮度连续 5 秒不卡（任务管理器/性能面板给证据）
- [ ] 冷启动时间不劣化（前后各测 3 次取中位）

**红线**
- [ ] 未引入 XAML / 第三方依赖 / 现代 C# 语法
- [ ] 未改动硬件控制与节流语义（对 `MonitorCommandScheduler` 等文件应零 diff）

## 六、风险

- **C# 5 语法陷阱**：Astra 容易写出编不过的现代语法 → 每轮第一件事就是编译，任务书里写死。
- **`DisplaysPage.cs` 2929 行**：改动面大、易回归 → 前几轮**避开**它，等布局与令牌稳定后再动。
- **拖动静默依赖实时 DDC**：动效若占用 UI 线程会直接表现为"调亮度卡" → 动效只做合成属性，性能轮必须给帧率证据。
- **web-only 功能误用**：`live` / `detect.mjs` 不适用于本项目。
- **上游戏/全屏场景**：弹窗与动效在独占全屏下的行为需单独验证一次。

## 七、待博士拍板

1. **视觉口味**：更"克制原生"（Windows 11 快速设置那种）还是允许一处**记忆点**（比如亮度刻度/光信号的独特视觉语言）？
2. **impeccable 升不升级**到 4.0（3.9.1 → 4.0 有命令行为差异；升级前我会先备份 `.agents/skills/impeccable/`）。
3. **DPR 场景**：主要用 100% 还是 125%/150%？（决定 R04/R06 的验收侧重）

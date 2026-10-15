# UI08 — 用「高级极简」标准重做显示页（一表面一轮）

> 优先级：**博士当次指令 > 本任务书 > AGENTS.md > 其他文档**。
> 博士原话：「拿给 gpt 跑一跑看看能不能做高级一些的前端」。
> 本轮是**视觉重做**，不是加功能。

## 先读这两份外部设计标准（必读，读完再动手）

1. `E:\Hermes\core\profiles\priestess\skills\design\frontend-taste\SKILL.md`（skill 名 `minimalist`）
   —— premium utilitarian minimalism / editorial UI；重点：**先自己产出并深度分析设计图，再照着实现**；拒绝"卡片套卡片"、拒绝小药丸标签堆砌、拒绝居中暗色 hero 套路、拒绝信息过载的首屏。
2. `E:\Hermes\core\profiles\priestess\skills\design\motion-design\SKILL.md`
   —— 动效服务于情绪与层级，不是装饰。

同时**必须**遵守本仓库既有约束：`AGENTS.md`（C# 5 / .NET 4.0 / 零 .xaml / 不改硬件语义 / 一轮一表面 / 一轮一 commit / 新颜色新字体必须先进令牌）+ 走仓库自带的 `impeccable`（先 `scripts\impeccable.cmd context`，UI 编辑前读 `reference/craft-floor.md`）。

## 本轮范围（严格）

**只做显示页 `DisplaysPage.cs` 这一个表面。**

- 允许：重排信息层级、字号/行高/间距节奏、色彩收敛、分割与留白、条目的对齐与密度、动效时长与缓动（走 `UiMotion.cs` 的 `MotionPolicy`，不新立一套）。
- 允许为落地新视觉而在 `Theme.cs` **新增令牌**（旧令牌不许改语义）。
- **禁止**：改任何功能行为、改文案措辞、改 DDC/硬件调用链、动别的页面、加新页面/新控件类型、引入第三方依赖、加 XAML 文件。

## 交付物（缺一项即未完成）

1. `cmd /c build-exe.cmd` 通过。
2. `powershell -File verify-visual-regression.ps1` 通过；**并给出显示页（亮 + 暗）改造前后的对比截图**（同窗口尺寸、同 DPI），落到 `runtime/diagnostics/`。
3. `powershell -File verify-release.ps1` 通过（全量门禁，退出码 0）。
4. 新增/修改的令牌在报告里**逐条列出**（名字 / 旧值 / 新值 / 用在哪）。
5. 报告 `docs/ui-upgrade/rounds/UI08-premium-displays.md`：目标 / 参照了那两份标准的哪几条 / 改动文件 / 前后对比图路径 / 令牌变更表 / 跑过的 verify 及结果 / 遗留与风险 / commit hash。
6. 一个 commit，信息 `ui: DisplaysPage - premium minimalist pass (frontend-taste + motion-design)`。

## 备注

- 先给**证据**（现状问题清单，按 P0/P1/P2 分级）再动手；改完给**前后对照**。这是 AGENTS.md 的既定流程。
- 拿不准就停下写进报告，不要为了"更好看"破坏既有视觉契约。
- 本轮**不要**碰安装器、不要碰 R01–R07 的任何验证资产。

---

# UI08 执行记录

## 当前状态（按用户批准的静态替代验收完成）

2026-10-15：已读取指定的两份外部标准、AGENTS.md、PRODUCT.md、DESIGN.md、impeccable 主技能与相关参考；已运行仓库技能目录下的 `scripts/impeccable.cmd context --target DisplaysPage.cs`。当前分支为 `codex/ui08-premium-displays`。

用户已回复“允许继续，保留失败记录”：本轮保留既有交互捕获失败，以稳定静态 WPF 矩阵完成亮暗前后对照。仅修改 `DisplaysPage.cs`、`Theme.cs` 的新增显示页令牌与本报告；未修改外壳、安装器、验证资产、其他页面。构建、运行时、344 项静态矩阵及最终全量发布门禁均退出 0；独立视觉审查为 ship，文档复核完成。本轮仅一个 commit。

## 证据与问题分级

- **P0（本轮验收阻塞，非已确认的产品缺陷）**：未改 UI 的基线连续两次执行交互视觉门禁，均在显示页亮色首帧失败，退出 18，截图只有一种颜色。补充诊断等待 500ms 后截图仍为单色，不能只归因为首帧过早。静态 WPF 渲染截图正常；尚未确认是当前捕获环境问题还是既有窗口呈现问题。不能修改外壳/门禁来使本轮通过，也不能将默认 SKIP 当作 PASS。
- **P1**：当前未发现有证据支持的显示页严重可用性问题。
- **P2**：设备名相对页标题内缩 18 DIP，削弱主要左对齐线；可编辑数值使用 12 DIP，与功能性价值的重要程度不匹配；横向铺满的四个预设按钮与主亮度控件争夺分量。现状本身已是平面列表，不能虚构“卡片套卡片”问题。

可复核的现状静态图（820×560，100%/96 DPI，来自上轮最终全量门禁，之后未改任何 UI 源文件）：

- `runtime/diagnostics/ui08/before-static/page-displays-ready-en-light-100.png`
- `runtime/diagnostics/ui08/before-static/page-displays-ready-en-dark-100.png`
- 同目录还保存原始完整静态矩阵，供后续对照其他页面是否保持不变。

## 已跑命令与原始结果

```powershell
Get-Process LumaDeck -ErrorAction SilentlyContinue | Stop-Process
cmd /c build-exe.cmd
```

基线构建退出 0，无 stdout/stderr；该次构建时尚未修改 UI 源文件。

机器默认执行策略拒绝直接 `powershell -File`，因此仅对子进程增加 `-ExecutionPolicy Bypass`，未修改任何系统执行策略。

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-visual-regression.ps1
```

```text
SKIP visual regression requires explicit -InteractiveGui permission.
```

返回 0，但结果是 SKIP，不计作视觉门禁通过。随后执行：

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-visual-regression.ps1 -InteractiveGui
```

第一次原始输出：

```text
METRIC tray flyout (light) first-capture=41ms blank=0.18%.
METRIC tray flyout (dark) first-capture=11ms blank=0%.
FAIL displays (light) first frame is predominantly white/transparent or visually empty. BlankRatio=0 Colors=1.
EXIT_CODE=18
```

原样复跑一次，第二次原始输出：

```text
METRIC tray flyout (light) first-capture=52ms blank=0%.
METRIC tray flyout (dark) first-capture=17ms blank=0%.
FAIL displays (light) first frame is predominantly white/transparent or visually empty. BlankRatio=0 Colors=1.
EXIT_CODE=18
```

补充诊断仅复用原脚本的窗口查找、PrintWindow 捕获与退出函数，未修改断言，也不计作验收。原始输出：

```text
INITIAL_BOUNDS=760x460
SETTLED_BOUNDS=720x520
diagnostic-initial.png COLORS=1
diagnostic-settled.png COLORS=1
DIAGNOSTIC ONLY: no gate assertions were changed or waived.
```

对应日志及截图在 `runtime/diagnostics/ui08/visual-before.txt`、`visual-before-retry.txt`、`capture-diagnostic.txt`、`diagnostic-initial.png`、`diagnostic-settled.png`。500ms 后的尺寸变化说明预览尺寸设置已执行，但不能据此证明整个窗口已经正确呈现。

## 设计方向与实施

参照 `frontend-taste/SKILL.md` 的第 2、8–9、16–17、22–26 节：先生成并分析参考图，精确提取对齐、字体层级、间距、组件比例；减少无意义围框与微标签；实现应忠于可读参考，不自由漂移。

设计参考由内置 ImageGen 基于现状截图生成，保存到 `runtime/diagnostics/ui08/design-reference-light.png`。它是设计参考，不是改后截图，也不是交付应用中的位图资源。提示要求保留外壳和所有文案，只改显示页，设备身份对齐页标题、保留五列亮度布局、缩短预设按钮并强化数值层级；禁止新卡片、文案、图标、装饰辉光、阴影、摄影和营销式 hero。

原始完整生成提示保存在 `runtime/diagnostics/ui08/design-reference-light.prompt.txt`，参考输入是改前英文亮色静态截图；使用内置 ImageGen，没有 CLI/API fallback，也没有给程序加入位图依赖。

分析结果：参考图采用一条主左对齐轴与平面设备列表；标题仍约 22 DIP，设备名约 14 DIP；主亮度轨道连续，预设按钮在等分网格内缩短；以留白区分身份、主控件与次级披露。生成图存在自然缩放，不能把它当作逐像素准确的 WPF 测量结果，也不能据其改变外壳。实现必须同时遵守原有 skeleton/ready 带区对齐、稳定行身份、焦点与高对比契约。

参照 `motion-design/SKILL.md` 的 Three Pillars、Property Selection 的最少属性原则与功能性反馈原则。外部标准的 Premium 350–600ms、环境动画、回弹或三层动画要求与 AGENTS/MotionPolicy 冲突，采用仓库优先级，不引入新时长或装饰动画。

沿用 ContinuousInput 0 / Press 60 / Hover 80 / Status 120 / Page 140ms 与现有 ease-out；不新增动效代码，不动画化布局属性，减少动画/菜单动画/高对比判定链不动。

## 令牌变更表

全部为新增的显示页专用令牌；旧值是原调用处字面量，未改变任何既有共享令牌的值或语义。无新增颜色、字体族、圆角、阴影或动效令牌。

| 名字 | 旧值（调用处） | 新值 | 用在哪 |
| --- | --- | --- | --- |
| DisplaysPageInsets | 24,20,24,20 | 28,24,28,24 DIP | 显示页根内容边距 |
| DisplaysHeaderMargin | 0,0,0,4 | 0,0,0,12 DIP | 标题与后续信息的距离 |
| DisplaysMonitorPadding | 就绪/加载 18,16,18,14；空态 18 | 0,24,0,20 DIP | 就绪、加载及空态设备行，统一主左轴 |
| DisplaysIdentityMetaMargin | 0,3,0,0 | 0 DIP | 设备名与来源说明，保持 34 DIP 身份带 |
| DisplaysMonitorNameFontSize | 13 DIP | 14 DIP | 主设备名，仍继承原字体与 SemiBold |
| DisplaysBrightnessFontSize | 12 DIP | 16 DIP | 亮度数字输入；对比度仍为 Caption 12 |
| DisplaysPresetMaxWidth | 无上限 | 60 DIP | 预设按钮及对应加载骨架；窄列仍可自适应收缩 |

数值对比度输入的原 12 绑定现有 Caption 角色，值和语义不变。页标题保留原 22/SemiBold 字面量，以满足既有源码门禁。新增 subtitle 自动换行以适应较窄宽度；文案没有改字。

## 验收例外与风险

- 用户已明确授权上述静态矩阵替代方案；交互捕获依旧记录为既有失败，不记 PASS。
- 构建、运行时等价、344 项静态矩阵、最终全量发布门禁已 PASS；该结论不包含失败的交互 PrintWindow 捕获。
- 不以默认脚本的退出 0/SKIP、单色图片或设计参考图冒充验收通过或改后截图。
- 就绪/加载行新增 14 DIP 留白；空态上下 padding 合计增加 8 DIP（36→44）。短窗口可能少露出部分下一行；沿用既有滚动容器，未删除、折叠或改变任何功能入口。
- Commit hash：见文末的精确 Git 查询；最终完整 SHA 同时在交付回复中给出。

## 前后对照与尺寸

以下四张均为同一静态 WPF fixture、同一窗口 820×560、100% 比例、PNG 编码 DPI 95.9866×95.9866（逻辑 96 DPI）。中文与亮度值 72、同一长设备名、同一刷新时刻一致。不是生成图，也不是单色 PrintWindow 捕获。

| 外观 | 改前 | 改后 |
| --- | --- | --- |
| 亮色 | `runtime/diagnostics/ui08/before-light.png` | `runtime/diagnostics/ui08/after-light.png` |
| 暗色 | `runtime/diagnostics/ui08/before-dark.png` | `runtime/diagnostics/ui08/after-dark.png` |

亮色前后：

![亮色改前](C:/Users/12547/Desktop/LumaDeck/runtime/diagnostics/ui08/before-light.png)

![亮色改后](C:/Users/12547/Desktop/LumaDeck/runtime/diagnostics/ui08/after-light.png)

暗色前后：

![暗色改前](C:/Users/12547/Desktop/LumaDeck/runtime/diagnostics/ui08/before-dark.png)

![暗色改后](C:/Users/12547/Desktop/LumaDeck/runtime/diagnostics/ui08/after-dark.png)

完整 before-static 与 after-static 目录各保存 344 张图，包含中英、亮暗、100/125/150/200% 与窄窗口及各状态。对照原始结果：

```text
PASS unchanged non-Displays screenshot SHA256 count=212
METRIC changed Displays screenshot count=132
runtime\diagnostics\ui08\before-light.png 820x560 DPI=95.9866x95.9866
runtime\diagnostics\ui08\after-light.png 820x560 DPI=95.9866x95.9866
runtime\diagnostics\ui08\before-dark.png 820x560 DPI=95.9866x95.9866
runtime\diagnostics\ui08\after-dark.png 820x560 DPI=95.9866x95.9866
```

## 本轮验证

| 命令 | 结果 |
| --- | --- |
| `cmd /c build-exe.cmd` | PASS，退出 0；构建前先停 LumaDeck |
| `powershell -ExecutionPolicy Bypass -File .\verify-product-shell-runtime.ps1` | PASS，退出 0；行身份、焦点、交互、硬件委托与骨架对齐不变 |
| `powershell -STA -ExecutionPolicy Bypass -File .\verify-static-ui-render.ps1` | PASS，退出 0，344 项；作为用户批准的亮暗对照依据 |
| `powershell -ExecutionPolicy Bypass -File .\verify-visual-regression.ps1` | 退出 0 / SKIP，未伪报为 PASS |
| `powershell -ExecutionPolicy Bypass -File .\verify-visual-regression.ps1 -InteractiveGui` | 基线两次退出 18；用户已明确允许保留失败记录并继续 |
| `powershell -ExecutionPolicy Bypass -File .\verify-release.ps1` | PASS，最终退出 0；全部默认门禁，含未修改的安装生命周期验证 |

关键运行时原始度量：

```text
METRIC shell-first-frame-ms=51
METRIC shell-first-frame-blank-percent=0.00
METRIC monitor-row-heights-100% ready=203 loading=203
METRIC monitor-row-heights-125% ready=253.75 loading=253.75
METRIC monitor-row-heights-150% ready=304.5 loading=304.5
METRIC monitor-row-heights-200% ready=406 loading=406
PASS product shell navigation and DisplaysPage runtime equivalence.
EXIT_CODE=0
```

原行高 189 DIP，新行高 203 DIP；增加的 14 DIP 仅来自行上/下留白。身份 34、主控件 44、预设 38、披露 42 DIP 的原有带区及五列结构保持不变。数值输入仍 46×28 DIP，增大字形但不增控件尺寸，未移动交互绑定或修改 TabIndex。

补充内容检查：`PASS localized content keys unchanged count=82`；本轮未改文案字符串或本地化资源。

静态矩阵原始结果：

```text
PASS static production-control matrix rendered 344 cases (15932532 bytes; manifest EB8873F421F3C7CAFF0030FBB251F2D8D82572C2A4CDF97A3F0F5F90FFBF603A) to C:\Users\12547\Desktop\LumaDeck\runtime\diagnostics\static-matrix without entering the visible virtual desktop, changing foreground focus, injecting input, or reading monitor hardware.
METRIC static-flyout-corners samples=16 production-contract=required first=flyout-normal-en-light-100=#FFF9FAFB,#FFF9FAFB,#FFF9FAFB,#FFF9FAFB
EXIT_CODE=0
```

首轮全量门禁发现 `verify-task-4-visual-system.ps1` 的既有源码正则要求 `FontSize = 22,`，等值绑定 `Theme.PageTitleFontSize` 也会失败。已仅恢复原 22/SemiBold 字面量，保持像素外观不变；没有改门禁。定向复测输出 `Task 4 visual-system contracts passed.`，构建退出 0。首轮失败日志完整保存在 `runtime/diagnostics/ui08/release-initial-failure.txt`，最终日志为 `release.txt`。

最终全量门禁再次生成的矩阵 manifest 仍为 `EB8873F421F3C7CAFF0030FBB251F2D8D82572C2A4CDF97A3F0F5F90FFBF603A`，与送审图片完全一致，确认标题源码兼容性修正未改变渲染。最终末段原始输出：

```text
== Monitor timeout behavior ==
PASS monitor enumeration timeout behavior is statically verified.
== Non-GUI smoke test ==
PASS non-GUI smoke test passed. Skipping GUI startup checks; re-run with -InteractiveGui to preview the tray UI.
== GUI checks skipped ==
Run verify-release.ps1 -InteractiveGui to include visible tray UI checks.
PASS release verification completed.
EXIT_CODE=0
```

`git diff --check` 通过。构建日志为 `build-after.txt`，定向运行时日志为 `runtime-after.txt`，静态日志为 `static-after.txt`，默认视觉脚本的最终 SKIP 日志为 `visual-default-after.txt`，均位于 `runtime/diagnostics/ui08/`。这些生成证据按任务要求留在 runtime，不额外修改忽略规则或提交生成图片。

## 独立审查

`impeccable_finish_reviewer` 独立查看全部要求的 20 张前后截图与最终产品 diff，给出 **disposition: ship**，`material_fixes: None`。其五节结论为 persistence / fidelity / ceiling / material_fixes / keep；确认原生字体、平面材质、亮暗主题、主对齐线、预设层级、错误恢复与窄窗口/200% 可读性符合本轮约束。未运行 web HTML/CSS 检测器，因为目标是 Windows WPF C#；使用本仓库平台契约与原有门禁。

本轮是既有世界内的显示页专用扩展，不替换全局视觉世界。按任务边界保持 DESIGN.md 和 .impeccable/design.json 不变；新增令牌的完整规范放在本报告中，旧令牌语义没有更改。外部 minimalist 标准中面向营销页的 hero、签名组件与跨页排版不机械移植到原生工具。

`impeccable_documenter` 随后独立核对令牌、旧调用值、截图文件哈希与图数、系统文档和动效实现；确认七项令牌与实现一致，两组矩阵各 344 图，四张主对照图与原 fixture 一致，全局系统文档按范围保持不变。其唯一措辞修正（区分就绪/加载 +14 DIP 与空态上下 +8 DIP）已并入本报告。

## Direction contract

**THESIS**：一个平面光学控制行，共同左轴、明确可编辑值、次级预设；以比例和留白建立精度，不增加围框或装饰。

**OWN-WORLD**：现有系统字体、瓷白/石墨与系统强调色，6 DIP 控件圆角、细线、零新增阴影。其余页面逐图哈希不变。

**STORY**：先识别设备，立即调亮度；需要时选预设或展开更多控制；加载、待定及错误仍在原位置清楚呈现。

**FIRST VIEWPORT**：28/24 DIP 页边距，22 DIP 页标题和原副标题；右侧保留计数与刷新；设备名 14 DIP 对齐标题；连续亮度轨道旁的 16 DIP 数字输入；四个上限 60 DIP 预设按钮与原披露。

**FORM**：任务已固定 Windows 产品世界，基于已生成且深度分析的单表面参考完成局部重做；该图是结构参照，不声称用户逐像素批准，不进行替换世界的概念抽签。

**FINISH**：原有运行时/静态/全量发布门禁、用户批准的捕获例外、独立审查、令牌文档与单 commit；不将未复核的生成图当作实际截图。

## 提交

分支：`codex/ui08-premium-displays`。提交仅含 `DisplaysPage.cs`、`Theme.cs` 和本报告。原先未跟踪的 `docs/project-completeness/R05-install-lifecycle.md` 保持原样，未加入提交。

提交信息：

```text
ui: DisplaysPage - premium minimalist pass (frontend-taste + motion-design)
```

Commit hash 为本报告所属的单个提交，可精确解析：

```powershell
git log -1 --format=%H -- docs/ui-upgrade/rounds/UI08-premium-displays.md
```

同一 commit 的文件无法预先包含自己的最终 SHA；报告保留精确查询，交付回复给出实际完整 SHA，避免写入父提交或 amend 前旧 hash。不合并、不推送。

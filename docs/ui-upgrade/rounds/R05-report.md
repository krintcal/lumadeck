# R05 · 动效层收敛

日期：2026-09-22 起草，2026-09-24 续作验收。目标：补齐减少动画判定、低风险收敛执行点，并落实唯一动效契约。对应 R01 F05。

## 编辑前证据

已运行仓库 impeccable v4.3.1 context，并阅读 animate、craft-floor、R01 动效盘点/F05、R02/R04/R06 报告。采用产品既有 Windows/quiet/precise/reliable 方向，不采用技能中的 web 时长建议。

| 等级 | 证据（修改前行号） | 本轮处置 |
|---|---|---|
| P1 | UiMotion.cs:21–100 已合并应用开关、ClientAreaAnimation、高对比，但未读取 MenuAnimation；Theme.cs:544–555 未监听它。 | 补 MenuAnimation；保留已有高对比保护，不声称高对比此前缺失。 |
| P1 | Theme.cs:623–635 RevealStatus 禁用分支只设置基础 Opacity，未清除已有动画时钟；页面/弹窗没有集中登记以在运行中禁用时结束。 | 统一透明度执行及弱引用登记，禁用时清钟并设置终态。 |
| P2 | Theme.cs:568–645 按压/状态执行散落；OpticalSignal.cs:108/112 有 pending/成功展示计时。 | 仅迁移透明度执行；绑定和计时器按风险保留，见下表。 |

无本轮新 P0。修改前从当时干净 HEAD 构建并生成完整 344 例矩阵；来源提交见 evidence/R05/baseline-commit.txt。编辑前证据基于源码度量；基线渲染使用修改前 exe，在源码编辑期间独立完成。已直接查看英文托盘及失败恢复页的亮/暗基线。

## 2026-09-24 半成品审阅

审阅 UiMotion.cs、Theme.cs、DESIGN.md 的全部 diff、验证脚本与旧报告后，生产实现符合任务书及 AGENTS.md，无需扩大或重写生产改动。动效只保留既有反馈与页面/弹窗连续性，预算沿用 0/60/80/120/140ms，无新增焦点动效。

P1：验收闭环未完成（after-render.log 为空、after 清单与配对缺失）；本次补全。P2：报告有待填字段，计划仍为“撞额度”；本次修正。无新增 P0。

旧基线提交为 20a24e3751af0243cd3394cdb99d82b46bed9744；与续作 HEAD 86a9209 之间只有计划、R03 报告和 verify-product-controls.ps1 差异，生产源码一致。before.sha256 有 344 个唯一文件名，留存 8 张 PNG 的实际哈希全部匹配清单。保留既有基线及来源，不覆盖成修改后图。

## 改动文件与行范围

- UiMotion.cs:1–114：读取 MenuAnimation，新建 RefreshSystemPreferences 三输入刷新；原 RefreshSystemPolicy 两参数入口保留，转发并读取真实 MenuAnimation，避免现有反射调用发生重载歧义。
- UiMotion.cs:399–471：WpfOpacityMotionAdapter 负责透明度过渡与正在运行的过渡登记；弱引用不持有控件生命周期，重复开始/完成时移除登记。
- UiMotion.cs:483–524、549–603：页面/弹窗复用登记，在禁用及完成时清理；原时长、位移、Window 不平移分支和缓动不变。
- Theme.cs:154–165、544–559：主题通知前结束禁用动画；监听三个系统属性。
- Theme.cs:623–641：RevealStatus 和 AnimateOpacity 委托统一执行。
- DESIGN.md:157–179：新增“动效契约”节，并改正原先仅列 ClientAreaAnimation 的概述。
- verify-motion-policy.ps1：新增离屏行为验证，覆盖策略组合、动态禁用和旧时钟清理。
- docs/UI-UPGRADE-PLAN.md、本报告及 evidence/R05/：轮次与验收证据。

Monitor*.cs、MccsCapabilitiesParser.cs、OpticalSignal.cs、所有页面/托盘生产源码、构建脚本、依赖、XAML 模板机制均零 diff。没有新颜色/字体/圆角或布局动画，没有修改用户文案。

## 三项任务逐条处置

| 任务 | 结果与理由 |
|---|---|
| 减少动画覆盖 | MenuAnimation 进入缓存初始化、For 和实时刷新判定；高对比保护保留。新增运行中透明度/页面/弹窗的终态收束；原按压复位与悬停画笔失效机制保留。 |
| 执行点收敛 | Theme 中通用 DoubleAnimation 构造与状态透明度构造合并到 UiMotion。Theme.EnablePressMotion 的事件绑定、AttachedProperty、WeakReference 列表仍原位：迁移会扩大绑定/解除绑定风险，没有必要。Theme 的两个入口名称保持不变。 |
| SuccessHold | OpticalSignal.cs:112 原位保留 1200ms 成功展示计时；:108 的 TransitionMilliseconds 仍是 Page 的既有别名，用作 pending 展示计时。两者属于状态机和计时器生命周期，迁移或改时长可能改变反馈语义，因此只文档化。 |
| 契约文档 | DESIGN.md 明列档位、允许/禁止属性、判定链、执行边界。sidecar 已是 0/60/80/120/140，无需变更。context 提示其时间戳落后于 DESIGN.md；本轮记录此提示，不扩展同步范围。 |

## 档位与减少动画代码证据

| 角色 | 时长 | 行为 |
|---|---|---|
| 连续输入 | 0ms | 即时，不改变 DDC 调度。 |
| 按压 | 60ms | 透明度 0.82 / 1；禁用时 1。 |
| 悬停 | 80ms | 保留 ColorAnimation。 |
| 状态 / 弹窗 | 120ms | 状态透明度；弹窗透明度与最多 4 DIP 平移，无缩放。 |
| 页面 | 140ms | 透明度与 2 DIP 平移。 |
| 成功停留 | 1200ms | 信息展示时长，非转场档位。 |

缓动统一 QuinticEase / EaseOut。允许 opacity / RenderTransform translate / scale / 颜色与背景 / 阴影与模糊；不因此添加效果。禁止 Width / Height / Margin / Padding / 位置重排动画。

判定：EnableMotion && ClientAreaAnimation && MenuAnimation && !HighContrast。

- UiMotion.cs:22–27 初始化系统缓存；:60–80 For 读取系统菜单动画；:82–114 刷新与 Current 判定。
- Theme.cs:544–559 监听 HighContrast / ClientAreaAnimation / MenuAnimation，读系统当前值并通知；UiMotion.cs:45–57 的应用偏好变化同样走主题通知。
- ClientAreaAnimation=false：禁用所有上述转场；MenuAnimation=false：同样全局禁用；HighContrast=true：同样禁用，沿用既有高对比画笔。恢复三个系统条件后仍须 EnableMotion=true。
- Theme.cs:154–159 在分发 ThemeChanged 前执行按压复位和 WpfOpacityMotionAdapter.FinishWhenDisabled。
- UiMotion.cs:432–446：清除活动透明度动画、Opacity=1，页面/弹窗 RenderTransform=Identity；:449–457 禁用状态直接清除时钟并设置目标。
- Theme.cs:568–616、643–671：按压禁用分支及既有控件弱引用复位，取消旧时钟，Opacity=1。
- UiMotion.cs:302–317、364–372：悬停主题变更使旧完成回调代次失效并替换最终画笔；禁用的新悬停直接目标画笔。
- UiMotion.cs:483–492、549–558：新页面/弹窗在禁用时清除时钟、Opacity=1、Transform.Identity。

## 验收

本次续作重新运行正式构建、一致性、非 GUI 冒烟、OpticalSignal、动效策略及完整静态矩阵，全部 PASS。verify-static-ui-render.ps1：344 例（exit 0）；capture-matrix.ps1 -Phase after：按文件名配对 344/344，344 相同、0 变化、0 缺失、0 新增。前后清单 SHA256 均为 335940E656EE0FF4AF116AAD04869C499035B4DFEC2FD90FB4C57928C4B22DCC。

- 2026-09-24 修改后 cmd /c build-exe.cmd 重跑 PASS（exit 0）；构建前停 LumaDeck。修改前构建和渲染为上一轮留存记录，本次未冒称重跑基线构建。
- verify-ui-consistency.ps1：PASS。
- smoke-test.ps1 -AllowCloseExisting：PASS（non-GUI，脚本明确跳过 GUI 启动检查）。
- verify-optical-signal.ps1：PASS（既有 optical feedback / tray states / segmented rails / icons / flyout effects）。
- verify-motion-policy.ps1：PASS。覆盖 16 种应用/系统开关组合；四个动态禁用入口；状态/按压/悬停/页面/弹窗终态；用可控时钟先激活旧状态动画再验证取消；模拟 MenuAnimation 属性通知验证实际监听刷新。最终正式 exe 已重跑通过。
- 新增测试不修改 Windows 系统开关、不注入鼠标、不创建可见窗口。未连接可见源的 WPF 元素不可靠地产生帧，因此验证排队登记、最终属性与可控时钟，不把这些检查当作真实动画播放测试。
- 所有 PowerShell 验证使用进程级 -NoProfile -ExecutionPolicy Bypass，未更改系统策略。

## 前后图像证据

目录 docs/ui-upgrade/evidence/R05/：before.sha256 / after.sha256 保存 344 例完整清单；comparison.json 按文件名配对，capture-matrix.ps1 可复现配对。before/ 与 after/ 各保存 8 张同名原尺寸截图：

- flyout-normal-en-{light,dark}-100.png（392×229）。
- page-settings-default-en-{light,dark}-100.png（820×560）。
- page-displays-ready-en-{light,dark}-100.png（820×560）。
- page-displays-write-failure-en-{light,dark}-100.png（820×560）。

before-render.log / after-render.log / build.log / consistency.log / smoke.log / optical.log / motion.log / comparison.log 保存验证记录。静态渲染未改变布局或默认状态。本次直接查看 before/after 的托盘亮暗原图及 after 的失败恢复页亮暗原图；托盘同尺寸且完全一致，恢复按钮边界完整。8 对留档 PNG 与对应清单相符，全部哈希相同。本轮不以图片证明运行时运动品质。

## 遗留与风险

真实交互 / 帧率实测：**未执行**。任务明确本机抓不到分层窗口像素，-InteractiveGui 首帧空白并会抢焦点；本轮未运行它。系统动画开关的真实设置界面切换、主题切换时持续悬停、快速导航往返、连续拖动帧时间、真实多屏和物理 DDC 行为仍需人工环境验证。

保持 Theme 既有 UI 线程调用约定；未扩展为跨 Dispatcher 动画服务。悬停原有画笔恢复/代次和订阅生命周期保持，未另做主题画笔重构。OpticalSignal 展示计时保留，不声称所有状态机计时都迁到 UiMotion。

## 提交

单一提交：ui: R05 - motion layer consolidation。

Commit hash 精确读取：git log -1 --format=%H -- docs/ui-upgrade/rounds/R05-report.md。与前轮相同，用报告所属提交解析避免自引用 hash；实际 hash 在交付回复中记录。

## 复核（普瑞塞斯 · 2026-09-24 15:54）

代码由 Codex 起草（9/22 撞额度停在半路）、9/24 续作完成并自验后提交 `3b85f62`。以下为**我按其工作区实际内容重跑**的结果，不采信自述：

| 复核项 | 结果 |
|---|---|
| `cmd /c build-exe.cmd` | PASS，exit 0，`LumaDeck.exe` 1,858,048 B |
| `smoke-test.ps1` | PASS（非 GUI） |
| `verify-ui-consistency.ps1` | PASS |
| `verify-motion-policy.ps1`（本轮新增） | **PASS**：16 种开关组合、4 处运行中禁用门、状态/按压/悬停/页面/弹窗终态与陈旧时钟取消（离屏；脚本自身已声明未做真实交互与帧率测量） |
| `verify-static-ui-render.ps1` | PASS，344 例，manifest `335940E656EE0FF4AF116AAD04869C499035B4DFEC2FD90FB4C57928C4B22DCC` |
| **344 例配对 vs R06 验证基线** | **344/344 配对、变化 0、无缺失无新增** —— 动效属运行时行为，静态渲染零变化，符合本轮预期；与本报告自测的"0 变化"一致 |

范围复核：本提交只含 `UiMotion.cs`(+95) / `Theme.cs` / `DESIGN.md` / 计划 / 本报告 / `verify-motion-policy.ps1`；**页面文件、`Monitor*`、XAML、构建脚本零 diff** ✓

未复核项（与本报告一致）：真实交互与帧率、混合 DPI/多屏、Narrator、`-InteractiveGui`（按要求未跑）。**R05 判定：通过。**


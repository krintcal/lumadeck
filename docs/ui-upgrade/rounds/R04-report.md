# R04 · 排版角色契约

日期：2026-09-22。范围：Theme.cs 与排版文档，对应 R01 F06。

## 目标与改动

将现有排版用法命名为语义角色，纠正文档，保持像素输出不变。

- Theme.cs：新增六组字号/字重令牌，仅 Theme.Btn 的 13/Medium 改用等值 ActionLabel 令牌。
- DESIGN.md：同步角色、使用边界、真实行高行为和 numeric input 既有覆盖值。
- .impeccable/design.json：同步六个角色元信息及按钮预览13/500、显示页数值预览12/600。
- docs/UI-UPGRADE-PLAN.md：更新 R04 状态。
- 本报告及 docs/ui-upgrade/evidence/R04/：验证与前后证据。

页面文件、Monitor*、UiMotion、构建脚本、依赖与模板机制均未改动。无新字体、颜色、圆角、动效或 XAML 文件。

## 修改前证据与 F06 处置

无本轮新增 P0/P1；F06 为 R01 定义的 P2 文档/角色缺口。

| 问题 | 源码证据（修改前） | 处置 |
|---|---|---|
| button type | Theme.cs:1225–1226 为13/Medium，文档label12 | 定义 ActionLabel，按钮等值引用，文档及两个按钮预览改为13/500。 |
| monitor identity | DisplaysPage.cs:1225–1226 为13/SemiBold | 定义 SectionTitleCompact，文档纠正；页面不改。 |
| headline18 | 全仓实际18仅 TrayFlyoutRows.cs:217–218亮度输入；页面标题22 | 定义 BrightnessValue；说明旧headline元数据键代表突出数值，没有18页面标题表面。 |
| 13与12说明 | SettingsPage.cs:79–81为13并换行；DisplaysPage.cs:327–329为12紧凑页头补充 | Body用于持续阅读的可换行说明，Caption用于紧凑上下文/状态。不是按句子完整与否机械分配；About页既有12正文保留。 |

已运行 impeccable context，阅读 typeset / craft-floor / R01 / 施工计划。保留 PRODUCT 的 windows 平台有意扩展，不接受工具的 web 回退建议。技能要求的独立字体评估由只读子代理完成，机械扫描由主代理独立执行；编辑前后 detect 均返回 []，C# 不在可靠覆盖范围，不能视为排版正确证明。

## 角色表与三档证据

每个角色在 Theme 中都有 `<名称>FontSize` 常量与 `<名称>FontWeight` 只读字段；单位为WPF DIP。DESIGN.md及sidecar字号/字重完全对应。

| 名称 | 字号 / 字重 | 用途 | 当前等值用法（不是全部已迁移） |
|---|---|---|---|
| PageTitle | 22 / SemiBold600 | 全页标题 | DisplaysPage:320、SettingsPage:73、AboutPage:102、QuickBrightnessPage:252 |
| BrightnessValue | 18 / SemiBold600 | 突出亮度数值 | TrayFlyoutRows:217–218 |
| SectionTitleCompact | 13 / SemiBold600 | 紧凑身份/分组标题 | DisplaysPage:1225–1226；Theme.BuildSectionTitle |
| ActionLabel | 13 / Medium500 | 常规命令文字 | Theme.Btn，已引用令牌；调用端覆盖值保留 |
| Body | 13 / Normal400 | 可换行说明 | SettingsPage:79；Theme.BuildHelperText（行高17） |
| Caption | 12 / Normal400 | 紧凑补充/状态 | DisplaysPage:327；Theme.BuildInlineStatus |

紧凑尺度为12/13/18三档，22为既有页标题；并不虚构全产品只有三种字号。11元数据、15对话框标题、图标字号、特定调用覆盖仍保留。字体沿用窗口既有系统字体栈，无下载或新增字体资产。移除未实际兑现的全局比例行高描述，保留WPF自动行高与helper17 DIP。只迁移按钮令牌，其他角色的页面接入留后续独立轮。

## 验证与前后证据

- 修改前 build-exe.cmd 通过；修改后 build-exe.cmd 通过。中途一次构建因基线渲染进程占用exe出现CS0016，等待该进程退出后原命令通过，非编译错误。
- verify-static-ui-render.ps1 修改前通过，344例；修改后通过，344例。文件名一对一配对344/344，变化0、缺失0、新增0；两份manifest SHA256同为1DAF1978CE06962261F1F679BF39AD1C3DF8DD51162A5174C79501B2CEA15B7D。
- verify-ui-consistency.ps1 通过：共享几何与设置控件一致。
- smoke-test.ps1 通过：non-GUI smoke；脚本明确跳过GUI启动检查。
- 首次普通 powershell -File 被本机执行策略阻止；后续均使用进程级 -NoProfile -ExecutionPolicy Bypass -File，未更改系统策略。
- git diff --check 通过；C#改动仅常量/readonly字段及两处等值引用，符合C#5/.NET4.0。

证据目录：docs/ui-upgrade/evidence/R04/。before.sha256 与 after.sha256 保存完整344例清单；按文件名映射配对比较（不是整行排序diff），结果见 comparison.json。before/ 与 after/ 保存下列16张对应PNG；相同820×560 DIP窗口，125%为1025×700像素，150%为1230×840像素。before-render.log / after-render.log / consistency.log / smoke.log 保存执行结果。

实际通过图像工具逐张查看以下16张基线图（来自runtime/diagnostics/static-matrix，随后复制到before/）；后测与同名基线的文件哈希配对验证确保适用性：

- page-displays-ready-en-dark-125.png
- page-displays-ready-en-dark-150.png
- page-displays-ready-en-light-125.png
- page-displays-ready-en-light-150.png
- page-displays-ready-zh-dark-125.png
- page-displays-ready-zh-dark-150.png
- page-displays-ready-zh-light-125.png
- page-displays-ready-zh-light-150.png
- page-settings-default-en-dark-125.png
- page-settings-default-en-dark-150.png
- page-settings-default-en-light-125.png
- page-settings-default-en-light-150.png
- page-settings-default-zh-dark-125.png
- page-settings-default-zh-dark-150.png
- page-settings-default-zh-light-125.png
- page-settings-default-zh-light-150.png

另直接打开复核了 after/page-settings-default-en-light-125.png 与 after/page-settings-default-en-dark-125.png；与before一致。构建验收后已重新启动LumaDeck，确认进程存在。

这些图中，设置说明按空间换行、英文预设编辑按钮保持边距；中英文长显示器名完整呈现，数值/滑杆/预设行未挤压。未见非预期截断、可辨识的半像素栅格模糊或控件重叠。此为静态图片视觉结论，不等同于真实屏幕ClearType或所有字体回退验证。


## 遗留与边界

- R01 F01 显示页失败恢复行裁切仍留R06，本轮没有修改其布局。
- 静态DPI截图不等价于真实跨屏DPI、系统文本大小、字体回退矩阵或辅助技术实测。
- 未执行 InteractiveGui、硬件交互、拖动帧率和真实多屏验证；不属于本轮角色契约验收，亦不据静态图推断通过。
- 其他页面继续保留字面量；不能宣称全产品已经接入令牌。

## 提交

单一提交：ui: R04 - type scale roles。
提交 hash 以 git log -1 --format=%H -- docs/ui-upgrade/rounds/R04-report.md 解析本报告所属提交（避免在提交自身内容中嵌入无法自洽的自引用hash）；最终交付回复记录实际hash。

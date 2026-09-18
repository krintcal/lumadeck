# R01 · Native 只读审计

日期：2026-09-18。审计基点：`5fb52ae`。唯一交付文件：本报告；未修改代码、设计资产、脚本或现成截图。

## 平台判定与结论

**原生形态通过，交付质量仍有缺口。** 三项主导航、紧凑亮度控制、渐进展开和 Windows 字形符合本产品定位，没有必要换视觉世界。确认 **P0 1 条、P1 4 条、P2 3 条**；按任务书定义分级，不使用技能默认的 P3。P0 是已见裁切，并不声称按钮完全无法点击。

本轮先运行 `.agents\skills\impeccable\scripts\impeccable.cmd context`（成功），再读 `audit.native.md`、`routing.md`。context 报 `windows` 不受支持并回退 web；按仓库明确扩展保留 windows，未运行 web detect/live，也未套用 iOS/Android 触控尺寸规则。选读 Theme、外壳、托盘、预设轨、显示页、设置/关于页实现；完整读取 UiMotion。未读取 craft-floor，因为没有 UI 编辑。

| 维度 | 暂评 /4 | 依据与边界 |
|---|---:|---|
| 可访问性 | 2 | 有命名、焦点样式和状态信息，但暗色错误文字对比度不足；未实测 Narrator |
| 性能 | — | 静态图片不能给出启动耗时、帧率或硬件延迟评分 |
| 外观与主题 | 2 | 语义画笔已集中，按钮内边距和设计资产仍有偏差 |
| 平台一致性 | 3 | WPF 控件与导航清楚；共享模板未兑现调用端的 Padding |
| 自适应 | 2 | 常规三档图稳定，但错误恢复区横向溢出 |
| 合计 | 9/16 已评项 | 不把未测性能记成通过，也不外推完整 /20 健康等级 |

## 证据完整性与采样

`runtime/diagnostics/static-matrix/` 实有 236 张 PNG：en-light 86、en-dark 86、zh-light 64，**zh-dark 0**。文件名末档位分布为 100：87（包含 compact）、125：57、150：54、200：38；并非完整语言×主题×DPI 笛卡尔积。

`docs/ui-upgrade/baseline/` 实有 2 张而非任务书所述 4 张；该目录及 runtime/diagnostics 递归查找均未找到 `.sha256`。两张留档与矩阵同名图 SHA256 一致：

| 留档图 | SHA256 |
|---|---|
| flyout-normal-zh-light-100.png | B1E2D864A7A5D8C6A29E9AB1B4BAB440AC6449C61CEE92D2DA97395859714316 |
| page-settings-default-zh-light-150.png | CE23AEFF7C0F14DABE6B252424D6D80C4E94A3CBBA97BD1D120516F8C4D10854 |

以下图名除明确标注 baseline 外均相对 `runtime/diagnostics/static-matrix/`。实际打开了 24 张现成图片（含两张留档）；不是逐张检查全部 236 张。来源清单缺失，无法证明截图对应当前源码编译产物；图片结论与源码结论分别陈述。脚本 `verify-static-ui-render.ps1:849` 使用 RenderTargetBitmap 的 DPI，不能代替真实窗口跨屏 DPI 切换。其 `:2344` 检查暗色配对、`:2408` 写清单，而现成产物不满足这些条件，因此不宣称这是一套已完整跑通的当前基线。

## 问题清单

[P0] 显示页 · F01 写入失败恢复行的 Restore 72% 按钮右边界被裁切，恢复操作可见区域不完整 — 证据：page-displays-write-failure-en-light-100.png、page-displays-write-failure-en-light-200.png、page-displays-write-failure-en-dark-150.png；DisplaysPage.cs:2261 横向 StackPanel 同排容纳错误文本及两个按钮，:2264 固定左缩进 74，:2287/:2288 再加间距 — 建议：`$impeccable adapt`，让错误说明与恢复动作分行或使用受约束 Grid，保留现有重试/恢复处理函数与硬件语义。

[P1] 共享按钮/关于页 · F02 调用端 Padding 未进入按钮模板，英文 Open data folder 几乎贴边，与旁边按钮内侧留白明显不一致 — 证据：AboutPage.cs:264 设置左右 14；Theme.cs:1648 至 :1659 的 Border/ContentPresenter 未绑定 Padding；page-about-default-en-dark-200.png、page-about-default-en-light-compact-100.png — 建议：`$impeccable harden`，在共享模板兑现 Padding 并复核自动宽度，避免仅增大关于页硬编码宽度。

[P1] 主题/错误状态 · F03 普通暗色模式沿用同一错误红，小号错误文字对比度不足，影响失败原因和危险操作辨识 — 证据：Theme.cs:723 固定 #C42B1C，:1263/:1264 用于危险按钮边框和文字；page-about-default-en-dark-100.png、page-displays-write-failure-en-dark-150.png — 建议：`$impeccable colorize`，先新增明暗错误文字语义令牌，再校验实际着色背景上的对比度，保留文字/图标而非只靠颜色。

[P1] 设计资产 · F04 中性色、控件圆角在实现/主文档与 sidecar 中分叉，后续提取或生成易回退旧视觉 — 证据：Theme.cs:176、:188、:192、:278；.impeccable/design.json:16、:22、:28、:63、:71、:79；DESIGN.md:56 — 建议：`$impeccable document`，R02 明确以当前主文档的 12/8/6 与中性色为基准同步元数据；不要为匹配旧 sidecar 改回代码。

[P1] 动效规范 · F05 三套时长契约并存且悬停使用颜色动画，无法按同一标准验收 — 证据：AGENTS.md:34 要求 150/250/400ms 及合成属性；PRODUCT.md:68、DESIGN.md:149 约定 60/80/120/140ms；UiMotion.cs:12 至 :19 实现后者，:306 使用 ColorAnimation；.impeccable/design.json:50/:51 写 130/180ms — 建议：R05 前先由用户决定规范，以 `$impeccable animate` 统一文档/令牌/适配器；本轮只记录冲突，不选择一套覆盖另一套。

[P2] 排版 · F06 实际字号角色与文档不一，维护者无法仅凭语义层级复用 — 证据：Theme.cs:1216 按钮 13 而 DESIGN.md:49 label 为 12；DisplaysPage.cs:1225 显示器名 13 而 DESIGN.md:171 headline 为 18；SettingsPage.cs:79 副说明 13，DisplaysPage.cs:327 为 12 — 建议：`$impeccable typeset`，先定义实际紧凑标题/说明角色，不机械把所有显示器名放大至 18。

[P2] 共享布局 · F07 间距尺度存在未说明的例外，后续修改难区分光学校正和漂移 — 证据：Theme.cs:359 的 10、:425 的 14、:453 的 3、:488 的 10 与 DESIGN.md:60 起的 4/8/12/16/20/24 尺度不完全对应 — 建议：R02 用命名语义记录确有需要的例外，禁止无差别替换这些数值。

[P2] 验收证据 · F08 现成矩阵缺中文暗色、留档缺图及清单，不能完成全组合回归追溯 — 证据：baseline/flyout-normal-zh-light-100.png、baseline/page-settings-default-zh-light-150.png 是该目录仅有两图；verify-static-ui-render.ps1:2344、:2408 所要求的配对与清单缺失 — 建议：下轮由人工在约定环境补完整矩阵和产物来源记录，本轮不生成或替换证据。

F03 的数值复核使用源码颜色的 sRGB 相对亮度：#C42B1C 对 #171A1C 为 **3.09:1**，对 #252A2E 为 **2.56:1**，低于本轮普通小字可读性检查采用的 4.5:1 阈值。背景实际还有少量 accent tint，以上不是截图像素采样值，最终需对真实画笔组合复测。

## 跨表面一致性

- 形状：Theme.cs:278/:285/:290 已集中 6/8/12；外壳导航 ProductShellWindow.cs:573 用 container 的 8，宜作为导航选中面例外记录，不据此认定视觉缺陷。预设轨使用分离按钮而非假状态胶囊，保留。
- 间距/按钮：F02 是共享模板问题，会影响多个调用端；F07 是令牌维护缺口，不等同于全部数值都应改。关于页英文长命令最直接暴露问题。
- 字号：F06 有具体角色偏差；现成中文图与英文图字面密度不同，不能由此推定字体回退错误。字体清单、实际安装字体和真实 DPI 需人工核实。
- 命名：Displays/Settings/About 与侧栏和托盘命令一致，未发现需要重命名的主入口；关于页 “current in-memory defaults” 属实现措辞，可后续 clarify，但未新增独立严重项。
- 焦点：ProductShellWindow.cs:580/:583、SettingsPage.cs:448/:450、AboutPage.cs:270/:272、SegmentedBrightnessRail.cs:48/:110 已接入命名与共享焦点样式。静态图未覆盖 Tab、Shift+Tab、焦点保持和朗读，不把“存在代码”算实际通过。

## 高 DPI 专项与图像对照

本轮没有 UI 改动，因此不存在 after 图；下表是同一状态的现成 DPI 对照，不冒充前后对比。100/150/200 分别指 96/144/192 DPI 的静态渲染。

| 表面与确实查看的图名组 | 对照结果 |
|---|---|
| flyout-commands-en-light-{100,150,200}.png | 长名称三档都带省略号；数值、轨道、预设按钮未见新增挤压或漂移。省略是有意截短，未证明目标身份无法访问，不列 P0 |
| flyout-normal-en-dark-{100,200}.png；baseline/flyout-normal-zh-light-100.png | 英文长名称同样省略；正常态与命令态宽度不同，不能混为同尺寸前后比较 |
| page-displays-ready-en-dark-{100,150,200}.png | 名称、滑杆、数值栏对齐稳定；未见新裁切或明显模糊 |
| page-settings-default-en-light-{100,150,200}.png；baseline/page-settings-default-zh-light-150.png | 说明正常换行，两列与底部分隔线保持；未见控件重叠 |
| page-about-default-en-dark-{100,150,200}.png | Open data folder 内侧留白不足贯穿三档，属于 F02；错误红较暗属于 F03，均非高 DPI 新生问题 |
| page-displays-write-failure-en-light-{100,200}.png；page-displays-write-failure-en-dark-150.png | F01 按比例持续存在：Restore 右圆角/边框消失于内容边界。现有截图文字仍可辨，点击命中范围待实测 |
| page-displays-ready-en-light-compact-100.png；page-settings-dirty-en-dark-compact-100.png；page-about-default-en-light-compact-100.png | 700×460 紧凑壳中导航转为图标，设置保存/放弃仍可见；关于按钮留白问题保留 |
| page-displays-unavailable-en-dark-100.png | 不可用原因和折叠入口可见，未见截断 |

所查看图片中，除 F01 外未确认新的非预期截断、控件挤压、对齐漂移或明显栅格模糊。**不声称覆盖未打开的图片或缺失组合**。125% 存在文件但本次未作图像精查；中文 200%、中文暗色、系统“文本大小”、跨屏拖动均未通过此次验证。

## 设计令牌差异账本

| 角色 | Theme / 实现 | DESIGN.md | design.json / 缺口 |
|---|---|---|---|
| light canvas | #F4F6F7（:188）+ 2.5% accent tint | #F4F6F7，允许 1–5% tint | :16 为 #F3F3F3 |
| light ink | #171A1C（:192） | #171A1C | :22 为 #1A1A1A |
| dark canvas | #171A1C（:176）+ 3.5% tint | #171A1C | :28 为 #202020 |
| control radius | 6（:278） | 6 | :63/:71/:79 预览 CSS 为 8；预览不是运行时 UI，但元数据已过期 |
| window/container | 12/8（:285/:290） | 12/8 | 无需改现有几何 |
| error | :723 亮暗同 #C42B1C | 单一 error 色 | canonical 一致但缺暗色可读文字角色（F03） |
| hover/track/header/scroll | :183 至 :214 有专门颜色及 tint 系数 | 仅部分叙述规则 | 缺完整明暗状态令牌表；这些集中常量本身不是违规 |
| button type | :1216 13/Medium | label 12/500 | 预览 12/500；F06 |
| monitor identity | DisplaysPage.cs:1225 为 13/SemiBold | headline 18 | 预览 monitor-row 为 13；角色定义三方不一致 |
| spacing | 共享构建器还有 3/10/14 等字面量 | 六档尺度 | 需语义例外而非“硬编码归零” |
| motion | 60/80/120/140；连续输入 0 | 同实现 | 130/180，与 AGENTS 三档也冲突 |

另：Theme.cs:1322 等处存在 **C# 字符串模板经 XamlReader.Parse 解析**。未发现本轮新增 XAML；“无任何 XAML”与现有实现字面事实并不完全一致。此为既有事实澄清，不建议顺手重写模板系统，也不新增问题计数。

## 动效盘点

- MotionPolicy：连续输入 0、按压 60、悬停 80、状态/弹窗 120、页面 140、成功停留 1200ms（UiMotion.cs:12）。成功停留是展示时长，不应直接当转场档位替换。
- 已有适配器：悬停 ColorAnimation（:302）、页面 opacity + Y 2 DIP（:383）、弹窗 opacity + Y 4 DIP（:438）。Window 参数分支不加平移；均采用 QuinticEase/EaseOut，无回弹。按压和状态反馈实际还分布在 Theme.cs:562/:577/:611；成功停留使用点在 OpticalSignal.cs:112，因此不能称 UiMotion 已完全拥有所有执行逻辑。
- 减少动画：UiMotion.cs:23/:74 将用户开关、ClientAreaAnimation、高对比合并；Theme.cs:525/:527 监听系统设置并刷新。禁用时适配器直接设置最终状态，这是应保留的正向实现。
- 缺口：F05 的档位冲突及颜色动画不满足 AGENTS 指定属性集合；UiMotion 未读 MenuAnimation，但 ClientAreaAnimation 已有保护，不据此误报“完全忽略减少动画”。未见此文件提供关闭转场；产品没有要求就不为增加动画而补。
- 待验证：运行中关闭动画是否立即终止已启动的各类动画、页面快速往返/主题切换是否留下过渡画笔、连续拖动是否产生 UI 线程压力。不能用静态截图断言闪烁或不卡顿。

## R02–R06 建议与先后依赖

| 轮次 | 单一表面/强相关范围 | 对应问题与验收重点 |
|---|---|---|
| R02 | Theme.cs 及其设计令牌文档 | F02/F03/F04/F07：兑现共享模板 Padding、暗色错误色、同步令牌；相关表面亮暗同尺寸前后截图。先完成这轮，再动 DisplaysPage |
| R03 | TrayFlyout.cs + SegmentedBrightnessRail.cs | 保持长名称省略与身份可访问、数值对齐、键盘/拖动稳定；已有截图未证明必须扩大窗口，不预设重新布局 |
| R04 | 排版令牌（Theme.cs 及对应文档） | F06：定义紧凑角色；本轮只集中规则，跨页面逐处应用应拆后续独立轮，不能“全局字号”成为跨表面改造 |
| R05 | UiMotion.cs 与其契约文档 | F05：先拍板档位及允许属性，再实施；若涉及 Theme 执行动画，限定为强相关适配，不碰硬件调度 |
| R06 | DisplaysPage.cs 错误恢复区 | 优先修 F01，完成 R02/R04 的宽度及字体契约后实施；同尺寸 en/zh、亮暗、100/125/150/200 验证，不夹带硬件性能优化 |

F01 不宜为等待美容轮而拖延：建议 **执行顺序 R02 → R04 → R06，再 R03/R05**；轮号保留主题身份。动 DisplaysPage 前必须明确共享按钮实际测量宽度、排版角色，并补齐失败态基线来源。R03/R05 不是修复恢复区布局的技术前置。真实多屏/帧率验证归人工清单；若需改全局 DPI 服务，另起独立轮，避免让 R06 蔓延。最终修复完再 `$impeccable audit`，最后 `$impeccable polish` 收口。

## 待人工执行与需要拍板

1. **契约选择**：AGENTS 的 150/250/400 与 PRODUCT/DESIGN 的 60/80/120/140 冲突；颜色动画也与允许属性集合冲突。R05 前需用户明确保留哪套，再修改契约，R01 无需因此停下诊断。
2. **恢复区真实验证**：复现失败态，在常规/最小窗口宽度以鼠标和键盘访问 Retry/Restore，核实裁切后命中范围和焦点框；修复不得改变写入/重试时机。
3. **完整静态产物**：确认匹配源码/可执行文件的版本，在约定验证环境运行 verify-static-ui-render.ps1，补中文暗色、125% 精查及 SHA256 清单，再留档亮暗同尺寸图片。
4. **真实窗口材料/放置**：人工运行 verify-visual-regression.ps1 -InteractiveGui，检查托盘靠各工作区边缘的定位、圆角/阴影、展开命令后底部锚定；本轮未启动它。
5. **混合 DPI/多屏**：100↔150↔200 屏间移动、125% 字体栅格化、切主屏、拔插、任务栏边缘、小工作区和系统文本放大；检查窗口可达、滚动和无模糊。
6. **键盘/辅助功能**：Tab/Shift+Tab、滑杆方向键、数字输入、Esc、页切换焦点恢复、dirty guard、Narrator 名称与状态、高对比焦点；可配合 verify-product-shell-accessibility.ps1。
7. **动画/性能/独占全屏**：系统及应用动画开关动态切换、主题切换、连续拖动 5 秒、慢设备 pending/失败反馈、独占全屏开合托盘；记录帧时间和输入响应，不以静态图推断。

## 本轮验证与交付记录

- context 成功；只读目录/源码检查完成；两张留档 SHA256 对照通过；按源码数值完成暗色错误色对比度计算。
- **build-exe.cmd、所有 verify 脚本及 smoke-test 均未运行**。R01 当次任务要求只读且只产出一个报告，优先于一般编辑轮构建/重截图要求；也没有停止或启动 LumaDeck。
- 没有 before/after 新图；所有证据来自以上既有路径。风险：截图版本链缺失、未覆盖全部状态、缺少交互与性能实测。
- 提交状态：**未完成，无 commit hash**。尝试仅暂存本报告时，`git add -- docs/ui-upgrade/rounds/R01-audit.md` 返回 `Unable to create '.git/index.lock': Permission denied`；当前环境将 .git 设为只读且禁止提权，未绕过限制。Git 所有权检查采用单次 `-c safe.directory=...`，未修改全局配置。
- 文档范围检查：工作区仅本报告为 untracked；清单计数 P0=1/P1=4/P2=3；`git diff --check` 无报错（未跟踪文件不在其检查范围）。有写入 Git 权限的终端可执行 `git add -- docs/ui-upgrade/rounds/R01-audit.md`，然后 `git commit -m "ui: R01 - native audit report (read-only)"`。本报告是唯一待提交文件。

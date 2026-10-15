# UI10 — 托盘弹窗（TrayFlyout + SegmentedBrightnessRail）高级极简重做

> 优先级：**博士当次指令 > 本任务书 > AGENTS.md > 其他文档**。
> 承接 UI08 / UI09（显示页已做完）。本轮换**下一个表面**：**托盘弹窗**。
> 博士原话：「继续」。

## 第 0 步：先读设计标准，并用数据库取建议（硬性，输出留证）

1. `E:\Hermes\core\profiles\priestess\skills\design\frontend-taste\SKILL.md`（内部名 `minimalist`）
2. `E:\Hermes\core\profiles\priestess\skills\design\motion-design\SKILL.md`
3. 跑 UI/UX Pro Max 的**离线**搜索引擎，把原始输出贴进报告：

```bash
PY="E:/Hermes/core/hermes-agent/venv/Scripts/python.exe"
S="E:/Hermes/core/profiles/priestess/skills/design/ui-ux-pro-max/scripts/search.py"

"$PY" "$S" "compact tray popup brightness control dark" --design-system
"$PY" "$S" "compact numeric control hierarchy" --domain typography -n 5
"$PY" "$S" "touch target size focus visible" --domain ux -n 5
"$PY" "$S" "popup panel dark elevation" --domain style -n 5
```

0 结果时按脚本提示换词重试一次；仍无命中就明说「无数据库匹配，回退通用规则」，**不要把空结果当有数据**。

### ⚠ 边界（必须遵守）

UI/UX Pro Max 的 **WPF 规则默认以 XAML 为前提**，而本仓库**零 `.xaml`**。
→ 只采纳 **风格 / 配色 / 字号字重行高 / 间距 / 层级 / 无障碍清单**；
→ **一律不采纳** XAML、`x:Class`、资源字典类建议。报告里单独写一句「XAML 类建议已识别并排除」。

## 本轮范围（严格）

**只做托盘弹窗这一组强相关文件**：`TrayFlyout.cs`、`SegmentedBrightnessRail.cs`（必要时含 `TrayFlyoutRows.cs`），以及 `Theme.cs`（**只新增令牌**）。

- **禁止**：改 `ProductShellWindow.cs` 外壳、改显示页/设置页/关于页、改文案措辞、改 DDC/硬件调用链、改任何 `verify-*.ps1`、动 `.gitignore`、加第三方依赖、加 XAML。
- 弹窗的**行为契约不得变**：呼出/关闭、点击外部关闭、键盘焦点遍历、渐变滑杆的连续输入语义、`UiMotion` 时长与缓动（ContinuousInput 0 / Press 60 / Hover 80 / Status 120 ✓ 沿用，不新立一套）、"减少动画/高对比"三条判定链。

## 验收（逐条给命令与原始输出）

1. `cmd /c build-exe.cmd` 通过（先 `Stop-Process -Name LumaDeck`）。
2. 静态渲染矩阵跑通；产出**托盘弹窗**的**三版并排**（同窗口尺寸、同 DPI）：
   - `runtime/diagnostics/ui10/before.png`（UI09 之后 = 当前）
   - `runtime/diagnostics/ui10/after.png`（本轮）
   - 亮/暗各一对；并渲染**窄尺寸**那一档（弹窗最窄时最容易裁切，必须单独看）。
3. ⚠ **已知环境抽风**（**不要**去改代码或验证脚本来治它）：
   - `verify-visual-regression.ps1` 的**首帧检查**偶发 `Colors=1`、退出码 18（真实窗口首帧抓到空白）；
   - **200% DPI 托盘焦点审计**偶发 exit 1（UI09 撞过，独立复跑即绿）。
   → 撞到就在报告里**如实记录原始输出**，改用**静态渲染矩阵**当亮/暗基线。
4. `powershell -File verify-release.ps1` 通过（全量门禁，退出码 0）。**若**全量门禁里出现与弹窗无关的红，按"三条无关失败即停"处理：停下写报告，**不要顺手修**。
5. 报告 `docs/ui-upgrade/rounds/UI10-tray-flyout.md`：目标 / 采纳了数据库哪几条（逐条对应原始输出）+ 排除了哪几条 / 改动文件 / 前后对比图路径 / 令牌变更表 / 跑过的 verify 及结果 / 遗留与风险 / commit hash。
6. 一个 commit：`ui: TrayFlyout - premium minimalist pass (design skills + pro max)`。

## 备注

- 先给证据（现状问题清单 P0/P1/P2，附"弹窗最窄档"的裁切/拥挤证据）再动手。
- 弹窗是**点一下就要用**的面：优先保证"数字一眼可读、滑杆拇指好按、留白不挤"，而不是好看。

---

# UI10 执行报告（2026-10-15，本次实测）

## 目标与范围

以 `36fe541`（UI09 后及18 DIP断言修正）为本次基线，改善托盘的对齐、说明可读性与操作区域。设备名13/SemiBold、数值18/SemiBold严格保持 DESIGN.md title/headline；说明采用既有 caption 12/Normal，预设采用 label 13。输入框高30符合 DESIGN.md 的28–30范围。颜色、系统字体、12/8/6圆角、文案、硬件与动效契约不变。

改动文件：TrayFlyout.cs、TrayFlyoutRows.cs、SegmentedBrightnessRail.cs、Theme.cs（只新增令牌），verify-flyout-surface.ps1、verify-task-4-visual-system.ps1（断言迁移及锁值），本报告。依据用户本次指令及任务书末尾教训2更新相关断言，优先于任务书前部“禁止改verify”的旧条款。未带入已有未跟踪的 docs/project-completeness/R05-install-lifecycle.md。

使用本仓库 impeccable v4.3.1；会话执行一次 `.agents\skills\impeccable\scripts\impeccable.cmd context --target TrayFlyout.cs`，读取 new-work、distill、operate 和编辑前 craft-floor。context 对有意扩展的 windows 平台仍有识别漂移，保留 PRODUCT.md 的 Platform: windows；不运行 web live、注入或网页 detector。读取指定 E:/Hermes 的 frontend-taste（内部名 minimalist）、motion-design、ui-ux-pro-max。网站图片先行规则不套用到已有原生产品系统；用真实生产控件渲染作证据。

## 改前证据与设计决策

- P0：未发现可证实的阻断缺陷。
- P1：未发现需要改变交互/硬件语义的缺陷。
- P2：标题左轴14 DIP、设备区20 DIP不齐；来源/状态11 DIP偏小；步进30和预设28 DIP可增加操作余量。320 DIP压力图无实际裁切，长名称沿用单行省略和原tooltip。

改前完整静态矩阵344项通过，manifest `BF48FD34C4ED6352FFB689D7BDA1469EB646BE62C70CCCA4C1B4E7B37FA44DD3`。初次自然高度窄档8项通过（普通229、展开320 DIP）；生产宽度固定392，320是额外压力档，不能称为产品已有可调最小宽度。

THESIS：打开即读设备和数字，标题与设备同轴，直接调整有足够操作区域。FORM：既有 Windows 仪器面板、平面行、系统字体和单强调色。FIRST VIEWPORT：标题左轴20 DIP，13/18/12字阶，34步进、36滑杆交互高度、32预设；保留数字框30高。STORY：识别设备→调整→现有反馈/恢复；所有次级命令仍在原处。

## 数据库建议的采纳与排除

| 原始输出 | 取舍 | 实际落地 |
| --- | --- | --- |
| search-1 / Minimalism & Swiss Style；search-6 / minimalism-and-swiss-style | 采纳清楚层级、留白、单强调色；不采纳12–16列网页栅格、默认200–250ms | 共轴、组间距、无新卡片/装饰；继续原MotionPolicy |
| search-3 Result 2 / Focus States / All | 采纳可见焦点 | 保留FocusVisualStyle、TabIndex、AutomationProperties与所有事件处理；运行UI运行时审计 |
| search-3 Result 1 / Touch Target Size | 采纳尺寸因平台而异；不把iOS44pt/Android48dp/Web24 CSS px当WPF统一要求 | WPF DIP步进30→34、预设28→32、滑杆交互区32→36，原拇指模板不动 |
| search-2 typography / Found 0；重试search-5 / Dashboard Data | 如实记录首次无命中；仅采纳数值/标签层级区分 | 系统字体与角色13/18/12保留，不引入Fira Code/Fira Sans |
| search-1 的 Hero+Features+CTA、蓝橙色板、Outfit/Work Sans、150–300ms、CSS | 排除，与现有产品契约不符 | 不换色、不换字体、不加网页结构/新动效 |
| search-4 / Dimensional Layering、OLED、Cyberpunk、Neumorphism | 有命中但风格不适用；换词一次得到search-6 | 排除辉光、霓虹、叠卡、双阴影和parallax |
| search-3 Web Focus Not Obscured/Target Size | 仅作可见性检查参考 | 不套CSS单位，不声称WCAG认证 |
| minimalist typography-first/spacing/反嵌套卡片；motion-design functional intent | 采纳功能性层级与即时反馈 | 不采用网站hero、三层环境动效、弹性或350–600ms；原0/60/80/120/140ms、ease-out和三条系统判定链不改 |

**XAML 类建议已识别并排除。** 不采纳XAML、x:Class或资源字典建议，不新增.xaml；Theme现有XamlReader.Parse机制不动。查询均使用指定离线Python与CSV，未联网/安装依赖，设置PYTHONDONTWRITEBYTECODE=1。首次排版无命中后按要求重试一次；不把空结果当有数据。

## 新增令牌表

Theme.cs只新增以下托盘令牌，没有修改既有共享令牌：

| 令牌 | 改前调用值 | 本轮值（DIP） | 契约/用途 |
| --- | --- | --- | --- |
| TrayPanelInsets | 12 | 12 | 等值令牌化，断言继续锁12 |
| TrayHeaderMargin | 2,0,2,8 | 8,0,8,8 | 与设备区同一20 DIP左轴 |
| TrayMonitorInsets | 8,12,8,12 | 8,12,8,12 | 等值令牌化，断言锁四边 |
| TrayIdentityMargin | 0,0,0,8 | 0,0,0,12 | 身份区与调整区间隔 |
| TraySliderMargin | 10,0,10,0 | 8,0,8,0 | 平衡目标尺寸与轨道长度 |
| TrayMonitorNameFontSize | 13 | 13 | DESIGN title，非14 |
| TraySupportingFontSize | 11 | 12 | DESIGN caption |
| TrayValueFontSize | 18 | 18 | DESIGN headline，非20 |
| TrayValueWidth | 48 | 54 | 三位数输入空间，现有numeric宽度54 |
| TrayValueHeight | 30 | 30 | 现有输入高度28–30契约 |
| TrayControlSize | 30 | 34 | 步进按钮及其列宽 |
| TraySliderHeight | 32 | 36 | 滑杆交互区域，不改拇指模板 |
| TrayPresetHeight | 28 | 32 | 托盘预设按钮和内部Grid |
| TrayPresetHostHeight | 30 | 34 | 托盘预设承载区 |
| TrayPresetFontSize | 12 | 13 | DESIGN label |

共享SegmentedBrightnessRail保留原构造器及默认28/30尺寸，仅TrayFlyoutRows调用ApplyTrayPresentation。显示页/设置页/关于页/外壳源码不变；无硬件调用链或输入事件修改。所有布局尺寸是静态赋值，不新增布局动画。

## 前后图与三版证据

对比图使用真实控件树、96 DPI、同一392×344或320×344 DIP窗口，不缩放像素：

- 标准亮：runtime/diagnostics/ui10/before.png → after.png；暗：before-dark.png → after-dark.png。
- 窄档亮：before-narrow.png → after-narrow.png；暗：before-dark-narrow.png → after-dark-narrow.png。
- 三版并排：comparison-light.png、comparison-dark.png、comparison-light-narrow.png、comparison-dark-narrow.png，均在runtime/diagnostics/ui10/。
- 全部中英文/普通/展开原图：run/before-fixed/、run/after-fixed/、run/before-fixed-narrow/、run/after-fixed-narrow/，各8张；原始自然高度窄档run/before-narrow/。
- 完整改前344图：run/before-static/；最终344图：runtime/diagnostics/static-matrix/及static-matrix.sha256。

UI08 `788ff00` 与UI09 `2824349` 的TrayFlyout/TrayFlyoutRows/SegmentedBrightnessRail源码相同，Theme差异只有显示页专用令牌；UI09→本轮基线36fe541只改数值断言。因此UI08/UI09的托盘列均使用本次隔离编译的同一真实基线渲染，并明确标注same tray baseline，不虚构历史差别。隔离基线源码来自git archive HEAD（编辑前HEAD仍为36fe541），只导出至runtime/diagnostics/ui10/run/baseline-source，再用原csc构建。没有改检出状态或当前源码。

静态渲染辅助脚本复用verify-static-ui-render.ps1的fixture、Render-Case与布局/文字断言；固定高度344、宽392或320，只写diagnostics，不改门禁。三版图只按原像素并排并加标签。主代理逐张查看4张并排图；独立审查查看392/320英文亮暗普通态及中文暗色展开前后12张，无新增裁切或重叠。固定高度图保留原根节点居中布局；自然生产窗口仍由SizeToContent确定高度。

补充截图原命令（各8项，exit0，输出见后文同名日志）：

~~~powershell
powershell -NoProfile -STA -ExecutionPolicy Bypass -File verify-static-ui-render.ps1
git archive --format=zip --output=runtime/diagnostics/ui10/run/baseline-source.zip HEAD -- '*.cs' build-exe.cmd 'assets/*.ico'
Expand-Archive -LiteralPath runtime/diagnostics/ui10/run/baseline-source.zip -DestinationPath runtime/diagnostics/ui10/run/baseline-source -Force
cmd /c runtime\diagnostics\ui10\run\baseline-source\build-exe.cmd
powershell -NoProfile -STA -ExecutionPolicy Bypass -File runtime/diagnostics/ui10/run/capture-fixed.ps1 -OutputDirectory runtime/diagnostics/ui10/run/before-fixed -AssemblyPath runtime/diagnostics/ui10/run/baseline-source/LumaDeck.exe
powershell -NoProfile -STA -ExecutionPolicy Bypass -File runtime/diagnostics/ui10/run/capture-fixed.ps1 -OutputDirectory runtime/diagnostics/ui10/run/after-fixed -AssemblyPath LumaDeck.exe
powershell -NoProfile -STA -ExecutionPolicy Bypass -File runtime/diagnostics/ui10/run/capture-fixed.ps1 -OutputDirectory runtime/diagnostics/ui10/run/before-fixed-narrow -AssemblyPath runtime/diagnostics/ui10/run/baseline-source/LumaDeck.exe -CaptureWidth 320
powershell -NoProfile -STA -ExecutionPolicy Bypass -File runtime/diagnostics/ui10/run/capture-fixed.ps1 -OutputDirectory runtime/diagnostics/ui10/run/after-fixed-narrow -AssemblyPath LumaDeck.exe -CaptureWidth 320
powershell -NoProfile -ExecutionPolicy Bypass -File runtime/diagnostics/ui10/run/compose-comparison.ps1
~~~

## 验证结果、失败与复跑

1. 构建：Stop-Process -Name LumaDeck后 `cmd /c build-exe.cmd`，最终exit0。隔离基线构建exit0。C#5/.NET4原构建方式保留。
2. `verify-flyout-surface.ps1` 与 `verify-task-4-visual-system.ps1` 独立通过；前者对等值内边距允许令牌并校验值，后者保留已有18锁值分支并增加13/12角色锁值。
3. 反向验证只在诊断脚本的内存源码中更改令牌：18→20、13→14、外边距12→16、行边距8→9，四项均exit1；生产代码未变。原始失败信息附后。
4. 固定392/320改前/改后四组各8项，全部exit0；布局与文字断言通过。最终全量release含完整静态344项、UIA/焦点/高对比及96/144/192 DPI检查。
5. 首次全量release exit1：静态矩阵报“Mounting the offscreen inline commands changed the foreground window or its focused HWND.”。当时并行做额外截图，存在焦点环境互扰的可能，未据此改产品/门禁。保留release-attempt1.txt，后续完整串行复跑；这是1项独立环境失败，未触发三条无关失败阈值。
6. `verify-visual-regression.ps1 -InteractiveGui` exit18：托盘亮/暗首帧48ms/5ms且blank=0%；显示页亮色Colors=1。与任务书列出的已知首帧问题一致，原始输出附后；未改显示页或脚本，静态矩阵作为视觉基线。
7. 最终 `powershell -NoProfile -ExecutionPolicy Bypass -File verify-release.ps1` 必须实际exit0才执行本报告生成及commit。GUI首帧单项失败不冒充通过，默认全量release的GUI可见交互项按原脚本跳过。

## 独立审查、遗留与风险

首次独立审查指出数字框曾随步进升到34高，超出DESIGN28–30范围；已新增TrayValueHeight=30.0恢复，重新构建及拍图。最终修复verdict为resolved、disposition ship，范围为该修复及所查看392/320图；运行门禁由主代理实测负责。Documenter结论No changes：字阶、颜色、12/8/6和输入高均吻合，托盘表面变体无需改写DESIGN.md或.impeccable/design.json。

遗留：真实窗口显示页首帧捕获exit18仍存在；本轮不修无关表面。静态/离屏焦点验证不等同真实键盘会话或物理多显示器DPI认证。长设备名继续省略并保留tooltip。runtime证据和脚本在现有忽略目录中，不改变.gitignore；report内保留原始输出以随commit留存。

## Commit

本轮唯一commit信息：`ui: TrayFlyout - premium minimalist pass (design skills + pro max)`。

commit hash：本报告所在提交（`git log -1 --format=%H -- docs/ui-upgrade/rounds/UI10-tray-flyout.md`）；精确哈希另在交付消息给出。此处使用可解析提交引用，避免在提交内容中自引用其尚未生成的哈希。

## 本地查询与门禁原始输出

以下逐项保留原始输出；日志文件路径相对于仓库根目录。EXIT_CODE记录由捕获器补充，空的构建日志表示csc无诊断输出。Markdown仅去掉行尾空白，诊断目录原始文件保留不变。

### search-1
~~~powershell
& "E:/Hermes/core/hermes-agent/venv/Scripts/python.exe" "E:/Hermes/core/profiles/priestess/skills/design/ui-ux-pro-max/scripts/search.py" "compact tray popup brightness control dark" --design-system
~~~
~~~text
╔═════════════════════════════════════════════════════════════════════════════════════════╗
║  TARGET: COMPACT TRAY POPUP BRIGHTNESS CONTROL DARK - RECOMMENDED DESIGN SYSTEM         ║
╚═════════════════════════════════════════════════════════════════════════════════════════╝
┌─────────────────────────────────────────────────────────────────────────────────────────┐
├─── PATTERN ─────────────────────────────────────────────────────────────────────────────┤
│  Name: Hero + Features + CTA                                                            │
│     Conversion: Deep CTA placement. For CTA label text, verify at least 4.5:1 against   │
│     the button fill; use 7:1 only when the product explicitly targets AAA normal-text   │
│     contrast. Keep focus and component boundaries independently visible. Disable hero   │
│     parallax under reduced motion and render its static final state.                    │
│     CTA: Hero (sticky) + Bottom                                                         │
│     Sections:                                                                           │
│       1. Hero with headline/image                                                       │
│       2. Value prop                                                                     │
│       3. Key features (3-5)                                                             │
│       4. CTA section                                                                    │
│       5. Footer                                                                         │
├─── STYLE ───────────────────────────────────────────────────────────────────────────────┤
│  Name: Minimalism & Swiss Style                                                         │
│     Mode Support: Light supported | Dark supported                                      │
│     Keywords: Clean, simple, spacious, functional, white space, high contrast,          │
│     geometric, sans-serif, grid-based, essential                                        │
│     Best For: Enterprise apps, dashboards, documentation sites, SaaS platforms,         │
│     professional tools                                                                  │
│     Performance: cost:low|drivers:none | Accessibility:                                 │
│     risk:low|requires:contrast-text-4.5,keyboard,visible-focus,reduced-motion           │
├─── COLORS ──────────────────────────────────────────────────────────────────────────────┤
│     Primary:           #2563EB    (--color-primary)                                     │
│     On Primary:        #FFFFFF    (--color-on-primary)                                  │
│     Secondary:         #3B82F6    (--color-secondary)                                   │
│     On Secondary:      #000000    (--color-on-secondary)                                │
│     Accent/CTA:        #EA580C    (--color-accent)                                      │
│     On Accent/CTA:     #000000    (--color-on-accent)                                   │
│     Background:        #F8FAFC    (--color-background)                                  │
│     Foreground:        #1E293B    (--color-foreground)                                  │
│     Card:              #FFFFFF    (--color-card)                                        │
│     Card Foreground:   #1E293B    (--color-card-foreground)                             │
│     Muted:             #E9EFF8    (--color-muted)                                       │
│     Muted Foreground:  #475569    (--color-muted-foreground)                            │
│     Border:            #E2E8F0    (--color-border)                                      │
│     Destructive:       #DC2626    (--color-destructive)                                 │
│     On Destructive:    #FFFFFF    (--color-on-destructive)                              │
│     Ring:              #2563EB    (--color-ring)                                        │
│     Notes: Trust blue + orange CTA contrast [Accent adjusted from #F97316]              │
├─── TYPOGRAPHY ──────────────────────────────────────────────────────────────────────────┤
│  Outfit / Work Sans                                                                     │
│     Mood: geometric, modern, clean, balanced, contemporary, versatile                   │
│     Best For: General purpose, portfolios, agencies, modern brands, landing pages       │
│     Google Fonts:                                                                       │
│     https://fonts.googleapis.com/css2?family=Outfit:wght@300;400;500;600;700&family=Wo  │
│     rk+Sans:wght@300;400;500;600;700&display=swap                                       │
│     CSS Import: @import url('https://fonts.googleapis.com/css2?family=Outfit:wght@3...  │
├─── KEY EFFECTS ─────────────────────────────────────────────────────────────────────────┤
│     Subtle hover (200-250ms), smooth transitions, sharp shadows if any, clear type      │
│     hierarchy, fast loading                                                             │
├─── PRE-DELIVERY CHECKLIST ──────────────────────────────────────────────────────────────┤
│     [ ] No emojis as icons (use SVG: Heroicons/Lucide)                                  │
│     [ ] cursor-pointer on all clickable elements                                        │
│     [ ] Hover states with smooth transitions (150-300ms)                                │
│     [ ] Light mode: text contrast 4.5:1 minimum                                         │
│     [ ] Focus states visible for keyboard nav                                           │
│     [ ] prefers-reduced-motion respected                                                │
│     [ ] Responsive: 375px, 768px, 1024px, 1440px                                        │
└─────────────────────────────────────────────────────────────────────────────────────────┘

EXIT_CODE=0
~~~
### search-2
~~~powershell
& "E:/Hermes/core/hermes-agent/venv/Scripts/python.exe" "E:/Hermes/core/profiles/priestess/skills/design/ui-ux-pro-max/scripts/search.py" "compact numeric control hierarchy" --domain typography -n 5
~~~
~~~text
## UI Pro Max Search Results
**Domain:** typography | **Query:** compact numeric control hierarchy
**Source:** typography.csv | **Found:** 0 results

No matches. This is not a match with an empty value -- the query did not hit the database. Retry with broader/different keywords before falling back to general defaults, and say explicitly that no database match was found if you do fall back.
**Closest known terms:** controls, cool

EXIT_CODE=0
~~~
### search-3
~~~powershell
& "E:/Hermes/core/hermes-agent/venv/Scripts/python.exe" "E:/Hermes/core/profiles/priestess/skills/design/ui-ux-pro-max/scripts/search.py" "touch target size focus visible" --domain ux -n 5
~~~
~~~text
## UI Pro Max Search Results
**Domain:** ux | **Query:** touch target size focus visible
**Source:** ux-guidelines.csv | **Found:** 5 results

### Result 1
- **Category:** Touch
- **Issue:** Touch Target Size
- **Platform:** Mobile
- **Description:** Touch target guidance depends on platform and web context
- **Do:** Use 44pt on iOS and 48dp on Android; for web use the separate WCAG Target Size rule
- **Don't:** Treat one unit or minimum as universal across platforms
- **Code Example Good:** iOS 44pt; Android 48dp; Web 24 CSS px plus WCAG exceptions
- **Code Example Bad:** w-6 h-6 buttons
- **Severity:** High

### Result 2
- **Category:** Interaction
- **Issue:** Focus States
- **Platform:** All
- **Description:** Keyboard focus, including controls inside a modal, needs a visible indicator
- **Do:** Use a visible focus ring on every interactive control, including modal controls
- **Don't:** Remove focus outline without replacement
- **Code Example Good:** focus:ring-2 focus:ring-blue-500
- **Code Example Bad:** outline-none without alternative
- **Severity:** High

### Result 3
- **Category:** Accessibility
- **Issue:** Focus Not Obscured (Enhanced)
- **Platform:** Web
- **Description:** WCAG 2.2 AAA requires keyboard focus to remain fully visible
- **Do:** Keep the entire focused component unobscured by author-created content
- **Don't:** Present this enhanced AAA criterion as an AA requirement or allow persistent UI to hide any part of focus
- **Code Example Good:** close persistent overlay before focus moves behind it
- **Code Example Bad:** sticky footer covers half the focused button
- **Severity:** Medium

### Result 4
- **Category:** Accessibility
- **Issue:** Focus Not Obscured (Minimum)
- **Platform:** Web
- **Description:** WCAG 2.2 AA requires keyboard focus to remain at least partially visible
- **Do:** Offset sticky UI with scroll-padding and dismiss or move persistent overlays
- **Don't:** Let headers footers banners or chat widgets fully cover focus
- **Code Example Good:** scroll-padding-top: var(--header-height)
- **Code Example Bad:** fixed overlay covers :focus
- **Severity:** High

### Result 5
- **Category:** Accessibility
- **Issue:** Target Size (Minimum)
- **Platform:** Web
- **Description:** WCAG 2.2 AA requires 24 CSS px pointer targets or an applicable exception
- **Do:** Use at least 24 by 24 CSS px or verify spacing equivalent inline user-agent or essential exceptions
- **Don't:** Assume native 44pt or 48dp guidance defines web conformance
- **Code Example Good:** min-width: 24px; min-height: 24px
- **Code Example Bad:** tiny adjacent icon buttons
- **Severity:** High


EXIT_CODE=0
~~~
### search-4
~~~powershell
& "E:/Hermes/core/hermes-agent/venv/Scripts/python.exe" "E:/Hermes/core/profiles/priestess/skills/design/ui-ux-pro-max/scripts/search.py" "popup panel dark elevation" --domain style -n 5
~~~
~~~text
## UI Pro Max Search Results
**Domain:** style | **Query:** popup panel dark elevation
**Source:** styles.csv | **Found:** 4 results

### Result 1
- **Style ID:** dimensional-layering
- **Style Category:** Dimensional Layering
- **Aliases:**
- **Status:** active
- **Parent Style ID:**
- **Preferred Mode:** auto
- **Type:** General
- **Keywords:** Depth, overlapping, z-index, layers, 3D, shadows, elevation, floating, cards, spatial hierarchy
- **Primary Colors:** Neutral base (#FFFFFF, #F5F5F5, #E0E0E0) + brand accent for elevated elements
- **Effects & Animation:** z-index stacking, box-shadow elevation (4 levels), transform: translateZ(), backdrop-filter, parallax
- **Best For:** Dashboards, card layouts, modals, navigation, product showcases, SaaS interfaces
- **Light Mode ✓:** supported
- **Dark Mode ✓:** supported
- **Performance:** cost:low|drivers:none
- **Accessibility:** risk:high|requires:contrast-text-4.5,keyboard,visible-focus,reduced-motion
- **Framework Compatibility:** tailwind|mui|chakra
- **Complexity:** Medium
- **AI Prompt Keywords:** Design with dimensional layering. Use: z-index depth (multiple layers), overlapping cards, elevation shadows (4 levels), floating elements, parallax depth, backdrop blur for hierarchy, spatial UI feel.
- **CSS/Technical Keywords:** z-index: 1-4 levels, box-shadow: elevation scale (sm/md/lg/xl), transform: translateZ(), backdrop-filter: blur(), position: relative for stacking, parallax on scroll
- **Implementation Checklist:** ☐ Layers clearly defined, ☐ Shadows show depth, ☐ Overlaps intentional, ☐ Hierarchy clear, ☐ Performance optimized, ☐ Mobile depth maintained
- **Design System Variables:** --elevation-1: 0 1px 3px rgba(0,0,0,0.1), --elevation-2: 0 4px 6px rgba(0,0,0,0.1), --elevation-3: 0 10px 20px rgba(0,0,0,0.1), --elevation-4: 0 20px 40px rgba(0,0,0,0.15), --blur-amount: 8px

### Result 2
- **Style ID:** dark-mode-oled
- **Style Category:** Dark Mode (OLED)
- **Aliases:** Dark Mode
- **Status:** active
- **Parent Style ID:**
- **Preferred Mode:** auto
- **Type:** General
- **Keywords:** Dark theme, low light, high contrast, deep black, midnight blue, eye-friendly, OLED, night mode, power efficient
- **Primary Colors:** Deep Black #000000, Dark Grey #121212, Midnight Blue #0A0E27
- **Effects & Animation:** Minimal glow (text-shadow: 0 0 10px), dark-to-light transitions, low white emission, high readability, visible focus
- **Best For:** Night-mode apps, coding platforms, entertainment, eye-strain prevention, OLED devices, low-light
- **Light Mode ✓:** not-recommended
- **Dark Mode ✓:** supported
- **Performance:** cost:low|drivers:none
- **Accessibility:** risk:low|requires:contrast-text-4.5,keyboard,visible-focus,reduced-motion
- **Framework Compatibility:** tailwind|mui|chakra
- **Complexity:** Low
- **AI Prompt Keywords:** Create an OLED-optimized dark interface with deep black (#000000), dark grey (#121212), midnight blue accents. Use minimal glow effects, vibrant neon accents (green, blue, gold, purple), high contrast text. Optimize for eye comfort and OLED power saving.
- **CSS/Technical Keywords:** background: #000000 or #121212, color: #FFFFFF or #E0E0E0, text-shadow: 0 0 10px neon-color (sparingly), filter: brightness(0.8) if needed, color-scheme: dark
- **Implementation Checklist:** ☐ Deep black #000000 or #121212, ☐ Vibrant neon accents used, ☐ Text contrast 7:1+, ☐ Minimal glow effects, ☐ OLED power optimization, ☐ No white (#FFFFFF) background
- **Design System Variables:** --bg-black: #000000, --bg-dark-grey: #121212, --text-primary: #FFFFFF, --accent-neon: neon colors, --glow-effect: minimal, --oled-optimized: true

### Result 3
- **Style ID:** cyberpunk-ui
- **Style Category:** Cyberpunk UI
- **Aliases:**
- **Status:** active
- **Parent Style ID:**
- **Preferred Mode:** auto
- **Type:** General
- **Keywords:** Neon, dark mode, terminal, HUD, sci-fi, glitch, dystopian, futuristic, matrix, tech noir
- **Primary Colors:** #00FF00 (Matrix Green), #FF00FF (Magenta), #00FFFF (Cyan), #0D0D0D (Dark)
- **Effects & Animation:** Neon glow (text-shadow), glitch animations (skew/offset), scanlines (::before overlay), terminal fonts
- **Best For:** Gaming platforms, tech products, crypto apps, sci-fi applications, developer tools, entertainment
- **Light Mode ✓:** not-recommended
- **Dark Mode ✓:** supported
- **Performance:** cost:moderate|drivers:animation,blur
- **Accessibility:** risk:low|requires:contrast-text-4.5,keyboard,visible-focus,reduced-motion
- **Framework Compatibility:** tailwind|css
- **Complexity:** Medium
- **AI Prompt Keywords:** Design a cyberpunk interface. Use: neon colors on dark (#0D0D0D), terminal/HUD aesthetic, glitch effects, scanlines overlay, matrix green accents, monospace fonts, angular shapes, dystopian tech feel.
- **CSS/Technical Keywords:** background: #0D0D0D, color: #00FF00 or #FF00FF, font-family: monospace, text-shadow: 0 0 10px neon, animation: glitch (transform skew), ::before scanlines (repeating-linear-gradient)
- **Implementation Checklist:** ☐ Dark background only, ☐ Neon accents visible, ☐ Glitch effect subtle, ☐ Scanlines optional, ☐ Monospace font, ☐ Terminal aesthetic
- **Design System Variables:** --bg-dark: #0D0D0D, --neon-green: #00FF00, --neon-magenta: #FF00FF, --neon-cyan: #00FFFF, --scanline-opacity: 0.1, --glitch-duration: 0.3s

### Result 4
- **Style ID:** neumorphism
- **Style Category:** Neumorphism
- **Aliases:**
- **Status:** active
- **Parent Style ID:**
- **Preferred Mode:** auto
- **Type:** General
- **Keywords:** Soft UI, embossed, debossed, convex, concave, light source, subtle depth, rounded (12-16px), monochromatic
- **Primary Colors:** Light pastels: Soft Blue #C8E0F4, Soft Pink #F5E0E8, Soft Grey #E8E8E8
- **Effects & Animation:** Soft box-shadow (multiple: -5px -5px 15px, 5px 5px 15px), smooth press (150ms), inner subtle shadow
- **Best For:** Health/wellness apps, meditation platforms, fitness trackers, minimal interaction UIs
- **Light Mode ✓:** supported
- **Dark Mode ✓:** conditional
- **Performance:** cost:low|drivers:none
- **Accessibility:** risk:high|requires:contrast-text-4.5,keyboard,visible-focus,reduced-motion
- **Framework Compatibility:** tailwind|css-in-js
- **Complexity:** Medium
- **AI Prompt Keywords:** Create a neumorphic UI with soft 3D effects. Use light pastels, rounded corners (12-16px), subtle soft shadows (multiple layers), no hard lines, monochromatic color scheme with light/dark variations. Embossed/debossed effect on interactive elements.
- **CSS/Technical Keywords:** border-radius: 12-16px, box-shadow: -5px -5px 15px rgba(0,0,0,0.1), 5px 5px 15px rgba(255,255,255,0.8), background: linear-gradient(145deg, color1, color2), transform: scale on press
- **Implementation Checklist:** ☐ Rounded corners 12-16px consistent, ☐ Multiple shadow layers (2-3), ☐ Pastel color verified, ☐ Monochromatic palette checked, ☐ Press animation smooth 150ms
- **Design System Variables:** --border-radius: 14px, --shadow-soft-1: -5px -5px 15px, --shadow-soft-2: 5px 5px 15px, --color-light: #F5F5F5, --color-primary: single pastel


EXIT_CODE=0
~~~
### search-5
~~~powershell
& "E:/Hermes/core/hermes-agent/venv/Scripts/python.exe" "E:/Hermes/core/profiles/priestess/skills/design/ui-ux-pro-max/scripts/search.py" "dashboard numeric" --domain typography -n 5
~~~
~~~text
## UI Pro Max Search Results
**Domain:** typography | **Query:** dashboard numeric
**Source:** typography.csv | **Found:** 1 results

### Result 1
- **Font Pairing Name:** Dashboard Data
- **Category:** Mono + Sans
- **Heading Font:** Fira Code
- **Body Font:** Fira Sans
- **Mood/Style Keywords:** dashboard, data, analytics, code, technical, precise
- **Best For:** Dashboards, analytics, data visualization, admin panels
- **Google Fonts URL:** https://fonts.googleapis.com/css2?family=Fira+Code:wght@400;500;600;700&family=Fira+Sans:wght@300;400;500;600;700&display=swap
- **CSS Import:** @import url('https://fonts.googleapis.com/css2?family=Fira+Code:wght@400;500;600;700&family=Fira+Sans:wght@300;400;500;600;700&display=swap');
- **Tailwind Config:** fontFamily: { mono: ['Fira Code', 'monospace'], sans: ['Fira Sans', 'sans-serif'] }
- **Notes:** Fira family cohesion. Code for data, Sans for labels.


EXIT_CODE=0
~~~
### search-6
~~~powershell
& "E:/Hermes/core/hermes-agent/venv/Scripts/python.exe" "E:/Hermes/core/profiles/priestess/skills/design/ui-ux-pro-max/scripts/search.py" "minimalism clean functional" --domain style -n 5
~~~
~~~text
## UI Pro Max Search Results
**Domain:** style | **Query:** minimalism clean functional
**Source:** styles.csv | **Found:** 1 results

### Result 1
- **Style ID:** minimalism-and-swiss-style
- **Style Category:** Minimalism & Swiss Style
- **Aliases:** Minimal|Minimalism|Minimalism (Frame)
- **Status:** active
- **Parent Style ID:**
- **Preferred Mode:** auto
- **Type:** General
- **Keywords:** Clean, simple, spacious, functional, white space, high contrast, geometric, sans-serif, grid-based, essential
- **Primary Colors:** Monochromatic, Black #000000, White #FFFFFF
- **Effects & Animation:** Subtle hover (200-250ms), smooth transitions, sharp shadows if any, clear type hierarchy, fast loading
- **Best For:** Enterprise apps, dashboards, documentation sites, SaaS platforms, professional tools
- **Light Mode ✓:** supported
- **Dark Mode ✓:** supported
- **Performance:** cost:low|drivers:none
- **Accessibility:** risk:low|requires:contrast-text-4.5,keyboard,visible-focus,reduced-motion
- **Framework Compatibility:** tailwind|bootstrap|mui
- **Complexity:** Low
- **AI Prompt Keywords:** Design a minimalist landing page. Use: white space, geometric layouts, sans-serif fonts, high contrast, grid-based structure, essential elements only. Avoid shadows and gradients. Focus on clarity and functionality.
- **CSS/Technical Keywords:** display: grid, gap: 2rem, font-family: sans-serif, color: #000 or #FFF, max-width: 1200px, clean borders, no box-shadow unless necessary
- **Implementation Checklist:** ☐ Grid-based layout 12-16 columns, ☐ Typography hierarchy clear, ☐ No unnecessary decorations, ☐ text contrast measured against the chosen project target, ☐ Mobile responsive grid
- **Design System Variables:** --spacing: 2rem, --border-radius: 0px, --font-weight: 400-700, --shadow: none, --accent-color: single primary only


EXIT_CODE=0
~~~
### runtime/diagnostics/ui10/run/build.txt
~~~text

EXIT_CODE=0
~~~
### runtime/diagnostics/ui10/run/before-fixed.txt
~~~text
PASS narrow-normal-en-light-100 width=392 height=344 dpi=96
PASS narrow-commands-en-light-100 width=392 height=344 dpi=96
PASS narrow-normal-en-dark-100 width=392 height=344 dpi=96
PASS narrow-commands-en-dark-100 width=392 height=344 dpi=96
PASS narrow-normal-zh-light-100 width=392 height=344 dpi=96
PASS narrow-commands-zh-light-100 width=392 height=344 dpi=96
PASS narrow-normal-zh-dark-100 width=392 height=344 dpi=96
PASS narrow-commands-zh-dark-100 width=392 height=344 dpi=96
PASS additional narrow flyout renders=8; original layout, text-ink and friendly-name assertions reused. No hardware writes or visible window.

EXIT_CODE=0
~~~
### runtime/diagnostics/ui10/run/after-fixed.txt
~~~text
PASS narrow-normal-en-light-100 width=392 height=344 dpi=96
PASS narrow-commands-en-light-100 width=392 height=344 dpi=96
PASS narrow-normal-en-dark-100 width=392 height=344 dpi=96
PASS narrow-commands-en-dark-100 width=392 height=344 dpi=96
PASS narrow-normal-zh-light-100 width=392 height=344 dpi=96
PASS narrow-commands-zh-light-100 width=392 height=344 dpi=96
PASS narrow-normal-zh-dark-100 width=392 height=344 dpi=96
PASS narrow-commands-zh-dark-100 width=392 height=344 dpi=96
PASS additional narrow flyout renders=8; original layout, text-ink and friendly-name assertions reused. No hardware writes or visible window.

EXIT_CODE=0
~~~
### runtime/diagnostics/ui10/run/before-fixed-narrow.txt
~~~text
PASS narrow-normal-en-light-100 width=320 height=344 dpi=96
PASS narrow-commands-en-light-100 width=320 height=344 dpi=96
PASS narrow-normal-en-dark-100 width=320 height=344 dpi=96
PASS narrow-commands-en-dark-100 width=320 height=344 dpi=96
PASS narrow-normal-zh-light-100 width=320 height=344 dpi=96
PASS narrow-commands-zh-light-100 width=320 height=344 dpi=96
PASS narrow-normal-zh-dark-100 width=320 height=344 dpi=96
PASS narrow-commands-zh-dark-100 width=320 height=344 dpi=96
PASS additional narrow flyout renders=8; original layout, text-ink and friendly-name assertions reused. No hardware writes or visible window.

EXIT_CODE=0
~~~
### runtime/diagnostics/ui10/run/after-fixed-narrow.txt
~~~text
PASS narrow-normal-en-light-100 width=320 height=344 dpi=96
PASS narrow-commands-en-light-100 width=320 height=344 dpi=96
PASS narrow-normal-en-dark-100 width=320 height=344 dpi=96
PASS narrow-commands-en-dark-100 width=320 height=344 dpi=96
PASS narrow-normal-zh-light-100 width=320 height=344 dpi=96
PASS narrow-commands-zh-light-100 width=320 height=344 dpi=96
PASS narrow-normal-zh-dark-100 width=320 height=344 dpi=96
PASS narrow-commands-zh-dark-100 width=320 height=344 dpi=96
PASS additional narrow flyout renders=8; original layout, text-ink and friendly-name assertions reused. No hardware writes or visible window.

EXIT_CODE=0
~~~
### runtime/diagnostics/ui10/run/guard-mutations.txt
~~~text
CASE value EXPECTED_EXIT=1 ACTUAL_EXIT=1
Task 4 visual-system contract failures:
- The flyout brightness value token must resolve to the 18-DIP headline role.
At C:\Users\12547\Desktop\LumaDeck\runtime\diagnostics\ui10\run\guard-value.ps1:151 char:5
+     throw ("Task 4 visual-system contract failures:`n- " +
+     ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    + CategoryInfo          : OperationStopped: (Task 4 visual-s... headline role.:String) [], RuntimeException
    + FullyQualifiedErrorId : Task 4 visual-system contract failures:
- The flyout brightness value token must resolve to the 18-DIP headline role.

CASE name EXPECTED_EXIT=1 ACTUAL_EXIT=1
Task 4 visual-system contract failures:
- The flyout monitor name token must resolve to the 13-DIP title role.
At C:\Users\12547\Desktop\LumaDeck\runtime\diagnostics\ui10\run\guard-name.ps1:151 char:5
+     throw ("Task 4 visual-system contract failures:`n- " +
+     ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    + CategoryInfo          : OperationStopped: (Task 4 visual-s...DIP title role.:String) [], RuntimeException
    + FullyQualifiedErrorId : Task 4 visual-system contract failures:
- The flyout monitor name token must resolve to the 13-DIP title role.

CASE panel EXPECTED_EXIT=1 ACTUAL_EXIT=1
FAIL flyout surface verification failed:
 - Tray flyout must keep its WPF surface square beneath the single DWM-owned outline, preserve visible backdrop alpha, and retain a solid no-shadow fallback.
CASE row EXPECTED_EXIT=1 ACTUAL_EXIT=1
FAIL flyout surface verification failed:
 - Monitor sections must use compact spacing and no shadows.

~~~
### runtime/diagnostics/ui10/run/visual.txt
~~~text
METRIC tray flyout (light) first-capture=48ms blank=0%.
METRIC tray flyout (dark) first-capture=5ms blank=0%.
FAIL displays (light) first frame is predominantly white/transparent or visually empty. BlankRatio=0 Colors=1.

EXIT_CODE=18
~~~
### runtime/diagnostics/ui10/run/release-attempt1.txt
~~~text
== Close existing tray instance ==
== Build production executable ==
== Installer lifecycle ==
PASS Installer entry point exists.
PASS Uninstaller entry point exists.
PASS Uninstaller rejects an installation nested inside retained settings.
PASS Installer rejects a target nested inside retained settings before staging a release.
PASS Installer rejects a target containing retained settings before changing files.
PASS Uninstaller rejects overlapping retention paths without deleting native settings.
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\d151976fbef04c5f944382e797b4d31a\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data\app\install.json
First installed UTC: 2026-10-15T10:09:47.6370795Z
SHA256 LumaDeck.exe CEBF963653E8DAD14EB6987F1DC2A0405513C9C41BF9E8A0EDF652D47F122E9A
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Install directory exists.
PASS Startup value uses the requested test key and quoted executable.
PASS Manifest version, directory and startup match the installation.
PASS First install timestamp is current UTC.
PASS Only runtime payload and manifest were copied; sources, scripts and private directories were excluded.
PASS Installed bytes and manifest SHA256 match: LumaDeck.exe
PASS Installed bytes and manifest SHA256 match: LumaDeck.exe.config
FAIL install: No rollback backup is available.
Use a user-writable path; this installer never requests elevation.
Rollback completed.
PASS No-backup rollback fails explicitly without changing the installation.
PASS Rollback and Version conflict fails before any write.
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\d151976fbef04c5f944382e797b4d31a\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data\app\install.json
First installed UTC: 2026-10-15T10:09:47.6370795Z
SHA256 LumaDeck.exe CEBF963653E8DAD14EB6987F1DC2A0405513C9C41BF9E8A0EDF652D47F122E9A
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Idempotent same-version reinstall retains installedAtUtc, payload hashes and settings.
PASS installed LumaDeck 9.8.7 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\d151976fbef04c5f944382e797b4d31a\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data\app\install.json
First installed UTC: 2026-10-15T10:09:47.6370795Z
SHA256 LumaDeck.exe 63718620ABCF366B079A0031742894FC37972B9ECBDBBDA9345404B7F5A1D446
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Upgrade retains the original installedAtUtc.
PASS Upgrade updates the actual release version.
PASS Upgrade updates manifest hashes and installed bytes.
PASS Upgrade preserves native runtime settings.
PASS Upgrade records updatedAtUtc and an exact previous manifest backup while preserving user settings.
WARN downgrade 9.8.7 -> 1.0.0
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data\app
Startup: False (HKCU:\Software\LumaDeck\TestRun\d151976fbef04c5f944382e797b4d31a\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data\app\install.json
First installed UTC: 2026-10-15T10:09:47.6370795Z
SHA256 LumaDeck.exe CEBF963653E8DAD14EB6987F1DC2A0405513C9C41BF9E8A0EDF652D47F122E9A
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
SHA256 rollback-only.dll 53462B0F801A8B3A25945678799B4F75417244F5A5AAA541C6F5D7EC0B7329A1
PASS Downgrade succeeds with warning, fresh metadata, payload, backup and preserved settings.
PASS rolled back LumaDeck 9.8.7 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\d151976fbef04c5f944382e797b4d31a\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data\app\install.json
First installed UTC: 2026-10-15T10:09:47.6370795Z
SHA256 LumaDeck.exe 63718620ABCF366B079A0031742894FC37972B9ECBDBBDA9345404B7F5A1D446
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Rollback restores the latest manifest, exact previous app payload and startup while preserving current settings.
PASS rolled back LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\d151976fbef04c5f944382e797b4d31a\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data\app\install.json
First installed UTC: 2026-10-15T10:09:47.6370795Z
SHA256 LumaDeck.exe CEBF963653E8DAD14EB6987F1DC2A0405513C9C41BF9E8A0EDF652D47F122E9A
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Rollback consumes backups in newest-first order without toggling versions.
Preserved native settings: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data\runtime\settings
Removed installation: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\d151976fbef04c5f944382e797b4d31a\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data\app)
  Settings directory retained: True (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data)
PASS uninstall completed.
PASS Uninstall removes the directory and manifest.
PASS Uninstall removes the startup value.
PASS Default uninstall preserves user settings byte for byte.
PASS Default uninstall retains settings originally inside the application directory.
Installation already absent: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\d151976fbef04c5f944382e797b4d31a\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data\app)
  Settings directory retained: True (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data)
PASS uninstall completed.
PASS Repeated uninstall succeeds and preserves settings.
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data\app
Startup: False (HKCU:\Software\LumaDeck\TestRun\d151976fbef04c5f944382e797b4d31a\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data\app\install.json
First installed UTC: 2026-10-15T10:10:00.9538195Z
SHA256 LumaDeck.exe CEBF963653E8DAD14EB6987F1DC2A0405513C9C41BF9E8A0EDF652D47F122E9A
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
SHA256 rollback-only.dll 53462B0F801A8B3A25945678799B4F75417244F5A5AAA541C6F5D7EC0B7329A1
PASS NoStartup skips startup registration.
PASS Reinstall restores retained native settings.
Removed installation: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data\app
Purged settings directory: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\d151976fbef04c5f944382e797b4d31a\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data\app)
  Settings directory retained: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data)
PASS uninstall completed.
PASS PurgeSettings removes application and settings directories.
PASS PurgeSettings leaves no startup value.
Installation already absent: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\d151976fbef04c5f944382e797b4d31a\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data\app)
  Settings directory retained: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-87b0edf63e164568b404f87423d7ff53\user data)
PASS uninstall completed.
PASS installer lifecycle verified entirely in an isolated filesystem and HKCU test key; no application was launched.
PASS sandbox and test registry key cleaned.
== Exit signal readiness ==
PASS delayed exit readiness signals once; bounded timeout returns failure without success logging.
== MSBuild project ==
  LumaDeck -> C:\Users\12547\Desktop\LumaDeck\artifacts\Release\LumaDeck.exe
PASS system MSBuild produced a runnable release layout with 24 verified named icon frames.
== Brightness control state ==
PASS brightness control state probe.
== Runtime layout ==
PASS runtime logs and diagnostics are isolated under runtime\.
== Script safety ==
PASS GUI preview/debug checks require explicit opt-in.
== Source layout ==
PASS source layout uses AppCommands and the WPF tray flyout without native tray menu production code.
== Luma Aperture performance budgets ==
METRIC aperture-performance shell-first-frame-ms=56 first-useful-ms=6 replacement-workers=2 timeout-workers=2
PASS Luma Aperture performance budgets.
== Luma Aperture visual system ==
Task 4 visual-system contracts passed.
== Task 9 documentation and release gate ==
PASS Task 9 documentation, source contracts, release execution, and mutation fixtures verified.
== Commercial readiness ==
LumaDeck 1.0.0
LumaDeck 1.0.0
Windows tray brightness controller.

Commands:
  --help                Show this help without launching the tray UI.
  --version             Print the product version without launching the tray UI.
  --self-check          Write runtime diagnostics without launching the tray UI.
  --verify-tray-commands  Invoke the tray command registry without opening UI, then exit.
  --verify-tray-menu      Compatibility alias for --verify-tray-commands.
  --preview-page PAGE  Open displays, quick, settings, or about for visual verification.
  --preview-flyout    Open the real tray flyout for visual verification.
  --visual-theme-light  Force light visuals for verification without changing Windows settings.
  --visual-theme-dark   Force dark visuals for verification without changing Windows settings.
  --visual-scale N      Render preview at 100, 150, or 200 percent.
  --exit                Ask a running tray instance to exit.
PASS commercial readiness commands and release gate are present.
== Self check ==
PASS self-check runs without launching GUI and reports required runtime state.
== Flyout surface ==
PASS tray flyout uses a compact themed panel with focused display controls.
== Monitor command scheduler ==
PASS monitor command scheduler probe.
== Monitor snapshot service ==
PASS snapshot identity
METRIC first-useful-ms=5
PASS first-useful and WMI cache
PASS external-empty internal-only
METRIC replacement-max-external-workers=2
METRIC repeated-timeout-max-external-workers=2
PASS timeout replacement and worker bound
PASS late merge and generation protection
PASS fast completion stress
PASS monitor snapshot service probe.
== Product controls ==
PASS product controls and settings behavior are statically verified.
== UI consistency ==
PASS UI geometry and settings controls use one shared Fluent system.
== Compact optical foundations ==
PASS compact optical foundations and non-visible policy/backdrop checks are present.
== Optical feedback and tray states ==
PASS Task 7 optical feedback, tray states, segmented rails, icons, and flyout effects.
== Luma Precision theme ==
PASS Luma Precision theme, motion, glyph, and quick-state contracts are present.
== Icon assets ==
PASS three tray states contain System.Drawing-compatible distinct transparent 16-256px DIB frames.
== UI runtime templates ==
NOTE unrelated desktop foreground HWND=394710; fixture foreground=395454 focus=395454.
NOTE unrelated desktop foreground HWND=394710; fixture foreground=395454 focus=395454.
NOTE unrelated desktop foreground HWND=394710; fixture foreground=460846 focus=460846.
NOTE unrelated desktop foreground HWND=394710; fixture foreground=460846 focus=460846.
NOTE unrelated desktop foreground HWND=394710; fixture foreground=526526 focus=526526.
NOTE unrelated desktop foreground HWND=394710; fixture foreground=526526 focus=526526.
NOTE unrelated desktop foreground HWND=394710; fixture foreground=526382 focus=526382.
NOTE unrelated desktop foreground HWND=394710; fixture foreground=526382 focus=526382.
PASS mounted production peers, localized UIA state, per-surface high contrast, WPF-predicted focus traversal, rendered 2-DIP focus adorner, intrinsic preview settings isolation, preview zoom, and 96/144/192 offscreen DPI rendering verified; no real keyboard session or per-monitor DPI behavior is claimed.
== Product shell accessibility ==
PASS product shell accessibility metadata and focus order verified.
== Static UI render ==
Mounting the offscreen inline commands changed the foreground window or its focused HWND.
At C:\Users\12547\Desktop\LumaDeck\verify-static-ui-render.ps1:1754 char:13
+             throw "Mounting the offscreen inline commands changed the ...
+             ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    + CategoryInfo          : OperationStopped: (Mounting the of...s focused HWND.:String) [], RuntimeException
    + FullyQualifiedErrorId : Mounting the offscreen inline commands changed the foreground window or its focused HWND
   .

FAIL Static UI render failed with exit code 1.

EXIT_CODE=1
~~~
### runtime/diagnostics/ui10/run/release.txt
~~~text
== Close existing tray instance ==
== Build production executable ==
== Installer lifecycle ==
PASS Installer entry point exists.
PASS Uninstaller entry point exists.
PASS Uninstaller rejects an installation nested inside retained settings.
PASS Installer rejects a target nested inside retained settings before staging a release.
PASS Installer rejects a target containing retained settings before changing files.
PASS Uninstaller rejects overlapping retention paths without deleting native settings.
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\2640ae027ada4fa793a4f352bc4395d7\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data\app\install.json
First installed UTC: 2026-10-15T10:14:12.2134559Z
SHA256 LumaDeck.exe B1AB0D53822A5798E1DB6D336D39C4C7D66D7F9E16C5E81DB805D0F5DE4C243D
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Install directory exists.
PASS Startup value uses the requested test key and quoted executable.
PASS Manifest version, directory and startup match the installation.
PASS First install timestamp is current UTC.
PASS Only runtime payload and manifest were copied; sources, scripts and private directories were excluded.
PASS Installed bytes and manifest SHA256 match: LumaDeck.exe
PASS Installed bytes and manifest SHA256 match: LumaDeck.exe.config
FAIL install: No rollback backup is available.
Use a user-writable path; this installer never requests elevation.
Rollback completed.
PASS No-backup rollback fails explicitly without changing the installation.
PASS Rollback and Version conflict fails before any write.
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\2640ae027ada4fa793a4f352bc4395d7\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data\app\install.json
First installed UTC: 2026-10-15T10:14:12.2134559Z
SHA256 LumaDeck.exe B1AB0D53822A5798E1DB6D336D39C4C7D66D7F9E16C5E81DB805D0F5DE4C243D
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Idempotent same-version reinstall retains installedAtUtc, payload hashes and settings.
PASS installed LumaDeck 9.8.7 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\2640ae027ada4fa793a4f352bc4395d7\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data\app\install.json
First installed UTC: 2026-10-15T10:14:12.2134559Z
SHA256 LumaDeck.exe B8917CBA7364A12FAB1703871CE0AE8D6A8A8A0F4F6E3F346B51E6ED522A60C9
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Upgrade retains the original installedAtUtc.
PASS Upgrade updates the actual release version.
PASS Upgrade updates manifest hashes and installed bytes.
PASS Upgrade preserves native runtime settings.
PASS Upgrade records updatedAtUtc and an exact previous manifest backup while preserving user settings.
WARN downgrade 9.8.7 -> 1.0.0
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data\app
Startup: False (HKCU:\Software\LumaDeck\TestRun\2640ae027ada4fa793a4f352bc4395d7\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data\app\install.json
First installed UTC: 2026-10-15T10:14:12.2134559Z
SHA256 LumaDeck.exe B1AB0D53822A5798E1DB6D336D39C4C7D66D7F9E16C5E81DB805D0F5DE4C243D
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
SHA256 rollback-only.dll 53462B0F801A8B3A25945678799B4F75417244F5A5AAA541C6F5D7EC0B7329A1
PASS Downgrade succeeds with warning, fresh metadata, payload, backup and preserved settings.
PASS rolled back LumaDeck 9.8.7 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\2640ae027ada4fa793a4f352bc4395d7\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data\app\install.json
First installed UTC: 2026-10-15T10:14:12.2134559Z
SHA256 LumaDeck.exe B8917CBA7364A12FAB1703871CE0AE8D6A8A8A0F4F6E3F346B51E6ED522A60C9
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Rollback restores the latest manifest, exact previous app payload and startup while preserving current settings.
PASS rolled back LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\2640ae027ada4fa793a4f352bc4395d7\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data\app\install.json
First installed UTC: 2026-10-15T10:14:12.2134559Z
SHA256 LumaDeck.exe B1AB0D53822A5798E1DB6D336D39C4C7D66D7F9E16C5E81DB805D0F5DE4C243D
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Rollback consumes backups in newest-first order without toggling versions.
Preserved native settings: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data\runtime\settings
Removed installation: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\2640ae027ada4fa793a4f352bc4395d7\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data\app)
  Settings directory retained: True (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data)
PASS uninstall completed.
PASS Uninstall removes the directory and manifest.
PASS Uninstall removes the startup value.
PASS Default uninstall preserves user settings byte for byte.
PASS Default uninstall retains settings originally inside the application directory.
Installation already absent: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\2640ae027ada4fa793a4f352bc4395d7\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data\app)
  Settings directory retained: True (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data)
PASS uninstall completed.
PASS Repeated uninstall succeeds and preserves settings.
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data\app
Startup: False (HKCU:\Software\LumaDeck\TestRun\2640ae027ada4fa793a4f352bc4395d7\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data\app\install.json
First installed UTC: 2026-10-15T10:14:25.8628434Z
SHA256 LumaDeck.exe B1AB0D53822A5798E1DB6D336D39C4C7D66D7F9E16C5E81DB805D0F5DE4C243D
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
SHA256 rollback-only.dll 53462B0F801A8B3A25945678799B4F75417244F5A5AAA541C6F5D7EC0B7329A1
PASS NoStartup skips startup registration.
PASS Reinstall restores retained native settings.
Removed installation: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data\app
Purged settings directory: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\2640ae027ada4fa793a4f352bc4395d7\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data\app)
  Settings directory retained: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data)
PASS uninstall completed.
PASS PurgeSettings removes application and settings directories.
PASS PurgeSettings leaves no startup value.
Installation already absent: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\2640ae027ada4fa793a4f352bc4395d7\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data\app)
  Settings directory retained: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-e0479edad5904a48b95e63c333e22407\user data)
PASS uninstall completed.
PASS installer lifecycle verified entirely in an isolated filesystem and HKCU test key; no application was launched.
PASS sandbox and test registry key cleaned.
== Exit signal readiness ==
PASS delayed exit readiness signals once; bounded timeout returns failure without success logging.
== MSBuild project ==
  LumaDeck -> C:\Users\12547\Desktop\LumaDeck\artifacts\Release\LumaDeck.exe
PASS system MSBuild produced a runnable release layout with 24 verified named icon frames.
== Brightness control state ==
PASS brightness control state probe.
== Runtime layout ==
PASS runtime logs and diagnostics are isolated under runtime\.
== Script safety ==
PASS GUI preview/debug checks require explicit opt-in.
== Source layout ==
PASS source layout uses AppCommands and the WPF tray flyout without native tray menu production code.
== Luma Aperture performance budgets ==
METRIC aperture-performance shell-first-frame-ms=56 first-useful-ms=5 replacement-workers=2 timeout-workers=2
PASS Luma Aperture performance budgets.
== Luma Aperture visual system ==
Task 4 visual-system contracts passed.
== Task 9 documentation and release gate ==
PASS Task 9 documentation, source contracts, release execution, and mutation fixtures verified.
== Commercial readiness ==
LumaDeck 1.0.0
LumaDeck 1.0.0
Windows tray brightness controller.

Commands:
  --help                Show this help without launching the tray UI.
  --version             Print the product version without launching the tray UI.
  --self-check          Write runtime diagnostics without launching the tray UI.
  --verify-tray-commands  Invoke the tray command registry without opening UI, then exit.
  --verify-tray-menu      Compatibility alias for --verify-tray-commands.
  --preview-page PAGE  Open displays, quick, settings, or about for visual verification.
  --preview-flyout    Open the real tray flyout for visual verification.
  --visual-theme-light  Force light visuals for verification without changing Windows settings.
  --visual-theme-dark   Force dark visuals for verification without changing Windows settings.
  --visual-scale N      Render preview at 100, 150, or 200 percent.
  --exit                Ask a running tray instance to exit.
PASS commercial readiness commands and release gate are present.
== Self check ==
PASS self-check runs without launching GUI and reports required runtime state.
== Flyout surface ==
PASS tray flyout uses a compact themed panel with focused display controls.
== Monitor command scheduler ==
PASS monitor command scheduler probe.
== Monitor snapshot service ==
PASS snapshot identity
METRIC first-useful-ms=4
PASS first-useful and WMI cache
PASS external-empty internal-only
METRIC replacement-max-external-workers=2
METRIC repeated-timeout-max-external-workers=2
PASS timeout replacement and worker bound
PASS late merge and generation protection
PASS fast completion stress
PASS monitor snapshot service probe.
== Product controls ==
PASS product controls and settings behavior are statically verified.
== UI consistency ==
PASS UI geometry and settings controls use one shared Fluent system.
== Compact optical foundations ==
PASS compact optical foundations and non-visible policy/backdrop checks are present.
== Optical feedback and tray states ==
PASS Task 7 optical feedback, tray states, segmented rails, icons, and flyout effects.
== Luma Precision theme ==
PASS Luma Precision theme, motion, glyph, and quick-state contracts are present.
== Icon assets ==
PASS three tray states contain System.Drawing-compatible distinct transparent 16-256px DIB frames.
== UI runtime templates ==
NOTE unrelated desktop foreground HWND=394710; fixture foreground=1837242 focus=1837242.
NOTE unrelated desktop foreground HWND=394710; fixture foreground=1837242 focus=1837242.
NOTE unrelated desktop foreground HWND=394710; fixture foreground=1181880 focus=1181880.
NOTE unrelated desktop foreground HWND=394710; fixture foreground=1181880 focus=1181880.
NOTE unrelated desktop foreground HWND=394710; fixture foreground=1247416 focus=1247416.
NOTE unrelated desktop foreground HWND=394710; fixture foreground=1247416 focus=1247416.
NOTE unrelated desktop foreground HWND=394710; fixture foreground=1574788 focus=1574788.
NOTE unrelated desktop foreground HWND=394710; fixture foreground=1574788 focus=1574788.
PASS mounted production peers, localized UIA state, per-surface high contrast, WPF-predicted focus traversal, rendered 2-DIP focus adorner, intrinsic preview settings isolation, preview zoom, and 96/144/192 offscreen DPI rendering verified; no real keyboard session or per-monitor DPI behavior is claimed.
== Product shell accessibility ==
PASS product shell accessibility metadata and focus order verified.
== Static UI render ==
PASS static production-control matrix rendered 344 cases (15957364 bytes; manifest 8E3CB421B70F576D9341A37FAEF8073B06E213F857F19FC746BDF51E6249ECD2) to C:\Users\12547\Desktop\LumaDeck\runtime\diagnostics\static-matrix without entering the visible virtual desktop, changing foreground focus, injecting input, or reading monitor hardware.
METRIC static-flyout-corners samples=16 production-contract=required first=flyout-normal-en-light-100=#FFF9FAFB,#FFF9FAFB,#FFF9FAFB,#FFF9FAFB
== Settings compatibility ==
PASS ordinary settings save preserves legacy profile XML and monitor overrides.
== Settings resilience ==
PASS settings use schema migration, atomic backup, and corrupt-primary recovery.
== Appearance settings ==
PASS appearance settings are defaulted, cloned, loaded, and saved.
== Monitor row identity ==
PASS monitor row identities are order-stable when distinguishable and snapshot-scoped when ambiguous.
== Tray command routing ==
PASS tray clicks share the WPF flyout and command registry.
== Product shell ==
PASS the single product shell owns an algorithm-equivalent Displays page.
== Product shell runtime, responsive layout, and first-frame pixels ==
METRIC window-chrome dwm=4 created=2 set=3 deleted=1
METRIC corner-pixels light/fallback=#FFF3F5F7 light/dwm=no-gdi-region dark/fallback=#FF181A1D dark/dwm=no-gdi-region mutation=REJECTED
METRIC flyout-placement routes=7 integration=7 first-turn=1 unchanged=0 pixel-dedupe=1 cleanup=1
METRIC advanced-native vcp-calls=2 capability-calls=1 destroy-calls=1 exception-destroy-calls=1
METRIC ordinal-write successful-writes=3 success-destroys=3 exception-destroys=1 legacy-single-writes=1 legacy-multi-writes=0
METRIC advanced-cache reads=3 transient-failure-reads=2 invalidated-inflight-reads=2 bounded-reads=3 bounded-max-active=2
METRIC wpf-first-frame-warmup-ms=0
METRIC shell-first-frame-ms=56
METRIC shell-first-frame-blank-percent=0.00
METRIC shell-first-frame-phases constructed=30 layout=33 measure=33 arrange=33 checkpoint=47 rendered=56
METRIC monitor-row-heights-100% ready=203 loading=203
METRIC monitor-row-heights-125% ready=253.75 loading=253.75
METRIC monitor-row-heights-150% ready=304.5 loading=304.5
METRIC monitor-row-heights-200% ready=406 loading=406
METRIC advanced-disclosure native-reads=2
METRIC pending interval-ms=250 observed-ms=268
PASS product shell navigation and DisplaysPage runtime equivalence.
== Quick brightness page ==
PASS quick brightness validation, persistence, shell routing, cloned events, and in-place propagation.
== Product settings, external exit signal, and About pages ==
PASS Settings, About, dirty guard, live theme/effects, diagnostics, identity, and lifecycle.
== App command registry ==
PASS AppCommandRegistry enforces registration and lookup invariants.
== Tray toggle lifecycle ==
PASS delayed deactivation close is cancelable and generation-guarded.
== Tray behavior ==
PASS tray behavior is documented and statically verified.
== Tray menu rendering ==
PASS English inline command panel rendered 368x91 with bounded labels and routed clicks.
PASS Chinese inline command panel rendered 368x91 with bounded labels and routed clicks.
PASS tray command menu rendering stayed offscreen for English and Chinese.
== Tray command invocation ==
PASS command success and three controlled failure routes exited without visible UI.
== Monitor timeout behavior ==
PASS monitor enumeration timeout behavior is statically verified.
== Non-GUI smoke test ==
PASS non-GUI smoke test passed. Skipping GUI startup checks; re-run with -InteractiveGui to preview the tray UI.
== GUI checks skipped ==
Run verify-release.ps1 -InteractiveGui to include visible tray UI checks.
PASS release verification completed.

EXIT_CODE=0
~~~
---
## 上一轮（被打断的那次）留下的两条硬教训 —— 本轮必须照做

**教训 1：令牌化是对的，但值不得偏离契约。**
`DESIGN.md` 的 `typography` 角色表（display 22 / **headline 18** / title 13 / body 13 / caption 12 / label 13）
与 `PRODUCT.md` 的「12/8/6 geometry」是**契约**。把字面量换成 `Theme` 令牌是鼓励的，但**令牌的值必须等于角色表的值**；
要改值就是**改设计系统**，必须先问人。上一轮把 `TrayValueFontSize` 写成 20、`TrayMonitorNameFontSize` 写成 14，撞了 `verify-task-4-visual-system.ps1`。

**教训 2：把字面量换成令牌时，必须同轮更新查字面量的断言。**
本仓库有一批 `verify-*.ps1` 是**源码字面量钉子**（例：要求出现 `Padding = new Thickness(12)`、
`Padding = new Thickness(8, 12, 8, 12)`、`brightnessInput.FontSize = 18;`）。换成令牌后这些断言**必然红**，而**值可能根本没变**。
正确做法是**同一轮里**把断言改成「**允许令牌 + 校验令牌值**」：

```powershell
if ($flyoutRows -match 'brightnessInput\.FontSize\s*=\s*Theme\.TrayValueFontSize\s*;') {
    Require-Pattern $theme 'TrayValueFontSize\s*=\s*18\.0\s*;' "..."
} else {
    Require-Pattern $flyoutRows 'brightnessInput\.FontSize\s*=\s*18\s*;' "..."
}
```

**判据**：先确认「值有没有变」。
- 值没变、只是换了写法 ⇒ 断言过时 ⇒ **本轮**改断言，并在报告里写明改了哪些、为什么。
- 值确实变了 ⇒ 对照 `DESIGN.md` / `PRODUCT.md`：**越契约就改回代码**，绝不为过门禁去改断言。
- 已知会查字面量的脚本（至少）：`verify-task-4-visual-system.ps1`、`verify-flyout-surface.ps1`。
- 提交前必须自己把全量 `verify-release.ps1` 跑通。

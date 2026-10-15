# UI09 — 用 UI/UX Pro Max 的设计数据库重做显示页（与 UI08 版对比）

> 优先级：**博士当次指令 > 本任务书 > AGENTS.md > 其他文档**。
> 博士原话：「再来一轮」。目标：让 **UI/UX Pro Max 的本地设计数据库真的被用上**，并与 UI08 的版本做对比。
> 只做**显示页 `DisplaysPage.cs` 一个表面**，但这一版必须**先用数据库给建议、再改**。

## 第 0 步（硬性，先做，输出要留证）

先跑这个**离线**搜索引擎，把它给的原始输出**贴进报告**：

```bash
PY="E:/Hermes/core/hermes-agent/venv/Scripts/python.exe"
S="E:/Hermes/core/profiles/priestess/skills/design/ui-ux-pro-max/scripts/search.py"

"$PY" "$S" "screen brightness utility desktop tool dark" --design-system
"$PY" "$S" "dark utility control panel" --domain color -n 5
"$PY" "$S" "compact label numeric value hierarchy" --domain typography -n 5
"$PY" "$S" "focus not obscured" --domain ux -n 5
"$PY" "$S" "slider" --stack wpf -n 5
```

数据全在本地（`skills/design/ui-ux-pro-max/data/`），**不联网**。

**命中率一般**：0 结果时脚本自己会打印「没命中」——按它的提示**换词重试一次**；仍无命中就明说「无数据库匹配，回退到通用规则」，**不要把空结果当有数据**。

### ⚠ 一条必须遵守的边界（否则会违反仓库硬约束）

UI/UX Pro Max 的 **WPF 规则（`data/stacks/wpf.csv`）默认以 XAML 为前提**（第 1 条就是 "Use XAML for declarative UI"）。
**本仓库是零 `.xaml`、UI 全在 C# 手建。**
→ 采纳范围：**风格、配色、字号/字重/行高、间距节奏、层级、无障碍清单**。
→ **一律不采纳**：XAML / `x:Class` / 资源字典 / 依赖属性那类建议。报告里要单独写一句「上述 XAML 类建议已识别并排除」。

## 第 1 步：把建议落到令牌与布局

- 允许改：`DisplaysPage.cs`、`Theme.cs`（**只新增令牌**，旧令牌语义不改）、`docs/ui-upgrade/rounds/UI09-displays-pro-max.md`（本轮报告）。
- 其余**一律不动**：不改任何其它 `*.cs`、不动外壳/托盘/设置/关于页、不改文案措辞、不改硬件调用链、不加第三方依赖、不加 XAML、不改任何 `verify-*.ps1`、不改 `.gitignore`。
- 必须走仓库自带的 `impeccable`（`scripts\impeccable.cmd context` → UI 编辑前读 `reference/craft-floor.md`）。
- 动效沿用 `UiMotion.cs` 的 `MotionPolicy`，不新立一套；禁止动画化布局属性。

## 第 2 步：验收（逐条给命令与原始输出）

1. `cmd /c build-exe.cmd` 通过（先 `Stop-Process -Name LumaDeck`）。
2. 静态渲染矩阵跑通，并**产出显示页的对比图**（同窗口尺寸、同 DPI、820×560 那档）：
   - `runtime/diagnostics/ui09/before.png` = **UI08 之后的当前版本**
   - `runtime/diagnostics/ui09/after.png` = 本轮
   - 亮/暗各一对，共四张。
3. ⚠ **已知环境抽风**：`verify-visual-regression.ps1` 的**首帧检查**（`first frame … Colors=1`，退出码 18）在本机会偶发失败，**与代码无关**。
   → 遇到就**在报告里如实记录**（贴原始输出），改用**静态渲染矩阵**当亮/暗基线，**不要**去改外壳、也**不要**改这条验证脚本来让它变绿。
4. `powershell -File verify-release.ps1` 通过（全量门禁，退出码 0）。
5. 报告里给**令牌变更表**（名字 / 旧值 / 新值 / 用途）+ **从 UI Pro Max 采纳了哪几条（逐条对应它的原始输出）+ 排除了哪几条（XAML 类）+ 与 UI08 版的差异说明**。
6. 一个 commit，信息：`ui: DisplaysPage - UI/UX Pro Max data-driven pass`。

## 备注

- 先给证据（现状问题清单 P0/P1/P2）再动手；改完给前后对照 —— 这是 AGENTS.md 的流程。
- **不要**为了"看起来更像大改"而破坏既有契约；本轮的价值在于**可追溯地"用上数据库"**，而不是幅度更大。
- 出现第三条与本轮无关的失败，**停下写报告**，不要顺手修。

---

# UI09 执行报告

## 目标、基线与改动边界

在 UI08（788ff00cbf6cb8fc9c555c221e5e633ce73ea790）的显示页基础上，先执行任务书五项本地数据库查询，再做可追溯的可读性调整。不追求变化幅度，不改变文案、控件行为、硬件调用和动效。只改 DisplaysPage.cs、Theme.cs 新增令牌及本报告；其余文件保持原样。

所有查询使用指定的 E:/Hermes 本地 Python 与 search.py，CSV 全在本地，未联网、未安装依赖、未下载字体。未使用 --persist，不生成或覆盖额外设计系统文件。完整命令及原始输出见下方证据区。

## 改前证据（编辑 UI 前记录）

- P0：已知 PrintWindow 交互首帧 Colors=1 的环境捕获问题，按 UI09 第 2 步第 3 条记录并使用静态矩阵，不改外壳或门禁。
- P1：UI08 未发现有证据支持的严重可用性问题。
- P2：主要设备来源说明仍为 11 DIP，亮度标签为 12 DIP 的 Muted 色；与 14 DIP 设备名、16 DIP 数值相比，字号偏弱。拟提高标签和来源说明的辨识度，但保留 UI08 的平面布局、主左轴及原 34 DIP 身份带。

改前参考来自 UI08 完成后的真实静态渲染图，不是早于 UI08 的版本：runtime/diagnostics/ui09/before.png（亮）及 before-dark.png（暗），两张均 820×560 / 100% / 逻辑 96 DPI。before-static 另保留 UI08 全部 344 张矩阵图。执行中发现该留存矩阵与本轮渲染连非显示页也有像素差异，当前环境的 UI08 重渲染随后失败，因此这些图目前只能作为 UI08 历史参考，不能宣称已取得可靠的同环境前后验收证据；详见停止原因。

## 数据采纳与排除（编辑前决策）

| 原始输出定位 | 适用判断 | 本轮处理 |
| --- | --- | --- |
| 01 design-system / STYLE Flat Design / no shadows、clean lines | 符合原生工具与既有 Flat Instrument 规则 | 保留平面行、细线、无新增阴影或渐变，不添加卡片或装饰 |
| 09 UX readability / Result 2 Contrast Readability / Use darker text on light backgrounds | 适用于主要亮度标签 | 标签由现有 MutedBrush 改用现有 TextBrush，并增至 13 DIP；暗色与高对比由原主题角色处理 |
| 09 UX readability / Result 1 Line Height / 避免 cramped or excessive line height | 来源说明需要增大字形，但不能破坏稳定几何 | 来源说明 11→12 DIP；设备名/说明行高设为 18/16 DIP，总计仍为 34 DIP。正文建议 1.5–1.75 不机械套到紧凑设备标签 |
| 06 typography retry / Dashboard Data / Code for data, Sans for labels | 字体配对不符合 Native Type，但数据与标签区分原则可用 | 保留系统字体；保持 16 DIP/SemiBold 数值，标签 13 DIP/Normal，来源 12 DIP/Normal；不导入 Fira 字体 |
| 04 focus / Focus States；07 WPF retry / Support keyboard navigation | 适用于检查现有焦点，不是授权新增功能 | 保留全部 TabIndex、AutomationProperties 和焦点样式，通过原有键盘/高对比/焦点渲染门禁复核；不声称新实现 WCAG AAA |
| 01 / full-screen tour、conversion CTA、红色 accent、Inter、150–300ms | 与产品任务、字体族、单强调色与 MotionPolicy 不符 | 全部不采纳；保持系统强调色与 0/60/80/120/140ms |
| 02 color / 影音及培训色板，08 color retry 无命中 | 没有经核实匹配本工具的数据库配色 | 无数据库匹配，回退到仓库既有主题通用规则；不将空结果当有数据 |
| 03 typography 初次无命中、06 重试有 1 条；05 slider 初次无命中、07 重试有 3 条 | 严格区分未命中与重试命中 | 保留两次原始输出；WPF slider 无直接数据库规则，不能声称其滑块实现来自数据库 |
| 10 grouping 命中轮播/焦点，11 proximity 重试无命中 | 未得到相关分组规则 | 无数据库匹配，回退到现有布局；不借数据库名义另改预设排列 |

**上述 XAML 类建议已识别并排除。** 包括 wpf.csv 的 Use XAML for declarative UI、x:Class、x:Name、资源字典/依赖属性类建议，以及本次返回的 StackPanel/Window.InputBindings/KeyBinding XAML 示例。只保留键盘可达的原则，不新增快捷键、不改现有按键处理、不增加 .xaml、资源字典或依赖属性。

## impeccable 与 Direction contract

已运行技能目录 scripts/impeccable.cmd context --target DisplaysPage.cs，退出 0；UI 编辑前读取 craft-floor，并按 Operate/既有布局规则执行。context 报告不识别 windows、误作 web；这是 AGENTS 明确要求保留的本地扩展，不修 PRODUCT.md，不使用 web 检测器或浏览器注入。

THESIS：沿用 UI08 的平面控制行，仅强化主要标签和设备来源信息的可读性，不添加视觉噪声。

OWN-WORLD：原系统字体、瓷白/石墨、原语义画笔和 6 DIP 控件圆角；不新增配色、字体族、阴影。

STORY：识别设备及来源，再调亮度或使用原预设/更多控制，键盘路径与状态反馈不变。

FIRST VIEWPORT：UI08 的页边距与控件布局保持；来源 12、标签 13、设备名 14、数值 16 DIP，身份带保持 34 DIP，不因字体调整移动滑轨和预设。

FORM：本地数据库建议驱动的既有显示页改版；排除不适用的营销结构、字体导入和 XAML 建议，不替换全局视觉世界。

FINISH：同尺寸亮暗对照、原始查询证据、构建及静态/全量门禁、独立审查、单个 commit；已知捕获例外不伪报 PASS。

## 搜索原始输出

以下命令原样执行；末尾 EXIT_CODE 为捕获器附加，其他为 search.py 原始输出。Python 通过进程环境禁止写入 bytecode cache；未改变脚本内容。查询匹配不等于采纳，具体取舍以上表为准。

### 01-design-system

~~~powershell
& "E:/Hermes/core/hermes-agent/venv/Scripts/python.exe" "E:/Hermes/core/profiles/priestess/skills/design/ui-ux-pro-max/scripts/search.py" "screen brightness utility desktop tool dark" --design-system
~~~

~~~text
╔═════════════════════════════════════════════════════════════════════════════════════════╗
║  TARGET: SCREEN BRIGHTNESS UTILITY DESKTOP TOOL DARK - RECOMMENDED DESIGN SYSTEM        ║
╚═════════════════════════════════════════════════════════════════════════════════════════╝
┌─────────────────────────────────────────────────────────────────────────────────────────┐
├─── PATTERN ─────────────────────────────────────────────────────────────────────────────┤
│  Name: Immersive/Interactive Experience                                                 │
│     Conversion: Measure engagement for the specific audience and device mix.            │
│     Performance trade-off. Provide skip option. Mobile fallback essential. Provide      │
│     skip, keyboard, reduced-motion, and non-3D fallback paths. Pause animation when     │
│     offscreen/hidden and preserve the completed final state when reduced motion is      │
│     enabled.                                                                            │
│     CTA: After interaction complete + Skip option for impatient users                   │
│     Sections:                                                                           │
│       1. Full-screen interactive element                                                │
│       2. Guided product tour                                                            │
│       3. Key benefits revealed                                                          │
│       4. CTA after completion                                                           │
├─── STYLE ───────────────────────────────────────────────────────────────────────────────┤
│  Name: Flat Design                                                                      │
│     Mode Support: Light supported | Dark supported                                      │
│     Keywords: 2D, minimalist, bold colors, no shadows, clean lines, simple shapes,      │
│     typography-focused, modern, icon-heavy                                              │
│     Best For: Web apps, mobile apps, cross-platform, startup MVPs, user-friendly,       │
│     SaaS, dashboards, corporate                                                         │
│     Performance: cost:low|drivers:none | Accessibility:                                 │
│     risk:low|requires:contrast-text-4.5,keyboard,visible-focus,reduced-motion           │
├─── COLORS ──────────────────────────────────────────────────────────────────────────────┤
│     Primary:           #0F172A    (--color-primary)                                     │
│     On Primary:        #FFFFFF    (--color-on-primary)                                  │
│     Secondary:         #1E293B    (--color-secondary)                                   │
│     On Secondary:      #FFFFFF    (--color-on-secondary)                                │
│     Accent/CTA:        #EF4444    (--color-accent)                                      │
│     On Accent/CTA:     #000000    (--color-on-accent)                                   │
│     Background:        #020617    (--color-background)                                  │
│     Foreground:        #F8FAFC    (--color-foreground)                                  │
│     Card:              #0E1223    (--color-card)                                        │
│     Card Foreground:   #F8FAFC    (--color-card-foreground)                             │
│     Muted:             #1A1E2F    (--color-muted)                                       │
│     Muted Foreground:  #94A3B8    (--color-muted-foreground)                            │
│     Border:            #334155    (--color-border)                                      │
│     Destructive:       #EF4444    (--color-destructive)                                 │
│     On Destructive:    #000000    (--color-on-destructive)                              │
│     Ring:              #FFFFFF    (--color-ring)                                        │
│     Notes: High contrast dark + brand accent + large touch targets                      │
├─── TYPOGRAPHY ──────────────────────────────────────────────────────────────────────────┤
│  Inter / Inter                                                                          │
│     Mood: dark, cinematic, technical, precision, clean, premium, developer,             │
│     professional, high-end utility                                                      │
│     Best For: Developer tools, fintech/trading, AI dashboards, streaming platforms,     │
│     high-end productivity apps                                                          │
│     Google Fonts:                                                                       │
│     https://fonts.googleapis.com/css2?family=Inter:wght@300;400;500;600;700&display=sw  │
│     ap                                                                                  │
│     CSS Import: @import url('https://fonts.googleapis.com/css2?family=Inter:wght@30...  │
├─── KEY EFFECTS ─────────────────────────────────────────────────────────────────────────┤
│     No gradients/shadows, simple hover (color/opacity shift), fast loading, clean       │
│     transitions (150-200ms ease), minimal icons                                         │
├─── AVOID ───────────────────────────────────────────────────────────────────────────────┤
│     Tiny tap targets + scroll-heavy layout + flashy motion                              │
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

### 02-color

~~~powershell
& "E:/Hermes/core/hermes-agent/venv/Scripts/python.exe" "E:/Hermes/core/profiles/priestess/skills/design/ui-ux-pro-max/scripts/search.py" "dark utility control panel" --domain color -n 5
~~~

~~~text
## UI Pro Max Search Results
**Domain:** color | **Query:** dark utility control panel
**Source:** colors.csv | **Found:** 5 results

### Result 1
- **Product Type:** Podcast Platform
- **Primary:** #1E1B4B
- **On Primary:** #FFFFFF
- **Secondary:** #312E81
- **On Secondary:** #FFFFFF
- **Accent:** #F97316
- **On Accent:** #0F172A
- **Background:** #0F0F23
- **Foreground:** #F8FAFC
- **Card:** #1B1B30
- **Card Foreground:** #F8FAFC
- **Muted:** #27273B
- **Muted Foreground:** #94A3B8
- **Border:** #4338CA
- **Destructive:** #EF4444
- **On Destructive:** #000000
- **Ring:** #FFFFFF
- **Notes:** Dark audio + warm accent

### Result 2
- **Product Type:** Music Streaming
- **Primary:** #1E1B4B
- **On Primary:** #FFFFFF
- **Secondary:** #4338CA
- **On Secondary:** #FFFFFF
- **Accent:** #22C55E
- **On Accent:** #0F172A
- **Background:** #0F0F23
- **Foreground:** #F8FAFC
- **Card:** #1B1B30
- **Card Foreground:** #F8FAFC
- **Muted:** #27273B
- **Muted Foreground:** #94A3B8
- **Border:** #312E81
- **Destructive:** #EF4444
- **On Destructive:** #000000
- **Ring:** #FFFFFF
- **Notes:** Dark audio + play green

### Result 3
- **Product Type:** Theater/Cinema
- **Primary:** #1E1B4B
- **On Primary:** #FFFFFF
- **Secondary:** #312E81
- **On Secondary:** #FFFFFF
- **Accent:** #CA8A04
- **On Accent:** #0F172A
- **Background:** #0F0F23
- **Foreground:** #F8FAFC
- **Card:** #1B1B30
- **Card Foreground:** #F8FAFC
- **Muted:** #27273B
- **Muted Foreground:** #94A3B8
- **Border:** #4338CA
- **Destructive:** #EF4444
- **On Destructive:** #000000
- **Ring:** #FFFFFF
- **Notes:** Dramatic dark + spotlight gold

### Result 4
- **Product Type:** Coding Bootcamp
- **Primary:** #0F172A
- **On Primary:** #FFFFFF
- **Secondary:** #1E293B
- **On Secondary:** #FFFFFF
- **Accent:** #22C55E
- **On Accent:** #0F172A
- **Background:** #020617
- **Foreground:** #F8FAFC
- **Card:** #0E1223
- **Card Foreground:** #F8FAFC
- **Muted:** #1A1E2F
- **Muted Foreground:** #94A3B8
- **Border:** #334155
- **Destructive:** #EF4444
- **On Destructive:** #000000
- **Ring:** #FFFFFF
- **Notes:** Terminal dark + success green

### Result 5
- **Product Type:** Calculator & Unit Converter
- **Primary:** #EA580C
- **On Primary:** #000000
- **Secondary:** #F97316
- **On Secondary:** #000000
- **Accent:** #2563EB
- **On Accent:** #FFFFFF
- **Background:** #1C1917
- **Foreground:** #FFFFFF
- **Card:** #262321
- **Card Foreground:** #FFFFFF
- **Muted:** #2C1E16
- **Muted Foreground:** #94A3B8
- **Border:** rgba(255,255,255,0.08)
- **Destructive:** #DC2626
- **On Destructive:** #FFFFFF
- **Ring:** #EA580C
- **Notes:** Operation orange on dark

EXIT_CODE=0
~~~

### 03-typography

~~~powershell
& "E:/Hermes/core/hermes-agent/venv/Scripts/python.exe" "E:/Hermes/core/profiles/priestess/skills/design/ui-ux-pro-max/scripts/search.py" "compact label numeric value hierarchy" --domain typography -n 5
~~~

~~~text
## UI Pro Max Search Results
**Domain:** typography | **Query:** compact label numeric value hierarchy
**Source:** typography.csv | **Found:** 0 results

No matches. This is not a match with an empty value -- the query did not hit the database. Retry with broader/different keywords before falling back to general defaults, and say explicitly that no database match was found if you do fall back.
EXIT_CODE=0
~~~

### 04-focus

~~~powershell
& "E:/Hermes/core/hermes-agent/venv/Scripts/python.exe" "E:/Hermes/core/profiles/priestess/skills/design/ui-ux-pro-max/scripts/search.py" "focus not obscured" --domain ux -n 5
~~~

~~~text
## UI Pro Max Search Results
**Domain:** ux | **Query:** focus not obscured
**Source:** ux-guidelines.csv | **Found:** 5 results

### Result 1
- **Category:** Accessibility
- **Issue:** Focus Not Obscured (Enhanced)
- **Platform:** Web
- **Description:** WCAG 2.2 AAA requires keyboard focus to remain fully visible
- **Do:** Keep the entire focused component unobscured by author-created content
- **Don't:** Present this enhanced AAA criterion as an AA requirement or allow persistent UI to hide any part of focus
- **Code Example Good:** close persistent overlay before focus moves behind it
- **Code Example Bad:** sticky footer covers half the focused button
- **Severity:** Medium

### Result 2
- **Category:** Accessibility
- **Issue:** Focus Not Obscured (Minimum)
- **Platform:** Web
- **Description:** WCAG 2.2 AA requires keyboard focus to remain at least partially visible
- **Do:** Offset sticky UI with scroll-padding and dismiss or move persistent overlays
- **Don't:** Let headers footers banners or chat widgets fully cover focus
- **Code Example Good:** scroll-padding-top: var(--header-height)
- **Code Example Bad:** fixed overlay covers :focus
- **Severity:** High

### Result 3
- **Category:** Accessibility
- **Issue:** Focus Appearance
- **Platform:** Web
- **Description:** WCAG 2.2 AAA defines minimum area and contrast for focus indicators
- **Do:** Use an indicator at least as large as a 2 CSS px perimeter with 3:1 state contrast
- **Don't:** Present this enhanced AAA criterion as an AA requirement or use a thin low-contrast outline
- **Code Example Good:** outline: 2px solid currentColor; outline-offset: 2px
- **Code Example Bad:** box-shadow: 0 0 1px low-contrast
- **Severity:** Medium

### Result 4
- **Category:** Interaction
- **Issue:** Focus States
- **Platform:** All
- **Description:** Keyboard focus, including controls inside a modal, needs a visible indicator
- **Do:** Use a visible focus ring on every interactive control, including modal controls
- **Don't:** Remove focus outline without replacement
- **Code Example Good:** focus:ring-2 focus:ring-blue-500
- **Code Example Bad:** outline-none without alternative
- **Severity:** High

### Result 5
- **Category:** Navigation
- **Issue:** Sticky Navigation
- **Platform:** Web
- **Description:** Fixed nav should not obscure content
- **Do:** Add padding-top to body equal to nav height
- **Don't:** Let nav overlap first section content
- **Code Example Good:** pt-20 (if nav is h-20)
- **Code Example Bad:** No padding compensation
- **Severity:** Medium

EXIT_CODE=0
~~~

### 05-wpf-slider

~~~powershell
& "E:/Hermes/core/hermes-agent/venv/Scripts/python.exe" "E:/Hermes/core/profiles/priestess/skills/design/ui-ux-pro-max/scripts/search.py" "slider" --stack wpf -n 5
~~~

~~~text
## UI Pro Max Stack Guidelines
**Stack:** wpf | **Query:** slider
**Source:** stacks/wpf.csv | **Found:** 0 results

No matches. This is not a match with an empty value -- the query did not hit the database. Retry with broader/different keywords before falling back to general defaults, and say explicitly that no database match was found if you do fall back.
EXIT_CODE=0
~~~

### 06-typography-retry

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

### 07-wpf-slider-retry

~~~powershell
& "E:/Hermes/core/hermes-agent/venv/Scripts/python.exe" "E:/Hermes/core/profiles/priestess/skills/design/ui-ux-pro-max/scripts/search.py" "keyboard focus" --stack wpf -n 5
~~~

~~~text
## UI Pro Max Stack Guidelines
**Stack:** wpf | **Query:** keyboard focus
**Source:** stacks/wpf.csv | **Found:** 3 results

### Result 1
- **Category:** Accessibility
- **Guideline:** Support keyboard navigation
- **Description:** All functionality reachable via keyboard
- **Do:** Tab order and KeyboardNavigation properties
- **Don't:** Mouse-only interactions
- **Code Good:** <StackPanel KeyboardNavigation.TabNavigation="Cycle">
- **Code Bad:** Click handlers with no keyboard equivalent
- **Severity:** High
- **Docs URL:** https://learn.microsoft.com/en-us/dotnet/desktop/wpf/advanced/focus-overview
- **Applies To:** wpf current
- **Status:** active
- **Verified At:** 2026-08-13

### Result 2
- **Category:** Architecture
- **Guideline:** Keep code-behind minimal
- **Description:** Code-behind should only contain view-specific logic
- **Do:** View logic like focus management and animations in code-behind
- **Don't:** Business logic and data access in code-behind
- **Code Good:** Loaded handler that sets initial focus
- **Code Bad:** Loaded handler that calls database and populates grid
- **Severity:** Medium
- **Docs URL:** https://learn.microsoft.com/en-us/dotnet/desktop/wpf/xaml/
- **Applies To:** wpf current
- **Status:** active
- **Verified At:** 2026-08-13

### Result 3
- **Category:** Commands
- **Guideline:** Use InputBindings for keyboard shortcuts
- **Description:** Bind keyboard gestures to commands without manual key handling
- **Do:** KeyBinding inside Window.InputBindings
- **Don't:** Custom key handling in PreviewKeyDown
- **Code Good:** <Window.InputBindings><KeyBinding Key="S" Modifiers="Ctrl" Command="{Binding SaveCommand}"/></Window.InputBindings>
- **Code Bad:** PreviewKeyDown handler checking for Ctrl+S
- **Severity:** Medium
- **Docs URL:** https://learn.microsoft.com/en-us/dotnet/desktop/wpf/advanced/commanding-overview
- **Applies To:** wpf current
- **Status:** active
- **Verified At:** 2026-08-13

EXIT_CODE=0
~~~

### 08-color-retry

~~~powershell
& "E:/Hermes/core/hermes-agent/venv/Scripts/python.exe" "E:/Hermes/core/profiles/priestess/skills/design/ui-ux-pro-max/scripts/search.py" "desktop utility" --domain color -n 5
~~~

~~~text
## UI Pro Max Search Results
**Domain:** color | **Query:** desktop utility
**Source:** colors.csv | **Found:** 0 results

No matches. This is not a match with an empty value -- the query did not hit the database. Retry with broader/different keywords before falling back to general defaults, and say explicitly that no database match was found if you do fall back.
**Closest known terms:** fertility
EXIT_CODE=0
~~~

### 09-ux-readability

~~~powershell
& "E:/Hermes/core/hermes-agent/venv/Scripts/python.exe" "E:/Hermes/core/profiles/priestess/skills/design/ui-ux-pro-max/scripts/search.py" "text readability line height" --domain ux -n 5
~~~

~~~text
## UI Pro Max Search Results
**Domain:** ux | **Query:** text readability line height
**Source:** ux-guidelines.csv | **Found:** 5 results

### Result 1
- **Category:** Typography
- **Issue:** Line Height
- **Platform:** All
- **Description:** Adequate line height improves readability
- **Do:** Use 1.5-1.75 for body text
- **Don't:** Cramped or excessive line height
- **Code Example Good:** leading-relaxed (1.625)
- **Code Example Bad:** leading-none (1)
- **Severity:** Medium

### Result 2
- **Category:** Typography
- **Issue:** Contrast Readability
- **Platform:** All
- **Description:** Body text needs good contrast
- **Do:** Use darker text on light backgrounds
- **Don't:** Gray text on gray background
- **Code Example Good:** text-gray-900 on white
- **Code Example Bad:** text-gray-400 on gray-100
- **Severity:** High

### Result 3
- **Category:** Typography
- **Issue:** Heading Line Balance
- **Platform:** Web
- **Description:** Short multi-line headings may use balanced wrapping as a progressive visual heuristic
- **Do:** Bound the measure and test natural-wrap fallback across widths fonts and locales
- **Don't:** Promise an exact final line or insert blanket nonbreaking spaces or hardcoded br tags
- **Code Example Good:** .hero-title { max-inline-size: 20ch; text-wrap: balance; }
- **Code Example Bad:** Heading copy rewritten with forced last-line breaks
- **Severity:** Medium

### Result 4
- **Category:** Content
- **Issue:** Number Formatting
- **Platform:** All
- **Description:** Format large numbers for readability
- **Do:** Use thousand separators or abbreviations
- **Don't:** Long unformatted numbers
- **Code Example Good:** 1.2K or 1,234
- **Code Example Bad:** 1234567
- **Severity:** Low

### Result 5
- **Category:** Accessibility
- **Issue:** Alt Text
- **Platform:** All
- **Description:** Images need text alternatives
- **Do:** Descriptive alt text for meaningful images
- **Don't:** Empty or missing alt attributes
- **Code Example Good:** alt='Dog playing in park'
- **Code Example Bad:** alt='' for content images
- **Severity:** High

EXIT_CODE=0
~~~

### 10-ux-grouping

~~~powershell
& "E:/Hermes/core/hermes-agent/venv/Scripts/python.exe" "E:/Hermes/core/profiles/priestess/skills/design/ui-ux-pro-max/scripts/search.py" "group related controls" --domain ux -n 5
~~~

~~~text
## UI Pro Max Search Results
**Domain:** ux | **Query:** group related controls
**Source:** ux-guidelines.csv | **Found:** 2 results

### Result 1
- **Category:** Animation
- **Issue:** Auto-Rotating Content Controls
- **Platform:** All
- **Description:** Auto-rotating content needs user control
- **Do:** Provide previous next and play/pause; stop on focus or hover and when reduced motion is requested
- **Don't:** Auto-advance slides without a stop control
- **Code Example Good:** button aria-label="Pause carousel"
- **Code Example Bad:** timer-only carousel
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

EXIT_CODE=0
~~~

### 11-ux-grouping-retry

~~~powershell
& "E:/Hermes/core/hermes-agent/venv/Scripts/python.exe" "E:/Hermes/core/profiles/priestess/skills/design/ui-ux-pro-max/scripts/search.py" "proximity" --domain ux -n 5
~~~

~~~text
## UI Pro Max Search Results
**Domain:** ux | **Query:** proximity
**Source:** ux-guidelines.csv | **Found:** 0 results

No matches. This is not a match with an empty value -- the query did not hit the database. Retry with broader/different keywords before falling back to general defaults, and say explicitly that no database match was found if you do fall back.
EXIT_CODE=0
~~~

## 实际改动与令牌变更表

只修改 `DisplaysPage.cs` 和 `Theme.cs`，另追加本报告。Theme 只新增以下四个角色，不更改既有令牌的值或语义。表中旧值是 UI08 调用点的实际值；新增令牌在 UI08 本身不存在。

| 新令牌名称 | UI08 旧值 | UI09 新值 | 用途 |
| --- | --- | --- | --- |
| DisplaysProMonitorMetaFontSize | 11 DIP（局部字面值） | 12 DIP | 设备来源说明更易辨认 |
| DisplaysProMonitorNameLineHeight | Auto | 18 DIP | 设备名显式行框；字体仍为原 14 DIP/SemiBold |
| DisplaysProMonitorMetaLineHeight | Auto | 16 DIP | 来源说明显式行框；与设备名合计保持原 34 DIP 身份带 |
| DisplaysProControlLabelFontSize | 12 DIP（局部字面值） | 13 DIP | 主要亮度标签，明确与 16 DIP 数值的层级 |

亮度标签颜色绑定从既有 `MutedBrush()` 改成既有 `TextBrush()`；没有新增颜色或改变画笔定义。对比度标签继续用原 12 DIP/Muted。两段身份文字使用 WPF 已有的 BlockLineHeight 属性，以 C# 构造器赋值，不新增自定义依赖属性。

与 UI08 相比：变化集中在来源说明、亮度标签的大小及亮度标签对比度。沿用 UI08 的平面结构、28/24 页边距、无左缩进身份栏、14 DIP 设备名、16 DIP 数值、60 DIP 预设按钮上限、74/30/*/30/68 控件列宽。未调整文案、TabIndex、自动化属性、事件、调度与硬件调用；未新增或修改动画。

## 截图证据

以下为 WPF 静态渲染，不是概念图。主对照均为简体中文、ready、100%、820×560，同尺寸同 DPI；暗色另外保存成一对。

| 主题 | UI08 基线 | UI09 |
| --- | --- | --- |
| 亮色 | runtime/diagnostics/ui09/before.png | runtime/diagnostics/ui09/after.png |
| 暗色 | runtime/diagnostics/ui09/before-dark.png | runtime/diagnostics/ui09/after-dark.png |

矩阵目录为 `runtime/diagnostics/ui09/before-static/` 与 `runtime/diagnostics/ui09/after-static/`；均包含全部主题、语言、DPI、状态及其他表面的 344 张图，但 before 是历史留存，未通过本次同环境复核。证据目录由仓库既有忽略规则排除，未改 `.gitignore`；路径及校验信息记录在本报告，截图保留在工作区供审阅。

## 停止原因与验收状态（未完成，未提交）

UI09 当前代码已构建通过，相关 runtime 门禁和静态矩阵首次执行均通过。随后与 UI08 留存矩阵做字节比较时，全部 344 张出现差异，包含未修改表面的 212 张。这不足以证明本轮影响其他表面，也不足以证明只是环境变化，故暂停 UI 编辑，尝试在当前环境渲染原提交的 UI08 基线。

基线通过 `git show HEAD:<path>` 导出 UI08 的 29 个生产源文件、原构建脚本及三个既有图标到忽略目录 `runtime/diagnostics/ui09/ui08-source/`；没有切换或覆盖工作区源码。基线构建退出 0，原 `verify-static-ui-render.ps1` 使用其已有的 `LUMADECK_VERIFY_EXE` 入口读取该可执行文件。该次渲染在 **flyout-commands-en-light-200** 的前台焦点保持审计失败，退出 1。此处是未修改的托盘表面，且运行的是 UI08 基线；不属于本轮显示页代码，也不是任务书第 3 条允许记录后继续的 Colors=1/退出 18 情形。失败原因尚未确定。

因此严格执行任务书“出现第三条与本轮无关的失败，停下写报告，不要顺手修”：停止后续测试与提交，不改托盘、外壳或验证脚本，不把这次失败改写成 PASS。没有重试该焦点门禁以获取一次绿灯。`runtime/diagnostics/static-matrix/` 当前是这次失败留下的部分基线，**不是** UI09 已通过的完整矩阵；本轮完整矩阵已提前保存到 after-static。

准备基线时还曾因辅助脚本误要求至少 30 个源文件而中断，随后对不存在的基线可执行文件启动脚本，得到“must be built before static rendering”的准备错误；确认实际清单为 29 个后修正辅助准备并构建成功。未改生产构建脚本或门禁。这一准备错误与后续真实焦点失败分别记录，不将准备错误归为产品回归。

| 任务验收项 | 本轮状态 |
| --- | --- |
| 0：离线搜索五项、无命中重试、完整原始输出 | 已完成；另附相关可读性查询和不相关结果的明确排除 |
| 1：停止运行实例后 cmd /c build-exe.cmd | PASS，退出 0 |
| 2：静态矩阵及可靠的同环境亮暗前后对照 | UI09 矩阵 PASS 344；UI08 同环境基线失败，对照验收未完成 |
| 3：交互视觉回归/已知 Colors=1 例外 | 本轮尚未执行；不引用 UI08 的旧失败冒充本轮输出 |
| 4：verify-release.ps1 全量门禁 | 未执行；因无关失败按任务书停止，不声称通过 |
| 5：令牌表、采纳/排除、UI08 差异 | 已记录；图片比较的局限已注明 |
| 6：单个指定信息的 commit | 未提交；没有 commit hash |

## 验收命令与原始输出

脚本使用进程级 `-ExecutionPolicy Bypass` 以适配本机脚本策略，没有修改系统策略或验证脚本。以下日志末尾的 EXIT_CODE 由捕获器附加；构建本身成功时无标准输出。

### 产品构建

~~~powershell
Get-Process LumaDeck -ErrorAction SilentlyContinue | Stop-Process
cmd /c build-exe.cmd
~~~

~~~text
EXIT_CODE=0
~~~

### 显示页与外壳 runtime 相关门禁

~~~powershell
powershell -ExecutionPolicy Bypass -File .\verify-product-shell-runtime.ps1
~~~

~~~text
METRIC window-chrome dwm=4 created=2 set=3 deleted=1
METRIC corner-pixels light/fallback=#FFF3F5F7 light/dwm=no-gdi-region dark/fallback=#FF181A1D dark/dwm=no-gdi-region mutation=REJECTED
METRIC flyout-placement routes=7 integration=7 first-turn=1 unchanged=0 pixel-dedupe=1 cleanup=1
METRIC advanced-native vcp-calls=2 capability-calls=1 destroy-calls=1 exception-destroy-calls=1
METRIC ordinal-write successful-writes=3 success-destroys=3 exception-destroys=1 legacy-single-writes=1 legacy-multi-writes=0
METRIC advanced-cache reads=3 transient-failure-reads=2 invalidated-inflight-reads=2 bounded-reads=3 bounded-max-active=2
METRIC wpf-first-frame-warmup-ms=1
METRIC shell-first-frame-ms=94
METRIC shell-first-frame-blank-percent=0.00
METRIC shell-first-frame-phases constructed=57 layout=63 measure=60 arrange=63 checkpoint=68 rendered=94
METRIC monitor-row-heights-100% ready=203 loading=203
METRIC monitor-row-heights-125% ready=253.75 loading=253.75
METRIC monitor-row-heights-150% ready=304.5 loading=304.5
METRIC monitor-row-heights-200% ready=406 loading=406
METRIC advanced-disclosure native-reads=2
METRIC pending interval-ms=250 observed-ms=279
PASS product shell navigation and DisplaysPage runtime equivalence.
EXIT_CODE=0
~~~

### UI09 静态完整矩阵

~~~powershell
powershell -STA -ExecutionPolicy Bypass -File .\verify-static-ui-render.ps1
~~~

~~~text
PASS static production-control matrix rendered 344 cases (15251770 bytes; manifest 65B3A634C3A6193B6E9FC1AE4861D57E6F939787056666696FC896A790896582) to C:\Users\12547\Desktop\LumaDeck\runtime\diagnostics\static-matrix without entering the visible virtual desktop, changing foreground focus, injecting input, or reading monitor hardware.
METRIC static-flyout-corners samples=16 production-contract=required first=flyout-normal-en-light-100=#FFF9FAFB,#FFF9FAFB,#FFF9FAFB,#FFF9FAFB
EXIT_CODE=0
~~~

### UI08 基线构建与失败的同环境渲染

~~~powershell
& .\runtime\diagnostics\ui09\ui08-source\build-exe.cmd
~~~

~~~text
EXIT_CODE=0
~~~

~~~powershell
$env:LUMADECK_VERIFY_EXE = Join-Path $PWD 'runtime/diagnostics/ui09/ui08-source/LumaDeck.exe'
powershell -STA -ExecutionPolicy Bypass -File .\verify-static-ui-render.ps1
~~~

~~~text
flyout-commands-en-light-200 did not preserve the inline-command focus audit through capture.
At C:\Users\12547\Desktop\LumaDeck\verify-static-ui-render.ps1:1846 char:9
+         throw "$Name did not preserve the inline-command focus audit  ...
+         ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    + CategoryInfo          : OperationStopped: (flyout-commands...hrough capture.:String) [], RuntimeException
    + FullyQualifiedErrorId : flyout-commands-en-light-200 did not preserve the inline-command focus audit through cap 
   ture.
 
EXIT_CODE=1
~~~

## 遗留与风险

- 未完成 UI08 同环境基线，无法排除当前截图环境差异；未修改表面的历史图哈希变化不应解释成代码回归，也不能忽略后宣称无变化。
- 后续全量门禁、交互视觉回归及独立完整 finish review 未完成；当前差异保留在工作区，不能视为可交付版本。
- 数据库字体、营销结构和 XAML 建议未采纳；没有新增第三方依赖。全局 PRODUCT/DESIGN/sidecar 未更改，context 的 windows 识别漂移仅记录。
- 无 commit；没有暂存其他任务的 `docs/project-completeness/R05-install-lifecycle.md`。

## 独立审查（不构成交付通过）

impeccable finish reviewer 独立查看了 10 张要求的 after 截图、两份代码差异、设计约束和本地查询证据，在这些有限范围内未发现实质问题。由于刷新 UI08 基线失败，完整前后审查未完成；其返回如下。没有进入交付后的 documenter 阶段。

~~~text
disposition: recapture

## recapture

Fresh UI08 baseline evidence is incomplete: the existing static gate stopped at `flyout-commands-en-light-200` with an inline-command focus audit failure, exit 1. The refreshed required before captures were not accepted or inspected following the stop instruction.

Partial scope reviewed: all 10 required after captures, the final `DisplaysPage.cs`/`Theme.cs` diff, design authorities, craft floor, and local search evidence. No material finding identified within that scope.

Full ship review remains blocked by the incomplete fresh baseline. The authorized PrintWindow `Colors=1` exception does not cover this failure. No edits, tests, or delegation performed.
~~~

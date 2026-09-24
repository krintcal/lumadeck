---
name: LumaDeck
description: A quiet, native Windows instrument panel for immediate display control.
colors:
  accent-system: "#0067C0"
  accent-system-dark: "#0078D4"
  light-canvas: "#F4F6F7"
  light-surface: "#FAFBFC"
  light-control: "#FFFFFF"
  light-border: "#DDE2E5"
  light-ink: "#171A1C"
  light-muted: "#50575D"
  light-subtle: "#747C83"
  dark-canvas: "#171A1C"
  dark-surface: "#1E2225"
  dark-control: "#252A2E"
  dark-border: "#3B4348"
  dark-ink: "#F7F9FA"
  dark-muted: "#B8C0C5"
  dark-subtle: "#7E878D"
  error: "#C42B1C"
  light-error-text: "#C42B1C"
  dark-error-text: "#FF99A4"
typography:
  display:
    fontFamily: "Segoe UI Variable Text, Microsoft YaHei UI, HarmonyOS Sans SC, MiSans, Segoe UI, sans-serif"
    fontSize: "22px"
    fontWeight: 600
    letterSpacing: "normal"
  headline:
    fontFamily: "Segoe UI Variable Text, Microsoft YaHei UI, HarmonyOS Sans SC, MiSans, Segoe UI, sans-serif"
    fontSize: "18px"
    fontWeight: 600
    letterSpacing: "normal"
  title:
    fontFamily: "Segoe UI Variable Text, Microsoft YaHei UI, HarmonyOS Sans SC, MiSans, Segoe UI, sans-serif"
    fontSize: "13px"
    fontWeight: 600
    letterSpacing: "normal"
  body:
    fontFamily: "Segoe UI Variable Text, Microsoft YaHei UI, HarmonyOS Sans SC, MiSans, Segoe UI, sans-serif"
    fontSize: "13px"
    fontWeight: 400
    letterSpacing: "normal"
  caption:
    fontFamily: "Segoe UI Variable Text, Microsoft YaHei UI, HarmonyOS Sans SC, MiSans, Segoe UI, sans-serif"
    fontSize: "12px"
    fontWeight: 400
    letterSpacing: "normal"
  label:
    fontFamily: "Segoe UI Variable Text, Microsoft YaHei UI, HarmonyOS Sans SC, MiSans, Segoe UI, sans-serif"
    fontSize: "13px"
    fontWeight: 500
    letterSpacing: "normal"
rounded:
  control: "6px"
  container: "8px"
  window: "12px"
  compact-indicator: "4px"
  pill: "999px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "12px"
  lg: "16px"
  xl: "20px"
  xxl: "24px"
components:
  button-primary:
    backgroundColor: "{colors.accent-system}"
    textColor: "{colors.dark-ink}"
    typography: "{typography.label}"
    rounded: "{rounded.control}"
    padding: "0 16px"
    height: "34px"
  button-secondary:
    backgroundColor: "{colors.light-control}"
    textColor: "{colors.light-ink}"
    typography: "{typography.label}"
    rounded: "{rounded.control}"
    padding: "0 14px"
    height: "34px"
  button-icon:
    backgroundColor: "{colors.light-control}"
    textColor: "{colors.light-muted}"
    rounded: "{rounded.control}"
    size: "34px"
  input-numeric:
    backgroundColor: "{colors.light-control}"
    textColor: "{colors.light-ink}"
    fontSize: "12px"
    fontWeight: 600
    rounded: "{rounded.control}"
    width: "54px"
    height: "28px"
  monitor-row:
    backgroundColor: "{colors.light-control}"
    textColor: "{colors.light-ink}"
    rounded: "{rounded.container}"
    padding: "12px"
---

# Design System: LumaDeck

## Overview

**Creative North Star: "Luma Precision, the Quiet Optical Instrument"**

LumaDeck should feel like a small, dependable optical instrument: present when needed, visually quiet at rest, and exact under the pointer or keyboard. Its hierarchy follows Windows 11 Quick Settings, while its monitor-first efficiency takes a behavioral cue from Twinkle Tray. Porcelain light surfaces and graphite dark surfaces receive a subtle tint from the calibrated Windows accent, producing identity without a decorative brand skin.

The production contract is 12/8/6 geometry with 120/140/80/60 motion: top-level windows, repeated surfaces, controls, flyout/page/hover/press. The flyout uses no scale.

TasteSkill dials: `DESIGN_VARIANCE 5`, `MOTION_INTENSITY 4`, `VISUAL_DENSITY 7`.

This is a product surface, so familiarity is a feature. Brightness is always the first task. Contrast, input source, diagnostics, and unavailable-device details must remain subordinate through progressive disclosure. The system explicitly rejects feature-stuffed monitor managers, card-heavy SaaS dashboards, and RGB gaming control centers.

**Key Characteristics:**
- Native Windows typography and system-theme behavior.
- One obvious brightness control per adjustable display.
- Soft, tonal separation with borders before shadows.
- Immediate local feedback with calm pending and error states.
- Compact structure with enough spacing to remain touch and keyboard friendly.
- One dependency-free Fluent glyph vocabulary and a multi-resolution monitor-light tray mark.

## Colors

The palette is a restrained Windows neutral system with one dynamic accent. The frontmatter values define the fallback accent and exact light/dark neutral roles. Slider state follows the Windows personalization color; command surfaces calibrate near-black or low-contrast accents to a legible Windows blue while preserving the system color for non-text indicators.

### Primary
- **System Focus Blue** (`accent-system`, `accent-system-dark`): slider progress, focus indication, selected state, and the single primary action. It is functional, never decorative.

### Neutral
- **Quiet Canvas** (`light-canvas`, `dark-canvas`): window background and unused workspace.
- **Instrument Surface** (`light-surface`, `dark-surface`): toolbars, flyout shells, and grouped settings bands.
- **Control Face** (`light-control`, `dark-control`): inputs, buttons, and the active monitor control surface.
- **Hairline Boundary** (`light-border`, `dark-border`): one-pixel separation where tonal contrast alone is insufficient.
- **Primary Ink** (`light-ink`, `dark-ink`): titles, values, and actionable labels.
- **Supporting Ink** (`light-muted`, `dark-muted`): metadata and helper text that still requires normal readability.
- **Subtle Ink** (`light-subtle`, `dark-subtle`): disabled or tertiary metadata only, never explanatory body copy.
- **Direct Error Red** (`error`): destructive close-hover fill, unchanged at #C42B1C.
- **Error Ink** (`light-error-text`, `dark-error-text`): theme-specific failure text, danger command labels, and their error borders via `ErrorBrush()`. High contrast uses system window text. Pair errors with text or an icon; color alone is forbidden.

### Named Rules

**The One Accent Rule.** The Windows accent is reserved for current value, focus, selection, and the primary command. It must not tint inactive cards or decorate headings.

**The Theme Pair Rule.** Every foreground, border, and surface decision must have an explicit light and dark role. Opacity-only guessing is prohibited.

**The Optical Tint Rule.** Neutral surfaces may receive only a 1-5% mix of the calibrated Windows accent. This creates cohesion without turning inactive regions into colored decoration.

## Motion

Motion communicates state and never delays brightness input. The flyout enters over 120ms with opacity, a 4 DIP vertical correction, and no scale. Page navigation uses a 140ms opacity transition with at most a 2 DIP vertical correction. Buttons use a 60ms press and an 80ms hover fill. Status feedback appears over 120ms. Continuous slider movement remains zero-duration and local-first.

Every hover-capable role, including primary, secondary, caption-close, tray-overflow, tray-settings, and tray-close, uses the shared 80ms fill transition. Press feedback remains a separate 60ms motion and never replaces the hover role.

All motion follows the shared MotionPolicy gate described below; disabled paths apply their final state immediately.

## 动效契约

`UiMotion.cs` 的 `MotionPolicy` 是唯一时长来源；保持 C# 5 / .NET Framework 4.0 的 WPF 实现。

| 角色 | 时长 | 属性与边界 |
|---|---|---|
| ContinuousInput | 0 ms | 连续亮度输入立即反馈，不增加硬件调用或等待。 |
| Press | 60 ms | 按下透明度 0.82，释放 1；禁用动效时保持 1。 |
| Hover | 80 ms | 保留 ColorAnimation 填充过渡。 |
| Status | 120 ms | 状态透明度 0.35 → 1。 |
| Flyout | 120 ms | 透明度与最多 4 DIP 的 RenderTransform 平移；Window 参数只淡入，无缩放。 |
| Page | 140 ms | 透明度与 2 DIP 的 RenderTransform 平移。 |
| SuccessHold | 1200 ms | 成功信息展示时长，不是转场档位；保留 OpticalSignal 计时器。 |

`TransitionMilliseconds` 是 Page 的既有别名；OpticalSignal 仍用它作为 pending 展示计时，不在本轮改变状态机时序。所有过渡使用 QuinticEase / EaseOut，不增加回弹、弹性或新档位。

允许 opacity、translate、scale、颜色/背景、阴影/模糊；允许属性不代表应新增效果。禁止动画化 Width、Height、Margin、Padding 以及位置重排；平移仅指 RenderTransform，不改变布局。

判定链：应用 EnableMotion（空 settings 默认开启）且 SystemParameters.ClientAreaAnimation 且 SystemParameters.MenuAnimation 且非 SystemParameters.HighContrast。任一动画开关关闭或高对比开启，全部上述过渡禁用，直接设置终态；成功展示计时仍保留。Theme 监听三个系统属性，刷新 MotionPolicy 后发出 ThemeChanged。恢复系统动画仍受用户 EnableMotion 限制。

执行边界：UiMotion 的悬停/页面/弹窗适配器及 WpfOpacityMotionAdapter 执行动画；Theme 保留按压事件、弱引用控件登记和 RevealStatus 入口，委托透明度执行。禁用时清除透明度动画时钟，按压/状态透明度回到 1，页面/弹窗同时恢复 Transform.Identity；正在运行的透明度过渡通过弱引用登记在 ThemeChanged 分发前结束。悬停沿用主题事件的代次失效机制，直接替换目标画笔。OpticalSignal 的状态机、计时器与生命周期不迁移，避免改变 pending/成功信息的语义。

## Iconography

`AppGlyphs` owns all interface glyph names, sizing, and the Segoe Fluent Icons with Segoe MDL2 fallback. Settings, refresh, close, minimize, maximize, logs, display, and disclosure icons must use this shared API instead of hard-coded glyph literals.

The application and tray mark is a compact monitor silhouette containing a light arc and center point. Explicit 16, 20, 24, 32, 48, 64, 128, and 256px frames preserve clarity instead of relying on automatic downscaling.

## Typography

**Display Font:** Segoe UI Variable Text with Microsoft YaHei UI and the existing Chinese system fallbacks.

**Body Font:** The same system family.

**Character:** Familiar, compact, and highly legible. One family keeps the application native and prevents decorative typography from competing with values and controls.

### Hierarchy

Sizes are WPF DIPs (the metadata uses px notation), not physical pixels. Theme.cs defines each role as `<Role>FontSize` and `<Role>FontWeight`. The three compact text tiers are caption 12, body/action/title 13, and prominent value 18; page titles remain 22. This is not a claim that every existing surface uses only three sizes.

| Metadata | Theme role | Size / weight | Purpose and current source |
|---|---|---|---|
| display | PageTitle | 22 / SemiBold (600) | Full-panel title: DisplaysPage, SettingsPage, AboutPage, QuickBrightnessPage. |
| headline | BrightnessValue | 18 / SemiBold (600) | TrayFlyoutRows brightness input. No current page headline uses 18; this legacy metadata key names the prominent value. |
| title | SectionTitleCompact | 13 / SemiBold (600) | DisplaysPage monitor name and Theme.BuildSectionTitle; compact identity/group headings. |
| label | ActionLabel | 13 / Medium (500) | Theme.Btn default command label; callers may retain explicit overrides. |
| body | Body | 13 / Normal (400) | SettingsPage introductory explanation and Theme.BuildHelperText; sustained explanatory copy with wrapping. |
| caption | Caption | 12 / Normal (400) | DisplaysPage compact page context and Theme.BuildInlineStatus; short context, status, or supporting metadata. |

R04 binds only Theme.Btn to the named role. Other locations above demonstrate existing equivalent values, not migrated token references. Body versus caption depends on reading purpose and density, not sentence punctuation: some existing AboutPage prose remains 12. Do not enlarge monitor names to 18 or normalize page literals in this round. Existing 11 DIP metadata, 15 DIP dialog headings, and explicit caller overrides remain outside this contract migration. The numeric-input preview represents DisplaysPage valueInput (12/SemiBold), an existing override rather than ActionLabel; the tray uses BrightnessValue instead.

Font family and normal tracking continue to inherit from the existing window font stack. Line height stays WPF automatic unless a caller specifies it; BuildHelperText explicitly uses 17 DIP for 13 DIP text. The old ratio metadata was not an implemented global line-height contract. Keep prose approximately under 65 characters per line where the surface permits, while respecting existing compact layouts and wrapping; no new measure, line-height, or font asset is applied here.

### Named Rules

**The Value Leads Rule.** Numeric values and monitor names receive weight before descriptive copy. Do not use oversized headings to manufacture hierarchy inside a utility window.

**The Native Type Rule.** UI labels, values, buttons, and settings always use the system family with normal letter spacing. Display fonts, wide tracking, and all-caps section labels are prohibited.

## Elevation

LumaDeck is flat by default and layered by tone. Standard monitor rows, settings groups, inputs, and buttons use surface contrast plus a one-pixel boundary; they do not cast shadows. A shadow is reserved for the tray flyout because it physically floats above unrelated desktop content. Hover feedback changes fill or border state instead of lifting components.

### Shadow Vocabulary
- **Desktop Flyout** (`0 4px 22px rgba(0,0,0,0.16)` light; `0 4px 22px rgba(0,0,0,0.28)` dark): the outer tray flyout only.

### Named Rules

**The Flat Instrument Rule.** If a component remains inside a window during normal use, it is flat. If every monitor row appears to float, the hierarchy has failed.

**The Border-or-Shadow Rule.** Never combine a visible card border with a broad decorative shadow. Choose tonal separation and a hairline border for in-window content.

## Components

Components are softly native rather than aggressively dense: familiar Windows proportions, consistent 6px control corners, visible focus, and immediate state feedback.

### Buttons
- **Shape:** soft Fluent controls (`control`, 6px), normally 34px high. The 16px checkbox indicator is the only 4px semantic exception so it remains recognizable as a checkbox.
- **Primary:** system accent with white text and medium-weight label; one primary action per surface.
- **Hover / Focus:** hover uses a calibrated tonal shift; keyboard focus uses a clearly visible two-pixel system-accent outline; active state reduces opacity briefly without bounce or movement.
- **Secondary / Ghost:** neutral control face with a one-pixel boundary. Icon-only commands use familiar Segoe MDL2 glyphs, a stable 34px square, and a tooltip.

### Chips
- **Style:** pills remain reserved for true read-only status chips such as controllable or unavailable device states. They use a neutral surface and one-pixel border.
- **State:** selected settings or commands must not masquerade as chips. A chip never replaces a button.

### Cards / Containers
- **Corner Style:** restrained repeated containers use `container` (8px); top-level application and flyout surfaces use `window` (12px).
- **Background:** control face over the canvas or surface layer.
- **Shadow Strategy:** none inside windows; refer to Elevation for the tray flyout exception.
- **Border:** one-pixel hairline only when adjacent tones do not separate the group.
- **Internal Padding:** 12px for compact monitor controls, 16px for settings sections, 20-24px only for large empty states.

Use containers for a real repeated entity or bounded control group. Do not place settings sections inside a sequence of equal visual cards when headings and spacing can provide the hierarchy.

### Inputs / Fields
- **Style:** 28-30px high, control-face background, one-pixel boundary, centered numeric text for brightness and contrast.
- **Focus:** two-pixel system-accent indication with select-all behavior for direct numeric editing.
- **Error / Disabled:** errors remain inline beside the affected control with a readable message; disabled state lowers emphasis but preserves label legibility.

### Navigation
- The tray icon is the primary entry point. Left click opens quick brightness; right click opens the same flyout with two compact command rows. Commands expand above the brightness controls so their bottom-anchored screen position remains stable. All command invocation is routed through `AppCommands`.
- `ProductShellWindow` owns Displays, brightness presets, Settings, and About. The primary rail exposes only Displays, Settings, and About; Settings contains the current preset summary and entry to the preset editor.
- Quick controls contain monitor adjustment only. Settings contain persistent behavior only. Diagnostics remain secondary and never compete with brightness.
- Double-click-only navigation and duplicate commands for the same destination are prohibited.

### Monitor Control Row

Each adjustable display receives one stable row: friendly monitor identity and useful source state first, then a synchronized numeric field, click/drag/keyboard slider, and one-point decrement/increment controls. Raw DDC/CI and MCCS capability strings never appear on the primary surface. Four user-defined presets are separate equal-width 6px actions with visible gaps. The row must remain mounted while values refresh. Pending device work is visible but must not block local pointer or keyboard response. Contrast and input-source controls belong behind a secondary disclosure unless the user is already in the full panel.

## Do's and Don'ts

### Do:
- **Do** follow the Windows light/dark theme and calibrated system accent.
- **Do** keep brightness as the first and most visually prominent control for every adjustable display.
- **Do** preserve focus, pointer capture, numeric input, and row identity during hardware refresh.
- **Do** use the 4/8/12/16/20/24px spacing scale with 6px controls and 8px containers and windows consistently.
- **Do** show pending, unavailable, and error states next to the affected monitor without interrupting modal dialogs.
- **Do** support Windows scaling, keyboard navigation, visible focus, high contrast, and reduced animation.

### Don't:
- **Don't** resemble a feature-stuffed monitor manager: remove configuration concepts that do not help the current task.
- **Don't** build a card-heavy SaaS dashboard: equal cards, nested cards, large empty canvases, and marketing-style headings are prohibited.
- **Don't** resemble an RGB gaming control center: no neon glow, saturated inactive states, gradient decoration, or theatrical motion.
- **Don't** mix arbitrary square and rounded chrome. Controls and menus use 6px, repeated containers use 8px, and top-level windows use 12px; only checkbox indicators use 4px and circular slider geometry or true read-only status chips use fully rounded shapes.
- **Don't** expose legacy brightness-profile data, duplicate tray commands, or diagnostic logs as primary navigation.
- **Don't** rebuild monitor controls during active adjustment or allow multiple hardware commands to compete for the same display.
- **Don't** communicate success, failure, or availability through color alone.

## Shared Template And Spacing Exceptions

Shared button chrome binds `Control.Padding` once on its Border. Auto-width callers therefore include their requested padding in measurement; fixed widths remain owned by callers.

These skeleton-only gaps preserve existing live-control alignment; they do not extend the general 4/8/12/16/20/24 spacing scale:

| Code token | DIP | Purpose |
|---|---:|---|
| SkeletonCompactTrackInset | 10 | Separate compact skeleton track from step buttons on both sides. |
| SkeletonControlsTopGap | 14 | Align the display skeleton control row below identity metadata. |
| SkeletonValueUnitGap | 3 | Optical separation between skeleton numeric value and unit. |
| SkeletonDisclosureTopGap | 10 | Separate the skeleton disclosure row from presets. |

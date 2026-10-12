# R04 — 测试脚手架编码与入场动画时序修复报告

日期：2026-10-12；基线：`5ccd5e1`。本轮只修改验证侧，目标是在本机 CP936 / Windows PowerShell 5.1 环境让默认 release gate 全绿，保留全部原有断言。原任务书备份：`runtime/diagnostics/R04/task-brief.md`；本轮原始日志、探针、前后图均位于已忽略的 `runtime/diagnostics/R04/`，不作为新依赖。

## 目标、证据与改动范围

- **P0 / 编码误报**：修复前，R03 中文最小探针返回 `STATUS=已选择 TAG=Selected`，随后原导航断言失败；显式中文完整入口也在原第 838 行失败。
- **P0 / 时序竞态**：R03 已证实 250ms 墙钟截止不能保证 WPF 动画推进；本轮反向探针再次测得 `Y=2`、页面 bottom=562、root height=560，与原 bounds 上限 561 不符。
- 本轮没有产品 UI、硬件调度、生产源码或缩放设置变更。改动文件仅为 `verify-ui-runtime.ps1`、`verify-commercial-readiness.ps1` 和本报告。

### 缺陷 A：UTF-8 BOM

扫描所有 Git 跟踪的 `*verify-*.ps1`（包括 docs 下脚本）。仅上述两个根目录脚本同时含非 ASCII 且缺少 BOM；给它们添加 `EF BB BF`。`verify-commercial-readiness.ps1` 内容逐字节保持不变；`verify-ui-runtime.ps1` 除 BOM 和下述等待块外，文本完全一致。未改中文正则、断言消息或行的顺序；`verify-task-9-documentation.ps1` 未改动。

### 缺陷 B：等待实际动画终态

仅替换 `Assert-HighContrastSurface` 中原来设置 `UtcNow+250ms` 的四行等待代码。保留动画开启，沿用现有 `Invoke-DispatcherUntil` 驱动 Dispatcher，采集 Root 和全部 UIElement 后代的 RenderTransform 矩阵。必须没有 transform 动画属性，并在至少相隔 20ms 的样本中连续三次比较一致才继续（初始样本之后至少三个稳定样本）。动画属性仍活动时会重置稳定计数，避免把尚未 tick 的起始矩阵当成终态。

上限 3000ms，超时立即抛出错误，包含表面名、原超时消息及所有实测 transform 值。所有 root 尺寸、±1 DIP bounds 容差、像素阈值和语言/页面循环完全保留；没有跳过断言，也没有按页面类型、语言或 DPI 特判。通用检查同时用于 shell 与 flyout 的 high-contrast 表面。

## 验收 1：构建

最终执行（此前也执行过相同构建，退出码均为 0）：

```powershell
Stop-Process -Name LumaDeck -ErrorAction SilentlyContinue
cmd /c build-exe.cmd
```

编译命令没有 stdout/stderr；捕获的退出状态：

```text
BUILD_FINAL_EXIT=0
```

原始日志：`runtime/diagnostics/R04/build-final.log`。release gate 内另一次 production build 也通过。没有更改构建入口；release 自带的 MSBuild 验证照常执行。

## 验收 2、5：同一命令修复前后原始输出

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-ui-runtime.ps1
```

修复前（`ui-before.log`）：

```text
PASS mounted production peers, localized UIA state, per-surface high contrast, WPF-predicted focus traversal, rendered 2-DIP focus adorner, intrinsic preview settings isolation, preview zoom, and 96/144/192 offscreen DPI rendering verified; no real keyboard session or per-monitor DPI behavior is claimed.
UI_BEFORE_EXIT=0
```

修复后（`ui-after.log`）：

```text
PASS mounted production peers, localized UIA state, per-surface high contrast, WPF-predicted focus traversal, rendered 2-DIP focus adorner, intrinsic preview settings isolation, preview zoom, and 96/144/192 offscreen DPI rendering verified; no real keyboard session or per-monitor DPI behavior is claimed.
UI_AFTER_EXIT=0
```

故障注入恢复后又执行同一命令（`ui-restored.log`）：

```text
PASS mounted production peers, localized UIA state, per-surface high contrast, WPF-predicted focus traversal, rendered 2-DIP focus adorner, intrinsic preview settings isolation, preview zoom, and 96/144/192 offscreen DPI rendering verified; no real keyboard session or per-monitor DPI behavior is claimed.
UI_RESTORED_EXIT=0
```

没有使用 `-Encoding UTF8` 载入完整 verify。精确默认命令修复前在本次子进程中自然 PASS，因此不把它描述成红转绿；中文失败通过 R03 已有 ASCII 包装器显式选择 `zh-CN` 复现，以下同一命令的前后对照为红转绿：

```powershell
powershell -NoProfile -STA -ExecutionPolicy Bypass -File runtime/diagnostics/R03/full-original.ps1 -Culture zh-CN
```

修复前（`ui-zh-before.log`）：

```text
powershell : Current navigation selection is not exposed through UIA.
所在位置 行:2 字符: 1
+ powershell -NoProfile -STA -ExecutionPolicy Bypass -File runtime/diag ...
+ ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    + CategoryInfo          : NotSpecified: (Current navigat...ed through UIA.:String) [], RemoteException
    + FullyQualifiedErrorId : NativeCommandError

At C:\Users\12547\Desktop\LumaDeck\verify-ui-runtime.ps1:838 char:9
+         throw "Current navigation selection is not exposed through UI ...
+         ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    + CategoryInfo          : OperationStopped: (Current navigat...ed through UIA.:String) [], RuntimeException
    + FullyQualifiedErrorId : Current navigation selection is not exposed through UIA.
ZH_BEFORE_EXIT=1
```

修复后（`ui-zh-after.log`）：

```text
PASS mounted production peers, localized UIA state, per-surface high contrast, WPF-predicted focus traversal, rendered 2-DIP focus adorner, intrinsic preview settings isolation, preview zoom, and 96/144/192 offscreen DPI rendering verified; no real keyboard session or per-monitor DPI behavior is claimed.
ZH_AFTER_EXIT=0
```

父宿主环境读数（`environment.log`；子进程 culture 由入口和包装器决定）：

```text
PS_VERSION=5.1.26100.9444
DEFAULT_CODEPAGE=936
CURRENT_UI_CULTURE=zh-CN
```

## 验收 3：全量默认 release gate

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-release.ps1
```

未使用 UTF8 绕过、未加跳过开关；退出码 0。完整原始输出（`release.log`，退出码另存 `release-exit.txt`）：

```text
== Close existing tray instance ==
== Build production executable ==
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
METRIC aperture-performance shell-first-frame-ms=47 first-useful-ms=4 replacement-workers=2 timeout-workers=2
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
PASS mounted production peers, localized UIA state, per-surface high contrast, WPF-predicted focus traversal, rendered 2-DIP focus adorner, intrinsic preview settings isolation, preview zoom, and 96/144/192 offscreen DPI rendering verified; no real keyboard session or per-monitor DPI behavior is claimed.
== Product shell accessibility ==
PASS product shell accessibility metadata and focus order verified.
== Static UI render ==
PASS static production-control matrix rendered 344 cases (15864105 bytes; manifest 335940E656EE0FF4AF116AAD04869C499035B4DFEC2FD90FB4C57928C4B22DCC) to C:\Users\12547\Desktop\LumaDeck\runtime\diagnostics\static-matrix without entering the visible virtual desktop, changing foreground focus, injecting input, or reading monitor hardware.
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
METRIC shell-first-frame-ms=45
METRIC shell-first-frame-blank-percent=0.00
METRIC shell-first-frame-phases constructed=27 layout=30 measure=29 arrange=30 checkpoint=36 rendered=45
METRIC monitor-row-heights-100% ready=189 loading=189
METRIC monitor-row-heights-125% ready=236.25 loading=236.25
METRIC monitor-row-heights-150% ready=283.5 loading=283.5
METRIC monitor-row-heights-200% ready=378 loading=378
METRIC advanced-disclosure native-reads=2
METRIC pending interval-ms=250 observed-ms=263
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
RELEASE_EXIT=0
```

## 验收 4：反向验证 A — 中文默认编码匹配

使用 R03 附录的同一最小探针；R04 副本仅把导航切片从原 `831..839` 对齐到 `861..869`、bounds 函数从 `718..791` 对齐到 `718..821`。探针保持纯 ASCII，不先执行前置验证序列。用于附加时序复验的 Delay 注入点同步对齐到新等待入口；本次 A/B 反向运行均为 Delay=0。

```powershell
powershell -NoProfile -STA -ExecutionPolicy Bypass -File runtime/diagnostics/R04/minimal.ps1 -Mode navigation -Culture zh-CN -Encoding Default
```

原始输出（`navigation-after.log`）：

```text
MINIMAL mode=navigation culture=zh-CN encoding=Default deadlineDelay=0 noMotion=False
STATUS=已选择 TAG=Selected
MINIMAL_PASS
NAV_AFTER_EXIT=0
```

`Default` 在本机为 CP936，Get-Content 自动识别源文件 BOM，原 `Selected|已选择` 断言准确匹配中文状态。对照：未修改的 R03 探针在修复前用相同参数读取原无 BOM verify，输出（`navigation-before.log`）：

```text
MINIMAL mode=navigation culture=zh-CN encoding=Default deadlineDelay=0 noMotion=False
STATUS=已选择 TAG=Selected
ERROR=Current navigation selection is not exposed through UIA.
POSITION=所在位置 行:7 字符: 9
+         throw "Current navigation selection is not exposed through UI ...
+         ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
NAV_BEFORE_EXIT=1
```

## 验收 4：反向验证 B — 故意破坏等待上限

临时将唯一新增调用中的 `Invoke-DispatcherUntil -TimeoutMilliseconds 3000` 替换为 `Invoke-DispatcherUntil -TimeoutMilliseconds 0`。没有改任何生产文件、动画策略或原 bounds 条件；执行后在 `finally` 中按保存字节还原。

```powershell
powershell -NoProfile -STA -ExecutionPolicy Bypass -File runtime/diagnostics/R04/minimal.ps1 -Mode bounds -Culture en-US -Encoding Default
```

原始输出（`bounds-negative.log`）：

```text
MINIMAL mode=bounds culture=en-US encoding=Default deadlineDelay=0 noMotion=False
ROOT=820,560 PAGE_BOUNDS=154,42,665.6,520 TRANSFORM=1,0,0,1,0,2 DEVICE=1.25,0,0,1.25,0,0
ERROR=English Displays production shell entrance motion did not settle: Timed out waiting for English Displays production shell entrance motion. transforms=Border=Identity;Grid=Identity;Grid=Identity;TextBlock=Identity;StackPanel=Identity;Button=Identity;Border=Identity;ContentPresenter=Identity;Viewbox=Identity;TextBlock=Identity;Button=Identity;Border=Identity;ContentPresenter=Identity;Viewbox=Identity;TextBlock=Identity;Button=Identity;Border=Identity;ContentPresenter=Identity;Viewbox=Identity;TextBlock=Identity;Grid=Identity;Border=Identity;StackPanel=Identity;Button=Identity;Border=Identity;ContentPresenter=Identity;Grid=Identity;Viewbox=Identity;TextBlock=Identity;TextBlock=Identity;Button=Identity;Border=Identity;ContentPresenter=Identity;Grid=Identity;Viewbox=Identity;TextBlock=Identity;TextBlock=Identity;Button=Identity;Border=Identity;ContentPresenter=Identity;Grid=Identity;Viewbox=Identity;TextBlock=Identity;TextBlock=Identity;ContentControl=Identity;ContentPresenter=Identity;DisplaysPage=1,0,0,1,0,2;Border=Identity;ContentPresenter=Identity;Grid=Identity;Grid=Identity;StackPanel=Identity;TextBlock=Identity;TextBlock=Identity;StackPanel=Identity;TextBlock=Identity;Button=Identity;Border=Identity;ContentPresenter=Identity;TextBlock=Identity;TextBlock=Identity;TextBlock=Identity;ScrollViewer=Identity;Grid=Identity;Rectangle=Identity;ScrollContentPresenter=Identity;StackPanel=Identity;Border=Identity;StackPanel=Identity;Grid=Identity;StackPanel=Identity;TextBlock=Identity;TextBlock=Identity;Grid=Identity;TextBlock=Identity;Button=Identity;Border=Identity;ContentPresenter=Identity;TextBlock=Identity;Slider=Identity;Grid=Identity;Border=Identity;Track=Identity;RepeatButton=Identity;Border=Identity;RepeatButton=Identity;Border=Identity;Thumb=Identity;Grid=Identity;Ellipse=Identity;Ellipse=Identity;Button=Identity;Border=Identity;ContentPresenter=Identity;TextBlock=Identity;StackPanel=Identity;TextBox=Identity;Border=Identity;ScrollViewer=Identity;Grid=Identity;Rectangle=Identity;ScrollContentPresenter=Identity;TextBoxView=Identity;AdornerLayer=Identity;ScrollBar=Identity;ScrollBar=Identity;TextBlock=Identity;StackPanel=Identity;TextBlock=Identity;WrapPanel=Identity;Button=Identity;Button=Identity;Border=Identity;Grid=Identity;Button=Identity;Border=Identity;ContentPresenter=Identity;TextBlock=Identity;Button=Identity;Border=Identity;ContentPresenter=Identity;TextBlock=Identity;Button=Identity;Border=Identity;ContentPresenter=Identity;TextBlock=Identity;Button=Identity;Border=Identity;ContentPresenter=Identity;TextBlock=Identity;Expander=Identity;StackPanel=Identity;ToggleButton=Identity;Border=Identity;Grid=Identity;TextBlock=Identity;ContentPresenter=Identity;TextBlock=Identity;ContentPresenter=Identity;AdornerLayer=Identity;ScrollBar=Identity;ScrollBar=Identity;Grid=Identity
POSITION=At line:45 char:9
+         throw "$Description entrance motion did not settle: $($_.Exce ...
+         ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
BOUNDS_NEGATIVE_EXIT=1
```

0ms 上限使新增的终态前置断言立即失败；实测矩阵 `1,0,0,1,0,2` 与页面 `154,42,665.6,520` 表明入场未结束。它没有继续执行依赖终态的 bounds/pixel 检查。原 bounds 判断逐字保持，因此没有放宽几何验收。

进一步执行完整默认命令也为红（`ui-negative.log`）：

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-ui-runtime.ps1
```

```text
powershell : English Displays production shell entrance motion did not settle: Timed out waiting for English Displays p
roduction she
所在位置 行:2 字符: 735
+ ... TEXITCODE"; powershell -ExecutionPolicy Bypass -File .\verify-ui-runt ...
+                 ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    + CategoryInfo          : NotSpecified: (English Display... production she:String) [], RemoteException
    + FullyQualifiedErrorId : NativeCommandError

ll entrance motion. transforms=Border=Identity;Grid=Identity;Grid=Identity;TextBlock=Identity;StackPanel=Identity;Butto
n=Identity;Border=Identity;ContentPresenter=Identity;Viewbox=Identity;TextBlock=Identity;Button=Identity;Border=Identit
y;ContentPresenter=Identity;Viewbox=Identity;TextBlock=Identity;Button=Identity;Border=Identity;ContentPresenter=Identi
ty;Viewbox=Identity;TextBlock=Identity;Grid=Identity;Border=Identity;StackPanel=Identity;Button=Identity;Border=Identit
y;ContentPresenter=Identity;Grid=Identity;Viewbox=Identity;TextBlock=Identity;TextBlock=Identity;Button=Identity;Border
=Identity;ContentPresenter=Identity;Grid=Identity;Viewbox=Identity;TextBlock=Identity;TextBlock=Identity;Button=Identit
y;Border=Identity;ContentPresenter=Identity;Grid=Identity;Viewbox=Identity;TextBlock=Identity;TextBlock=Identity;Conten
tControl=Identity;ContentPresenter=Identity;DisplaysPage=1,0,0,1,0,2;Border=Identity;ContentPresenter=Identity;Grid=Ide
ntity;Grid=Identity;StackPanel=Identity;TextBlock=Identity;TextBlock=Identity;StackPanel=Identity;TextBlock=Identity;Bu
tton=Identity;Border=Identity;ContentPresenter=Identity;TextBlock=Identity;TextBlock=Identity;TextBlock=Identity;Scroll
Viewer=Identity;Grid=Identity;Rectangle=Identity;ScrollContentPresenter=Identity;StackPanel=Identity;Border=Identity;St
ackPanel=Identity;Grid=Identity;StackPanel=Identity;TextBlock=Identity;TextBlock=Identity;Grid=Identity;TextBlock=Ident
ity;Button=Identity;Border=Identity;ContentPresenter=Identity;TextBlock=Identity;Slider=Identity;Grid=Identity;Border=I
dentity;Track=Identity;RepeatButton=Identity;Border=Identity;RepeatButton=Identity;Border=Identity;Thumb=Identity;Grid=
Identity;Ellipse=Identity;Ellipse=Identity;Button=Identity;Border=Identity;ContentPresenter=Identity;TextBlock=Identity
;StackPanel=Identity;TextBox=Identity;Border=Identity;ScrollViewer=Identity;Grid=Identity;Rectangle=Identity;ScrollCont
entPresenter=Identity;TextBoxView=Identity;AdornerLayer=Identity;ScrollBar=Identity;ScrollBar=Identity;TextBlock=Identi
ty;StackPanel=Identity;TextBlock=Identity;WrapPanel=Identity;Button=Identity;Button=Identity;Border=Identity;Grid=Ident
ity;Button=Identity;Border=Identity;ContentPresenter=Identity;TextBlock=Identity;Button=Identity;Border=Identity;Conten
tPresenter=Identity;TextBlock=Identity;Button=Identity;Border=Identity;ContentPresenter=Identity;TextBlock=Identity;But
ton=Identity;Border=Identity;ContentPresenter=Identity;TextBlock=Identity;Expander=Identity;StackPanel=Identity;ToggleB
utton=Identity;Border=Identity;Grid=Identity;TextBlock=Identity;ContentPresenter=Identity;TextBlock=Identity;ContentPre
senter=Identity;AdornerLayer=Identity;ScrollBar=Identity;ScrollBar=Identity;Grid=Identity
At C:\Users\12547\Desktop\LumaDeck\verify-ui-runtime.ps1:763 char:9
+         throw "$Description entrance motion did not settle: $($_.Exce ...
+         ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    + CategoryInfo          : OperationStopped: (English Display...y;Grid=Identity:String) [], RuntimeException
    + FullyQualifiedErrorId : English Displays production shell entrance motion did not settle: Timed out waiting for
   English Displays production shell entrance motion. transforms=Border=Identity;Grid=Identity;Grid=Identity;TextBloc
  k=Identity;StackPanel=Identity;Button=Identity;Border=Identity;ContentPresenter=Identity;Viewbox=Identity;TextBloc
 k=Identity;Button=Identity;Border=Identity;ContentPresenter=Identity;Viewbox=Identity;TextBlock=Identity;Button=Id
entity;Border=Identity;ContentPresenter=Identity;Viewbox=Identity;TextBlock=Identity;Grid=Identity;Border=Identity    ;
StackPanel=Identity;Button=Identity;Border=Identity;ContentPresenter=Identity;Grid=Identity;Viewbox=Identity;Text    Bl
ock=Identity;TextBlock=Identity;Button=Identity;Border=Identity;ContentPresenter=Identity;Grid=Identity;Viewbox=    Ide
ntity;TextBlock=Identity;TextBlock=Identity;Button=Identity;Border=Identity;ContentPresenter=Identity;Grid=Iden    tity
;Viewbox=Identity;TextBlock=Identity;TextBlock=Identity;ContentControl=Identity;ContentPresenter=Identity;Disp    laysP
age=1,0,0,1,0,2;Border=Identity;ContentPresenter=Identity;Grid=Identity;Grid=Identity;StackPanel=Identity;Tex    tBlock
=Identity;TextBlock=Identity;StackPanel=Identity;TextBlock=Identity;Button=Identity;Border=Identity;ContentP    resente
r=Identity;TextBlock=Identity;TextBlock=Identity;TextBlock=Identity;ScrollViewer=Identity;Grid=Identity;Rec    tangle=I
dentity;ScrollContentPresenter=Identity;StackPanel=Identity;Border=Identity;StackPanel=Identity;Grid=Ident    ity;Stack
Panel=Identity;TextBlock=Identity;TextBlock=Identity;Grid=Identity;TextBlock=Identity;Button=Identity;Bor    der=Identi
ty;ContentPresenter=Identity;TextBlock=Identity;Slider=Identity;Grid=Identity;Border=Identity;Track=Iden    tity;Repeat
Button=Identity;Border=Identity;RepeatButton=Identity;Border=Identity;Thumb=Identity;Grid=Identity;Elli    pse=Identity
;Ellipse=Identity;Button=Identity;Border=Identity;ContentPresenter=Identity;TextBlock=Identity;StackPa    nel=Identity;
TextBox=Identity;Border=Identity;ScrollViewer=Identity;Grid=Identity;Rectangle=Identity;ScrollContent    Presenter=Iden
tity;TextBoxView=Identity;AdornerLayer=Identity;ScrollBar=Identity;ScrollBar=Identity;TextBlock=Iden    tity;StackPanel
=Identity;TextBlock=Identity;WrapPanel=Identity;Button=Identity;Button=Identity;Border=Identity;Gri    d=Identity;Butto
n=Identity;Border=Identity;ContentPresenter=Identity;TextBlock=Identity;Button=Identity;Border=Ide    ntity;ContentPres
enter=Identity;TextBlock=Identity;Button=Identity;Border=Identity;ContentPresenter=Identity;TextB    lock=Identity;Butt
on=Identity;Border=Identity;ContentPresenter=Identity;TextBlock=Identity;Expander=Identity;Stack    Panel=Identity;Togg
leButton=Identity;Border=Identity;Grid=Identity;TextBlock=Identity;ContentPresenter=Identity;Te    xtBlock=Identity;Con
tentPresenter=Identity;AdornerLayer=Identity;ScrollBar=Identity;ScrollBar=Identity;Grid=Identi    ty
UI_NEGATIVE_EXIT=1
```

恢复确认：

```text
RESTORED_BYTES=True SHA256=3C6D5D8D11F4C0387634DE93C9CA801C4F1A2A9E64F4C453E47C40AF6C69DFBF
```

恢复后的单跑和 release 均 PASS；提交中等待上限为 3000ms。正常最小 bounds 原始输出（`bounds-after.log`）：

```text
MINIMAL mode=bounds culture=en-US encoding=Default deadlineDelay=0 noMotion=False
ROOT=820,560 PAGE_BOUNDS=154,40,665.6,520 TRANSFORM=Identity DEVICE=1.25,0,0,1.25,0,0
MINIMAL_PASS
BOUNDS_AFTER_EXIT=0
```

额外复验 R03 的 300ms 受控停顿（只在内存探针等待入口注入 Sleep，未修改提交文件）：

```powershell
powershell -NoProfile -STA -ExecutionPolicy Bypass -File runtime/diagnostics/R04/minimal.ps1 -Mode bounds -Culture en-US -Encoding Default -Delay 300
```

```text
MINIMAL mode=bounds culture=en-US encoding=Default deadlineDelay=300 noMotion=False
ROOT=820,560 PAGE_BOUNDS=154,40,665.6,520 TRANSFORM=Identity DEVICE=1.25,0,0,1.25,0,0
MINIMAL_PASS
BOUNDS_STALL_EXIT=0
```

## 验收 5：范围、BOM 与截图证据

报告写入前的脚本 diff：

```powershell
git diff --stat
```

```text
 verify-commercial-readiness.ps1 |  2 +-
 verify-ui-runtime.ps1           | 40 +++++++++++++++++++++++++++++++++++-----
 2 files changed, 36 insertions(+), 6 deletions(-)
```

逐字节/文本核对输出（比较备份与当前文件，UI 仅将新等待块替换回旧块后再比较）：

```text
COMMERCIAL_ONLY_BOM=True
UI_TEXT_ONLY_SETTLE_BLOCK=True
UI_BOM=EF-BB-BF
```

`git diff --check` 无输出、退出码 0。最终含报告的 `git diff --stat` 原始输出保存为 `runtime/diagnostics/R04/diff-final-stat.log`；实际提交后的 `git show --stat HEAD` 原始输出保存为 `runtime/diagnostics/R04/commit-stat.log`。BOM 在文本 diff 中只表现为两个文件首行各一次替换，另外只有指定等待块变化。

截图来自原生产控件静态矩阵；修复前单独执行、修复后由 release 的相同脚本执行：

```powershell
powershell -STA -ExecutionPolicy Bypass -File .\verify-static-ui-render.ps1
```

修复前原始输出（`static-before.log`）：

```text
PASS static production-control matrix rendered 344 cases (15864105 bytes; manifest 335940E656EE0FF4AF116AAD04869C499035B4DFEC2FD90FB4C57928C4B22DCC) to C:\Users\12547\Desktop\LumaDeck\runtime\diagnostics\static-matrix without entering the visible virtual desktop, changing foreground focus, injecting input, or reading monitor hardware.
METRIC static-flyout-corners samples=16 production-contract=required first=flyout-normal-en-light-100=#FFF9FAFB,#FFF9FAFB,#FFF9FAFB,#FFF9FAFB
STATIC_BEFORE_EXIT=0
```

亮/暗各一组；均为 Displays、English、820×560、100% 静态渲染尺寸：

| 主题 | before | after |
| --- | --- | --- |
| Light | [before-light.png](../../runtime/diagnostics/R04/before-light.png) | [after-light.png](../../runtime/diagnostics/R04/after-light.png) |
| Dark | [before-dark.png](../../runtime/diagnostics/R04/before-dark.png) | [after-dark.png](../../runtime/diagnostics/R04/after-dark.png) |

尺寸和 SHA256 比较原始输出（`image-comparison.log`）：

```text
before-light.png SIZE=820x560 SHA256=B0F215E9B68BBB6E1A015228424B82CFECEA5F149466C2F703735D0E585556EA
after-light.png SIZE=820x560 SHA256=B0F215E9B68BBB6E1A015228424B82CFECEA5F149466C2F703735D0E585556EA
LIGHT_PIXEL_ARTIFACT_IDENTICAL=True
before-dark.png SIZE=820x560 SHA256=F04736D7E0802B101F6AE99CB16939F4F7A3D3E81EB86B471FCA66B9E2FE5478
after-dark.png SIZE=820x560 SHA256=F04736D7E0802B101F6AE99CB16939F4F7A3D3E81EB86B471FCA66B9E2FE5478
DARK_PIXEL_ARTIFACT_IDENTICAL=True
```

## 验收 6、7：提交与交付

一个提交，精确信息：

```text
test: R04 - fix CP936 source decoding and animation-settle race in ui-runtime checks
```

本报告位于 `docs/project-completeness/R04-harness-fixes.md`，包含本轮全部修改与验收证据。

Commit hash：实际完整 40 位 hash 保存在 `runtime/diagnostics/R04/commit-hash.txt`，并在交付回复给出。为避免报告内嵌其自身提交 hash 的自引用，版本库内使用以下精确查询；它在未来提交后仍可定位本轮：

```powershell
git log -1 --format=%H --grep='^test: R04 - fix CP936 source decoding and animation-settle race in ui-runtime checks$'
git show --stat HEAD
```

## 遗留与风险

- 没有发现第三条 release 红项；没有顺手修其他问题。
- 显示缩放未修改。隐藏 WPF host 实测 device matrix=`1.25,0,0,1.25,0,0`（125%）；本轮未声称重新执行真实桌面 100% 检查。静态矩阵按现有脚本验证多个离屏 DPI。
- 3000ms 是验证侧失败上限；异常宿主若不能在上限内完成动画，会输出实测 transform 并明确 FAIL，不静默放行。
- release 的默认模式按既有设计提示跳过交互 GUI 检查；本轮按任务指定的精确命令执行，不把离屏截图称为真实桌面截图。
- 日志/图片在已忽略的 diagnostics 路径；关键文本原始输出已内嵌本报告（仅清理行尾空格，diagnostics 原始日志不改），提交不包含临时故障注入、探针或新增依赖。
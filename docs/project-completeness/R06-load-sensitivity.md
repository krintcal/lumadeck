# R06 — ui-runtime 焦点断言的负载敏感性修复报告

## 目标与范围

只修验证侧：让内联命令宿主关闭时的焦点断言只约束夹具进程自身窗口，继续拒绝错误 HWND、焦点漂移及窗口销毁后的焦点丢失。

改动文件只有 `verify-ui-runtime.ps1` 和本报告。`verify-release.ps1` 无需修改；生产 `*.cs`、安装脚本、设计文档、构建入口和依赖均未改动。开始时已有未跟踪的 `docs/project-completeness/R05-install-lifecycle.md`，保留原样且不纳入提交。

## 缺陷与修改前证据

- **P1**：任务书记录两次完整门禁失败而单独 ui-runtime 通过。原 `New-RuntimeOpenCommandHost` 与 `Close-RuntimeOpenCommandHost` 均把整机前台/前台线程焦点当作基线，外部进程激活即可使它们假红。该历史证据来自任务书，本轮未冒充新跑出的原始日志。
- 代码检查确认两处断言、普通主题与高对比两类调用点；英文、中文共四组宿主生命周期共用相同函数。
- 开发实测发现，仅改读当前线程也不够：离屏宿主正常创建时可成为后台线程活动/焦点 HWND，销毁后归零。最终采用独立存活的焦点锚点，避免把正常销毁判红。开发尝试日志保留于 `runtime/diagnostics/r06-evidence/standalone-attempt2.log`、`standalone-attempt3.log`；它们是同一目标断言的夹具设置问题，没有发现范围外第四条门禁红项。
- 修改前运行静态渲染矩阵并保存命令表面亮/暗截图；前后均为 **380×315**，SHA256 完全一致，详见下文。

## 改法与严格性

1. `GetFixtureFocusState()` 使用非零当前 UI 线程 ID 调用 `GetGUIThreadInfo`，读取线程 `hwndActive` / `hwndFocus`。本夹具的目标 WPF 窗口均在此线程创建。每个非零 HWND 用 `GetWindowThreadProcessId` 核对为 `Process.GetCurrentProcess().Id`；API 失败或无效/非本进程 HWND 直接失败，不转换成成功或静默跳过。
2. 命令宿主 Loaded 后，在同一夹具进程/线程建立离屏、1×1、NOACTIVATE 的 `FocusAnchor`。仅设置阶段建立它的线程活动/焦点状态，先断言二者确实等于此有效 HWND，再将实际读取的自身状态记录到 `PopupHost.Foreground` / `ForegroundFocus`。两个基线均非零，避免恒定零的空断言。
3. 关闭路径先折叠命令、销毁命令宿主、归还内容，再重新读取自身两个值并精确比较。**关闭路径不调用 SetFocus/SetActiveWindow、不重采基线、不修复焦点、不重试断言**。焦点锚点在断言后由 finally 释放；创建失败也清理。
4. 两处断言共用 `Assert-RuntimeFixtureFocus`，覆盖所有普通/高对比、英文/中文调用点。任一字段不同即抛错，打印 `ActualForeground` / `ExpectedForeground` 和 `ActualForegroundFocus` / `ExpectedForegroundFocus`。
5. 整机前台仅用于 `NOTE`：外部进程 HWND 会被打印，但自身两个字段仍无条件比较。没有因为外部进程处于前台而跳过检查。反向验证也在外部前台情况下正确失败。

API 依据：[GUITHREADINFO](https://learn.microsoft.com/en-us/windows/win32/api/winuser/ns-winuser-guithreadinfo) 定义线程活动/焦点字段；[GetGUIThreadInfo](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-getguithreadinfo) 支持指定线程，传零才查询前台线程；[SetActiveWindow](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-setactivewindow) 区分线程活动状态与整机前台。实现据此保留后台夹具状态。

## 验收命令与结果

工作目录：`C:\Users\12547\Desktop\LumaDeck`。stdout/stderr 经 `cmd /c` 合并保存至 `runtime/diagnostics/r06-evidence/*.log`，命令后立即保存 `$LASTEXITCODE` 并追加 `verify exit=`。下列代码块为原始日志。

### 1. 构建

```powershell
Stop-Process -Name LumaDeck -ErrorAction SilentlyContinue
cmd /c build-exe.cmd
$buildExit = $LASTEXITCODE
"build exit=$buildExit"
```

```text
build exit=0
```

### 2. 单独 ui-runtime

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-ui-runtime.ps1
$verifyExit = $LASTEXITCODE
"verify exit=$verifyExit"
```

```text
NOTE unrelated desktop foreground HWND=787242; fixture foreground=460410 focus=460410.
NOTE unrelated desktop foreground HWND=787242; fixture foreground=460410 focus=460410.
NOTE unrelated desktop foreground HWND=787242; fixture foreground=394878 focus=394878.
NOTE unrelated desktop foreground HWND=787242; fixture foreground=394878 focus=394878.
NOTE unrelated desktop foreground HWND=787242; fixture foreground=263816 focus=263816.
NOTE unrelated desktop foreground HWND=787242; fixture foreground=263816 focus=263816.
NOTE unrelated desktop foreground HWND=787242; fixture foreground=919170 focus=919170.
NOTE unrelated desktop foreground HWND=787242; fixture foreground=919170 focus=919170.
PASS mounted production peers, localized UIA state, per-surface high contrast, WPF-predicted focus traversal, rendered 2-DIP focus adorner, intrinsic preview settings isolation, preview zoom, and 96/144/192 offscreen DPI rendering verified; no real keyboard session or per-monitor DPI behavior is claimed.
verify exit=0
```

### 3. 全量门禁，运行期间切换外部前台窗口

```powershell
$noiseWorker = Start-Process powershell -ArgumentList @(
    '-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-File',
    'C:\Users\12547\Desktop\LumaDeck\runtime\diagnostics\r06-evidence\foreground-noise.ps1'
) -WindowStyle Hidden -PassThru
powershell -ExecutionPolicy Bypass -File .\verify-release.ps1
$verifyExit = $LASTEXITCODE
"verify exit=$verifyExit"
```

辅助脚本仅存于忽略目录，不纳入交付代码。它在独立 PowerShell 进程显示两个 WinForms 窗口，标题 `R06 external foreground A/B`；UI-runtime 步骤运行时每 150ms 交替激活，并记录 `GetForegroundWindow()` 的实际变化。两窗口同属辅助进程 PID 19364，与 ui-runtime 夹具进程独立。共 **83 次实际 HWND 变化**，ui-runtime NOTE 同时观察到两个外部句柄 263828 / 198324。

干扰施加于本轮目标 UI-runtime 步骤，进入下一步骤后停止切换；完整门禁继续执行所有默认步骤，包括静态矩阵。通过后辅助窗口和进程已关闭。辅助脚本初次读取正在写入的日志遇到共享访问问题，在目标步骤开始前退出；改用 FileShare.ReadWrite 后重新启动辅助进程。这只修正验收辅助脚本，没有修改交付脚本或删减门禁。

完整门禁原始输出：

```text
== Close existing tray instance ==
== Build production executable ==
== Installer lifecycle ==
PASS Installer entry point exists.
PASS Uninstaller entry point exists.
PASS Uninstaller rejects an installation nested inside retained settings.
PASS Installer rejects a target nested inside retained settings before staging a release.
PASS Installer rejects a target containing retained settings before changing files.
PASS Uninstaller rejects overlapping retention paths without deleting native settings.
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-6be6f40f619948bb87c1dd57cb172c9b\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\e61a52eeac8049a983ff25ed3c8a2228\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-6be6f40f619948bb87c1dd57cb172c9b\user data\app\install.json
First installed UTC: 2026-10-15T01:33:55.7218355Z
SHA256 LumaDeck.exe 510D604486FD7377CCC19A32AC1360B5B5627E2AACD4BF2DFF894CC82C4E05C3
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Install directory exists.
PASS Startup value uses the requested test key and quoted executable.
PASS Manifest version, directory and startup match the installation.
PASS First install timestamp is current UTC.
PASS Only runtime payload and manifest were copied; sources, scripts and private directories were excluded.
PASS Installed bytes and manifest SHA256 match: LumaDeck.exe
PASS Installed bytes and manifest SHA256 match: LumaDeck.exe.config
PASS installed LumaDeck 9.8.7 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-6be6f40f619948bb87c1dd57cb172c9b\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\e61a52eeac8049a983ff25ed3c8a2228\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-6be6f40f619948bb87c1dd57cb172c9b\user data\app\install.json
First installed UTC: 2026-10-15T01:33:55.7218355Z
SHA256 LumaDeck.exe 25C213939823F1D9F6A9219CB726587C5C5F14D0008472ED732E8A754440B257
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Upgrade retains the original installedAtUtc.
PASS Upgrade updates the actual release version.
PASS Upgrade updates manifest hashes and installed bytes.
PASS Upgrade preserves native runtime settings.
Preserved native settings: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-6be6f40f619948bb87c1dd57cb172c9b\user data\runtime\settings
Removed installation: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-6be6f40f619948bb87c1dd57cb172c9b\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\e61a52eeac8049a983ff25ed3c8a2228\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-6be6f40f619948bb87c1dd57cb172c9b\user data\app)
  Settings directory retained: True (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-6be6f40f619948bb87c1dd57cb172c9b\user data)
PASS uninstall completed.
PASS Uninstall removes the directory and manifest.
PASS Uninstall removes the startup value.
PASS Default uninstall preserves user settings byte for byte.
PASS Default uninstall retains settings originally inside the application directory.
Installation already absent: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-6be6f40f619948bb87c1dd57cb172c9b\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\e61a52eeac8049a983ff25ed3c8a2228\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-6be6f40f619948bb87c1dd57cb172c9b\user data\app)
  Settings directory retained: True (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-6be6f40f619948bb87c1dd57cb172c9b\user data)
PASS uninstall completed.
PASS Repeated uninstall succeeds and preserves settings.
PASS installed LumaDeck 9.8.7 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-6be6f40f619948bb87c1dd57cb172c9b\user data\app
Startup: False (HKCU:\Software\LumaDeck\TestRun\e61a52eeac8049a983ff25ed3c8a2228\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-6be6f40f619948bb87c1dd57cb172c9b\user data\app\install.json
First installed UTC: 2026-10-15T01:34:00.8906352Z
SHA256 LumaDeck.exe 25C213939823F1D9F6A9219CB726587C5C5F14D0008472ED732E8A754440B257
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS NoStartup skips startup registration.
PASS Reinstall restores retained native settings.
Removed installation: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-6be6f40f619948bb87c1dd57cb172c9b\user data\app
Purged settings directory: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-6be6f40f619948bb87c1dd57cb172c9b\user data
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\e61a52eeac8049a983ff25ed3c8a2228\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-6be6f40f619948bb87c1dd57cb172c9b\user data\app)
  Settings directory retained: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-6be6f40f619948bb87c1dd57cb172c9b\user data)
PASS uninstall completed.
PASS PurgeSettings removes application and settings directories.
PASS PurgeSettings leaves no startup value.
Installation already absent: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-6be6f40f619948bb87c1dd57cb172c9b\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\e61a52eeac8049a983ff25ed3c8a2228\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-6be6f40f619948bb87c1dd57cb172c9b\user data\app)
  Settings directory retained: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-6be6f40f619948bb87c1dd57cb172c9b\user data)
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
METRIC aperture-performance shell-first-frame-ms=39 first-useful-ms=4 replacement-workers=2 timeout-workers=2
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
NOTE unrelated desktop foreground HWND=198324; fixture foreground=1573466 focus=1573466.
NOTE unrelated desktop foreground HWND=198324; fixture foreground=1573466 focus=1573466.
NOTE unrelated desktop foreground HWND=263828; fixture foreground=460488 focus=460488.
NOTE unrelated desktop foreground HWND=198324; fixture foreground=460488 focus=460488.
NOTE unrelated desktop foreground HWND=263828; fixture foreground=526024 focus=526024.
NOTE unrelated desktop foreground HWND=198324; fixture foreground=526024 focus=526024.
NOTE unrelated desktop foreground HWND=198324; fixture foreground=2162972 focus=2162972.
NOTE unrelated desktop foreground HWND=263828; fixture foreground=2162972 focus=2162972.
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
METRIC shell-first-frame-ms=40
METRIC shell-first-frame-blank-percent=0.00
METRIC shell-first-frame-phases constructed=27 layout=29 measure=29 arrange=29 checkpoint=33 rendered=40
METRIC monitor-row-heights-100% ready=189 loading=189
METRIC monitor-row-heights-125% ready=236.25 loading=236.25
METRIC monitor-row-heights-150% ready=283.5 loading=283.5
METRIC monitor-row-heights-200% ready=378 loading=378
METRIC advanced-disclosure native-reads=2
METRIC pending interval-ms=250 observed-ms=267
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
verify exit=0
```

外部前台变化原始输出：

```text
worker pid=19364 A=263828 B=198324
2026-10-15T01:35:10.4021623Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:10.5513515Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:10.7007207Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:10.8585938Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:11.0163072Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:11.1741408Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:11.3262085Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:11.4830749Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:11.6408864Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:11.7978843Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:11.9529561Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:12.1052297Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:12.2606350Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:12.4182295Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:12.5722220Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:12.7289401Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:12.8904821Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:13.0683381Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:13.2143358Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:13.4098750Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:13.5483358Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:13.6815070Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:13.8385061Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:14.0102093Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:14.1819251Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:14.3270321Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:14.5201687Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:14.6363249Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:14.7884302Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:14.9484181Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:15.1335308Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:15.2883028Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:15.4279298Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:15.5728867Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:15.7179299Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:15.8761513Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:16.0341217Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:16.2265724Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:16.3436724Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:16.5224999Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:16.6542344Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:16.8142185Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:16.9669284Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:17.1424372Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:17.2823472Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:17.4394736Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:17.5956940Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:17.7520562Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:17.9265251Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:18.0963843Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:18.2391233Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:18.3973680Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:18.5484089Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:18.6863949Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:18.8432834Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:18.9950810Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:19.1734843Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:19.3301644Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:19.4803003Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:19.6390266Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:19.7752643Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:19.9466203Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:20.1042324Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:20.2542032Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:20.4369837Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:20.5893911Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:20.7126270Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:20.8712194Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:21.0270985Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:21.2044000Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:21.3567198Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:21.5157262Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:21.6626720Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:21.8086608Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:21.9636335Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:22.1415993Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:22.2773181Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:22.4346925Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:22.6128933Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:22.7605958Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:22.9426704Z runtime-active foreground=263828 requested=263828
2026-10-15T01:35:23.0892764Z runtime-active foreground=198324 requested=198324
2026-10-15T01:35:23.2324745Z runtime-active foreground=263828 requested=263828
runtime noise complete observed-changes=83
```

### 4. 反向验证：基线故意错一位，还原复绿

临时在 `Close-RuntimeOpenCommandHost` 的 try 前插入：

```powershell
$PopupHost.Foreground = [IntPtr]::new($PopupHost.Foreground.ToInt64() -bxor 1)
```

修改前用 `[IO.File]::ReadAllBytes` 保存脚本；执行 `powershell -ExecutionPolicy Bypass -File .\verify-ui-runtime.ps1` 后，finally 用 `[IO.File]::WriteAllBytes` 恢复原字节，再运行相同命令。故障注入不提交。

错误基线原始输出（exit 1，实测与期望相差一位）：

```text
NOTE unrelated desktop foreground HWND=787242; fixture foreground=525974 focus=525974.
Closing runtime inline commands changed fixture foreground focus. ActualForeground=525974 ExpectedForeground=525975 Act
ualForegroundFocus=525974 ExpectedForegroundFocus=525974
At C:\Users\12547\Desktop\LumaDeck\verify-ui-runtime.ps1:508 char:9
+         throw "$Description ActualForeground=$($actual.Foreground) Ex ...
+         ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    + CategoryInfo          : OperationStopped: (Closing runtime...undFocus=525974:String) [], RuntimeException
    + FullyQualifiedErrorId : Closing runtime inline commands changed fixture foreground focus. ActualForeground=52597 
   4 ExpectedForeground=525975 ActualForegroundFocus=525974 ExpectedForegroundFocus=525974
 
verify exit=1
```

还原后原始输出（exit 0）：

```text
NOTE unrelated desktop foreground HWND=787242; fixture foreground=198296 focus=198296.
NOTE unrelated desktop foreground HWND=787242; fixture foreground=198296 focus=198296.
NOTE unrelated desktop foreground HWND=787242; fixture foreground=722602 focus=722602.
NOTE unrelated desktop foreground HWND=787242; fixture foreground=722602 focus=722602.
NOTE unrelated desktop foreground HWND=787242; fixture foreground=1115310 focus=1115310.
NOTE unrelated desktop foreground HWND=787242; fixture foreground=1115310 focus=1115310.
NOTE unrelated desktop foreground HWND=787242; fixture foreground=2098766 focus=2098766.
NOTE unrelated desktop foreground HWND=787242; fixture foreground=2098766 focus=2098766.
PASS mounted production peers, localized UIA state, per-surface high contrast, WPF-predicted focus traversal, rendered 2-DIP focus adorner, intrinsic preview settings isolation, preview zoom, and 96/144/192 offscreen DPI rendering verified; no real keyboard session or per-monitor DPI behavior is claimed.
verify exit=0
```

补充两项独立反向验证，也都临时插入后按原字节还原：

```powershell
# Separate run: only the focus baseline is wrong.
$PopupHost.ForegroundFocus = [IntPtr]::new($PopupHost.ForegroundFocus.ToInt64() -bxor 1)
# Separate run: destroy the expected fixture focus window before closing.
$PopupHost.FocusAnchor.Dispose()
```

焦点字段错误：

```text
NOTE unrelated desktop foreground HWND=787242; fixture foreground=132890 focus=132890.
Closing runtime inline commands changed fixture foreground focus. ActualForeground=132890 ExpectedForeground=132890 Act
ualForegroundFocus=132890 ExpectedForegroundFocus=132891
At C:\Users\12547\Desktop\LumaDeck\verify-ui-runtime.ps1:508 char:9
+         throw "$Description ActualForeground=$($actual.Foreground) Ex ...
+         ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    + CategoryInfo          : OperationStopped: (Closing runtime...undFocus=132891:String) [], RuntimeException
    + FullyQualifiedErrorId : Closing runtime inline commands changed fixture foreground focus. ActualForeground=13289 
   0 ExpectedForeground=132890 ActualForegroundFocus=132890 ExpectedForegroundFocus=132891
 
verify exit=1
```

焦点窗口销毁（Actual=0，Expected 为原有效 HWND）：

```text
NOTE unrelated desktop foreground HWND=787242; fixture foreground=263984 focus=263984.
Closing runtime inline commands changed fixture foreground focus. ActualForeground=0 ExpectedForeground=263984 ActualFo
regroundFocus=0 ExpectedForegroundFocus=263984
At C:\Users\12547\Desktop\LumaDeck\verify-ui-runtime.ps1:508 char:9
+         throw "$Description ActualForeground=$($actual.Foreground) Ex ...
+         ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    + CategoryInfo          : OperationStopped: (Closing runtime...undFocus=263984:String) [], RuntimeException
    + FullyQualifiedErrorId : Closing runtime inline commands changed fixture foreground focus. ActualForeground=0 Exp 
   ectedForeground=263984 ActualForegroundFocus=0 ExpectedForegroundFocus=263984
 
verify exit=1
```

补充反向验证后再次还原复绿：

```text
NOTE unrelated desktop foreground HWND=787242; fixture foreground=329520 focus=329520.
NOTE unrelated desktop foreground HWND=787242; fixture foreground=329520 focus=329520.
NOTE unrelated desktop foreground HWND=787242; fixture foreground=132902 focus=132902.
NOTE unrelated desktop foreground HWND=787242; fixture foreground=132902 focus=132902.
NOTE unrelated desktop foreground HWND=787242; fixture foreground=198438 focus=198438.
NOTE unrelated desktop foreground HWND=787242; fixture foreground=198438 focus=198438.
NOTE unrelated desktop foreground HWND=787242; fixture foreground=395034 focus=395034.
NOTE unrelated desktop foreground HWND=787242; fixture foreground=395034 focus=395034.
PASS mounted production peers, localized UIA state, per-surface high contrast, WPF-predicted focus traversal, rendered 2-DIP focus adorner, intrinsic preview settings isolation, preview zoom, and 96/144/192 offscreen DPI rendering verified; no real keyboard session or per-monitor DPI behavior is claimed.
verify exit=0
```

### 5. 全量门禁连续三次

```powershell
$verifiedHash = (Get-FileHash .\verify-ui-runtime.ps1 -Algorithm SHA256).Hash
for ($run = 1; $run -le 3; $run++) {
    powershell -ExecutionPolicy Bypass -File .\verify-release.ps1
    $verifyExit = $LASTEXITCODE
    "verify exit=$verifyExit"
    if ($verifyExit -ne 0) { exit $verifyExit }
    if ((Get-FileHash .\verify-ui-runtime.ps1 -Algorithm SHA256).Hash -ne $verifiedHash) {
        throw 'Verified script changed during consecutive gates'
    }
}
```

每轮 stdout/stderr 分别保存为 `full-stability-1.log`、`full-stability-2.log`、`full-stability-3.log`；同一个顺序循环记录各轮开始时间与退出码。循环三次之间无源码编辑或其它测试插入。

```text
run=1 verify exit=0
run=2 verify exit=0
run=3 verify exit=0
```

第 1 次完整原始输出：

```text
== Close existing tray instance ==
== Build production executable ==
== Installer lifecycle ==
PASS Installer entry point exists.
PASS Uninstaller entry point exists.
PASS Uninstaller rejects an installation nested inside retained settings.
PASS Installer rejects a target nested inside retained settings before staging a release.
PASS Installer rejects a target containing retained settings before changing files.
PASS Uninstaller rejects overlapping retention paths without deleting native settings.
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c38a29ea1bb346e99fd20806b37ff5e6\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\f7a4d2e40bc7484787fc60073573530c\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c38a29ea1bb346e99fd20806b37ff5e6\user data\app\install.json
First installed UTC: 2026-10-15T01:38:44.4668074Z
SHA256 LumaDeck.exe 6E9D41C44558E94D5A911C9C4CD86449FBEF0110DB09A31E055068BEB947FE81
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Install directory exists.
PASS Startup value uses the requested test key and quoted executable.
PASS Manifest version, directory and startup match the installation.
PASS First install timestamp is current UTC.
PASS Only runtime payload and manifest were copied; sources, scripts and private directories were excluded.
PASS Installed bytes and manifest SHA256 match: LumaDeck.exe
PASS Installed bytes and manifest SHA256 match: LumaDeck.exe.config
PASS installed LumaDeck 9.8.7 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c38a29ea1bb346e99fd20806b37ff5e6\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\f7a4d2e40bc7484787fc60073573530c\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c38a29ea1bb346e99fd20806b37ff5e6\user data\app\install.json
First installed UTC: 2026-10-15T01:38:44.4668074Z
SHA256 LumaDeck.exe A68B1B6EC93B071073F8A82C8E15E565A774E2837D8522C740EBEFAE9E4475C4
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Upgrade retains the original installedAtUtc.
PASS Upgrade updates the actual release version.
PASS Upgrade updates manifest hashes and installed bytes.
PASS Upgrade preserves native runtime settings.
Preserved native settings: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c38a29ea1bb346e99fd20806b37ff5e6\user data\runtime\settings
Removed installation: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c38a29ea1bb346e99fd20806b37ff5e6\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\f7a4d2e40bc7484787fc60073573530c\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c38a29ea1bb346e99fd20806b37ff5e6\user data\app)
  Settings directory retained: True (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c38a29ea1bb346e99fd20806b37ff5e6\user data)
PASS uninstall completed.
PASS Uninstall removes the directory and manifest.
PASS Uninstall removes the startup value.
PASS Default uninstall preserves user settings byte for byte.
PASS Default uninstall retains settings originally inside the application directory.
Installation already absent: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c38a29ea1bb346e99fd20806b37ff5e6\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\f7a4d2e40bc7484787fc60073573530c\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c38a29ea1bb346e99fd20806b37ff5e6\user data\app)
  Settings directory retained: True (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c38a29ea1bb346e99fd20806b37ff5e6\user data)
PASS uninstall completed.
PASS Repeated uninstall succeeds and preserves settings.
PASS installed LumaDeck 9.8.7 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c38a29ea1bb346e99fd20806b37ff5e6\user data\app
Startup: False (HKCU:\Software\LumaDeck\TestRun\f7a4d2e40bc7484787fc60073573530c\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c38a29ea1bb346e99fd20806b37ff5e6\user data\app\install.json
First installed UTC: 2026-10-15T01:38:49.1806353Z
SHA256 LumaDeck.exe A68B1B6EC93B071073F8A82C8E15E565A774E2837D8522C740EBEFAE9E4475C4
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS NoStartup skips startup registration.
PASS Reinstall restores retained native settings.
Removed installation: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c38a29ea1bb346e99fd20806b37ff5e6\user data\app
Purged settings directory: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c38a29ea1bb346e99fd20806b37ff5e6\user data
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\f7a4d2e40bc7484787fc60073573530c\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c38a29ea1bb346e99fd20806b37ff5e6\user data\app)
  Settings directory retained: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c38a29ea1bb346e99fd20806b37ff5e6\user data)
PASS uninstall completed.
PASS PurgeSettings removes application and settings directories.
PASS PurgeSettings leaves no startup value.
Installation already absent: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c38a29ea1bb346e99fd20806b37ff5e6\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\f7a4d2e40bc7484787fc60073573530c\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c38a29ea1bb346e99fd20806b37ff5e6\user data\app)
  Settings directory retained: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c38a29ea1bb346e99fd20806b37ff5e6\user data)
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
METRIC aperture-performance shell-first-frame-ms=42 first-useful-ms=4 replacement-workers=2 timeout-workers=2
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
NOTE unrelated desktop foreground HWND=328208; fixture foreground=329546 focus=329546.
NOTE unrelated desktop foreground HWND=328208; fixture foreground=329546 focus=329546.
NOTE unrelated desktop foreground HWND=328208; fixture foreground=1312540 focus=1312540.
NOTE unrelated desktop foreground HWND=328208; fixture foreground=1312540 focus=1312540.
NOTE unrelated desktop foreground HWND=328208; fixture foreground=1378076 focus=1378076.
NOTE unrelated desktop foreground HWND=328208; fixture foreground=1378076 focus=1378076.
NOTE unrelated desktop foreground HWND=328208; fixture foreground=1246934 focus=1246934.
NOTE unrelated desktop foreground HWND=328208; fixture foreground=1246934 focus=1246934.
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
METRIC wpf-first-frame-warmup-ms=2
METRIC shell-first-frame-ms=54
METRIC shell-first-frame-blank-percent=0.00
METRIC shell-first-frame-phases constructed=39 layout=42 measure=41 arrange=42 checkpoint=46 rendered=54
METRIC monitor-row-heights-100% ready=189 loading=189
METRIC monitor-row-heights-125% ready=236.25 loading=236.25
METRIC monitor-row-heights-150% ready=283.5 loading=283.5
METRIC monitor-row-heights-200% ready=378 loading=378
METRIC advanced-disclosure native-reads=2
METRIC pending interval-ms=250 observed-ms=280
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
verify exit=0
```

第 2 次完整原始输出：

```text
== Close existing tray instance ==
== Build production executable ==
== Installer lifecycle ==
PASS Installer entry point exists.
PASS Uninstaller entry point exists.
PASS Uninstaller rejects an installation nested inside retained settings.
PASS Installer rejects a target nested inside retained settings before staging a release.
PASS Installer rejects a target containing retained settings before changing files.
PASS Uninstaller rejects overlapping retention paths without deleting native settings.
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c117042c9c6b441cbcffec0c5e92b957\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\16c38b6a11004a188ff557f83216dde4\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c117042c9c6b441cbcffec0c5e92b957\user data\app\install.json
First installed UTC: 2026-10-15T01:47:46.1702645Z
SHA256 LumaDeck.exe CC662FC421881D96EB38CDABE16E107917123FC6800BDFF19933CF20C8D3AF37
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Install directory exists.
PASS Startup value uses the requested test key and quoted executable.
PASS Manifest version, directory and startup match the installation.
PASS First install timestamp is current UTC.
PASS Only runtime payload and manifest were copied; sources, scripts and private directories were excluded.
PASS Installed bytes and manifest SHA256 match: LumaDeck.exe
PASS Installed bytes and manifest SHA256 match: LumaDeck.exe.config
PASS installed LumaDeck 9.8.7 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c117042c9c6b441cbcffec0c5e92b957\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\16c38b6a11004a188ff557f83216dde4\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c117042c9c6b441cbcffec0c5e92b957\user data\app\install.json
First installed UTC: 2026-10-15T01:47:46.1702645Z
SHA256 LumaDeck.exe DB9C322A4154E53465F57A8C4300F0E640CFD80B87D6498CC4B4868BFC4F9C88
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Upgrade retains the original installedAtUtc.
PASS Upgrade updates the actual release version.
PASS Upgrade updates manifest hashes and installed bytes.
PASS Upgrade preserves native runtime settings.
Preserved native settings: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c117042c9c6b441cbcffec0c5e92b957\user data\runtime\settings
Removed installation: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c117042c9c6b441cbcffec0c5e92b957\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\16c38b6a11004a188ff557f83216dde4\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c117042c9c6b441cbcffec0c5e92b957\user data\app)
  Settings directory retained: True (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c117042c9c6b441cbcffec0c5e92b957\user data)
PASS uninstall completed.
PASS Uninstall removes the directory and manifest.
PASS Uninstall removes the startup value.
PASS Default uninstall preserves user settings byte for byte.
PASS Default uninstall retains settings originally inside the application directory.
Installation already absent: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c117042c9c6b441cbcffec0c5e92b957\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\16c38b6a11004a188ff557f83216dde4\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c117042c9c6b441cbcffec0c5e92b957\user data\app)
  Settings directory retained: True (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c117042c9c6b441cbcffec0c5e92b957\user data)
PASS uninstall completed.
PASS Repeated uninstall succeeds and preserves settings.
PASS installed LumaDeck 9.8.7 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c117042c9c6b441cbcffec0c5e92b957\user data\app
Startup: False (HKCU:\Software\LumaDeck\TestRun\16c38b6a11004a188ff557f83216dde4\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c117042c9c6b441cbcffec0c5e92b957\user data\app\install.json
First installed UTC: 2026-10-15T01:47:51.3346848Z
SHA256 LumaDeck.exe DB9C322A4154E53465F57A8C4300F0E640CFD80B87D6498CC4B4868BFC4F9C88
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS NoStartup skips startup registration.
PASS Reinstall restores retained native settings.
Removed installation: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c117042c9c6b441cbcffec0c5e92b957\user data\app
Purged settings directory: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c117042c9c6b441cbcffec0c5e92b957\user data
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\16c38b6a11004a188ff557f83216dde4\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c117042c9c6b441cbcffec0c5e92b957\user data\app)
  Settings directory retained: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c117042c9c6b441cbcffec0c5e92b957\user data)
PASS uninstall completed.
PASS PurgeSettings removes application and settings directories.
PASS PurgeSettings leaves no startup value.
Installation already absent: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c117042c9c6b441cbcffec0c5e92b957\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\16c38b6a11004a188ff557f83216dde4\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c117042c9c6b441cbcffec0c5e92b957\user data\app)
  Settings directory retained: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-c117042c9c6b441cbcffec0c5e92b957\user data)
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
METRIC aperture-performance shell-first-frame-ms=48 first-useful-ms=5 replacement-workers=2 timeout-workers=2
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
NOTE unrelated desktop foreground HWND=526230; fixture foreground=526332 focus=526332.
NOTE unrelated desktop foreground HWND=526230; fixture foreground=526332 focus=526332.
NOTE unrelated desktop foreground HWND=526230; fixture foreground=1246924 focus=1246924.
NOTE unrelated desktop foreground HWND=526230; fixture foreground=1246924 focus=1246924.
NOTE unrelated desktop foreground HWND=526230; fixture foreground=1312460 focus=1312460.
NOTE unrelated desktop foreground HWND=526230; fixture foreground=1312460 focus=1312460.
NOTE unrelated desktop foreground HWND=526230; fixture foreground=591788 focus=591788.
NOTE unrelated desktop foreground HWND=526230; fixture foreground=591788 focus=591788.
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
METRIC shell-first-frame-ms=61
METRIC shell-first-frame-blank-percent=0.00
METRIC shell-first-frame-phases constructed=32 layout=35 measure=34 arrange=35 checkpoint=49 rendered=61
METRIC monitor-row-heights-100% ready=189 loading=189
METRIC monitor-row-heights-125% ready=236.25 loading=236.25
METRIC monitor-row-heights-150% ready=283.5 loading=283.5
METRIC monitor-row-heights-200% ready=378 loading=378
METRIC advanced-disclosure native-reads=2
METRIC pending interval-ms=250 observed-ms=265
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
verify exit=0
```

第 3 次完整原始输出：

```text
== Close existing tray instance ==
== Build production executable ==
== Installer lifecycle ==
PASS Installer entry point exists.
PASS Uninstaller entry point exists.
PASS Uninstaller rejects an installation nested inside retained settings.
PASS Installer rejects a target nested inside retained settings before staging a release.
PASS Installer rejects a target containing retained settings before changing files.
PASS Uninstaller rejects overlapping retention paths without deleting native settings.
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a669672500a84617a8cde380c42ac5a5\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\05682cf1b25f436ea483b0df3ca55f78\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a669672500a84617a8cde380c42ac5a5\user data\app\install.json
First installed UTC: 2026-10-15T01:56:03.4393114Z
SHA256 LumaDeck.exe 541B5426F164DED26DE112C44BE0FD9F3CFBD5760AA5B57B8AB403307959FA70
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Install directory exists.
PASS Startup value uses the requested test key and quoted executable.
PASS Manifest version, directory and startup match the installation.
PASS First install timestamp is current UTC.
PASS Only runtime payload and manifest were copied; sources, scripts and private directories were excluded.
PASS Installed bytes and manifest SHA256 match: LumaDeck.exe
PASS Installed bytes and manifest SHA256 match: LumaDeck.exe.config
PASS installed LumaDeck 9.8.7 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a669672500a84617a8cde380c42ac5a5\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\05682cf1b25f436ea483b0df3ca55f78\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a669672500a84617a8cde380c42ac5a5\user data\app\install.json
First installed UTC: 2026-10-15T01:56:03.4393114Z
SHA256 LumaDeck.exe 035E9A28E80EF798F634F16FC6B0CA382F3FCA26A0B8C350DAADC0EC45000951
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Upgrade retains the original installedAtUtc.
PASS Upgrade updates the actual release version.
PASS Upgrade updates manifest hashes and installed bytes.
PASS Upgrade preserves native runtime settings.
Preserved native settings: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a669672500a84617a8cde380c42ac5a5\user data\runtime\settings
Removed installation: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a669672500a84617a8cde380c42ac5a5\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\05682cf1b25f436ea483b0df3ca55f78\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a669672500a84617a8cde380c42ac5a5\user data\app)
  Settings directory retained: True (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a669672500a84617a8cde380c42ac5a5\user data)
PASS uninstall completed.
PASS Uninstall removes the directory and manifest.
PASS Uninstall removes the startup value.
PASS Default uninstall preserves user settings byte for byte.
PASS Default uninstall retains settings originally inside the application directory.
Installation already absent: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a669672500a84617a8cde380c42ac5a5\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\05682cf1b25f436ea483b0df3ca55f78\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a669672500a84617a8cde380c42ac5a5\user data\app)
  Settings directory retained: True (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a669672500a84617a8cde380c42ac5a5\user data)
PASS uninstall completed.
PASS Repeated uninstall succeeds and preserves settings.
PASS installed LumaDeck 9.8.7 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a669672500a84617a8cde380c42ac5a5\user data\app
Startup: False (HKCU:\Software\LumaDeck\TestRun\05682cf1b25f436ea483b0df3ca55f78\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a669672500a84617a8cde380c42ac5a5\user data\app\install.json
First installed UTC: 2026-10-15T01:56:08.6549757Z
SHA256 LumaDeck.exe 035E9A28E80EF798F634F16FC6B0CA382F3FCA26A0B8C350DAADC0EC45000951
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS NoStartup skips startup registration.
PASS Reinstall restores retained native settings.
Removed installation: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a669672500a84617a8cde380c42ac5a5\user data\app
Purged settings directory: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a669672500a84617a8cde380c42ac5a5\user data
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\05682cf1b25f436ea483b0df3ca55f78\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a669672500a84617a8cde380c42ac5a5\user data\app)
  Settings directory retained: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a669672500a84617a8cde380c42ac5a5\user data)
PASS uninstall completed.
PASS PurgeSettings removes application and settings directories.
PASS PurgeSettings leaves no startup value.
Installation already absent: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a669672500a84617a8cde380c42ac5a5\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\05682cf1b25f436ea483b0df3ca55f78\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a669672500a84617a8cde380c42ac5a5\user data\app)
  Settings directory retained: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a669672500a84617a8cde380c42ac5a5\user data)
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
METRIC aperture-performance shell-first-frame-ms=54 first-useful-ms=3 replacement-workers=2 timeout-workers=2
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
NOTE unrelated desktop foreground HWND=1443532; fixture foreground=329824 focus=329824.
NOTE unrelated desktop foreground HWND=1443532; fixture foreground=329824 focus=329824.
NOTE unrelated desktop foreground HWND=1443532; fixture foreground=2295612 focus=2295612.
NOTE unrelated desktop foreground HWND=1443532; fixture foreground=2295612 focus=2295612.
NOTE unrelated desktop foreground HWND=1443532; fixture foreground=2361148 focus=2361148.
NOTE unrelated desktop foreground HWND=1443532; fixture foreground=2361148 focus=2361148.
NOTE unrelated desktop foreground HWND=1443532; fixture foreground=2295728 focus=2295728.
NOTE unrelated desktop foreground HWND=1443532; fixture foreground=2295728 focus=2295728.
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
METRIC shell-first-frame-ms=51
METRIC shell-first-frame-blank-percent=0.00
METRIC shell-first-frame-phases constructed=27 layout=30 measure=29 arrange=30 checkpoint=43 rendered=51
METRIC monitor-row-heights-100% ready=189 loading=189
METRIC monitor-row-heights-125% ready=236.25 loading=236.25
METRIC monitor-row-heights-150% ready=283.5 loading=283.5
METRIC monitor-row-heights-200% ready=378 loading=378
METRIC advanced-disclosure native-reads=2
METRIC pending interval-ms=250 observed-ms=271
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
verify exit=0
```

### 6. 同尺寸亮/暗前后证据与检查

修改前执行：`powershell -ExecutionPolicy Bypass -File .\verify-static-ui-render.ps1`。

```text
PASS static production-control matrix rendered 344 cases (15864105 bytes; manifest 335940E656EE0FF4AF116AAD04869C499035B4DFEC2FD90FB4C57928C4B22DCC) to C:\Users\12547\Desktop\LumaDeck\runtime\diagnostics\static-matrix without entering the visible virtual desktop, changing foreground focus, injecting input, or reading monitor hardware.
METRIC static-flyout-corners samples=16 production-contract=required first=flyout-normal-en-light-100=#FFF9FAFB,#FFF9FAFB,#FFF9FAFB,#FFF9FAFB
static-before exit=0
```

修改后使用带前台干扰全量门禁执行的同一静态矩阵。复制 `flyout-commands-en-light-100.png` / `flyout-commands-en-dark-100.png` 后，以 `System.Drawing.Image` 核对尺寸，以 `Get-FileHash -Algorithm SHA256` 核对前后文件。

| 主题 | Before | After |
|---|---|---|
| 亮 | [before-light.png](../../runtime/diagnostics/r06-evidence/before-light.png) | [after-light.png](../../runtime/diagnostics/r06-evidence/after-light.png) |
| 暗 | [before-dark.png](../../runtime/diagnostics/r06-evidence/before-dark.png) | [after-dark.png](../../runtime/diagnostics/r06-evidence/after-dark.png) |

```text
PASS light before/after dimensions=380x315; SHA256=83EB9701105413CEFF70BB276BAC1C7999CABE7EF8E467368780D00DB2C0D2BE
PASS dark before/after dimensions=380x315; SHA256=9DD95591042360F41CE5694DAD79F8E1AB2C24B3A7A46AF8B4D78855CB7E70D5
```

四次全量门禁均执行全部 **42 个默认 Invoke-Step**，未减少步骤。任务指定的是默认门禁；不声称完成 `-InteractiveGui` 生产托盘交互或真实显示器硬件验收。Impeccable context 已通过技能内 `scripts/impeccable.cmd context` 执行；保留有意扩展的 Platform: windows。本轮无产品 UI 编辑。`git diff --check -- verify-ui-runtime.ps1` 通过。包含本报告的 `git diff --cached --check` 仅提示上述三份预期失败原始输出中的六处行尾空格（PowerShell 原生错误排版）；为逐字保留证据，未修剪日志行尾，源码没有空白错误。

```text
verified-script-sha256=27B3B3C4CE14926238A6047090F2128C64A9A01C557E53FEB79F42FD47F16C52
```

## 遗留与风险

- 当前夹具目标 WPF 窗口均同步创建于同一 UI 线程，并核对 HWND 属于当前进程；若未来引入第二条 UI 线程，应显式扩展它的活动/焦点基线。
- 静态渲染等其它脚本也有整机前台比较，本轮不在白名单内，不修改；本次门禁均通过。干扰特意覆盖目标 ui-runtime 步骤，不能声称其它脚本也已对持续桌面干扰免疫。
- 锚点只存在于验证进程，始终离屏，无键盘输入注入、无真实显示器控制。关闭断言之前不得新增焦点修复，否则会掩盖错误。
- 原始日志、截图置于既有忽略的 runtime 目录；必做验收原始输出均在报告内联保存。截图作为本地验收产物，不提交，也不新增忽略规则。
- 未发现需要停止的范围外第四条红项，未顺手修复其它代码。

## 提交

唯一提交信息，完全按任务书：

```text
test: R06 - scope ui-runtime focus assertion to the fixture's own windows
```

Commit hash：本报告所在的唯一 R06 提交。完整 40 位 hash 的精确解析命令：

```powershell
git log -1 --format=%H -- docs/project-completeness/R06-load-sensitivity.md
```

提交后实际 hash 同时保存于 [commit.txt](../../runtime/diagnostics/r06-evidence/commit.txt)，并在最终交付消息给出。沿用 R05 的报告约定：包含自身报告字节的单一提交无法在报告内嵌自身最终 hash（写入会再次改变 hash），因此用精确自引用及提交后 hash 文件，避免编造 hash、额外提交或留下未提交报告。

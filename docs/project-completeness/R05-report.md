# R05 — 每用户安装生命周期验收报告

日期：2026-10-12。任务书：[R05-install-lifecycle.md](R05-install-lifecycle.md)。工作目录：`C:\Users\12547\Desktop\LumaDeck`。基线提交：`38e8be3`。

## 目标与范围

完成每用户安装、原地升级、干净卸载、HKCU 登录启动项和无人值守沙盒安装门禁。只新增 `install.ps1`、`uninstall.ps1`、`verify-installer.ps1`、`docs/INSTALL.md`、本报告；修改 README 的安装节、CHANGELOG 一条记录和 verify-release 一行门禁调用。任务书原有未跟踪状态保持，未加入本轮提交。

未修改任何 C#、硬件链、XAML、第三方依赖、构建入口、设计文档、AGENTS、.gitignore、其他既有验证脚本或 `docs/ui-upgrade`。遵照 R05 指定的报告位置与 commit 信息，不另建 UI 轮报告或使用 UI commit 信息。

## 修改前证据与设计取舍

- P1：仓库没有安装、卸载和沙盒安装门禁脚本；初始 test-first 执行因安装入口缺失退出 1，见下面原始输出。
- P1：`Services.cs` 的现有设置路径是 exe 所在目录的 `runtime\settings`；直接删除 app 会删除设置及其内的预设/显示器覆盖。普通卸载先把这部分内容保存到设置根下的 `runtime\settings` 并核对 SHA256，重装恢复；升级保留已安装 runtime，而源目录 runtime 始终不属于发布复制清单。
- P2：启动项命令需要明确引用带空格的安装路径；门禁使用含空格的源/安装/设置路径，核对双引号和真实测试注册表值。

选用系统 PowerShell 5.1 + HKCU 注册表，无需 Inno/MSI 或第三方安装器。当前单 exe/WPF 工具不需要机器级安装服务；可审阅脚本、同盘暂存切换、manifest 哈希、显式清理与测试隔离足以覆盖本轮范围。所有本轮脚本为 UTF-8 BOM、注释和输出为英文。verify-release 的唯一逻辑改动是一行 `Invoke-Step` 调用，同时补 BOM 以满足本轮脚本编码约束。

安装默认 `%LOCALAPPDATA%\LumaDeck\app`，允许绝对 `-InstallDir`、`-SourceDir`、`-SettingsDir` 覆盖；启动项为 HKCU Run 的 `LumaDeck` 字符串值。`-NoStartup` 跳过登记并清除本安装原有值。manifest 版本来自 exe 产品版本，不执行 exe 获取版本；升级保留首次 UTC 时间并刷新版本与全部发布文件 SHA256。文件替换/注册表失败时尝试回滚，访问失败显式返回 1，不请求提升权限。

卸载限定安装路径对应进程，先 CloseMainWindow，等待 5 秒后才 Stop-Process；默认保留设置，明确 `-PurgeSettings` 才删除专用设置根。拒绝未经 manifest 标记的既有目录、路径不匹配、重解析点、系统/广泛用户根路径和安装/设置保留路径的双向重叠。结束打印三项剩余清单；重复卸载成功。

沙盒门禁使用 TEMP 唯一目录和 `HKCU\Software\LumaDeck\TestRun\<GUID>` 唯一测试子键，所有生命周期调用显式传隔离参数。复制实际发布 exe，但不启动它；升级用系统 csc 编译一个不执行的 `9.8.7` 测试 exe，证明实际版本与文件哈希发生变化。测试涵盖排除项、manifest、安装/注册表/哈希、幂等升级、非空设置保留、重装恢复、NoStartup、PurgeSettings、重复卸载和非法路径拒绝。finally 清理沙盒与测试子键，返回 0/1；从不写真实 Windows Run 键、不操作桌面、不注入输入、不读显示器硬件。

## 验收命令与原始输出

所有命令在仓库根目录串行运行；日志位置：[runtime/diagnostics/r05-evidence](../../runtime/diagnostics/r05-evidence/)。以下完整输出从实际捕获日志直接嵌入；构建成功无编译器输出。

### 1. 构建

```powershell
Get-Process LumaDeck -ErrorAction SilentlyContinue | Stop-Process
cmd /c build-exe.cmd
```

```text
(no compiler output)
Exit code: 0
```

### 2. 安装沙盒门禁

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-installer.ps1
```

```text
PASS Installer entry point exists.
PASS Uninstaller entry point exists.
PASS Uninstaller rejects an installation nested inside retained settings.
PASS Installer rejects a target nested inside retained settings before staging a release.
PASS Installer rejects a target containing retained settings before changing files.
PASS Uninstaller rejects overlapping retention paths without deleting native settings.
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a5e8bc082bcd4bbd9524ded8b63a81b7\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\8c8441a797144b82aa0d696a6ccdb615\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a5e8bc082bcd4bbd9524ded8b63a81b7\user data\app\install.json
First installed UTC: 2026-10-12T13:25:57.1918086Z
SHA256 LumaDeck.exe 07D3089E83B7A5C08DADEB9B09D7D6FB9237E3DC2730627A1E36F736E2F4A5E7
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Install directory exists.
PASS Startup value uses the requested test key and quoted executable.
PASS Manifest version, directory and startup match the installation.
PASS First install timestamp is current UTC.
PASS Only runtime payload and manifest were copied; sources, scripts and private directories were excluded.
PASS Installed bytes and manifest SHA256 match: LumaDeck.exe
PASS Installed bytes and manifest SHA256 match: LumaDeck.exe.config
PASS installed LumaDeck 9.8.7 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a5e8bc082bcd4bbd9524ded8b63a81b7\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\8c8441a797144b82aa0d696a6ccdb615\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a5e8bc082bcd4bbd9524ded8b63a81b7\user data\app\install.json
First installed UTC: 2026-10-12T13:25:57.1918086Z
SHA256 LumaDeck.exe 4A8C0570DC444B326978283FE032CB28A92F398FC530001C107B5BB0BCC442D9
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Upgrade retains the original installedAtUtc.
PASS Upgrade updates the actual release version.
PASS Upgrade updates manifest hashes and installed bytes.
PASS Upgrade preserves native runtime settings.
Preserved native settings: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a5e8bc082bcd4bbd9524ded8b63a81b7\user data\runtime\settings
Removed installation: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a5e8bc082bcd4bbd9524ded8b63a81b7\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\8c8441a797144b82aa0d696a6ccdb615\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a5e8bc082bcd4bbd9524ded8b63a81b7\user data\app)
  Settings directory retained: True (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a5e8bc082bcd4bbd9524ded8b63a81b7\user data)
PASS uninstall completed.
PASS Uninstall removes the directory and manifest.
PASS Uninstall removes the startup value.
PASS Default uninstall preserves user settings byte for byte.
PASS Default uninstall retains settings originally inside the application directory.
Installation already absent: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a5e8bc082bcd4bbd9524ded8b63a81b7\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\8c8441a797144b82aa0d696a6ccdb615\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a5e8bc082bcd4bbd9524ded8b63a81b7\user data\app)
  Settings directory retained: True (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a5e8bc082bcd4bbd9524ded8b63a81b7\user data)
PASS uninstall completed.
PASS Repeated uninstall succeeds and preserves settings.
PASS installed LumaDeck 9.8.7 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a5e8bc082bcd4bbd9524ded8b63a81b7\user data\app
Startup: False (HKCU:\Software\LumaDeck\TestRun\8c8441a797144b82aa0d696a6ccdb615\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a5e8bc082bcd4bbd9524ded8b63a81b7\user data\app\install.json
First installed UTC: 2026-10-12T13:25:59.5554210Z
SHA256 LumaDeck.exe 4A8C0570DC444B326978283FE032CB28A92F398FC530001C107B5BB0BCC442D9
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS NoStartup skips startup registration.
PASS Reinstall restores retained native settings.
Removed installation: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a5e8bc082bcd4bbd9524ded8b63a81b7\user data\app
Purged settings directory: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a5e8bc082bcd4bbd9524ded8b63a81b7\user data
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\8c8441a797144b82aa0d696a6ccdb615\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a5e8bc082bcd4bbd9524ded8b63a81b7\user data\app)
  Settings directory retained: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a5e8bc082bcd4bbd9524ded8b63a81b7\user data)
PASS uninstall completed.
PASS PurgeSettings removes application and settings directories.
PASS PurgeSettings leaves no startup value.
Installation already absent: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a5e8bc082bcd4bbd9524ded8b63a81b7\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\8c8441a797144b82aa0d696a6ccdb615\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a5e8bc082bcd4bbd9524ded8b63a81b7\user data\app)
  Settings directory retained: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-a5e8bc082bcd4bbd9524ded8b63a81b7\user data)
PASS uninstall completed.
PASS installer lifecycle verified entirely in an isolated filesystem and HKCU test key; no application was launched.
PASS sandbox and test registry key cleaned.
Exit code: 0
```

### 3. 全量默认 release 门禁

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-release.ps1
```

完整运行默认门禁，包括新安装门禁和全部原有默认步骤，未跳过或修改任何已有步骤。任务书所述 45 条并非当前默认模式 Invoke-Step 数量；下面保留真实的全部输出，不改写统计。InteractiveGui 属于原有显式选项，本次按任务书的无参数命令执行。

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
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-2bfca957702e44d7974f2d2a3f48c211\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\27d3e56b61a2408395a494800dbea158\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-2bfca957702e44d7974f2d2a3f48c211\user data\app\install.json
First installed UTC: 2026-10-12T13:26:11.3483592Z
SHA256 LumaDeck.exe 32D5005E8FC237D0DEAA134CA519702C97BB062A038B66078F3A57696ACC972A
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Install directory exists.
PASS Startup value uses the requested test key and quoted executable.
PASS Manifest version, directory and startup match the installation.
PASS First install timestamp is current UTC.
PASS Only runtime payload and manifest were copied; sources, scripts and private directories were excluded.
PASS Installed bytes and manifest SHA256 match: LumaDeck.exe
PASS Installed bytes and manifest SHA256 match: LumaDeck.exe.config
PASS installed LumaDeck 9.8.7 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-2bfca957702e44d7974f2d2a3f48c211\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\27d3e56b61a2408395a494800dbea158\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-2bfca957702e44d7974f2d2a3f48c211\user data\app\install.json
First installed UTC: 2026-10-12T13:26:11.3483592Z
SHA256 LumaDeck.exe B34186FA28D75156990C876188BB305B5A04C4BA25F1600F60619837AC67EA14
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Upgrade retains the original installedAtUtc.
PASS Upgrade updates the actual release version.
PASS Upgrade updates manifest hashes and installed bytes.
PASS Upgrade preserves native runtime settings.
Preserved native settings: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-2bfca957702e44d7974f2d2a3f48c211\user data\runtime\settings
Removed installation: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-2bfca957702e44d7974f2d2a3f48c211\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\27d3e56b61a2408395a494800dbea158\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-2bfca957702e44d7974f2d2a3f48c211\user data\app)
  Settings directory retained: True (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-2bfca957702e44d7974f2d2a3f48c211\user data)
PASS uninstall completed.
PASS Uninstall removes the directory and manifest.
PASS Uninstall removes the startup value.
PASS Default uninstall preserves user settings byte for byte.
PASS Default uninstall retains settings originally inside the application directory.
Installation already absent: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-2bfca957702e44d7974f2d2a3f48c211\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\27d3e56b61a2408395a494800dbea158\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-2bfca957702e44d7974f2d2a3f48c211\user data\app)
  Settings directory retained: True (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-2bfca957702e44d7974f2d2a3f48c211\user data)
PASS uninstall completed.
PASS Repeated uninstall succeeds and preserves settings.
PASS installed LumaDeck 9.8.7 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-2bfca957702e44d7974f2d2a3f48c211\user data\app
Startup: False (HKCU:\Software\LumaDeck\TestRun\27d3e56b61a2408395a494800dbea158\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-2bfca957702e44d7974f2d2a3f48c211\user data\app\install.json
First installed UTC: 2026-10-12T13:26:13.8483327Z
SHA256 LumaDeck.exe B34186FA28D75156990C876188BB305B5A04C4BA25F1600F60619837AC67EA14
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS NoStartup skips startup registration.
PASS Reinstall restores retained native settings.
Removed installation: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-2bfca957702e44d7974f2d2a3f48c211\user data\app
Purged settings directory: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-2bfca957702e44d7974f2d2a3f48c211\user data
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\27d3e56b61a2408395a494800dbea158\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-2bfca957702e44d7974f2d2a3f48c211\user data\app)
  Settings directory retained: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-2bfca957702e44d7974f2d2a3f48c211\user data)
PASS uninstall completed.
PASS PurgeSettings removes application and settings directories.
PASS PurgeSettings leaves no startup value.
Installation already absent: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-2bfca957702e44d7974f2d2a3f48c211\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\27d3e56b61a2408395a494800dbea158\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-2bfca957702e44d7974f2d2a3f48c211\user data\app)
  Settings directory retained: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-2bfca957702e44d7974f2d2a3f48c211\user data)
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
METRIC aperture-performance shell-first-frame-ms=45 first-useful-ms=3 replacement-workers=2 timeout-workers=2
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
METRIC shell-first-frame-phases constructed=32 layout=35 measure=34 arrange=35 checkpoint=37 rendered=45
METRIC monitor-row-heights-100% ready=189 loading=189
METRIC monitor-row-heights-125% ready=236.25 loading=236.25
METRIC monitor-row-heights-150% ready=283.5 loading=283.5
METRIC monitor-row-heights-200% ready=378 loading=378
METRIC advanced-disclosure native-reads=2
METRIC pending interval-ms=250 observed-ms=253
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
Exit code: 0
```

### 4. 反向验证：错误启动项名称会红，还原后复绿

只临时将 install.ps1 实际启动项写入行中的 `-Name 'LumaDeck'` 改为 `-Name 'LumaDeckWrong'`，测试自身的正确名称断言不变；变异仅命中启动项写入位置。保存原文件字节，finally 按字节还原，并核对脚本 SHA256 相同。变异未提交。两次均运行：

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-installer.ps1
```

错误名称时的完整输出：

```text
PASS Installer entry point exists.
PASS Uninstaller entry point exists.
PASS Uninstaller rejects an installation nested inside retained settings.
PASS Installer rejects a target nested inside retained settings before staging a release.
PASS Installer rejects a target containing retained settings before changing files.
PASS Uninstaller rejects overlapping retention paths without deleting native settings.
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-042312e271b544cc9dd536ac7f69705c\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\fcda4c3dad47422784eb6455caf1f624\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-042312e271b544cc9dd536ac7f69705c\user data\app\install.json
First installed UTC: 2026-10-12T13:26:02.7945505Z
SHA256 LumaDeck.exe 07D3089E83B7A5C08DADEB9B09D7D6FB9237E3DC2730627A1E36F736E2F4A5E7
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Install directory exists.
FAIL installer verification: Property LumaDeck does not exist at path HKEY_CURRENT_USER\Software\LumaDeck\TestRun\fcda4c3dad47422784eb6455caf1f624.
PASS sandbox and test registry key cleaned.
Exit code: 1
```

还原后的完整输出：

```text
PASS Installer entry point exists.
PASS Uninstaller entry point exists.
PASS Uninstaller rejects an installation nested inside retained settings.
PASS Installer rejects a target nested inside retained settings before staging a release.
PASS Installer rejects a target containing retained settings before changing files.
PASS Uninstaller rejects overlapping retention paths without deleting native settings.
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-f8c9d4604c9b4b729bcd25a39f145c9e\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\d5c0a75e6d6a441faf4c2d590aea8197\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-f8c9d4604c9b4b729bcd25a39f145c9e\user data\app\install.json
First installed UTC: 2026-10-12T13:26:05.2896375Z
SHA256 LumaDeck.exe 07D3089E83B7A5C08DADEB9B09D7D6FB9237E3DC2730627A1E36F736E2F4A5E7
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Install directory exists.
PASS Startup value uses the requested test key and quoted executable.
PASS Manifest version, directory and startup match the installation.
PASS First install timestamp is current UTC.
PASS Only runtime payload and manifest were copied; sources, scripts and private directories were excluded.
PASS Installed bytes and manifest SHA256 match: LumaDeck.exe
PASS Installed bytes and manifest SHA256 match: LumaDeck.exe.config
PASS installed LumaDeck 9.8.7 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-f8c9d4604c9b4b729bcd25a39f145c9e\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\d5c0a75e6d6a441faf4c2d590aea8197\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-f8c9d4604c9b4b729bcd25a39f145c9e\user data\app\install.json
First installed UTC: 2026-10-12T13:26:05.2896375Z
SHA256 LumaDeck.exe D48C7E1CA2FDD19546BA835A74CCE3CF377B60F7AD38451C2E3F6DDB1EFE44E8
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Upgrade retains the original installedAtUtc.
PASS Upgrade updates the actual release version.
PASS Upgrade updates manifest hashes and installed bytes.
PASS Upgrade preserves native runtime settings.
Preserved native settings: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-f8c9d4604c9b4b729bcd25a39f145c9e\user data\runtime\settings
Removed installation: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-f8c9d4604c9b4b729bcd25a39f145c9e\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\d5c0a75e6d6a441faf4c2d590aea8197\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-f8c9d4604c9b4b729bcd25a39f145c9e\user data\app)
  Settings directory retained: True (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-f8c9d4604c9b4b729bcd25a39f145c9e\user data)
PASS uninstall completed.
PASS Uninstall removes the directory and manifest.
PASS Uninstall removes the startup value.
PASS Default uninstall preserves user settings byte for byte.
PASS Default uninstall retains settings originally inside the application directory.
Installation already absent: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-f8c9d4604c9b4b729bcd25a39f145c9e\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\d5c0a75e6d6a441faf4c2d590aea8197\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-f8c9d4604c9b4b729bcd25a39f145c9e\user data\app)
  Settings directory retained: True (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-f8c9d4604c9b4b729bcd25a39f145c9e\user data)
PASS uninstall completed.
PASS Repeated uninstall succeeds and preserves settings.
PASS installed LumaDeck 9.8.7 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-f8c9d4604c9b4b729bcd25a39f145c9e\user data\app
Startup: False (HKCU:\Software\LumaDeck\TestRun\d5c0a75e6d6a441faf4c2d590aea8197\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-f8c9d4604c9b4b729bcd25a39f145c9e\user data\app\install.json
First installed UTC: 2026-10-12T13:26:07.4415449Z
SHA256 LumaDeck.exe D48C7E1CA2FDD19546BA835A74CCE3CF377B60F7AD38451C2E3F6DDB1EFE44E8
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS NoStartup skips startup registration.
PASS Reinstall restores retained native settings.
Removed installation: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-f8c9d4604c9b4b729bcd25a39f145c9e\user data\app
Purged settings directory: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-f8c9d4604c9b4b729bcd25a39f145c9e\user data
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\d5c0a75e6d6a441faf4c2d590aea8197\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-f8c9d4604c9b4b729bcd25a39f145c9e\user data\app)
  Settings directory retained: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-f8c9d4604c9b4b729bcd25a39f145c9e\user data)
PASS uninstall completed.
PASS PurgeSettings removes application and settings directories.
PASS PurgeSettings leaves no startup value.
Installation already absent: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-f8c9d4604c9b4b729bcd25a39f145c9e\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\d5c0a75e6d6a441faf4c2d590aea8197\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-f8c9d4604c9b4b729bcd25a39f145c9e\user data\app)
  Settings directory retained: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-f8c9d4604c9b4b729bcd25a39f145c9e\user data)
PASS uninstall completed.
PASS installer lifecycle verified entirely in an isolated filesystem and HKCU test key; no application was launched.
PASS sandbox and test registry key cleaned.
Exit code: 0
```

### 5. 真实路径安装 → 普通卸载

演练目标是实际 `C:\Users\12547\AppData\Local\LumaDeck\app`；使用默认真实 Run 键，不传 RegistryRoot、不传 PurgeSettings、不启动应用。开始前确认 app 和 LumaDeck 启动值不存在，安装后读取真实启动值并核对带引号的目标 exe 路径，保存实际 manifest；卸载后复查两项均不存在。

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

最终脚本的真实安装完整输出：

```text
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\LumaDeck\app
Startup: True (HKCU:\Software\Microsoft\Windows\CurrentVersion\Run\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\LumaDeck\app\install.json
First installed UTC: 2026-10-12T13:25:21.8895504Z
SHA256 LumaDeck.exe C77F5868A7B8F646D70925B02FDBE8C85E95C782DA8BC4C6F474BA6AE0633DC3
Exit code: 0
```

真实普通卸载完整输出：

```text
Removed installation: C:\Users\12547\AppData\Local\LumaDeck\app
Remaining items:
  Startup value exists: False (HKCU:\Software\Microsoft\Windows\CurrentVersion\Run\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\LumaDeck\app)
  Settings directory retained: True (C:\Users\12547\AppData\Local\LumaDeck)
PASS uninstall completed.
Exit code: 0
```

设置数据核对命令：

```powershell
$realRoot = Join-Path $env:LOCALAPPDATA 'LumaDeck'
Get-ChildItem -LiteralPath $realRoot -Recurse -Force -File |
    Sort-Object FullName | ForEach-Object {
        $_.FullName.Substring($realRoot.Length).TrimStart('\') + '|' +
        $_.Length + '|' + (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
    }
```

| 设置文件 | 演练前 SHA256 | 演练后 SHA256 | 对比 |
| --- | --- | --- | --- |
| 无文件（0 项） | 无 | 无 | 文件清单完全一致，0 → 0 |

真实用户目录在初次演练前不存在，没有可列举的真实设置、预设或覆盖文件。首次演练后保留了空设置根；最终复验前后均为空设置根。没有制造真实用户设置来充数。所有已有真实设置数据原样保留（本机为零项），非空 XML/预设/覆盖内容的保留另由沙盒哈希断言验证。完整清单保存为 `real-settings-before.txt` 与 `real-settings-after.txt`；两份均为空。演练后 app 和启动项已移除，空设置根按默认保留。

```text
PASS real drill: settings files unchanged before=0, after=0; app/startup absent; root retained=True
```

### 6. 编码、语法与边界回归

`[Management.Automation.Language.Parser]::ParseFile` 在 Windows PowerShell 5.1 下解析全部四个脚本，错误数为 0；首三字节全部 `EF-BB-BF`。`git diff --check` 退出 0。

代码审查发现自定义安装路径与保留目录重叠的问题；先用沙盒测试复现“安装目录包含保留路径”“反向嵌套”缺少拦截，再在两个脚本修改前置校验。最终四项双向重叠拒绝断言均通过；已有文件哈希未变。审查者仅作只读审查，没有修改文件或运行真实安装。

安装路径包含保留目录时的 test-first 原始输出：

```text
PASS Installer entry point exists.
PASS Uninstaller entry point exists.
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-0c28ef8e2afd4e4d8502d54c4ffb4536\overlap data\runtime
Startup: True (HKCU:\Software\LumaDeck\TestRun\d41c8d12d9c14b13b3d4dc0d52d89132\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-0c28ef8e2afd4e4d8502d54c4ffb4536\overlap data\runtime\install.json
First installed UTC: 2026-10-12T13:20:17.9978720Z
SHA256 LumaDeck.exe DDE789AC40FDBA2AE047840DE08FDE727A6F980ECDFC6CF5A816769BC8884BE3
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
FAIL installer verification: Installer rejects a target containing retained settings before changing files.
PASS sandbox and test registry key cleaned.
Exit code: 1
```

卸载数据丢失回归的原始输出：

```text
PASS Installer entry point exists.
PASS Uninstaller entry point exists.
FAIL install: Installation must not contain the retained settings directory.
Use a user-writable path; this installer never requests elevation.
Rollback completed.
PASS Installer rejects a target containing retained settings before changing files.
Preserved native settings: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-38be5b2dac504800aa701bda2bb4f342\overlap data\runtime\settings
Removed installation: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-38be5b2dac504800aa701bda2bb4f342\overlap data\runtime
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\9cb536d3a4e94a92bb7df607cbff88b5\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-38be5b2dac504800aa701bda2bb4f342\overlap data\runtime)
  Settings directory retained: True (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-38be5b2dac504800aa701bda2bb4f342\overlap data)
PASS uninstall completed.
FAIL installer verification: Uninstaller rejects overlapping retention paths without deleting native settings.
PASS sandbox and test registry key cleaned.
Exit code: 1
```

反向嵌套回归的原始输出：

```text
PASS Installer entry point exists.
PASS Uninstaller entry point exists.
Installation already absent: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-bfd5d2df1c504a5bac26dfd07f20b3b5\overlap data\runtime\settings\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\c0a4085362404ef9b5baca43602e46a1\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-bfd5d2df1c504a5bac26dfd07f20b3b5\overlap data\runtime\settings\app)
  Settings directory retained: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-bfd5d2df1c504a5bac26dfd07f20b3b5\overlap data)
PASS uninstall completed.
FAIL installer verification: Uninstaller rejects an installation nested inside retained settings.
PASS sandbox and test registry key cleaned.
Exit code: 1
```

初始缺失入口的 test-first 输出：

```text
FAIL installer verification: Installer entry point exists.
PASS sandbox and test registry key cleaned.
Exit code: 1
```

### 7. 前后视觉证据

本轮不编辑 UI。修改前单独运行 `powershell -ExecutionPolicy Bypass -File .\verify-static-ui-render.ps1`，修改后完整 release 门禁再次运行同一静态生产控件矩阵。344 张同条件 PNG 的 SHA256 全部相同；亮/暗显示页尺寸与像素哈希一致，不进入可见桌面、不触发硬件查询。

| 表面与条件 | 修改前 | 修改后 |
| --- | --- | --- |
| 显示页，light，en，100% | [before-light.png](../../runtime/diagnostics/r05-evidence/before-light.png) | [after-light.png](../../runtime/diagnostics/r05-evidence/after-light.png) |
| 显示页，dark，en，100% | [before-dark.png](../../runtime/diagnostics/r05-evidence/before-dark.png) | [after-dark.png](../../runtime/diagnostics/r05-evidence/after-dark.png) |

```text
PASS static rendering before: exit code 0
PASS static production-control matrix rendered 344 cases (15864105 bytes; manifest 335940E656EE0FF4AF116AAD04869C499035B4DFEC2FD90FB4C57928C4B22DCC) to C:\Users\12547\Desktop\LumaDeck\runtime\diagnostics\static-matrix without entering the visible virtual desktop, changing foreground focus, injecting input, or reading monitor hardware.
METRIC static-flyout-corners samples=16 production-contract=required first=flyout-normal-en-light-100=#FFF9FAFB,#FFF9FAFB,#FFF9FAFB,#FFF9FAFB
PASS before/after 344 PNG manifest hashes match: 335940E656EE0FF4AF116AAD04869C499035B4DFEC2FD90FB4C57928C4B22DCC
PASS light before/after dimensions=820x560; SHA256=B0F215E9B68BBB6E1A015228424B82CFECEA5F149466C2F703735D0E585556EA
PASS dark before/after dimensions=820x560; SHA256=F04736D7E0802B101F6AE99CB16939F4F7A3D3E81EB86B471FCA66B9E2FE5478
Default release Invoke-Step headers executed: 42
```

验证产物置于现有忽略的 runtime diagnostics，不新增忽略规则，不提交截图或沙盒产物；门禁自己的文件与注册表沙盒已清理。Impeccable context 本会话已执行（通过仓库技能内 scripts/impeccable.cmd），本轮无 UI 编辑。

## 遗留与风险

- 文件系统与注册表无法共同原子提交。脚本执行失败会尝试回滚；断电或清理/回滚权限故障可能留暂存或备份目录，需要按报错人工检查。
- 只读审查的次要项：若原 `LumaDeck` 启动值由外部工具写为 ExpandString 等非 String 类型，失败回滚当前会按 String 恢复其读取值，类型/环境变量展开形式可能变化。本脚本自身始终登记 String。此项记录为遗留，未扩大本轮关键修复范围。
- 卸载强制停止仅发生在 CloseMainWindow 的 5 秒等待超时后；未保存的编辑可能丢失。真实演练未运行生产 UI，因此本机生产进程的活动退出分支未实测，静态代码确认顺序；没有为验证而启动亮度硬件调用。
- 发布 DLL 通过同目录第一层清单选择；只应从可信干净发布目录安装。现有 ZIP 打包脚本不在白名单内，本轮未加入安装脚本，使用说明明确脚本需另取同版本仓库。
- 真实设置保留核对为零文件场景，不能将其表述为已有非空用户 XML 的真实迁移证明；非空数据及 native runtime 迁移在沙盒中有字节哈希证据。
- `-PurgeSettings` 明确删除整个专用设置根，包括放在其内的其他文件；默认从不清除该根。
- 全量默认门禁未发现既有红项；真实交互与显示器硬件验收不属于此次安装门禁。

## 提交

唯一提交信息（完全按任务书）：

```text
feat: R05 - per-user install, clean uninstall, and startup registration
```

Commit hash：本报告所在的唯一 R05 提交，准确解析命令为 `git log -1 --format=%H -- docs/project-completeness/R05-report.md`；提交后完整 hash 记录在 [commit.txt](../../runtime/diagnostics/r05-evidence/commit.txt)。单一提交中的文件无法嵌入包含自身字节的提交 hash（会改变 hash）；这里用精确自引用与提交后证据避免编造 hash、额外提交或留下未提交报告。

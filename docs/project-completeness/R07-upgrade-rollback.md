# R07 — 升级 / 降级 / 回滚（安装生命周期的第二轮）

> 依据：`docs/SELF_AUDIT_AND_PLAN.md` 的「Next phase」第 2 条剩余部分（R05 已做安装、卸载、启动项）。
> 优先级：**博士当次指令 > 本任务书 > AGENTS.md > 其他文档**。
> 本轮只做**安装生命周期的升级/降级/回滚**，不加功能、不动硬件调用链、不改 UI。

## 本轮目标

让 `install.ps1` / `uninstall.ps1` / `verify-installer.ps1` 支持并验证：

1. **同版本重装（幂等）**：重复 install 不改变 `installedAtUtc`，只刷新 `version` 与 `sha256`（R05 已有，本轮补断言）。
2. **升级**：`install.ps1 -Version <更高版本>` 覆盖安装时保留用户设置、更新 `install.json` 的 `version`/`sha256`/`updatedAtUtc`，并**备份**被覆盖的旧 `install.json`（`install.json.bak-<时间戳>`）。
3. **降级**：装一个更低 `-Version`，同样保留设置、更新 `install.json`、留备份；**不报错**，但要打印一行 `WARN downgrade <from> -> <to>`。
4. **回滚**：`install.ps1 -Rollback` —— 用最近的备份把 `install.json` 与 `app` 目录还原到上一个版本；**没有备份时必须明确失败**（退出码非 0、提示"没有可回滚的备份"），不得静默成功。
5. 以上四条全部写进 `verify-installer.ps1` 的**沙盒**流程里（用临时目录 + 测试注册表键，绝不碰真实的 `HKCU\...\Run` 与真实安装目录），并且**保留 R05 已有的全部断言**。

## 允许改动的文件（白名单）

- `install.ps1`、`uninstall.ps1`、`verify-installer.ps1`（仅围绕上述能力）。
- `docs/INSTALL.md`（补一节：升级/降级/回滚的用法与限制）。
- `docs/project-completeness/R07-upgrade-rollback.md`（本轮报告）。

**其它一律不动**：不改任何 `*.cs`、不动 `docs/ui-upgrade/**`、不改 `PRODUCT.md`/`DESIGN.md`/`AGENTS.md`、不改构建脚本、不加第三方依赖、不改 `.gitignore`。

## 约束

- 纯 **PowerShell 5.1** 语法；`.ps1` 必须是 **UTF-8 with BOM**；脚本内注释与输出**用英文**。
- 不需要管理员权限；需要提权的路径必须**显式失败**并给出提示。
- 所有操作必须先做**路径合法性检查**（拒绝 `C:\`、`%SystemRoot%`、空路径、非预期前缀），沿用 R05 的沙盒守卫风格。
- `-Rollback` 与 `-Version` 同时给出时：**报错退出**，不做任何写入。

## 硬性验收（逐条给命令与原始输出）

1. `cmd /c build-exe.cmd` 通过（构建前先 `Stop-Process -Name LumaDeck`）。
2. `powershell -ExecutionPolicy Bypass -File .\verify-installer.ps1` **PASS**（退出码 0），输出里能逐条看到：幂等、升级、降级、回滚成功、无备份回滚失败 —— 五条各自一行 `PASS`。
3. **全量** `powershell -ExecutionPolicy Bypass -File .\verify-release.ps1` **PASS**（退出码 0）。
4. **反向验证**：临时把"无备份时回滚"分支改成静默成功（不提交）→ 证明 `verify-installer.ps1` **会红**；还原后复绿。给出两次原始输出。
5. **真实路径演练**：在真实 `%LOCALAPPDATA%\LumaDeck\app` 上 install → 再 install（升级）→ `-Rollback`，贴三次完整输出，并列出演练前后 `%LOCALAPPDATA%\LumaDeck` 下的文件与哈希对比（证明设置数据未被破坏）。
6. 一个 commit，信息：`feat: R07 - upgrade, downgrade, and rollback for the installer lifecycle`。
7. 报告写到 `docs/project-completeness/R07-upgrade-rollback.md`：目标 / 改法与取舍 / 每条验收命令与结果 / 反向验证两次输出 / 真实演练输出与哈希对比 / 遗留与风险 / commit hash。

## 备注

- 发现第四条红**不要顺手修**，停下写进报告。
- 署名代码签名（Authenticode）本轮**不做**：需要购买证书，等博士决定。

---

# R07 执行报告（2026-10-15，Asia/Shanghai）

## 目标与结果

完成同版本重装、升级、降级与回滚。构建、安装器沙盒、全量发布验收通过；反向验证成功捕获静默成功；真实路径三次操作全部退出 0。下面保留完整原始输出；`EXIT_CODE` / `REHEARSAL_EXIT_CODE` 行由捕获器附加，其余为命令原始输出。

只修改 `install.ps1`、`verify-installer.ps1`、`docs/INSTALL.md`、本报告。`uninstall.ps1` 保持原样：备份位于受管 app 目录，既有卸载自动一并删除，设置保留不变。未修改 C#、UI、硬件链、构建脚本、依赖、.gitignore、docs/ui-upgrade。任务书优先，本轮不产 UI 改造报告。已有未跟踪 R05 任务文档未修改、未提交。

## 改法与取舍

- 新增 `-Version`（2–4 段数字，缺省取 exe ProductVersion）和 `-Rollback`。版本标签不重写 exe 内嵌版本，比较时补零。降级允许成功并输出规定的 WARN。
- 同版本重装及跨版本安装保留 `installedAtUtc`，刷新版本、SHA256 和 `updatedAtUtc`。同标签重装不增加备份。
- 版本变化时，在暂存阶段保存旧清单原始字节到 `install.json.bak-<UTC时间戳>`，程序文件保存到 `.LumaDeck-restore-<同时间戳>`，同时保留更早记录。runtime 不进快照。
- 回滚按时间戳取最近记录，校验程序 SHA256，再走既有目录切换和失败补偿流程，恢复旧清单原始字节、旧 exe/config/DLL 和旧启动项状态；保留当前 runtime，包括备份后新编辑的设置。清单原样恢复意味着 `updatedAtUtc` 也回到旧值。
- 使用后的备份被消费，支持连续向更早版本回滚，不为撤销版本增加新记录。回滚不依赖原发布源，采用备份启动项状态，忽略 `-NoStartup`。
- `-Rollback` 与显式 `-Version` 冲突在任何写入前失败。补齐广泛用户/源码目录、系统目录守卫；备份名、payload 单层文件名、清单安装路径、重解析点均验证后才操作。
- 无备份退出 1，输出 `No rollback backup is available.`。为遵守同一任务书的“脚本输出英文”约束，采用“没有可回滚的备份”的英文等义提示。
- 保留 R05 全部 26 个原断言/函数声明匹配行。新增断言覆盖五类生命周期、参数互斥、元数据、精确备份、真实 payload 变化、旧版本多余 DLL 清除、启动项恢复、后续设置编辑及连续回滚。

## 验收 1：构建

```powershell
Get-Process LumaDeck -ErrorAction SilentlyContinue | Stop-Process
cmd /c build-exe.cmd
```

通过。构建器成功时 stdout/stderr 为空，下方仅有捕获器附加的退出码：

~~~text
EXIT_CODE=0
~~~

## 验收 2：安装器沙盒

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-installer.ps1
```

退出 0。完整原始输出见验收 4“还原后复绿”，该次独立运行同时满足本项，不重复粘贴相同输出。五类各有独立 PASS：

```text
PASS Idempotent same-version reinstall retains installedAtUtc, payload hashes and settings.
PASS Upgrade records updatedAtUtc and an exact previous manifest backup while preserving user settings.
PASS Downgrade succeeds with warning, fresh metadata, payload, backup and preserved settings.
PASS Rollback restores the latest manifest, exact previous app payload and startup while preserving current settings.
PASS No-backup rollback fails explicitly without changing the installation.
```

负例子进程的 `FAIL install: No rollback backup is available.` 为预期输出，外层确认其非 0 后给出 PASS。所有测试使用 TEMP 唯一目录与 HKCU TestRun 唯一键，没有访问真实安装目录或真实 Run 键，没有启动生产应用。

## 验收 3：全量发布验证

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-release.ps1
```

退出 0。所有默认步骤全部运行，包含 344 个静态渲染用例；未传任务书未要求的可选 `-InteractiveGui`。完整原始输出：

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
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\1778bdfb93e1428e82b3a1d4449af336\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data\app\install.json
First installed UTC: 2026-10-15T02:43:01.0766086Z
SHA256 LumaDeck.exe 2CDA23CE0F84F6C96B09E733390AEF81F9B1EA69FFCB6C857F2329BB72F9732D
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
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\1778bdfb93e1428e82b3a1d4449af336\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data\app\install.json
First installed UTC: 2026-10-15T02:43:01.0766086Z
SHA256 LumaDeck.exe 2CDA23CE0F84F6C96B09E733390AEF81F9B1EA69FFCB6C857F2329BB72F9732D
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Idempotent same-version reinstall retains installedAtUtc, payload hashes and settings.
PASS installed LumaDeck 9.8.7 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\1778bdfb93e1428e82b3a1d4449af336\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data\app\install.json
First installed UTC: 2026-10-15T02:43:01.0766086Z
SHA256 LumaDeck.exe 7E26A9221CF1C701A4200475A8A04F35FE909C5F5BDACBA8B5F1D5FB5635E4EC
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Upgrade retains the original installedAtUtc.
PASS Upgrade updates the actual release version.
PASS Upgrade updates manifest hashes and installed bytes.
PASS Upgrade preserves native runtime settings.
PASS Upgrade records updatedAtUtc and an exact previous manifest backup while preserving user settings.
WARN downgrade 9.8.7 -> 1.0.0
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data\app
Startup: False (HKCU:\Software\LumaDeck\TestRun\1778bdfb93e1428e82b3a1d4449af336\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data\app\install.json
First installed UTC: 2026-10-15T02:43:01.0766086Z
SHA256 LumaDeck.exe 2CDA23CE0F84F6C96B09E733390AEF81F9B1EA69FFCB6C857F2329BB72F9732D
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
SHA256 rollback-only.dll 53462B0F801A8B3A25945678799B4F75417244F5A5AAA541C6F5D7EC0B7329A1
PASS Downgrade succeeds with warning, fresh metadata, payload, backup and preserved settings.
PASS rolled back LumaDeck 9.8.7 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\1778bdfb93e1428e82b3a1d4449af336\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data\app\install.json
First installed UTC: 2026-10-15T02:43:01.0766086Z
SHA256 LumaDeck.exe 7E26A9221CF1C701A4200475A8A04F35FE909C5F5BDACBA8B5F1D5FB5635E4EC
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Rollback restores the latest manifest, exact previous app payload and startup while preserving current settings.
PASS rolled back LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\1778bdfb93e1428e82b3a1d4449af336\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data\app\install.json
First installed UTC: 2026-10-15T02:43:01.0766086Z
SHA256 LumaDeck.exe 2CDA23CE0F84F6C96B09E733390AEF81F9B1EA69FFCB6C857F2329BB72F9732D
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Rollback consumes backups in newest-first order without toggling versions.
Preserved native settings: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data\runtime\settings
Removed installation: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\1778bdfb93e1428e82b3a1d4449af336\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data\app)
  Settings directory retained: True (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data)
PASS uninstall completed.
PASS Uninstall removes the directory and manifest.
PASS Uninstall removes the startup value.
PASS Default uninstall preserves user settings byte for byte.
PASS Default uninstall retains settings originally inside the application directory.
Installation already absent: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\1778bdfb93e1428e82b3a1d4449af336\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data\app)
  Settings directory retained: True (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data)
PASS uninstall completed.
PASS Repeated uninstall succeeds and preserves settings.
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data\app
Startup: False (HKCU:\Software\LumaDeck\TestRun\1778bdfb93e1428e82b3a1d4449af336\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data\app\install.json
First installed UTC: 2026-10-15T02:43:14.8725464Z
SHA256 LumaDeck.exe 2CDA23CE0F84F6C96B09E733390AEF81F9B1EA69FFCB6C857F2329BB72F9732D
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
SHA256 rollback-only.dll 53462B0F801A8B3A25945678799B4F75417244F5A5AAA541C6F5D7EC0B7329A1
PASS NoStartup skips startup registration.
PASS Reinstall restores retained native settings.
Removed installation: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data\app
Purged settings directory: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\1778bdfb93e1428e82b3a1d4449af336\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data\app)
  Settings directory retained: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data)
PASS uninstall completed.
PASS PurgeSettings removes application and settings directories.
PASS PurgeSettings leaves no startup value.
Installation already absent: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\1778bdfb93e1428e82b3a1d4449af336\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data\app)
  Settings directory retained: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-4812eaec4aa04be89d89bf562722f7ed\user data)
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
METRIC aperture-performance shell-first-frame-ms=56 first-useful-ms=4 replacement-workers=2 timeout-workers=2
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
NOTE unrelated desktop foreground HWND=1443532; fixture foreground=5441232 focus=5441232.
NOTE unrelated desktop foreground HWND=1443532; fixture foreground=5441232 focus=5441232.
NOTE unrelated desktop foreground HWND=1443532; fixture foreground=2623576 focus=2623576.
NOTE unrelated desktop foreground HWND=1443532; fixture foreground=2623576 focus=2623576.
NOTE unrelated desktop foreground HWND=1443532; fixture foreground=2230378 focus=2230378.
NOTE unrelated desktop foreground HWND=1443532; fixture foreground=2230378 focus=2230378.
NOTE unrelated desktop foreground HWND=1443532; fixture foreground=3082328 focus=3082328.
NOTE unrelated desktop foreground HWND=1443532; fixture foreground=3082328 focus=3082328.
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
METRIC shell-first-frame-ms=57
METRIC shell-first-frame-blank-percent=0.00
METRIC shell-first-frame-phases constructed=30 layout=33 measure=32 arrange=33 checkpoint=49 rendered=57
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
EXIT_CODE=0
~~~

## 验收 4：反向验证

临时将下面分支：

```powershell
if ($history.Count -eq 0) { throw 'No rollback backup is available.' }
```

改为：

```powershell
if ($history.Count -eq 0) { exit 0 }
```

运行同一命令：

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-installer.ps1
```

预期且实测退出 1。没有修改断言绕过失败；这是成功捕获变异，不是验收 4 失败。完整原始输出：

~~~text
PASS Installer entry point exists.
PASS Uninstaller entry point exists.
PASS Uninstaller rejects an installation nested inside retained settings.
PASS Installer rejects a target nested inside retained settings before staging a release.
PASS Installer rejects a target containing retained settings before changing files.
PASS Uninstaller rejects overlapping retention paths without deleting native settings.
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-0a11ae4a6f86411eae4fa352a6ae6265\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\bf1669e7a53c4aecba8cf27b86c45bea\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-0a11ae4a6f86411eae4fa352a6ae6265\user data\app\install.json
First installed UTC: 2026-10-15T02:37:24.2411716Z
SHA256 LumaDeck.exe 3F623B58A2AF0F2E45FE1BFCAF2B7F4A8419C4433FE296F252E1F304DEC4F6E6
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Install directory exists.
PASS Startup value uses the requested test key and quoted executable.
PASS Manifest version, directory and startup match the installation.
PASS First install timestamp is current UTC.
PASS Only runtime payload and manifest were copied; sources, scripts and private directories were excluded.
PASS Installed bytes and manifest SHA256 match: LumaDeck.exe
PASS Installed bytes and manifest SHA256 match: LumaDeck.exe.config
FAIL installer verification: No-backup rollback fails explicitly without changing the installation.
PASS sandbox and test registry key cleaned.
EXIT_CODE=1
~~~

在 `finally` 中用运行前保存的字节数组恢复脚本，恢复后的 SHA256 为 `47829730C600AFDA49C75D1B99A75CD1D489018E3796A2906340AE64C234F8DC`。变异未提交。再次执行同一命令，退出 0，完整原始输出：

~~~text
PASS Installer entry point exists.
PASS Uninstaller entry point exists.
PASS Uninstaller rejects an installation nested inside retained settings.
PASS Installer rejects a target nested inside retained settings before staging a release.
PASS Installer rejects a target containing retained settings before changing files.
PASS Uninstaller rejects overlapping retention paths without deleting native settings.
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\a33203051c6247809652b4964fd3c42f\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data\app\install.json
First installed UTC: 2026-10-15T02:37:32.2493506Z
SHA256 LumaDeck.exe 3F623B58A2AF0F2E45FE1BFCAF2B7F4A8419C4433FE296F252E1F304DEC4F6E6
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
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\a33203051c6247809652b4964fd3c42f\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data\app\install.json
First installed UTC: 2026-10-15T02:37:32.2493506Z
SHA256 LumaDeck.exe 3F623B58A2AF0F2E45FE1BFCAF2B7F4A8419C4433FE296F252E1F304DEC4F6E6
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Idempotent same-version reinstall retains installedAtUtc, payload hashes and settings.
PASS installed LumaDeck 9.8.7 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\a33203051c6247809652b4964fd3c42f\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data\app\install.json
First installed UTC: 2026-10-15T02:37:32.2493506Z
SHA256 LumaDeck.exe 250F35E11E6B737CC8EF19843C37FDC46418628CFFBD8ECBF44FE82CA495C1C8
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Upgrade retains the original installedAtUtc.
PASS Upgrade updates the actual release version.
PASS Upgrade updates manifest hashes and installed bytes.
PASS Upgrade preserves native runtime settings.
PASS Upgrade records updatedAtUtc and an exact previous manifest backup while preserving user settings.
WARN downgrade 9.8.7 -> 1.0.0
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data\app
Startup: False (HKCU:\Software\LumaDeck\TestRun\a33203051c6247809652b4964fd3c42f\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data\app\install.json
First installed UTC: 2026-10-15T02:37:32.2493506Z
SHA256 LumaDeck.exe 3F623B58A2AF0F2E45FE1BFCAF2B7F4A8419C4433FE296F252E1F304DEC4F6E6
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
SHA256 rollback-only.dll 53462B0F801A8B3A25945678799B4F75417244F5A5AAA541C6F5D7EC0B7329A1
PASS Downgrade succeeds with warning, fresh metadata, payload, backup and preserved settings.
PASS rolled back LumaDeck 9.8.7 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\a33203051c6247809652b4964fd3c42f\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data\app\install.json
First installed UTC: 2026-10-15T02:37:32.2493506Z
SHA256 LumaDeck.exe 250F35E11E6B737CC8EF19843C37FDC46418628CFFBD8ECBF44FE82CA495C1C8
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Rollback restores the latest manifest, exact previous app payload and startup while preserving current settings.
PASS rolled back LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data\app
Startup: True (HKCU:\Software\LumaDeck\TestRun\a33203051c6247809652b4964fd3c42f\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data\app\install.json
First installed UTC: 2026-10-15T02:37:32.2493506Z
SHA256 LumaDeck.exe 3F623B58A2AF0F2E45FE1BFCAF2B7F4A8419C4433FE296F252E1F304DEC4F6E6
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
PASS Rollback consumes backups in newest-first order without toggling versions.
Preserved native settings: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data\runtime\settings
Removed installation: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\a33203051c6247809652b4964fd3c42f\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data\app)
  Settings directory retained: True (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data)
PASS uninstall completed.
PASS Uninstall removes the directory and manifest.
PASS Uninstall removes the startup value.
PASS Default uninstall preserves user settings byte for byte.
PASS Default uninstall retains settings originally inside the application directory.
Installation already absent: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\a33203051c6247809652b4964fd3c42f\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data\app)
  Settings directory retained: True (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data)
PASS uninstall completed.
PASS Repeated uninstall succeeds and preserves settings.
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data\app
Startup: False (HKCU:\Software\LumaDeck\TestRun\a33203051c6247809652b4964fd3c42f\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data\app\install.json
First installed UTC: 2026-10-15T02:37:46.1576198Z
SHA256 LumaDeck.exe 3F623B58A2AF0F2E45FE1BFCAF2B7F4A8419C4433FE296F252E1F304DEC4F6E6
SHA256 LumaDeck.exe.config 1B3C0B7A904AB20B742D138098814964399FF5B34598BDCA726DF3626DF06D3A
SHA256 rollback-only.dll 53462B0F801A8B3A25945678799B4F75417244F5A5AAA541C6F5D7EC0B7329A1
PASS NoStartup skips startup registration.
PASS Reinstall restores retained native settings.
Removed installation: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data\app
Purged settings directory: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\a33203051c6247809652b4964fd3c42f\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data\app)
  Settings directory retained: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data)
PASS uninstall completed.
PASS PurgeSettings removes application and settings directories.
PASS PurgeSettings leaves no startup value.
Installation already absent: C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data\app
Remaining items:
  Startup value exists: False (HKCU:\Software\LumaDeck\TestRun\a33203051c6247809652b4964fd3c42f\LumaDeck)
  Installation directory exists: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data\app)
  Settings directory retained: False (C:\Users\12547\AppData\Local\Temp\LumaDeck-Installer-ab466c9515fd48f6a9460967a3fbf600\user data)
PASS uninstall completed.
PASS installer lifecycle verified entirely in an isolated filesystem and HKCU test key; no application was launched.
PASS sandbox and test registry key cleaned.
EXIT_CODE=0
~~~

## 验收 5：真实路径演练与文件哈希

真实目录为 `C:\Users\12547\AppData\Local\LumaDeck\app`。演练前真实根目录存在但没有文件，启动项不存在。为使设置保留有实际数据可比较，临时创建根目录 XML 和 retained settings XML 两个明确命名的样本；首次安装又恢复一份到 app 内。未覆盖任何既有设置。

三次实际命令：

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Version 1.0.0 -NoStartup
powershell -ExecutionPolicy Bypass -File .\install.ps1 -SourceDir C:\Users\12547\Desktop\LumaDeck\artifacts\Release -Version 1.0.1 -NoStartup
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Rollback
```

第二次使用全量发布验收产生的 MSBuild 产物，与第一次直接 csc 构建的 exe 哈希和大小不同；因此确实验证旧程序字节恢复，未仅比较版本标签。清单格式为 `根目录下相对路径|字节数|SHA256`。三次完整输出与前后文件清单：

~~~text
=== Original real root ===
<no files>
=== Before install with temporary settings samples ===
R07-rehearsal-user.xml|63|5F845D114875C4422E0CE700DC81E717D3152D05B7F8B5E1015616B65CF69F0F
runtime\settings\R07-rehearsal-settings.xml|88|B4868325BF3F8585B6EFEF54C6FAB5E1E2F9FC9736BFF6407CE50EB5AEB18002
COMMAND powershell -ExecutionPolicy Bypass -File .\install.ps1 -Version 1.0.0 -NoStartup
PASS installed LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\LumaDeck\app
Startup: False (HKCU:\Software\Microsoft\Windows\CurrentVersion\Run\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\LumaDeck\app\install.json
First installed UTC: 2026-10-15T02:36:15.8777490Z
SHA256 LumaDeck.exe 3F623B58A2AF0F2E45FE1BFCAF2B7F4A8419C4433FE296F252E1F304DEC4F6E6
EXIT_CODE=0
=== After initial install ===
app\install.json|378|9CBFD66942C2217986CC506D09307D90DEEBC11CBFDCC814B0C6E3A2C6E97D33
app\LumaDeck.exe|1858048|3F623B58A2AF0F2E45FE1BFCAF2B7F4A8419C4433FE296F252E1F304DEC4F6E6
app\runtime\settings\R07-rehearsal-settings.xml|88|B4868325BF3F8585B6EFEF54C6FAB5E1E2F9FC9736BFF6407CE50EB5AEB18002
R07-rehearsal-user.xml|63|5F845D114875C4422E0CE700DC81E717D3152D05B7F8B5E1015616B65CF69F0F
runtime\settings\R07-rehearsal-settings.xml|88|B4868325BF3F8585B6EFEF54C6FAB5E1E2F9FC9736BFF6407CE50EB5AEB18002
COMMAND powershell -ExecutionPolicy Bypass -File .\install.ps1 -SourceDir C:\Users\12547\Desktop\LumaDeck\artifacts\Release -Version 1.0.1 -NoStartup
PASS installed LumaDeck 1.0.1 to C:\Users\12547\AppData\Local\LumaDeck\app
Startup: False (HKCU:\Software\Microsoft\Windows\CurrentVersion\Run\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\LumaDeck\app\install.json
First installed UTC: 2026-10-15T02:36:15.8777490Z
SHA256 LumaDeck.exe 91BA089806432008AB712C81EE26797A26C6C1243054A5B06EE8112D21634CFD
EXIT_CODE=0
=== After upgrade ===
app\.LumaDeck-restore-20261015T0236181862224Z\LumaDeck.exe|1858048|3F623B58A2AF0F2E45FE1BFCAF2B7F4A8419C4433FE296F252E1F304DEC4F6E6
app\install.json|378|9D55865ADB4BD3DCC199F4220D1D8771786C42693593A3F55793078B0A09D218
app\install.json.bak-20261015T0236181862224Z|378|9CBFD66942C2217986CC506D09307D90DEEBC11CBFDCC814B0C6E3A2C6E97D33
app\LumaDeck.exe|1832960|91BA089806432008AB712C81EE26797A26C6C1243054A5B06EE8112D21634CFD
app\runtime\settings\R07-rehearsal-settings.xml|88|B4868325BF3F8585B6EFEF54C6FAB5E1E2F9FC9736BFF6407CE50EB5AEB18002
R07-rehearsal-user.xml|63|5F845D114875C4422E0CE700DC81E717D3152D05B7F8B5E1015616B65CF69F0F
runtime\settings\R07-rehearsal-settings.xml|88|B4868325BF3F8585B6EFEF54C6FAB5E1E2F9FC9736BFF6407CE50EB5AEB18002
COMMAND powershell -ExecutionPolicy Bypass -File .\install.ps1 -Rollback
PASS rolled back LumaDeck 1.0.0 to C:\Users\12547\AppData\Local\LumaDeck\app
Startup: False (HKCU:\Software\Microsoft\Windows\CurrentVersion\Run\LumaDeck)
Manifest: C:\Users\12547\AppData\Local\LumaDeck\app\install.json
First installed UTC: 2026-10-15T02:36:15.8777490Z
SHA256 LumaDeck.exe 3F623B58A2AF0F2E45FE1BFCAF2B7F4A8419C4433FE296F252E1F304DEC4F6E6
EXIT_CODE=0
=== After rollback ===
app\install.json|378|9CBFD66942C2217986CC506D09307D90DEEBC11CBFDCC814B0C6E3A2C6E97D33
app\LumaDeck.exe|1858048|3F623B58A2AF0F2E45FE1BFCAF2B7F4A8419C4433FE296F252E1F304DEC4F6E6
app\runtime\settings\R07-rehearsal-settings.xml|88|B4868325BF3F8585B6EFEF54C6FAB5E1E2F9FC9736BFF6407CE50EB5AEB18002
R07-rehearsal-user.xml|63|5F845D114875C4422E0CE700DC81E717D3152D05B7F8B5E1015616B65CF69F0F
runtime\settings\R07-rehearsal-settings.xml|88|B4868325BF3F8585B6EFEF54C6FAB5E1E2F9FC9736BFF6407CE50EB5AEB18002
PASS real root settings, retained settings, native settings, original manifest and original executable SHA256 match.
PASS real LumaDeck startup value remains absent.
=== Final real root after temporary sample cleanup ===
app\install.json|378|9CBFD66942C2217986CC506D09307D90DEEBC11CBFDCC814B0C6E3A2C6E97D33
app\LumaDeck.exe|1858048|3F623B58A2AF0F2E45FE1BFCAF2B7F4A8419C4433FE296F252E1F304DEC4F6E6
PASS real path rehearsal completed; version 1.0.0 remains installed and was not launched.
REHEARSAL_EXIT_CODE=0
~~~

| 数据 | 首次安装前/后 SHA256 | 回滚后 |
| --- | --- | --- |
| 根目录 XML | 5F845D114875C4422E0CE700DC81E717D3152D05B7F8B5E1015616B65CF69F0F | 相同 |
| retained 与 app 内 XML | B4868325BF3F8585B6EFEF54C6FAB5E1E2F9FC9736BFF6407CE50EB5AEB18002 | 两份均相同 |
| app/install.json | 9CBFD66942C2217986CC506D09307D90DEEBC11CBFDCC814B0C6E3A2C6E97D33 | 相同 |
| app/LumaDeck.exe | 3F623B58A2AF0F2E45FE1BFCAF2B7F4A8419C4433FE296F252E1F304DEC4F6E6 | 相同 |

演练后仅删除三个经过路径和前缀检查的临时 XML 样本，没有递归删除真实根目录。保留回滚后的 1.0.0 安装，未启动，启动项仍不存在；最终文件清单已给出。

## 补充验证、审查与环境

Windows PowerShell 5.1 语法/BOM 检查及 R05 断言保留结果：

~~~text
POWERSHELL=5.1.26100.9711
PASS UTF-8 BOM and PowerShell 5.1 parse: install.ps1
PASS UTF-8 BOM and PowerShell 5.1 parse: uninstall.ps1
PASS UTF-8 BOM and PowerShell 5.1 parse: verify-installer.ps1
PASS all 26 original R05 assertion/function lines retained verbatim.
~~~

独立只读代码审查通过：R07 diff 未发现需修复的正确性问题，确认路径守卫、哈希校验、最新记录消费、runtime 保留及原断言保留。`git diff --check` 通过。

原始捕获文件位于忽略目录 `runtime/diagnostics/r07/`，完整输出已内嵌本报告，交付不依赖未提交日志。初次受限沙盒执行因 HKCU 写权限限制返回 1，转入正常用户上下文后通过，未请求管理员权限。按 AGENTS 尝试 `cmd /c scripts\impeccable.cmd context` 返回 1，因为仓库没有该入口；本轮不改 UI，未补建入口，不影响安装验收。

## 遗留与风险

- 版本标签与内嵌版本允许不同，由发布者负责正确声明；Authenticode 按任务书延期。
- 备份占用磁盘，当前不自动裁剪；同标签重装不保存本次覆盖的恢复点。
- 不支持并发安装/卸载；断电不具备文件系统和注册表跨资源原子性，事务残留需人工检查。
- 审查指出 R05 原有补偿逻辑中，若恢复注册表自身失败，后续目录恢复也会跳过。该行为未被 R07 改动，需保留事务备份人工恢复；未顺手修改原错误恢复策略。
- 回滚保留当前 runtime；未来修改设置格式时，应用仍须保证迁移兼容。未额外模拟断电、磁盘损坏和并发竞争。

## 验收 6、7：提交与报告

分支 `codex/r07-upgrade-rollback`，只提交本报告与上述三个改动文件，不合并、不推送。提交信息：

```text
feat: R07 - upgrade, downgrade, and rollback for the installer lifecycle
```

Commit hash：本报告所属提交，可精确复现查询：

```powershell
git log -1 --format=%H -- docs/project-completeness/R07-upgrade-rollback.md
```

同一个 Git commit 无法在自己的文件内容中预先嵌入自己的最终 SHA；这里保存精确查询，最终完整 hash 在交付回复中给出，避免将父提交或 amend 前旧 hash 冒充本轮 hash。

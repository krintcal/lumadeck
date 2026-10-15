# 安装与卸载

LumaDeck 使用 Windows PowerShell 5.1 脚本进行每用户安装，无需管理员权限或第三方安装器。默认安装到 `%LOCALAPPDATA%\LumaDeck\app`，默认将当前用户登录启动项写到 `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` 的 `LumaDeck` 字符串值，命令为带双引号的 exe 绝对路径。安装不会自动启动应用。

## 安装

在仓库根目录构建，或准备已验收的发布 exe，然后运行：

```powershell
Get-Process LumaDeck -ErrorAction SilentlyContinue | Stop-Process
cmd /c build-exe.cmd
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

安装脚本默认从自身所在目录取发布产物。可指定独立的发布目录和可写安装目录；所有目录参数必须是绝对路径：

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1 -SourceDir 'C:\Users\me\Downloads\LumaDeck-release' -InstallDir 'C:\Users\me\Apps\LumaDeck' -NoStartup
```

复制清单为 `LumaDeck.exe`、可选的 `LumaDeck.exe.config` 和源目录第一层的运行期 DLL。请使用可信、干净的发布目录：其中的 DLL 都会被视为运行期依赖。不复制源目录的 `runtime`、`artifacts`、源码、验证脚本、PDB 或文档。安装脚本和卸载脚本从原始脚本目录运行，不复制进安装目录；保留这两份脚本。既有 ZIP 打包流程本轮未变，包不包含新安装脚本，可从同版本仓库取得脚本并用 `-SourceDir` 指向解压目录。

`install.json` 保存实际 exe 产品版本、安装绝对路径、首次安装 UTC 时间、启动项布尔值和发布文件 SHA256。重复安装会原地升级并保留首次时间，同时更新版本与哈希。`-NoStartup` 同时用于禁用此前由本安装登记的启动项；以后不带此参数安装会重新登记。它不改变应用内已有的“启动时显示弹窗”设置。

升级前先退出已安装的 LumaDeck。安装在同一父目录暂存并校验文件，完成后切换目录，再更新启动项；失败时尝试还原旧目录和原启动值。既有安装目录必须有路径匹配的 `install.json`，避免误覆盖其他文件。访问失败会明确报错并返回 1，不自动提权；Windows、Program Files、广泛系统/用户根目录与重解析点不支持安装或删除。成功返回 0。文件系统与注册表无法构成跨资源原子事务；断电或回滚失败时保留的 `.LumaDeck-backup-*` 需要人工检查。

## 设置保留与卸载

本轮不修改 exe 的设置路径。现有程序仍写 `app\runtime\settings`，其中 XML 含亮度预设与显示器覆盖。升级保留当前安装的 runtime 数据；普通卸载先将安装内的设置复制到 `%LOCALAPPDATA%\LumaDeck\runtime\settings` 并核对 SHA256，再删除 `app`。用户根目录内原有 `settings*.xml` 等其他文件不被删除。重装时如果新安装内尚无设置，会恢复此前保存的 `runtime\settings`。

```powershell
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

卸载只关闭安装路径对应的 LumaDeck 进程：先请求 `CloseMainWindow`，等待 5 秒，超时才强制停止。超时强制退出可能丢失未保存的编辑，请先保存。之后移除启动项 `LumaDeck` 值并删除安装目录与 manifest，不删除整个 Windows Run 键。目标已经不存在时说明状态并成功返回，重复卸载安全。

```powershell
# Explicitly delete all data under the settings root as well.
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1 -PurgeSettings
```

`-PurgeSettings` 会删除整个设置根目录 `%LOCALAPPDATA%\LumaDeck`（含保留的预设、覆盖和其他文件）。自定义安装时，卸载必须传相同 `-InstallDir`；`-SettingsDir` 可同时用于安装与卸载，默认仍为 `%LOCALAPPDATA%\LumaDeck`，必须位于安装目录之外。安装目录与 `SettingsDir\runtime\settings` 必须互不包含，重叠时在修改文件前拒绝。不要在该专用设置目录放其他应用或无关文件。

结束时输出剩余项清单：启动项值、安装目录、设置目录是否存在；成功返回 0，失败返回 1。卸载失败不会自动提权。

## 沙盒验证

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-installer.ps1
powershell -ExecutionPolicy Bypass -File .\verify-release.ps1
```

安装验证使用 TEMP 下唯一目录及唯一 `HKCU\Software\LumaDeck\TestRun\<GUID>` 子键，通过 `-InstallDir`、`-SettingsDir`、`-SourceDir`、`-RegistryRoot` 显式隔离。它校验安装、升级后的真实版本/哈希变化、首次时间、默认设置保留、重装恢复、禁用启动项、清除设置和重复卸载，并在 finally 清理沙盒与测试子键。不会写真实 Windows Run 键，不启动生产应用、不显示界面、不注入输入、不读显示器硬件。`-RegistryRoot` 是测试隔离接口，仅接受 HKCU 的 Software 子键；普通安装和卸载应使用默认值。

## 升级、降级与回滚（R07）

先退出安装目录中的 LumaDeck，再从可信发布目录运行；不需要管理员权限：

```powershell
# Omit Version to use the executable product version.
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Version '1.1.0'
# Lower versions are allowed and print WARN downgrade <from> -> <to>.
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Version '1.0.0'
# Restore the most recent saved release without needing its source directory.
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Rollback
```

自定义安装必须继续传相同的 `-InstallDir`、`-SettingsDir`、`-RegistryRoot`。`-Version` 是发布清单的版本标签（2–4 段非负整数），不修改 exe 内嵌版本；省略时读取 exe 的 ProductVersion。比较时将缺少的段补零。`-Rollback` 与显式 `-Version` 同时使用会在任何写入之前返回 1。

同版本重装保留 `installedAtUtc`，刷新版本、SHA256 与 `updatedAtUtc`，不额外增加回滚记录。版本标签变化时，安装目录内新增 `install.json.bak-<UTC时间戳>`（旧清单原始字节）及配套 `.LumaDeck-restore-<同一时间戳>`（旧 exe、config、DLL），并保留较早记录。设置及其他 runtime 数据沿用当前安装，不放入版本快照；升级、降级与回滚都保留当前 runtime 数据。

回滚按备份名称中的 UTC 时间戳从新到旧选择，先校验快照的 SHA256，再通过既有暂存/目录切换流程恢复旧清单原始字节、程序文件和旧启动项状态。恢复后的 `updatedAtUtc` 因清单原样恢复而回到旧值。回滚会消费所用记录，不为被撤销的版本另留记录；可以继续回到更早版本，不支持向前恢复。回滚采用备份清单中的启动项状态，忽略 `-NoStartup`。没有记录时输出英文 `FAIL install: No rollback backup is available.`（没有可回滚的备份），返回 1；损坏的最新记录也明确失败，不静默跳过。

R05 安装没有历史快照，首次切换版本后才可回滚。备份在安装目录内，普通卸载一并删除，保留设置的行为不变，因此未修改 `uninstall.ps1`。每次跨版本安装需为历史程序文件留出磁盘空间，目前不自动裁剪。没有跨进程互斥；不要并发运行安装、卸载或回滚。清单、程序文件与注册表的更新依赖失败补偿，不能保证断电时跨资源原子性。Authenticode 签名本轮未涉及。

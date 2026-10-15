# R05 — 安装 / 卸载 / 启动项（项目完整性第五轮）

> 依据：`docs/SELF_AUDIT_AND_PLAN.md` 的「Next phase」第 1、2 条。
> 优先级：**博士当次指令 > 本任务书 > AGENTS.md > 其他文档**。
> 本轮只做**分发与生命周期**，不加任何亮度功能，不改硬件调用链。

## 本轮目标

让 LumaDeck 有一个**可重复、可回滚、可验证**的**每用户**安装生命周期：

1. `install.ps1` —— 每用户安装（不需要管理员）：
   - 目标目录默认 `%LOCALAPPDATA%\LumaDeck\app`（可用 `-InstallDir` 覆盖）；
   - 复制发布产物（`LumaDeck.exe` + 其同目录运行期所需文件，**不复制** `runtime/`、`artifacts/`、验证脚本、源码；
   - **启动项注册**写 `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` 的 `LumaDeck` 值（可用 `-NoStartup` 跳过）；
   - 写一份 `install.json` 到安装目录：`{ version, installDir, installedAtUtc, startup: bool, sha256: {<文件名>: <哈希>} }`；
   - 幂等：重复运行＝原地升级（保留 `install.json` 里的 `installedAtUtc` 首次值，更新 `version`/`sha256`）。
2. `uninstall.ps1` —— 干净卸载：
   - 关闭正在运行的 `LumaDeck.exe`（先 `CloseMainWindow`，超时才 `Stop-Process`）；
   - 删 `HKCU\...\Run` 里的 `LumaDeck` 值；
   - 删安装目录（含 `install.json`）；
   - **不动**用户设置：`%LOCALAPPDATA%\LumaDeck\*` 中设置数据（`settings*.xml` / 亮度预设 / 显示器覆盖）默认**保留**，除非传 `-PurgeSettings`；
   - 结束打印「剩余项清单」：注册表值是否存在、安装目录是否存在、设置目录是否保留。
3. `verify-installer.ps1` —— 无人值守自检（**不碰真实桌面、不注入输入、不读显示器硬件**）：
   - 在一个**临时沙盒**目录里跑安装 → 断言目录/注册表/`install.json`/哈希四件事；
   - 再跑一次安装（幂等）→ 断言 `installedAtUtc` 未变、版本与哈希已更新；
   - 跑卸载 → 断言目录与注册表值都没了、设置目录仍在；
   - 跑 `-PurgeSettings` 卸载 → 断言设置目录也没了；
   - 全流程用**测试专用注册表键**（如 `HKCU\Software\LumaDeck\TestRun`）或 `-RegistryRoot` 参数隔离，**绝不写真实的 `HKCU\...\Run`**；
   - 结束时清理沙盒，退出码 0/1。

## 允许改动的文件（白名单）

- 新增：`install.ps1`、`uninstall.ps1`、`verify-installer.ps1`、`docs/INSTALL.md`、`docs/project-completeness/R05-report.md`。
- 修改：`CHANGELOG.md`（加一行）、`README.md`（安装一节指向 `docs/INSTALL.md`）、`verify-release.ps1`（把 `verify-installer.ps1` 加进门禁，仅加一行调用）。
- **其它一律不动**：不改任何 `*.cs`、不动 `verify-task-*.ps1` 以外的既有脚本、不改 `AGENTS.md`/`PRODUCT.md`/`DESIGN.md`、不引入第三方依赖或安装器框架、不改 `.gitignore`（若确需忽略沙盒产物，只允许加注释说明）。

## 约束

- **纯 PowerShell 5.1 可用语法**；脚本文件必须是 **UTF-8 with BOM**（中文宿主机 CP936 的坑，R04 已证实）。脚本里的注释与输出**用英文**，避免编码风险。
- 不需要管理员权限；任何需要提权的路径必须**显式失败并给出提示**，不得静默。
- 卸载必须**幂等**：目标不存在时也返回成功并说明。
- 不新增运行时依赖；不改变 `LumaDeck.exe` 的行为。

## 硬性验收（逐条给命令与原始输出）

1. `cmd /c build-exe.cmd` 通过（构建前先 `Stop-Process -Name LumaDeck`）。
2. `powershell -ExecutionPolicy Bypass -File .\verify-installer.ps1` **PASS**，退出码 0。
3. **全量** `powershell -ExecutionPolicy Bypass -File .\verify-release.ps1` **PASS**，退出码 0（证明加进门禁后不破坏既有 45 条）。
4. **反向验证**：故意把 `install.ps1` 的启动项写入改成写错的键名（临时、不提交）→ 证明 `verify-installer.ps1` **会红**；还原后再跑一次证明复绿。给出两次原始输出。
5. **真实路径演练（需谨慎）**：在**真实** `%LOCALAPPDATA%\LumaDeck\app` 上跑一次 install → uninstall（不带 `-PurgeSettings`），把两次的完整输出贴进报告，并说明演练前后 `%LOCALAPPDATA%\LumaDeck` 下**设置数据是否原样保留**（列出文件与哈希对比）。
6. 一个 commit，信息：`feat: R05 - per-user install, clean uninstall, and startup registration`。
7. 报告写到 `docs/project-completeness/R05-report.md`：目标 / 设计与取舍（为什么不用 Inno/MSI）/ 每条验收的命令与结果 / 反向验证两次输出 / 遗留与风险 / commit hash。

## 备注

- 若动手过程中发现既有门禁有别的红，**不要顺手修**：停下写进报告。
- `docs/ui-upgrade/` 一线（R01–R07）已完成，**不要碰**。
- 装机技术取舍要写清理由：本轮选「脚本 + 注册表」，不引第三方安装器；若你判断必须引，先在报告里论证并**停下来**等博士决定。

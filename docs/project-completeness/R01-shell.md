# R01 — 项目外壳（项目完整性 P0：许可 / 变更记录 / CI / 发布文档）

> 本任务书由普瑞塞斯（博士的助手）依据 `LumaDeck-项目完整性缺口.md` 起草，交 Codex CLI 执行。
> 生效优先级：**博士当次指令 > 本任务书 > AGENTS.md > 其他文档**。

## 本轮唯一目标

把仓库从"能跑、能证"补到"能交出去"：**只新增项目外壳文件，不改任何生产代码。**

## 允许新增/修改的文件（白名单，其他一律不碰）

1. `LICENSE` —— 使用 **MIT License**，版权行 `Copyright (c) 2026 LumaDeck`（与 `Properties/AssemblyInfo.cs` 的 `AssemblyCopyright` 保持一致）。
2. `CHANGELOG.md` —— Keep a Changelog 格式，首个条目 `## [1.0.0] - 2026-10-12`，内容按本次实际状态写（初始版本：托盘优先的显示器亮度控制；内屏 WMI + 外屏 DDC/CI；配置预设；本地诊断）。不要编造不存在的功能。
3. `docs/VERSIONING.md` —— 版本策略：语义化版本；`AssemblyInfo.cs` 的 `AssemblyVersion/AssemblyFileVersion` 与 `CHANGELOG` 条目的对应规则；什么时候打 tag。
4. `docs/BUILD.md` —— 构建文档：两条构建路径（`build-exe.cmd` 直编 / `LumaDeck.sln`+`LumaDeck.csproj`）、目标框架与语言版本（.NET Framework 4.0 / LangVersion 5）、输出位置、**构建前必须 `Stop-Process -Name LumaDeck`**（否则 CS0016）、产物清单与实际产物 sha256（自己跑一次算出真实值，不要留占位符）。
5. `docs/RELEASE.md` —— 发布文档：一次发布的完整步骤（构建 → 门禁 → 打包 → 记录）、门禁顺序（`verify-release.ps1` 默认档 → `-InteractiveGui` → 真实硬件验收）、失败时怎么办、回滚办法、以及**每次发布必须记录**的内容（Windows 版本、显示拓扑、应用版本、产物 sha256、签名状态、已知问题）。同时新增一个小脚本 `scripts/package-release.ps1`：按清单把"已验证产物 + assets + LICENSE + CHANGELOG + 支持文档"打进 `artifacts/release/lumadeck-<version>.zip`，并输出同名 `.sha256`。脚本必须用纯 ASCII 字面量。
6. `.github/workflows/verify.yml` —— GitHub Actions（`windows-latest`）：checkout → 跑 `build-exe.cmd` → 跑 `verify-release.ps1` → 跑静态渲染矩阵并校验其 sha256 清单 → 上传产物与日志为 artifact。若某个校验依赖交互/真硬件，显式跳过并打印原因。
7. `.github/ISSUE_TEMPLATE/bug.yml` + `.github/ISSUE_TEMPLATE/config.yml` —— bug 报告模板：Windows 版本、显示拓扑（内屏/外屏数量与分辨率）、缩放比例、LumaDeck 版本、复现步骤、期望/实际、以及"如何导出诊断（`runtime/diagnostics`）"的指引。
8. `CONTRIBUTING.md` —— 贡献说明：如何构建、如何跑验证、一轮一个 commit 的约定、commit 信息格式、以及**必须遵守 AGENTS.md 的硬约束**（C# 5 语法禁令、零 XAML、不动硬件控制语义）。
9. `SUPPORT.md` —— 支持入口与 FAQ 骨架（先写 5 条最常见的：显示器调不了亮度/不支持 DDC；是否需要管理员；笔记本内屏与外屏的行为差异；遥控/串流场景下 DDC 可能失效；如何导出诊断）。
10. `SECURITY.md` —— 安全问题上报方式（先用 GitHub Security Advisory，不留邮箱占位符以外的私人信息）。
11. `.editorconfig` —— 固化 C# 5 约束与现有风格（`indent_size`、`end_of_line`、`charset` 与仓库现状一致），并在文件头注释里写明"本项目目标为 C# 5 / .NET Framework 4.0，禁止字符串插值、nameof、表达式体成员、out var、模式匹配、元组、局部函数、??="。

## 硬性禁止

- **不改任何生产代码**：`*.cs`（除 `Properties/AssemblyInfo.cs` 的版本号如与你写的版本策略一致则保持不动）、`*.cmd`（除新增 `scripts/package-release.ps1`）、`build-exe.cmd`、`LumaDeck.csproj`、`LumaDeck.sln` 一律不动。
- **不改任何现有 `verify-*.ps1`**，不改 `AGENTS.md`、`PRODUCT.md`、`DESIGN.md`。
- **不重排、不移动任何现有文件**，不改 `.gitignore`。
- 不新增第三方依赖，不引入 NuGet，不改构建方式。
- 所有新增 `.ps1` 只用 ASCII 字面量（中文宿主机的 PowerShell 5.1 按 GBK 读文件，中文串会解析崩）。
- 不写 TODO 占位、不留 `XXX` 占位符；sha256 必须是自己跑出来的真实值。

## 验收（必须逐条做到并在报告里给出证据）

1. `cmd /c build-exe.cmd` 仍然通过（先 `Stop-Process -Name LumaDeck`）。
2. `powershell -ExecutionPolicy Bypass -File .\verify-release.ps1` 仍然通过（**不得**修改任何 verify 脚本来让它变绿）。
3. `git status --porcelain` 只包含上述白名单里的新增文件（+ 交付报告）。
4. `scripts/package-release.ps1` 能真实产出一个 zip 和对应 `.sha256`（在本机跑一次，报告里给出文件名与大小）。
5. 一个 commit，信息：`docs: R01 - project shell (license, changelog, CI, release docs)`。
6. 交付报告写到 `docs/project-completeness/R01-shell.md`，含：目标 / 新增文件清单 / 每条验收的实际命令与结果 / 遗留与风险 / commit hash。其中"遗留"至少要写明：本轮**没有**做安装器、自动更新、代码签名、兼容性矩阵、.NET 4.8 升级、i18n。

## 备注

- 本轮的 CI workflow 首次运行时可能因环境差异失败（例如 `verify-release.ps1` 里依赖本机路径的探针）。**不要求它当轮变绿**；要求的是：workflow 文件语法正确、步骤清晰、失败原因可读。若发现某个脚本硬依赖本机路径，**写进报告的"遗留"里**，不要顺手改脚本。

---

## R01 执行报告 — 2026-10-12

### 目标与交付结论

补齐许可、版本记录、构建/发布/支持/贡献/安全文档、Windows CI 和便携 ZIP 打包脚本。只新增白名单文件，并保留上面的原任务书；没有修改任何生产代码、既有 verify、构建入口、项目元数据、AGENTS、PRODUCT、DESIGN 或 .gitignore。

**白名单交付已完成；R01 整体验收未完成，不可正式发布。** 默认发布门禁在既有 `verify-task-9-documentation.ps1` 中失败，任务书禁止修改其断言和 PRODUCT.md。试包仅验证归档流程，不宣称已经通过完整发布门禁。

### 新增文件清单

- `LICENSE`：完整 MIT License，版权行与 AssemblyInfo 一致。
- `CHANGELOG.md`：首条 `1.0.0 / 2026-10-12`，只记录实际功能与本轮外壳。
- `docs/VERSIONING.md`：三个程序集字段、CHANGELOG、tag 和包名的对应规则。
- `docs/BUILD.md`：两条既有构建路径、目标、输出、真实字节数与 SHA256。
- `docs/RELEASE.md`：门禁顺序、候选包/正式发布区别、失败、记录与回滚。
- `scripts/package-release.ps1`：ASCII 脚本；核对已记录 exe 哈希和版本后按清单归档。
- `.github/workflows/verify.yml`：Windows 构建、默认门禁、静态渲染/清单逐条核对、失败时上传证据；显式说明 GUI/硬件跳过原因。
- `.github/ISSUE_TEMPLATE/bug.yml`、`config.yml`：必填环境、版本、显示拓扑、缩放、步骤、期望/实际及诊断指引。
- `CONTRIBUTING.md`、`SUPPORT.md`、`SECURITY.md`：约束、五项 FAQ、GitHub 私密安全上报。
- `.editorconfig`：4 空格、以 LF/UTF-8 为默认，保留实际 BOM 和 Theme/UiMotion 的 CRLF 例外；头注释明确 C# 5 禁令。
- 本文件：原任务书后的交付报告。

### 证据与问题分级

| 等级 | 证据/问题 | 本轮处理 |
| --- | --- | --- |
| P0 | 默认门禁退出 1：`FAIL PRODUCT Product Shell must state ProductShellWindow ownership.` | 复现并定位；因禁止修改 PRODUCT/verify，保留失败，R01 未完全验收 |
| P0 | 缺少许可、版本、CI、发布与支持外壳 | 新增白名单文件，真实试包与解压验证通过 |
| P1 | GUI、真实硬件及 GitHub hosted CI 未执行 | 明确未验收，CI 不将跳过表述为认证；不打 tag、不上传发布 |
| P2 | 源文件编码和换行有既有混用 | 只记录 EditorConfig 规则，未批量格式化任何文件 |

门禁定位：`verify-task-9-documentation.ps1:784–786` 要求 Product Shell 同一行匹配 `ProductShellWindow.*Displays.*Quick brightness.*Settings.*About`；`PRODUCT.md:47` 当前为 `ProductShellWindow owns Displays, brightness presets, Settings, and About`。该失败与本轮新增文件无关。单独执行该 verify 也得到同一失败。

### 每条验收的实际命令与结果

以下路径均相对仓库根目录。完整本机日志在 `artifacts/R01/logs`；这是既有 .gitignore 排除的诊断产物，不纳入源码提交。

1. **直接构建通过（退出 0）**：先执行 `Stop-Process -Name LumaDeck -ErrorAction SilentlyContinue`，再执行 `cmd /c build-exe.cmd`。日志 `artifacts/R01/logs/build.log`；编译器成功时无输出。默认门禁的重编译子步骤也通过，MSBuild 子步骤明确输出 `PASS system MSBuild produced a runnable release layout with 24 verified named icon frames.`。
2. **默认发布门禁失败（退出 1）**：`powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-release.ps1`。串行重跑日志 `artifacts/R01/logs/verify-release.log`。在 Task 9 文档步骤停止，后续步骤不能记为通过。`powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-task-9-documentation.ps1` 单独复现，日志 `verify-task-9-documentation.log`，同样退出 1。没有修改验证脚本。第一次尝试的 CS0016 来自我让静态渲染与重建并行，证据留在 `verify-release-first-attempt.log`；等待渲染退出后重跑已排除此锁定问题。
3. **白名单检查通过**：`git diff --name-only` 在暂存前为空；`git status --porcelain --untracked-files=all` 仅列出上述 14 个文件，证据 `artifacts/R01/logs/status-before-commit.log`。生产源文件和所有既有验证文件没有工作区改动。提交后再核对提交清单与工作区状态。
4. **真实试包通过（退出 0）**：最终命令 `powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\package-release.ps1 -Version 1.0.0 -ExpectedExecutableSha256 DFBC39D5C965F628F01800CAE258C09A3095884BD48B6850480B3E1A06FEE481 -Force`。`-Force` 仅替换本轮未发布的初次候选包。日志 `artifacts/R01/logs/package.log`。

   | 文件 | 字节数 | SHA256 |
   | --- | ---: | --- |
   | `artifacts/release/lumadeck-1.0.0.zip` | 4129523 | `6E36B1B8694313DAE7AEA800CD1A6D15EE58EEB413CC71B138EE96487D014ECB` |
   | `artifacts/release/lumadeck-1.0.0.zip.sha256` | 86 | 内容为上列 ZIP 哈希和 `lumadeck-1.0.0.zip` 文件名 |

   使用 Python 标准库 zipfile/hashlib 核对 ZIP 校验和、49 个准确清单项、包内 exe 的已记录哈希，以及诊断模块与原文件字节相同。解压到 `artifacts/R01/unpacked-final`，包内 `LumaDeck.exe --version` 返回 `LumaDeck 1.0.0`，`--self-check` 检查图标存在且 `WouldLaunchGui=false`；退出码均为 0。PowerShell 5.1 `-ExecutionPolicy Bypass` 下导入包内 `MonitorControl.psm1` 并确认 `Get-MonitorSnapshot` 可用，没有调用硬件查询。日志 `package-content.log`、`package-module.log`。错误哈希、错误版本和无 `-Force` 的覆盖请求均退出 1，证据为三个 `package-*.log`。

   只读审查发现初包遗漏诊断脚本依赖，已把**现有** `MonitorControl.psm1` 随包归档，未修改模块。首次打包的 `ZipArchiveMode` 类型未加载问题已通过显式加载系统 Compression 与 Compression.FileSystem 程序集修复。最终包复核通过。Windows 的 `artifacts/Release` 与 `artifacts/release` 是同一目录；脚本只收录显式清单，不扫入该目录中的 runtime、旧包或其他输出。
5. **单个提交**：信息严格为 `docs: R01 - project shell (license, changelog, CI, release docs)`。基线完整 hash 为 `618ab7de3556b4e79053530ec70cfc41378e0fde`。本轮最终完整 [commit hash 记录](../../artifacts/R01/commit.txt) 在创建提交后写出，并在最终交付消息给出。也可执行 `git log -1 --format=%H -- docs/project-completeness/R01-shell.md` 取得本报告所属提交。包含报告自身的 Git 提交无法在同一报告里固化自身 hash（写入会改变 hash），因此保留可解析引用和提交后的真实 hash 证据，不用第二个 commit 或虚构 hash。
6. **报告位置**：本报告写回任务书指定的 `docs/project-completeness/R01-shell.md`，不另外新增 UI 升级报告。

### 静态前后对照与 CI 检查

改动前、后分别实际执行 `powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-static-ui-render.ps1`，两次均退出 0，渲染 **344 cases / 15864105 bytes**。日志 `static-before.log`、`static-after.log`。两次完整 SHA256 清单字节相同，清单哈希均为 `335940E656EE0FF4AF116AAD04869C499035B4DFEC2FD90FB4C57928C4B22DCC`。

| 主题 | before 图路径 | after 图路径 | 尺寸与对照 |
| --- | --- | --- | --- |
| 亮 | `artifacts/R01/before/flyout-normal-en-light-100.png` | `artifacts/R01/after/flyout-normal-en-light-100.png` | 392 × 229，字节相同；SHA256 `8CC679EE0D4BF136BC94962060174F219202DCACF18B872BEA9559D6931B9EA6` |
| 暗 | `artifacts/R01/before/flyout-normal-en-dark-100.png` | `artifacts/R01/after/flyout-normal-en-dark-100.png` | 392 × 229，字节相同；SHA256 `8B4FE58CA2AE3D4F83A3AACD13102C1766715F6C5AA58D1A25B1D41ED7169596` |

这是同尺寸、同 fixture 的静态生产控件对照，完整矩阵也未变化；不是交互 GUI 截图。原始矩阵位于 `runtime/diagnostics/static-matrix`，前后清单各另存于 `artifacts/R01/before`、`after`，对照日志为 `before-after.log`。

三个新 YAML 均通过预装 PyYAML 解析；另外使用 BaseLoader 检查 workflow 触发器和 windows-latest。全部内嵌 run 块抽出后经 PowerShell Language.Parser 检查，无语法错误；最终打包脚本也解析无错误，非 ASCII 字节数为 0。实际执行 workflow 的 SHA256 核对块（`artifacts/R01/workflow-steps/5.ps1`），得到 `PASS verified 344 static PNG checksums.`，日志 `artifacts/ci/logs/static-sha256.log`。这不等于 hosted Actions 已运行。

使用 requesting-code-review 技能进行了独立只读审查。缺少诊断模块和 EditorConfig 换行规则两项意见均已修复并复核；审查确认可提交本轮文档，但不能宣称 R01 完整验收通过。

### 遗留与风险

- **P0 阻塞仍在**：默认门禁失败；修复需要后续明确授权修改 PRODUCT 文档或对应断言，不在本轮越界。没有为失败寻找绕过路径。
- 本轮**没有**做安装器、自动更新、代码签名、兼容性矩阵、.NET 4.8 升级、i18n。Release exe 当前 Authenticode 为 `NotSigned`。
- 本机环境为 Windows 11 Pro `10.0.26300`、PowerShell `5.1.26100.9444`；未开展真实硬件查询/写入或鼠标控制验收，也未启动交互 GUI 验收。现有构建的真实 hash 在 BUILD.md，本轮哈希不是未来重建的固定值。
- GitHub remote 当前为空，没有推送、创建 tag、发布包或执行 hosted CI。workflow 的实际 hosted 环境表现未验证；本机未发现硬编码用户目录依赖，本机默认门禁先在上述文档断言处失败。CI 的 windows-latest/系统 Framework 工具链仍可能发生环境差异，完整输出将按 always 条件上传。
- GitHub private vulnerability reporting 是否启用尚未确认；SECURITY.md 明确指出这一前提，维护者需在正式分发前启用并核对入口。
- impeccable context 已按会话约束运行。工具提示 Register/sidecar 漂移、不了解 windows 平台词汇及可用升级；依任务优先级保留本项目的 windows/product 信息与 v4.3.1，不升级、不修复设计资产，也不使用 web live 流程。
- 本机日志、图像、ZIP 和 commit.txt 均属于既有忽略目录中的交付证据，未提交进 Git；需随本机交付保存。便携包仍是候选包，默认门禁及后续 GUI/硬件验收通过前不可正式发布。

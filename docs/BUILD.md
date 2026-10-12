# 构建说明

目标是 Windows WPF、.NET Framework 4.0、C# 5、x64。所有界面使用 C#；没有 `.xaml` 文件或 NuGet 依赖。需要 Windows 的 Framework64 v4 系统编译器/MSBuild、WPF 程序集及 PowerShell 5.1。应用的目标框架是 v4.0，不代表机器只安装了 .NET 4.0；不在本轮升级框架。

## 构建前退出应用

先处理未保存的设置，再从仓库根目录执行：

```powershell
Stop-Process -Name LumaDeck -ErrorAction SilentlyContinue
```

这是两条路径的构建前步骤。运行中的 exe 或正在加载它的验证 PowerShell 进程会锁定文件，导致 CS0016。静态渲染、发布门禁和重建同一 exe 必须串行；只停止 LumaDeck 不会释放其他进程持有的程序集。

## 路径 A：直接编译

```powershell
cmd /c build-exe.cmd
if ($LASTEXITCODE -ne 0) { throw 'Direct build failed' }
```

`build-exe.cmd` 使用系统 `csc.exe`，首选 `C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe`，目标 winexe/x64，嵌入三种托盘图标；默认输出根目录 `LumaDeck.exe`。它没有显式 `/langversion:5` 开关，C# 5 约束由既定工具链、源代码约束及 formal project 的 `LangVersion=5` 保持；本轮不更改脚本。

可传入输出路径进行隔离构建：`cmd /c build-exe.cmd build-checks\LumaDeck.check.exe`。直接编译默认不输出 PDB；不要把这条路径与 MSBuild Release 的哈希混用。

## 路径 B：既有 solution/project

`LumaDeck.sln` + `LumaDeck.csproj` 是既有非 SDK-style 项目，声明 `TargetFrameworkVersion=v4.0`、`LangVersion=5`、`PlatformTarget=x64`。可在 Visual Studio 中选择 Release/x64，或用现有系统 MSBuild：

```powershell
$msbuild = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\MSBuild.exe'
& $msbuild .\LumaDeck.sln /nologo /t:Rebuild /p:Configuration=Release /p:Platform=x64
if ($LASTEXITCODE -ne 0) { throw 'MSBuild failed' }
```

项目默认输出 `bin/x64/Release/LumaDeck.exe` 与 `LumaDeck.pdb`（Debug 为 `bin/x64/Debug`）。标准验证用以下入口覆盖输出路径为 `artifacts/Release`，并核对版本、嵌入资源和图标帧：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify-build-project.ps1
if ($LASTEXITCODE -ne 0) { throw 'Build verification failed' }
```

本轮实际运行的 `verify-release.ps1` 已执行并通过该 MSBuild 子步骤，生成 `artifacts/Release/LumaDeck.exe` 和 `LumaDeck.pdb`。后续默认发布门禁在既有 PRODUCT 文档断言失败，不能将单独构建成功称为完整发布验收通过。

## 本轮实际产物（2026-10-12）

本地环境：Windows 11 Pro `10.0.26300`，PowerShell `5.1.26100.9444`。以下为本轮亲自构建后用 `Get-FileHash -Algorithm SHA256` 记录的真实字节，不是跨构建保证；编译路径、工具链、时间及源代码变化都可能改变哈希。

| 路径 | 字节数 | SHA256 |
| --- | ---: | --- |
| `LumaDeck.exe` | 1858048 | `2C0DE061154EADFFD1AEC27651DE9AFCBA7B7489F14EC5BDCF49DB8C60CEF3B3` |
| `artifacts/Release/LumaDeck.exe` | 1832960 | `DFBC39D5C965F628F01800CAE258C09A3095884BD48B6850480B3E1A06FEE481` |
| `artifacts/Release/LumaDeck.pdb` | 597504 | `1329462C7A6936372A558229773544E1D2E4A120F080BEAAA38C516FCB07EA92` |

当前应用版本 `1.0.0`，AssemblyVersion / AssemblyFileVersion 均为 `1.0.0.0`；Release exe 的 Authenticode 状态为 `NotSigned`。

```powershell
Get-FileHash -Algorithm SHA256 .\LumaDeck.exe, .\artifacts\Release\LumaDeck.exe, .\artifacts\Release\LumaDeck.pdb
Get-AuthenticodeSignature .\artifacts\Release\LumaDeck.exe
```

## 分发清单

发布脚本使用 `artifacts/Release` 的 exe/PDB，加入全部 `assets`、LICENSE、CHANGELOG、README、SUPPORT、SECURITY、`docs/BUILD.md`、`docs/RELEASE.md`、`docs/VERSIONING.md` 与既有 `diagnose-lumadeck.ps1` 及其依赖 `MonitorControl.psm1`。不分发 runtime、用户设置、验证探针或中间输出。图标已嵌入 exe，assets 仍按任务书随包提供。

ZIP 与对应 SHA256 由 `scripts/package-release.ps1` 生成，具体命令与完整门禁见 [RELEASE](RELEASE.md)。本轮试包仅验证打包流程；默认发布门禁未通过，不能正式分发。

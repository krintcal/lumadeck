# R02 — 启动时发布导航选中状态（UIA 可访问性缺陷）

> 由普瑞塞斯起草并定位。优先级：**博士当次指令 > 本任务书 > AGENTS.md > 其他文档**。

## 缺陷（已定位，带回溯证据）

`verify-ui-runtime.ps1` 必现失败：

```
== UI runtime templates ==
Current navigation selection is not exposed through UIA.
FAIL UI runtime templates failed with exit code 1.
```

根因（已核对代码）：

- 该检查读取 Displays 导航按钮的 `AutomationProperties.ItemStatus`，要求匹配 `Selected|已选择`。
- `ProductShellWindow.UpdateNavigationSelection(ProductPage)`（`ProductShellWindow.cs:617`）是**唯一**写 `ItemStatus` 的地方，而它**只被 `TryShowPage()` 调用**（`:440`）。
- `RequestPage()`（`:407`）在 `page == activePage` 时**提前返回**（`:415-417`），不进入 `TryShowPage()`。
- 结果：启动后默认页（Displays）**从未发布过选中状态**，`ItemStatus` 为空串 → 检查失败。

这同时是一条**真实可访问性缺陷**：自动化与屏幕阅读器在启动时读不到"当前在哪一页"，而 `PRODUCT.md` 的 Accessibility 段明确要求"状态不得只靠颜色表达"。

## 本轮目标

让外壳在**首次显示默认页时**就把导航选中状态发布出去（UIA `ItemStatus` 与视觉高亮都要与 `TryShowPage` 现有语义一致），并且**不改变任何其它行为与像素**（预期视觉零变化）。

## 允许改动的文件（白名单）

- `ProductShellWindow.cs` —— 只允许：在构造/首次显示默认页的路径上补一次 `UpdateNavigationSelection(activePage)`（或等价的最小改动），必要时让 `RequestPage()` 在 `page == activePage` 的提前返回分支里也保证选中状态已发布。不得重构导航结构、不得改名、不得改视觉令牌。
- `docs/project-completeness/R02-nav-selection-uia.md` —— 本轮交付报告。

**其它一律不动**：不改任何 `verify-*.ps1`、不改 `PRODUCT.md`/`DESIGN.md`/`AGENTS.md`、不改 `DisplaysPage.cs` 等其它源码、不改构建脚本、不重排文件、不新增依赖。

## 硬性验收（每条都要在报告里给命令与原始输出）

1. `cmd /c build-exe.cmd` 通过（构建前先 `Stop-Process -Name LumaDeck`）。
2. **单跑** `powershell -ExecutionPolicy Bypass -File .\verify-ui-runtime.ps1` **PASS**。
3. **全量** `powershell -ExecutionPolicy Bypass -File .\verify-release.ps1` **PASS**（R01 之后它只剩这一条红；本轮之后应为全绿。**不得修改任何验证脚本来让它变绿**——若发现别的断言过时，写进报告，不要顺手改）。
4. 证据：
   - `verify-ui-runtime.ps1` 在改动前/后的失败与通过输出（原始文本）。
   - Displays 按钮的 `ItemStatus` 实际值（改动前为空、改动后为 `已选择`/`Selected`，用脚本打印出来）。
   - 亮/暗两张 Displays 页截图（若像素完全一致，明确写"视觉零变化"并给出两张图路径；不一致则必须解释原因）。
5. 视觉零变化的构造证明：`git diff --stat 0cc5861..HEAD -- '*.cs'` 只应列出 `ProductShellWindow.cs`。
6. 一个 commit，信息：`ui: R02 - publish initial navigation selection to UIA`。
7. 报告写到 `docs/project-completeness/R02-nav-selection-uia.md`：目标 / 根因 / 改动文件与 diff 摘要 / 每条验收的命令与结果 / 遗留与风险 / commit hash。

## 备注

- 已知与本轮无关的背景：R01（`docs: R01 - project shell`）只新增文档与 CI 文件，未改任何生产代码；其后的 `test: accept current PRODUCT.md phrasing in the task-9 doc gate` 只修了一条过期断言。
- 若 `verify-release.ps1` 还暴露出**第三条**与本轮无关的失败，不要顺手修：停下来，把它写进报告，由博士决定是否开下一轮。

---

## 执行报告（2026-10-12）

**结果：未完成验收，已按本任务书的停止条件结束修改工作。** 全量验证暴露了任务书所述导航缺陷以外的失败；未修改生产代码或任何验证脚本。

### 目标、根因复核与证据分级

目标保持原任务书：默认 Displays 页首次显示时发布导航 UIA 状态，保持其它行为和像素不变。

本次起点为 `0cc5861`，工作区只有本任务书未跟踪。实际源码与上面的根因描述不一致：

- `ProductShellWindow.cs:326` 构造函数末尾已有 `TryShowPage(ProductPage.Displays)`。
- `ProductShellWindow.cs:440` 的 `TryShowPage()` 已调用 `UpdateNavigationSelection(page)`。
- `ProductShellWindow.cs:625` 已使用 `AutomationProperties.SetItemStatus()` 发布本地化状态。
- `git show 0cc5861:ProductShellWindow.cs` 同样包含上述首次显示调用；不是本轮补上的代码。
- 从当前源码重建后，构造完成的 Displays 按钮、标准 AutomationPeer 的 `ItemStatus` 均为 `已选择`，`Tag` 为 `Selected`。再次调用 `RequestPage(Displays)` 后状态仍为 `已选择`。

**P0（本轮验收阻塞）**：重建后的单跑与全量验证均报 `English Displays production shell contains an out-of-bounds DisplaysPage.`，位置为 `verify-ui-runtime.ps1:755`。这与导航状态断言不同；本轮没有定位或修复其原因。

**P1（任务定位不符）**：没有复现 `Current navigation selection is not exposed through UIA.`，也没有观察到构造后 `ItemStatus` 为空。开始时现有可执行文件的单跑 PASS；从当前源码重建后遇到上述越界失败。两次结果差异的原因尚未确定，不能据此声称现有可执行文件过期或源码已修复了越界问题。

### 改动文件与 diff 摘要

仅提交 `docs/project-completeness/R02-nav-selection-uia.md`：保留原任务书并追加本报告、命令与原始输出。`ProductShellWindow.cs` 无改动；不添加重复的状态更新调用。其它源码、验证脚本、构建脚本、设计文档、依赖均无改动。

证据日志和截图位于已忽略的 `runtime/diagnostics/R02/`，不加入提交。依据本任务书的白名单，不另建 `docs/ui-upgrade/rounds/` 报告。

### 验收结果

| 条目 | 结果 |
| --- | --- |
| 停进程后 `cmd /c build-exe.cmd` | PASS，退出码 0，无编译器输出 |
| 单跑 `verify-ui-runtime.ps1` | 开始时现有可执行文件 PASS；重建后 FAIL，退出码 1，DisplaysPage 越界 |
| 全量 `verify-release.ps1` | FAIL，退出码 1，停在 UI runtime templates 的同一越界断言 |
| 导航 `ItemStatus` 实际值 | 构造后、AutomationPeer、重复请求均为 `已选择`；不存在可提供的“空串 → 已选择”修复对照 |
| 亮/暗 Displays 截图 | 已保存 820 × 560、100%、英文 ready 固定数据截图；为当前源码基线，未伪造修改后截图 |
| 静态渲染证据 | `verify-static-ui-render.ps1` PASS，344 个用例；不替代失败的 UI runtime 全量门禁 |
| C# 差异构造证明 | `git diff --stat 0cc5861..HEAD -- '*.cs'` 输出为空；本轮没有源码差异 |
| 一个 commit | 仅报告提交，使用指定消息；不能视为修复完成或全绿验收 |

### 截图与视觉结论

- 亮：`runtime/diagnostics/R02/displays-light-before.png`
- 暗：`runtime/diagnostics/R02/displays-dark-before.png`

两张图来自现有 `verify-static-ui-render.ps1` 的生产控件静态渲染，分别复制自 `page-displays-ready-en-light-100.png` 与 `page-displays-ready-en-dark-100.png`。已直接查看，两张图的 Displays 导航均高亮。它们不是交互式真实窗口截图，不证明真实键盘或每显示器 DPI 行为。

**源码视觉零变化**：生产源码、令牌与布局未改；没有进行独立的修改后渲染，因此不声称已完成前后逐像素相等验证。

```text
displays-light-before.png SHA256 B0F215E9B68BBB6E1A015228424B82CFECEA5F149466C2F703735D0E585556EA
displays-dark-before.png  SHA256 F04736D7E0802B101F6AE99CB16939F4F7A3D3E81EB86B471FCA66B9E2FE5478
```

### 遗留与风险

遵守“暴露其它失败时停下”的指令，没有改 `DisplaysPage.cs` 或放宽断言。全量门禁停在 UI runtime templates，其后的步骤没有由该次全量执行覆盖。R02 的全绿验收、导航失败前后对照、独立前后截图对比未完成；任务书的根因需要先与当前基线重新对齐，再决定下一轮范围。

未启动正式托盘实例：构建前已按要求停止 LumaDeck，失败后保持停止状态，避免将尚未通过全量验证的运行状态当成交付结果。

### 提交标识

基线 commit：`0cc5861`。本报告所在提交的完整 hash 可用以下命令取得（提交不在自身正文内嵌自己的 hash，避免自引用；最终交付回复提供实际短 hash）：

```powershell
git log -1 --format=%H -- docs/project-completeness/R02-nav-selection-uia.md
```

提交消息：`ui: R02 - publish initial navigation selection to UIA`。该消息按任务书保留；提交内容是执行报告，导航状态发布是基线已有行为。

### 命令与原始输出

以下按实际执行结果记录；没有生成任务书预期但未观测到的导航失败文本。

#### 构建

```powershell
Stop-Process -Name LumaDeck -ErrorAction SilentlyContinue; cmd /c build-exe.cmd
```

原始输出（末行是执行包装器打印的退出码）：

```text

BUILD_EXIT=0
```

#### 现有可执行文件：修改前单跑

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-ui-runtime.ps1
```

原始输出（末行是执行包装器打印的退出码）：

```text
PASS mounted production peers, localized UIA state, per-surface high contrast, WPF-predicted focus traversal, rendered 2-DIP focus adorner, intrinsic preview settings isolation, preview zoom, and 96/144/192 offscreen DPI rendering verified; no real keyboard session or per-monitor DPI behavior is claimed.

VERIFY_EXIT=0
```

#### 从当前源码重建后：单跑（无源码修改）

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-ui-runtime.ps1
```

原始输出（末行是执行包装器打印的退出码）：

```text
powershell : English Displays production shell contains an out-of-bounds DisplaysPage.
所在位置 行:2 字符: 1
+ powershell -ExecutionPolicy Bypass -File .\verify-ui-runtime.ps1 2>&1 ...
+ ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    + CategoryInfo          : NotSpecified: (English Display...s DisplaysPage.:String) [], RemoteException
    + FullyQualifiedErrorId : NativeCommandError

At C:\Users\12547\Desktop\LumaDeck\verify-ui-runtime.ps1:755 char:13
+             throw "$Description contains an out-of-bounds $($element. ...
+             ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    + CategoryInfo          : OperationStopped: (English Display...s DisplaysPage.:String) [], RuntimeException
    + FullyQualifiedErrorId : English Displays production shell contains an out-of-bounds DisplaysPage.


VERIFY_EXIT=1
```

#### 全量（无源码修改）

```powershell
powershell -ExecutionPolicy Bypass -File .\verify-release.ps1
```

原始输出（末行是执行包装器打印的退出码）：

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
METRIC aperture-performance shell-first-frame-ms=57 first-useful-ms=7 replacement-workers=2 timeout-workers=2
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
powershell : English Displays production shell contains an out-of-bounds DisplaysPage.
所在位置 行:2 字符: 1
+ powershell -ExecutionPolicy Bypass -File .\verify-release.ps1 > runti ...
+ ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    + CategoryInfo          : NotSpecified: (English Display...s DisplaysPage.:String) [], RemoteException
    + FullyQualifiedErrorId : NativeCommandError

At C:\Users\12547\Desktop\LumaDeck\verify-ui-runtime.ps1:755 char:13
+             throw "$Description contains an out-of-bounds $($element. ...
+             ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    + CategoryInfo          : OperationStopped: (English Display...s DisplaysPage.:String) [], RuntimeException
    + FullyQualifiedErrorId : English Displays production shell contains an out-of-bounds DisplaysPage.

FAIL UI runtime templates failed with exit code 1.

RELEASE_EXIT=1
```

#### 实际导航状态与标准 AutomationPeer（重建后，无源码修改）

以下反射探针在 PowerShell 中执行。没有调用 `TryShowPage()` 或私有状态更新方法来修饰初始结果；第一次读取发生在构造函数返回后。

```powershell
Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
$r02Assembly = [Reflection.Assembly]::LoadFrom((Join-Path (Get-Location) 'LumaDeck.exe'))
$r02Static = [Reflection.BindingFlags]'NonPublic,Public,Static'
$r02Instance = [Reflection.BindingFlags]'NonPublic,Public,Instance'
$r02PanelType = $r02Assembly.GetType('LumaDeckApp.ProductShellWindow')
$r02PageType = $r02Assembly.GetType('LumaDeckApp.ProductPage')
$r02Settings = $r02Assembly.GetType('LumaDeckApp.AppSettings').GetMethod('CreateDefault', $r02Static).Invoke($null, @())
$r02Snapshot = [Activator]::CreateInstance($r02Assembly.GetType('LumaDeckApp.MonitorSnapshotService'), $true)
$r02Scheduler = [Activator]::CreateInstance($r02Assembly.GetType('LumaDeckApp.MonitorCommandScheduler'), $true)
$r02Commands = [Activator]::CreateInstance($r02Assembly.GetType('LumaDeckApp.AppCommandRegistry'), $true)
$r02Constructor = @($r02PanelType.GetConstructors($r02Instance) | Where-Object { $_.GetParameters().Count -eq 4 })[0]
$r02Panel = $null
try {
    $r02Panel = $r02Constructor.Invoke(@($r02Settings, $r02Snapshot, $r02Scheduler, $r02Commands))
    $r02Nav = $r02PanelType.GetField('navigationButtons', $r02Instance).GetValue($r02Panel)
    $r02Button = $r02Nav[[Enum]::Parse($r02PageType, 'Displays')]
    $r02Status = [System.Windows.Automation.AutomationProperties]::GetItemStatus($r02Button)
    $r02Peer = [System.Windows.Automation.Peers.UIElementAutomationPeer]::CreatePeerForElement($r02Button)
    $r02Lines = @(('Constructed Displays.ItemStatus="{0}"; Peer.ItemStatus="{1}"; Tag="{2}"' -f $r02Status, $r02Peer.GetItemStatus(), $r02Button.Tag))
    [void]$r02PanelType.GetMethod('RequestPage', $r02Instance).Invoke($r02Panel, @([Enum]::Parse($r02PageType, 'Displays')))
    $r02Lines += ('After RequestPage(Displays).ItemStatus="{0}"' -f [System.Windows.Automation.AutomationProperties]::GetItemStatus($r02Button))
    $r02Lines | Tee-Object -FilePath runtime/diagnostics/R02/item-status.txt
}
finally {
    if ($null -ne $r02Panel) { $r02Panel.Close() }
    $r02Scheduler.Dispose()
}
```

原始输出：

```text
Constructed Displays.ItemStatus="已选择"; Peer.ItemStatus="已选择"; Tag="Selected"
After RequestPage(Displays).ItemStatus="已选择"
```

#### 源码差异证明

```powershell
git diff --stat 0cc5861..HEAD -- '*.cs'
```

原始输出为空（退出码 0）。与预期“只列出 ProductShellWindow.cs”不同，本轮没有修改任何 C# 文件。

#### 静态渲染与截图保存（无源码修改）

```powershell
powershell -STA -ExecutionPolicy Bypass -File .\verify-static-ui-render.ps1
Copy-Item -LiteralPath runtime/diagnostics/static-matrix/page-displays-ready-en-light-100.png -Destination runtime/diagnostics/R02/displays-light-before.png
Copy-Item -LiteralPath runtime/diagnostics/static-matrix/page-displays-ready-en-dark-100.png -Destination runtime/diagnostics/R02/displays-dark-before.png
```

原始输出（最后一行为包装器打印的退出码；Copy-Item 无输出）：

```text
PASS static production-control matrix rendered 344 cases (15864105 bytes; manifest 335940E656EE0FF4AF116AAD04869C499035B4DFEC2FD90FB4C57928C4B22DCC) to C:\Users\12547\Desktop\LumaDeck\runtime\diagnostics\static-matrix without entering the visible virtual desktop, changing foreground focus, injecting input, or reading monitor hardware.
METRIC static-flyout-corners samples=16 production-contract=required first=flyout-normal-en-light-100=#FFF9FAFB,#FFF9FAFB,#FFF9FAFB,#FFF9FAFB
STATIC_EXIT=0
```

#### 设计流程准备

已读取本仓库 impeccable v4.3.1 的 `SKILL.md`、`reference/audit.native.md`、`reference/craft-floor.md` 及项目 `PRODUCT.md`、`DESIGN.md`。根目录的 `scripts\impeccable.cmd context` 路径不可用，随后执行实际技能目录内的 `.\.agents\skills\impeccable\scripts\impeccable.cmd context` 成功。保持 Windows/product 上下文；未使用浏览器 live 工作流，也未修改设计资产。

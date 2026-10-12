# R03 — UI runtime 两条失败的诊断报告

日期：2026-10-12；基线：`10d5bd0`。本轮只诊断，未实施修法；唯一提交文件为本报告。完整日志、ASCII 探针及截图保存在已忽略的 `runtime/diagnostics/R03/`。原任务书保存在该目录的 `task-brief.md`；附录提供完整最小探针，便于从本报告重新生成。

## ① 结论摘要（8 条）

1. **P0 / 门禁误报**：`verify-ui-runtime.ps1:838` 需要“中文 ItemStatus + 被错误解码的中文正则”这一组合。本机 PowerShell 5.1 / CP936 将无 BOM UTF-8 的 `Selected|已选择` 读为 `Selected|宸查€夋嫨`。
2. 按钮及 AutomationPeer 正确返回 `已选择`，`Tag=Selected`；不是产品缺失 UIA 状态。英文 `Selected` 能匹配同一损坏正则的英文分支。
3. **P0 / 时序不稳定**：第二条实际抛出位置为 `verify-ui-runtime.ps1:755`，调用点 `:1641–1648`；不是 `verify-static-ui-render.ps1:317`。
4. 自然失败时 root=`820×560`，page=`665.6×520`，入场 Y=`1.92624828612675`，bottom=`561.9262482861268`，超过断言的 `561`。
5. `:731–735` 的 250ms 墙钟等待不保证 140ms 页面动画时钟完成；受控停顿可让等待循环一次 DispatcherFrame 都不执行。
6. **真实桌面 100% / 125%** 均复现中文误报与受控时序越界；禁用探针实例动画后同样停顿通过，100% 不是第二条的充分修法。
7. 两条独立：第一条在前，会遮住后面的英文高对比检查；分别只运行到目标断言的最小探针无需任何前置 PASS。
8. 不声称“CI / 干净机器不会红”。自然越界的具体调度延迟来源尚未确定；直接条件是检查时页面平移未消退，而非只在某种语言或 DPI 下发生。

## ② 完整复现命令与原始输出

从仓库根目录执行。将附录 A 的完整 ASCII 脚本保存为 `runtime/diagnostics/R03/minimal.ps1`；它只读取原 verify 的声明与目标断言，没有修改原文件。切片行号对应本报告基线与文末 SHA256；后续脚本改版需重新对齐。

### 失败一：正确中文状态匹配错误解码的正则

```powershell
powershell -NoProfile -STA -ExecutionPolicy Bypass -File runtime/diagnostics/R03/minimal.ps1 -Mode navigation -Culture zh-CN -Encoding Default
```

原始输出（`minimal-nav-zh.log`）：

```text
MINIMAL mode=navigation culture=zh-CN encoding=Default deadlineDelay=0 noMotion=False
STATUS=已选择 TAG=Selected
ERROR=Current navigation selection is not exposed through UIA.
POSITION=所在位置 行:7 字符: 9
+         throw "Current navigation selection is not exposed through UI ...
+         ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
```

同一脚本的英文与 UTF-8 对照：

```powershell
powershell -NoProfile -STA -ExecutionPolicy Bypass -File runtime/diagnostics/R03/minimal.ps1 -Mode navigation -Culture en-US -Encoding Default
powershell -NoProfile -STA -ExecutionPolicy Bypass -File runtime/diagnostics/R03/minimal.ps1 -Mode navigation -Culture zh-CN -Encoding UTF8
```

```text
MINIMAL mode=navigation culture=en-US encoding=Default deadlineDelay=0 noMotion=False
STATUS=Selected TAG=Selected
MINIMAL_PASS
```
```text
MINIMAL mode=navigation culture=zh-CN encoding=UTF8 deadlineDelay=0 noMotion=False
STATUS=已选择 TAG=Selected
MINIMAL_PASS
```

直接调用未修改完整 verify 的 ASCII 包装器如下，保存为 `runtime/diagnostics/R03/full-original.ps1`：

```powershell
param([string]$Culture='zh-CN')
[Threading.Thread]::CurrentThread.CurrentCulture=[Globalization.CultureInfo]::GetCultureInfo($Culture)
[Threading.Thread]::CurrentThread.CurrentUICulture=[Globalization.CultureInfo]::GetCultureInfo($Culture)
$repo=(Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
& (Join-Path $repo 'verify-ui-runtime.ps1')
```

完整调用命令（本轮也已串行执行，中文在原文件第 838 行失败，英文 PASS）：

```powershell
powershell -NoProfile -STA -ExecutionPolicy Bypass -File runtime/diagnostics/R03/full-original.ps1 -Culture zh-CN
powershell -NoProfile -STA -ExecutionPolicy Bypass -File runtime/diagnostics/R03/full-original.ps1 -Culture en-US
```

本轮完整调用实际抛出 `verify-ui-runtime.ps1:838` 的堆栈见第 ③ 节。`Default` 在本机是 CP936；UTF-8 默认编码的宿主不自动满足此条件。

### 失败二：边界检查时入场平移尚未结束

```powershell
powershell -NoProfile -STA -ExecutionPolicy Bypass -File runtime/diagnostics/R03/minimal.ps1 -Mode bounds -Culture en-US -Encoding UTF8 -Delay 300
```

**这是确定性故障注入**：只在内存里的目标断言函数中，原 `motionSettledAt=UtcNow+250ms` 后插入 300ms 停顿，模拟进入 Dispatcher 等待前失去调度。原文件未变，300ms 不是自然失败已测得的停顿长度。它证明墙钟等待与动画终态不等价。

原始输出（真实 125%，`minimal-bounds-en.log`）：

```text
MINIMAL mode=bounds culture=en-US encoding=UTF8 deadlineDelay=300 noMotion=False
ROOT=820,560 PAGE_BOUNDS=154,42,665.6,520 TRANSFORM=1,0,0,1,0,2 DEVICE=1.25,0,0,1.25,0,0
ERROR=English Displays production shell contains an out-of-bounds DisplaysPage.
POSITION=At line:37 char:13
+             throw "$Description contains an out-of-bounds $($element. ...
+             ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
```

唯一改变探针实例动画设置的反事实对照：

```powershell
powershell -NoProfile -STA -ExecutionPolicy Bypass -File runtime/diagnostics/R03/minimal.ps1 -Mode bounds -Culture en-US -Encoding UTF8 -Delay 300 -DisableMotion
```

```text
MINIMAL mode=bounds culture=en-US encoding=UTF8 deadlineDelay=300 noMotion=True
ROOT=820,560 PAGE_BOUNDS=154,40,665.6,520 TRANSFORM=Identity DEVICE=1.25,0,0,1.25,0,0
MINIMAL_PASS
```

**未注入停顿的自然失败**：完整 verify 源码显式按 UTF-8 载入内存以绕过第一条；仅在 `:755` 抛出前增加坐标输出。入口 zh-CN，经原脚本切换至 English 分支后失败。`full-zh-utf8-sequential.log` 原始执行段：

```text
REQUEST Culture=zh-CN Encoding=UTF8 Mode=full-memory Language=Default Prefix=False
SOURCE_HEAD=70-61-72-61-6D-28-29-0A
FAIL_BOUNDS description=English Displays production shell root=820,560 page=665.6,520 bounds=154,41.9262482861268,665.6,520 transform=1,0,0,1,0,1.92624828612675 dpi=1.25,0,0,1.25,0,0
ERROR=English Displays production shell contains an out-of-bounds DisplaysPage.
POSITION=At line:755 char:311
+ ... mToDevice); throw "$Description contains an out-of-bounds $($element. ...
+                 ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
STACK=at Assert-HighContrastSurface, <No file>: line 755
at <ScriptBlock>, <No file>: line 1645
at <ScriptBlock>, C:\Users\12547\Desktop\LumaDeck\runtime\diagnostics\R03\probe.ps1: line 45
PROBE_EXIT=1
```

可重建自然失败入口的 ASCII 包装器如下。保存为 `runtime/diagnostics/R03/full-utf8.ps1`，从仓库根运行 `powershell -NoProfile -STA -ExecutionPolicy Bypass -File runtime/diagnostics/R03/full-utf8.ps1`。**未注入停顿，结果受调度影响，也可能 PASS。**

```powershell
[Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::GetCultureInfo('zh-CN')
[Threading.Thread]::CurrentThread.CurrentUICulture = [Globalization.CultureInfo]::GetCultureInfo('zh-CN')
$env:LUMADECK_VERIFY_EXE = (Resolve-Path '.\LumaDeck.exe').Path
$text = Get-Content '.\verify-ui-runtime.ps1' -Raw -Encoding UTF8
$text = $text.Replace('$root = Split-Path -Parent $MyInvocation.MyCommand.Path', '$root = (Get-Location).Path')
$text = $text.Replace('throw "$Description contains an out-of-bounds $($element.GetType().Name)."', 'Write-Output ("FAIL_BOUNDS description=" + $Description + " root=" + $Root.RenderSize + " page=" + $element.RenderSize + " bounds=" + $bounds + " transform=" + $element.RenderTransform.Value + " dpi=" + ([System.Windows.PresentationSource]::FromVisual($Root)).CompositionTarget.TransformToDevice); throw "$Description contains an out-of-bounds $($element.GetType().Name)."')
& ([scriptblock]::Create($text))
```

完整验证有固定临时设置目录，应串行运行。本轮一次并行验证的第三条错误见第 ⑤ 节。

## ③ 问题 1–5：逐项答案与原始输出

### 问题 1：抛出位置及前置状态

| 失败 | 抛出 / 调用位置 | 前置状态 |
| --- | --- | --- |
| 导航选中状态 | `verify-ui-runtime.ps1:838`；条件 `:837`，读取状态 `:832–836` | 四参数 Shell 已构造，Content 手工 Measure/Arrange `820×560` DIP；中文状态与错误解码正则不匹配。前面已检查 Name、HelpText、ItemStatus 非空及焦点样式，失败在状态匹配而非状态发布。 |
| English Displays 越界 | `verify-ui-runtime.ps1:755`；条件 `:752–754`；调用 `:1641–1648` | 独立 highContrastPanel 已注入颜色与固定快照；Content 脱离 Window 后挂入隐藏 HwndSource；RequestPage(Displays) 为当前页，构造时入场动画可能仍活动。TransformToAncestor 含 RenderTransform，bottom > root.ActualHeight+1。 |

`verify-static-ui-render.ps1:317` 是不同静态矩阵断言：容差 0.75 DIP，消息为 `contains out-of-bounds ...: bounds`，与本轮 `contains an out-of-bounds ...` 不同。本轮第二条没有来自静态脚本；没有重跑 release/static 来代替定位。高对比颜色注入只覆盖 Theme 配色，不等于系统 HighContrast=true，不保证 MotionPolicy 禁用动画。

`DisplaysPage.cs:196` 构造 AppState，`Models.cs:11–13,19–25` 按 CurrentUICulture 判定语言并设置 Localizer；构造前的默认 Localizer 枚举值不是最终 UI 语言。`Services.cs:194/:360` 定义中文/英文 selected；`ProductShellWindow.cs:624–627` 发布状态，`:326` 已调用首次 TryShowPage(Displays)。

详细探针的构造后中文状态、Peer 与实际解析后的字面量：

```text
REQUEST Culture=zh-CN Encoding=Default Mode=navigation Language=Default Prefix=False
SOURCE_HEAD=70-61-72-61-6D-28-29-0A
LOCALIZER=Chinese
STATUS=已选择 TAG=Selected PEER=已选择
LOCALIZER_AFTER=Chinese
STATUS_CODEPOINTS=U+5DF2,U+9009,U+62E9
PATTERN=Selected|宸查€夋嫨
PATTERN_CODEPOINTS=U+0053,U+0065,U+006C,U+0065,U+0063,U+0074,U+0065,U+0064,U+007C,U+5BB8,U+67E5,U+20AC,U+590B,U+5AE8
ERROR=Current navigation selection is not exposed through UIA.
POSITION=所在位置 行:7 字符: 9
+         throw "Current navigation selection is not exposed through UI ...
+         ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
STACK=在 <ScriptBlock>、<无文件> 中: 第 7 行
在 <ScriptBlock>、C:\Users\12547\Desktop\LumaDeck\runtime\diagnostics\R03\probe.ps1 中: 第 92 行
PROBE_EXIT=1
```
```text
REQUEST Culture=zh-CN Encoding=UTF8 Mode=navigation Language=Default Prefix=False
SOURCE_HEAD=70-61-72-61-6D-28-29-0A
LOCALIZER=Chinese
STATUS=已选择 TAG=Selected PEER=已选择
LOCALIZER_AFTER=Chinese
STATUS_CODEPOINTS=U+5DF2,U+9009,U+62E9
PATTERN=Selected|已选择
PATTERN_CODEPOINTS=U+0053,U+0065,U+006C,U+0065,U+0063,U+0074,U+0065,U+0064,U+007C,U+5DF2,U+9009,U+62E9
PASS first navigation assertion
PROBE_EXIT=0
```

### 问题 2：完整性、DPI 感知、系统语言与显示缩放

实际系统动效开关与构造后的 MotionPolicy 也已读取（`actual125-policy.log`）；原始输出如下，说明“高对比测试配色”没有自动禁用页面动画：

正文日志块仅清理行尾空格；完整原始日志在诊断目录保留。

```text
SYSTEM_MOTION ClientAreaAnimation=True MenuAnimation=True HighContrast=False MotionPolicyEnabled=True
```

执行验证的进程为 64 位 Windows PowerShell 5.1、CLR 4.0、STA、管理员，token 完整性 RID=`0x3000`（High）。未将此读数推广到其它用户会话或 CI。

默认探针不调用 SetProcessDpiAwareness；项目生产源码和 verify 中也未找到显式调用。WPF 初始化前 GetProcessDpiAwareness=0，创建 WPF 宿主后读回 1（System-aware）。因此初始化前的 GetDpiForSystem=96 不代表真实桌面 100%。WPF 创建后，真实 125% 的系统/窗口 DPI 都为 120；真实 100% 都为 96。

未做 native API 拦截，不能排除框架内部调用 DPI API，也不声称已证明其内部调用的具体名称。额外进程明确调用 `SetProcessDpiAwareness(1)`，返回 `0x00000000` 且读回 awareness=1。两组原始环境输出如下（保留到 REQUEST 之前，不重复粘贴后面的断言输出）：

显式 awareness=1，`env-aware1-nav.log`：

```text
DPI_BEFORE=0
SetProcessDpiAwareness(1)=0x00000000
ADMIN=True
INTEGRITY_RID=0x3000
PROCESS_DPI_AWARENESS=1
THREAD_DPI_AWARENESS=1
GetDpiForSystem=120
LOGPIXELSX=120
LOGPIXELSY=120
PS_VERSION=5.1.26100.9444
CLR_VERSION=4.0.30319.42000
IS64BIT=True
APARTMENT=STA
CurrentCulture=zh-CN
CurrentUICulture=en-US
DEFAULT_CODEPAGE=936
USER_DEFAULT_UI_LANG=0x0804
SYSTEM_DEFAULT_UI_LANG=0x0804


LanguageTag     : zh-Hans-CN
Autonym         : 中文(中华人民共和国)
EnglishName     : Chinese
LocalizedName   : 简体中文(中国大陆)
ScriptName      : 中文(简体)
InputMethodTips : {0804:{81D4E9C9-1D3B-41BC-9E6C-4B40BF79E35E}{FA550B04-5AD7-411F-A5AC-CA038EC515D7}}
Spellchecking   : True
Handwriting     : True





Parent                         : en
LCID                           : 1033
KeyboardLayoutId               : 1033
Name                           : en-US
IetfLanguageTag                : en-US
DisplayName                    : English (United States)
NativeName                     : English (United States)
EnglishName                    : English (United States)
TwoLetterISOLanguageName       : en
ThreeLetterISOLanguageName     : eng
ThreeLetterWindowsLanguageName : ENU
CompareInfo                    : CompareInfo - en-US
TextInfo                       : TextInfo - en-US
IsNeutralCulture               : False
CultureTypes                   : SpecificCultures, InstalledWin32Cultures, FrameworkCultures
NumberFormat                   : System.Globalization.NumberFormatInfo
DateTimeFormat                 : System.Globalization.DateTimeFormatInfo
Calendar                       : System.Globalization.GregorianCalendar
OptionalCalendars              : {System.Globalization.GregorianCalendar, System.Globalization.GregorianCalendar}
UseUserOverride                : True
IsReadOnly                     : False





LogPixels      :
Win8DpiScaling : 0





PSChildName : AOC2703XI7RBHA022583_2F_07E9_FD^3F91515E5373607A076DC4A473AD9107
DpiValue    : 1

PSChildName : AOCB423XL4R7HA006339_1F_07E9_C8^C22137F0D6B16202F167D75AE53B38AF
DpiValue    : 0

PSChildName : AOCB512XM8RCHA003664_31_07E9_6C^FC02534D07BD06A492494AB1536B866B
DpiValue    : 0

PSChildName : SNY9E0216843009_05_07DB_78^00144087A5DA5C159815B436DA93BD63
DpiValue    : 4294967294

PSChildName : YCT1B310_30_07E9_0A^581776D42B40250DA9AA2B4E2D9DA880
DpiValue    : 4294967294

PSChildName : YCT1B310_35_07E9_05^E919191708856271C55DEB934C1AD83C
DpiValue    : 4294967294
```

初始默认进程，`nav-en-default.log`：

```text
DPI_BEFORE=0
SetProcessDpiAwareness=not called by probe
ADMIN=True
INTEGRITY_RID=0x3000
PROCESS_DPI_AWARENESS=0
THREAD_DPI_AWARENESS=0
GetDpiForSystem=96
LOGPIXELSX=96
LOGPIXELSY=96
PS_VERSION=5.1.26100.9444
CLR_VERSION=4.0.30319.42000
IS64BIT=True
APARTMENT=STA
CurrentCulture=zh-CN
CurrentUICulture=en-US
DEFAULT_CODEPAGE=936


LanguageTag     : zh-Hans-CN
Autonym         : 中文(中华人民共和国)
EnglishName     : Chinese
LocalizedName   : 简体中文(中国大陆)
ScriptName      : 中文(简体)
InputMethodTips : {0804:{81D4E9C9-1D3B-41BC-9E6C-4B40BF79E35E}{FA550B04-5AD7-411F-A5AC-CA038EC515D7}}
Spellchecking   : True
Handwriting     : True





Parent                         : en
LCID                           : 1033
KeyboardLayoutId               : 1033
Name                           : en-US
IetfLanguageTag                : en-US
DisplayName                    : English (United States)
NativeName                     : English (United States)
EnglishName                    : English (United States)
TwoLetterISOLanguageName       : en
ThreeLetterISOLanguageName     : eng
ThreeLetterWindowsLanguageName : ENU
CompareInfo                    : CompareInfo - en-US
TextInfo                       : TextInfo - en-US
IsNeutralCulture               : False
CultureTypes                   : SpecificCultures, InstalledWin32Cultures, FrameworkCultures
NumberFormat                   : System.Globalization.NumberFormatInfo
DateTimeFormat                 : System.Globalization.DateTimeFormatInfo
Calendar                       : System.Globalization.GregorianCalendar
OptionalCalendars              : {System.Globalization.GregorianCalendar, System.Globalization.GregorianCalendar}
UseUserOverride                : True
IsReadOnly                     : False





LogPixels      :
Win8DpiScaling : 0





PSChildName : AOC2703XI7RBHA022583_2F_07E9_FD^3F91515E5373607A076DC4A473AD9107
DpiValue    : 1

PSChildName : AOCB423XL4R7HA006339_1F_07E9_C8^C22137F0D6B16202F167D75AE53B38AF
DpiValue    : 0

PSChildName : AOCB512XM8RCHA003664_31_07E9_6C^FC02534D07BD06A492494AB1536B866B
DpiValue    : 0

PSChildName : SNY9E0216843009_05_07DB_78^00144087A5DA5C159815B436DA93BD63
DpiValue    : 4294967294

PSChildName : YCT1B310_30_07E9_0A^581776D42B40250DA9AA2B4E2D9DA880
DpiValue    : 4294967294

PSChildName : YCT1B310_35_07E9_05^E919191708856271C55DEB934C1AD83C
DpiValue    : 4294967294
```

用户/系统默认 UI LANGID 都是 `0x0804`（中文），Get-WinUserLanguageList=`zh-Hans-CN`；Windows 设置实际显示中文。验证进程最初 CurrentCulture=zh-CN、CurrentUICulture=en-US，包装器随后显式切换 culture。CP936 是默认代码页，不因 CurrentUICulture=en-US 而变成 UTF-8。

**真实缩放对照**：使用已安装 computer-use 的 Windows 设置页，将 125% 临时切到 100%，各项启动新进程，随后恢复 125% 并返回原“网络和 Internet”页面。证据：

- `runtime/diagnostics/R03/windows-scale-125.png`
- `runtime/diagnostics/R03/windows-scale-100.png`
- `runtime/diagnostics/R03/windows-scale-125-restored.png`

| 真实缩放 | 原 verify，en-US 入口 | 原 verify，zh-CN 入口 | 独立英文 bounds，截止后停顿 300ms | 相同停顿，禁用实例动画 |
| --- | --- | --- | --- | --- |
| 100% / 96 DPI | 本次 PASS | `:838` UIA 误报 | FAIL，bottom=562 > 561 | PASS，bottom=560 |
| 125% / 120 DPI | 本次 PASS；另一次完整 UTF-8 内存调用自然越界 | `:838` UIA 误报 | FAIL，bottom=562 > 561 | PASS，bottom=560 |

真实 100% 与 125% 的受控失败原始输出：

```text
REQUEST Culture=en-US Encoding=UTF8 Mode=bounds Language=Default Prefix=False
SOURCE_HEAD=70-61-72-61-6D-28-29-0A
LOCALIZER=Chinese
BEFORE assertion
DPI_AFTER_WPF=1 THREAD_AFTER_WPF=1 SYSTEM_AFTER_WPF=96
HOST requestedPixels=820x560 nativeRect=820x560 GetDpiForWindow=96 TransformToDevice=Identity
ROOT actual=820x560 desired=590,350 RenderSize=820,560
PAGE actual=666x520 desired=436,310 bounds=154,42,666,520 renderTransform=1,0,0,1,0,2
RENDER_TRACE injectedDelay=0 elapsed=376.1648 ticks=0 first=-1 last=-1
AFTER assertion
DPI_AFTER_WPF=1 THREAD_AFTER_WPF=1 SYSTEM_AFTER_WPF=96
HOST requestedPixels=820x560 nativeRect=820x560 GetDpiForWindow=96 TransformToDevice=Identity
ROOT actual=820x560 desired=590,350 RenderSize=820,560
PAGE actual=666x520 desired=436,310 bounds=154,42,666,520 renderTransform=1,0,0,1,0,2
ERROR=English Displays production shell contains an out-of-bounds DisplaysPage.
POSITION=At line:37 char:13
+             throw "$Description contains an out-of-bounds $($element. ...
+             ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
STACK=at Assert-HighContrastSurface, <No file>: line 37
at <ScriptBlock>, C:\Users\12547\Desktop\LumaDeck\runtime\diagnostics\R03\probe.ps1: line 140
PROBE_EXIT=1
```
```text
REQUEST Culture=en-US Encoding=UTF8 Mode=bounds Language=Default Prefix=False
SOURCE_HEAD=70-61-72-61-6D-28-29-0A
LOCALIZER=Chinese
BEFORE assertion
DPI_AFTER_WPF=1 THREAD_AFTER_WPF=1 SYSTEM_AFTER_WPF=120
HOST requestedPixels=820x560 nativeRect=820x560 GetDpiForWindow=120 TransformToDevice=1.25,0,0,1.25,0,0
ROOT actual=820x560 desired=590,351.2 RenderSize=820,560
PAGE actual=665.6x520 desired=436,311.2 bounds=154,42,665.6,520 renderTransform=1,0,0,1,0,2
RENDER_TRACE injectedDelay=0 elapsed=393.0915 ticks=0 first=-1 last=-1
AFTER assertion
DPI_AFTER_WPF=1 THREAD_AFTER_WPF=1 SYSTEM_AFTER_WPF=120
HOST requestedPixels=820x560 nativeRect=820x560 GetDpiForWindow=120 TransformToDevice=1.25,0,0,1.25,0,0
ROOT actual=820x560 desired=590,351.2 RenderSize=820,560
PAGE actual=665.6x520 desired=436,311.2 bounds=154,42,665.6,520 renderTransform=1,0,0,1,0,2
ERROR=English Displays production shell contains an out-of-bounds DisplaysPage.
POSITION=At line:37 char:13
+             throw "$Description contains an out-of-bounds $($element. ...
+             ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
STACK=at Assert-HighContrastSurface, <No file>: line 37
at <ScriptBlock>, C:\Users\12547\Desktop\LumaDeck\runtime\diagnostics\R03\probe.ps1: line 140
PROBE_EXIT=1
```

真实 100% 与 125% 的禁用动画对照：

```text
REQUEST Culture=zh-CN Encoding=UTF8 Mode=bounds Language=Default Prefix=False
SOURCE_HEAD=70-61-72-61-6D-28-29-0A
LOCALIZER=Chinese
BEFORE assertion
DPI_AFTER_WPF=1 THREAD_AFTER_WPF=1 SYSTEM_AFTER_WPF=96
HOST requestedPixels=820x560 nativeRect=820x560 GetDpiForWindow=96 TransformToDevice=Identity
ROOT actual=820x560 desired=590,350 RenderSize=820,560
PAGE actual=666x520 desired=436,310 bounds=154,40,666,520 renderTransform=Identity
PASS first high-contrast bounds assertion
RENDER_TRACE injectedDelay=0 elapsed=840.7057 ticks=0 first=-1 last=-1
AFTER assertion
DPI_AFTER_WPF=1 THREAD_AFTER_WPF=1 SYSTEM_AFTER_WPF=96
HOST requestedPixels=820x560 nativeRect=820x560 GetDpiForWindow=96 TransformToDevice=Identity
ROOT actual=820x560 desired=590,350 RenderSize=820,560
PAGE actual=666x520 desired=436,310 bounds=154,40,666,520 renderTransform=Identity
PROBE_EXIT=0
```
```text
REQUEST Culture=en-US Encoding=UTF8 Mode=bounds Language=Default Prefix=False
SOURCE_HEAD=70-61-72-61-6D-28-29-0A
LOCALIZER=Chinese
BEFORE assertion
DPI_AFTER_WPF=1 THREAD_AFTER_WPF=1 SYSTEM_AFTER_WPF=120
HOST requestedPixels=820x560 nativeRect=820x560 GetDpiForWindow=120 TransformToDevice=1.25,0,0,1.25,0,0
ROOT actual=820x560 desired=590,351.2 RenderSize=820,560
PAGE actual=665.6x520 desired=436,311.2 bounds=154,40,665.6,520 renderTransform=Identity
PASS first high-contrast bounds assertion
RENDER_TRACE injectedDelay=0 elapsed=881.7039 ticks=0 first=-1 last=-1
AFTER assertion
DPI_AFTER_WPF=1 THREAD_AFTER_WPF=1 SYSTEM_AFTER_WPF=120
HOST requestedPixels=820x560 nativeRect=820x560 GetDpiForWindow=120 TransformToDevice=1.25,0,0,1.25,0,0
ROOT actual=820x560 desired=590,351.2 RenderSize=820,560
PAGE actual=665.6x520 desired=436,311.2 bounds=154,40,665.6,520 renderTransform=Identity
PROBE_EXIT=0
```

另有 awareness=0 的进程级 96 DPI 虚拟化对照（`bounds-deadline300-aware0.log`），也失败；**它不是实际桌面 100% 测试**，没有替代上表的真实缩放对照。没有测试 Medium / 非管理员 token，故不能排除完整性相关影响；没有修改系统语言、代码页、动画或高对比开关。

### 问题 3：同一脚本显式切换英文 / 中文

详细探针 `probe.ps1 -Mode full` 先显式设置 CurrentCulture 和 CurrentUICulture，然后在独立作用域直接 `& $path` 执行未修改原 verify。实际命令（100% / 125% 各串行一组）：

```powershell
powershell -NoProfile -STA -ExecutionPolicy Bypass -File runtime/diagnostics/R03/probe.ps1 -Mode full -Culture en-US
powershell -NoProfile -STA -ExecutionPolicy Bypass -File runtime/diagnostics/R03/probe.ps1 -Mode full -Culture zh-CN
```

不依赖临时详细探针的重建方式是第 ② 节完整的 full-original.ps1 包装器（切换其 Culture 参数）。以下原样摘录完整日志从 REQUEST 到退出状态；环境原始段已在前节给出，没有翻译或改写错误。

100%，en-US（`actual100-full-en.log`）：

```text
REQUEST Culture=en-US Encoding=Default Mode=full Language=Default Prefix=False
SOURCE_HEAD=70-61-72-61-6D-28-29-0A
PASS mounted production peers, localized UIA state, per-surface high contrast, WPF-predicted focus traversal, rendered 2-DIP focus adorner, intrinsic preview settings isolation, preview zoom, and 96/144/192 offscreen DPI rendering verified; no real keyboard session or per-monitor DPI behavior is claimed.
PROBE_EXIT=0
```

100%，zh-CN（`actual100-full-zh.log`）：

```text
REQUEST Culture=zh-CN Encoding=Default Mode=full Language=Default Prefix=False
SOURCE_HEAD=70-61-72-61-6D-28-29-0A
ERROR=Current navigation selection is not exposed through UIA.
POSITION=所在位置 C:\Users\12547\Desktop\LumaDeck\verify-ui-runtime.ps1:838 字符: 9
+         throw "Current navigation selection is not exposed through UI ...
+         ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
STACK=在 <ScriptBlock>、C:\Users\12547\Desktop\LumaDeck\verify-ui-runtime.ps1 中: 第 838 行
在 <ScriptBlock>、C:\Users\12547\Desktop\LumaDeck\runtime\diagnostics\R03\probe.ps1 中: 第 62 行
PROBE_EXIT=1
```

125%，en-US（`actual125-full-en.log`）：

```text
REQUEST Culture=en-US Encoding=Default Mode=full Language=Default Prefix=False
SOURCE_HEAD=70-61-72-61-6D-28-29-0A
PASS mounted production peers, localized UIA state, per-surface high contrast, WPF-predicted focus traversal, rendered 2-DIP focus adorner, intrinsic preview settings isolation, preview zoom, and 96/144/192 offscreen DPI rendering verified; no real keyboard session or per-monitor DPI behavior is claimed.
PROBE_EXIT=0
```

125%，zh-CN（`actual125-full-zh.log`）：

```text
REQUEST Culture=zh-CN Encoding=Default Mode=full Language=Default Prefix=False
SOURCE_HEAD=70-61-72-61-6D-28-29-0A
ERROR=Current navigation selection is not exposed through UIA.
POSITION=所在位置 C:\Users\12547\Desktop\LumaDeck\verify-ui-runtime.ps1:838 字符: 9
+         throw "Current navigation selection is not exposed through UI ...
+         ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
STACK=在 <ScriptBlock>、C:\Users\12547\Desktop\LumaDeck\verify-ui-runtime.ps1 中: 第 838 行
在 <ScriptBlock>、C:\Users\12547\Desktop\LumaDeck\runtime\diagnostics\R03\probe.ps1 中: 第 62 行
PROBE_EXIT=1
```

第一条由入口 culture 决定初始 UIA 字符串。第二条所在的原 verify 矩阵在 `:1247–1255` 自行先切换 en-US / English；所以入口 zh-CN 绕过第一条后仍首先测试英文表面。独立中文 bounds 同样失败，详细探针输出 `Chinese Displays`（`actual100-bounds-zh-delay.log`），英文不是越界必要条件。

### 问题 4：窗口尺寸 / DPI 的全部相关参数

| 位置 | 原脚本实际参数 |
| --- | --- |
| 初始 UIA `:807–809` | Content Measure/Arrange=`820×560` WPF DIP，Window 未 Show，无隐藏 HWND；不读取宿主 ActualWidth/Height 作尺寸输入 |
| Mount-RuntimeRoot `:433–444` | 默认 `820×560` DIP，Measure / Arrange / UpdateLayout |
| New-HiddenRuntimeHost `:447–469` | PositionX/Y=`-32000/-32000`；Width/Height=int 原生像素；WindowStyle=`-1879048192` (`0x90000000`)，Extended=`0x08000080`；不获取键盘焦点 |
| 高对比 Shell `:1631–1648` | HWND=`820×560` 像素；断言再次 Mount=`820×560` DIP；读取 root.ActualWidth/Height 作为 bounds 检查边界，不读取 native client size 来定布局 |
| 边界 `:749–755` | TransformToAncestor 含 RenderTransform；Left/Top >= -1，Right/Bottom <= root.ActualWidth/Height+1 |
| 等待 `:731–735` | UtcNow+250ms；Invoke-DispatcherUntil 超时 3000ms，Background DispatcherFrame + 每轮 Sleep 5ms；无动画完成条件 |
| 位图 `:759–765` | ceil(Width)×ceil(Height) 像素，固定 96×96 DPI，Pbgra32；在边界检查后，不能反向触发该断言 |
| Shell 本身 `ProductShellWindow.cs:287–290` | Min=`640×420` DIP，初值=`760×460` DIP；未 Show 的 Window 尺寸不是测试 Content 尺寸 |
| 其它 preview/DPI 检查 | preview 150/200% LayoutTransform，另有 96/144/192 DPI 位图检查；不等于首次高对比 shell 的参数或实际 Windows 缩放 |

两种缩放下 nativeRect 都是 820×560 原生像素，root 实测均是 820×560 DIP，**不是自动缩为 656×448**。125% 的 TransformToDevice=1.25，100%=Identity；页面 width 分别是 665.6 / 666（像素取整），height 都是 520，静态 y=40、初始动画 y=42。自然失败的 root 不小于测试尺寸，超出量由剩余 Y 平移完整解释。

真实 100% 无延迟的独立正常探针（含宿主读数，`actual100-bounds-en.log`）：

```text
REQUEST Culture=en-US Encoding=UTF8 Mode=bounds Language=Default Prefix=False
SOURCE_HEAD=70-61-72-61-6D-28-29-0A
LOCALIZER=Chinese
BEFORE assertion
DPI_AFTER_WPF=1 THREAD_AFTER_WPF=1 SYSTEM_AFTER_WPF=96
HOST requestedPixels=820x560 nativeRect=820x560 GetDpiForWindow=96 TransformToDevice=Identity
ROOT actual=820x560 desired=590,350 RenderSize=820,560
PAGE actual=666x520 desired=436,310 bounds=154,42,666,520 renderTransform=1,0,0,1,0,2
PASS first high-contrast bounds assertion
RENDER_TRACE injectedDelay=0 elapsed=768.791 ticks=13 first=36.1534 last=253.3665
AFTER assertion
DPI_AFTER_WPF=1 THREAD_AFTER_WPF=1 SYSTEM_AFTER_WPF=96
HOST requestedPixels=820x560 nativeRect=820x560 GetDpiForWindow=96 TransformToDevice=Identity
ROOT actual=820x560 desired=590,350 RenderSize=820,560
PAGE actual=666x520 desired=436,310 bounds=154,40,666,520 renderTransform=Identity
PROBE_EXIT=0
```

125% 宿主读数见前述 `actual125-bounds-delay.log`。扩大尺寸的命令与原始输出：

```powershell
powershell -NoProfile -STA -ExecutionPolicy Bypass -File runtime/diagnostics/R03/minimal.ps1 -Mode bounds -Culture en-US -Encoding UTF8 -Delay 300 -Width 1024 -Height 700
```

```text
MINIMAL mode=bounds culture=en-US encoding=UTF8 deadlineDelay=300 noMotion=False
ROOT=1024,700 PAGE_BOUNDS=154,42,870.4,660 TRANSFORM=1,0,0,1,0,2 DEVICE=1.25,0,0,1.25,0,0
ERROR=English Displays production shell contains an out-of-bounds DisplaysPage.
POSITION=At line:37 char:13
+             throw "$Description contains an out-of-bounds $($element. ...
+             ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
```

page height=660、y=42，bottom=702 > 701，增大窗口未消除入场平移对贴满剩余高度页面的影响。这不证明真实用户能看到内容越界：pageHost.ClipToBounds=true（`ProductShellWindow.cs:264–267`），而测试检查整个页面变换包围盒，没有考虑祖先裁剪。

### 问题 5：次序和前序状态残留

- 完整 verify 先在 `:838` 检查导航，再进入后来调用 `:755` 的 English 高对比检查；行号较小因函数先定义。第一条失败即停止，遮住第二条。
- 最小 navigation 只运行声明、构造一次、目标断言；没有前序模板、配色、动效、焦点 PASS，CP936 中文仍失败。
- 最小 bounds 只构造一个高对比 Shell、固定快照和隐藏宿主，运行第一次断言；不跑初始 UIA、其它语言/页面、flyout、dirty guard 或前序焦点检查。受控停顿仍失败，故不要求这些对象残留。
- 额外 `-Prefix` 执行原 `:223–798` 前序检查后的独立无延迟 bounds 也 PASS（`bounds-en-prefix.log`、`bounds-zh-prefix.log`）。没有穷举所有残留组合，不排除前序渲染工作影响自然失败概率。
- 最小 bounds 两种 culture 均失败；该最小脚本的描述标签固定英文，不应从标签推断实际 culture。详细探针按实际语言报告。

最小中文 bounds 原始输出（`minimal-bounds-zh.log`）：

```text
MINIMAL mode=bounds culture=zh-CN encoding=UTF8 deadlineDelay=300 noMotion=False
ROOT=820,560 PAGE_BOUNDS=154,42,665.6,520 TRANSFORM=1,0,0,1,0,2 DEVICE=1.25,0,0,1.25,0,0
ERROR=English Displays production shell contains an out-of-bounds DisplaysPage.
POSITION=所在位置 行:37 字符: 13
+             throw "$Description contains an out-of-bounds $($element. ...
+             ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
```

受控越界的 Render ticks=0、Y=2；禁用实例动画后相同 ticks=0、Y=0 并通过。正常独立渲染有多个 ticks 且进入 Identity。自然完整调用也有 PASS，例如 `full-zh-utf8-trace.log` 的首次高对比第一帧约 274.72ms、elapsed≈302.05ms 仍通过；首帧晚于 250ms 本身不是充分条件，必须看断言瞬间的平移/时钟状态。

## ④ 问题 6：候选修法（未实施）与风险

| 失败 | 一个候选修法 | 影响文件及风险 |
| --- | --- | --- |
| 中文匹配字符串损坏 | 将非 ASCII 断言字面量改为 ASCII 安全的 Unicode 构造，并按当前 Localizer.Get("selected") 精确比较；保留 UIA 检查，不以 Tag 替代，也不删除断言。 | `verify-ui-runtime.ps1`，必要的编码验证资产。应在 CP936 PowerShell 5.1 / UTF-8 宿主下各测中文/英文；Localizer 与状态若同时错误，单用 Localizer 做 expected 可能掩盖语言初始化错误，仍需显式语言与 code point 对照。不需修改 ProductShellWindow.cs。 |
| 静态 bounds 检查受动画时钟影响 | 为这组 high-contrast 布局/像素测试实例设置 EnableMotion=false，使其明确验证终态；动画覆盖保留在独立的现有 motion 合约验证中。 | `verify-ui-runtime.ps1` 的 highContrastPanel / highContrastFlyout 创建；必要时审阅已有 motion 测试。风险是这组测试对入场动画覆盖降低，须确保时长、ease-out、系统减少动画/高对比门控仍被验证。不要改 UiMotion.cs 或产品动画来迁就断言，不建议单纯放宽容差到 2 或增加固定等待。 |

本轮 `-DisableMotion` 仅改变临时探针实例 settings，没有写回真实配置，没有实现候选修法。

## ⑤ 第三条观察、未确定事项与交付范围

### 第三条：并行完整验证的临时目录冲突（P2，诊断执行方式）

曾并行启动 zh-CN/UTF8、en-US/Default 两个完整内存 verify。原脚本 `:1808–1814` 使用固定 `runtime/diagnostics/isolated-settings/runtime-preview-parent`，`:1947` 删除目录，其中一个 cleanup 报错（`full-zh-utf8.log`）：

```text
REQUEST Culture=zh-CN Encoding=UTF8 Mode=full-memory Language=Default Prefix=False
SOURCE_HEAD=70-61-72-61-6D-28-29-0A
ERROR=未能找到路径“C:\Users\12547\Desktop\LumaDeck\runtime\diagnostics\isolated-settings\runtime-preview-parent”的一部分。
POSITION=所在位置 行:1947 字符: 9
+         Remove-Item -LiteralPath $previewParentFixture -Recurse -Forc ...
+         ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
STACK=在 <ScriptBlock>、<无文件> 中: 第 1947 行
在 <ScriptBlock>、C:\Users\12547\Desktop\LumaDeck\runtime\diagnostics\R03\probe.ps1 中: 第 45 行
PROBE_EXIT=1
```

这是本次诊断并行执行场景的错误，不是第三个生产 UI 缺陷。共享目录/同时清理是符合源码的解释，未做确定性目录竞态注入，故不声称每次必现。随后完整验证全部串行，zh-CN/UTF8 有自然 bounds FAIL 和全量 PASS（`full-zh-utf8-sequential.log` / `full-zh-utf8-trace.log`），未再观察 cleanup 错误。未修脚本。

### 仍未确定的事项与证据边界

- 自然越界那次剩余 Y=1.92624828612675 的具体延迟来源未采 ETW / native 调用栈，无法唯一归因为 CPU 抢占、字体冷启动、渲染调度等。故障注入证明足够触发机制，不代替自然延迟来源实证。
- 未测干净 Windows / CI / Medium token，不能声称“仅此机出现”或“CI 不会红”。不同代码页需另测；动画检查一次 PASS 也不足以证明稳定。
- 没做真实 150%/200%、混合 DPI 多显示器、真实键盘或屏幕阅读器检查；这些不属于两条直接条件的证据范围。
- 没有 UI 修改，不伪造应用修复 before/after；证据为真实缩放前/后/恢复截图、坐标及日志。按当次 R03 任务只交本报告，不另建 UI upgrade 文档。

### 构建、文件边界及提交

构建前执行 `Stop-Process -Name LumaDeck -ErrorAction SilentlyContinue`，然后 `cmd /c build-exe.cmd`，无编译器输出，退出码 0。开始时无正式 LumaDeck 托盘实例，结束时仍无正式实例。Windows 缩放及设置页面恢复到原状态。

```text
BUILD_EXIT=0
```

已读取仓库 impeccable v4.3.1 SKILL.md，运行 `.agents/skills/impeccable/scripts/impeccable.cmd context`，读取 `reference/audit.native.md`；保持 Windows/product 上下文。未编辑 UI，未用 web live，未变更 DESIGN/PRODUCT/令牌。

`environment.ps1`、`probe.ps1`、`minimal.ps1` 字节扫描均为 `NON_ASCII_BYTES=0`。没有新增依赖，没有修改生产 `.cs`、任何 `verify-*.ps1`、其它文档或 `.gitignore`。写报告前，以下两条命令输出均为空：

```powershell
git diff --stat 0cc5861..HEAD -- '*.cs'
git diff --name-only HEAD
```

本报告开始时为未跟踪任务书，提交以新增文件呈现。核对 SHA256：

```text
verify-ui-runtime.ps1        5A66A3CABBF2530FFF044D636A97A9625A45FB734BE1F0AE483C36ACA826F364
verify-static-ui-render.ps1  53265A49F56212D933650F0E337E4F40393C95406E8387AF08C3A435707C8D50
LumaDeck.exe                7ECE4C6F03CAB286D82A6D1609667EBCA20ABF78AB89B931B35595F01163C617
```

唯一 commit 消息：`docs: R03 - diagnose ui-runtime failures under English locale`。实际短 hash 见交付回复；正文不内嵌自身 hash，避免自引用。完整 hash 查询：

```powershell
git log -1 --format=%H -- docs/project-completeness/R03-ui-runtime-diagnosis.md
```

## 附录 A：完整最小 ASCII 探针

保存位置为 `runtime/diagnostics/R03/minimal.ps1`；仅依赖原 verify 和已构建 exe。所有实例构造前先设置 culture；所有最小探针运行到目标第一次断言即结束。

```powershell
param(
 [ValidateSet('navigation','bounds')][string]$Mode = 'navigation',
 [string]$Culture = 'zh-CN',
 [ValidateSet('Default','UTF8')][string]$Encoding = 'Default',
 [int]$Delay = 0,
 [int]$Width = 820,
 [int]$Height = 560,
 [switch]$DisableMotion
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
$exe = Join-Path $repo 'LumaDeck.exe'
$lines = Get-Content (Join-Path $repo 'verify-ui-runtime.ps1') -Encoding $Encoding
[Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::GetCultureInfo($Culture)
[Threading.Thread]::CurrentThread.CurrentUICulture = [Globalization.CultureInfo]::GetCultureInfo($Culture)
# Only assembly/type/helper declarations; no earlier PASS/assertion sequence.
. ([scriptblock]::Create(($lines[15..221] -join "`n")))
. ([scriptblock]::Create(($lines[310..431] -join "`n")))
. ([scriptblock]::Create(($lines[432..470] -join "`n")))
Write-Output ('MINIMAL mode=' + $Mode + ' culture=' + $Culture + ' encoding=' + $Encoding + ' deadlineDelay=' + $Delay + ' noMotion=' + $DisableMotion)
$scheduler = [Activator]::CreateInstance($schedulerType,$true)
$source = $null
$panel = $null
try {
 $ctor = @($panelType.GetConstructors($instanceFlags) | Where-Object { $_.GetParameters().Count -eq 4 })[0]
 $settings = $settingsType.GetMethod('CreateDefault',$staticFlags).Invoke($null,@())
 if ($DisableMotion) { $settingsType.GetProperty('EnableMotion').SetValue($settings,$false,$null) }
 $fixture = New-RuntimeSnapshot -MonitorName 'Professional UltraWide Runtime Accessibility Monitor'
 $service = New-RuntimeSnapshotService -Snapshot $fixture
 if ($Mode -eq 'bounds') {
  [void]$systemTheme.GetMethod('Initialize',$staticFlags).Invoke($null,@())
  $highlight = [System.Windows.Media.Color]::FromRgb(0,90,158)
  $windowText = [System.Windows.Media.Color]::FromRgb(0,0,0)
  [void]$theme.GetMethod('RefreshPaletteForVerification',$staticFlags).Invoke($null,@($true,$highlight,$windowText))
  $assert = $lines[718..791] -join "`n"
  if ($Delay -gt 0) {
   # Controlled scheduler stall after the original wall-clock deadline is set.
   $assert = $assert.Replace('$motionSettledAt = [DateTime]::UtcNow.AddMilliseconds(250)', '$motionSettledAt = [DateTime]::UtcNow.AddMilliseconds(250); [Threading.Thread]::Sleep($Delay)')
  }
  . ([scriptblock]::Create($assert))
 }
 $panel = $ctor.Invoke(@($settings,$service,$scheduler,(New-RuntimeCommands)))
 $content = [System.Windows.FrameworkElement]$panel.Content
 if ($Mode -eq 'navigation') {
  Mount-RuntimeRoot -Root $content -Width $Width -Height $Height
  $navigation = $panelType.GetField('navigationButtons',$instanceFlags).GetValue($panel)
  $displays = [Enum]::Parse($pageType,'Displays')
  $button = $navigation[$displays]
  Write-Output ('STATUS=' + [System.Windows.Automation.AutomationProperties]::GetItemStatus($button) + ' TAG=' + $button.Tag)
  . ([scriptblock]::Create(($lines[831..839] -join "`n")))
 } else {
  $page = $panelType.GetField('displaysPage',$instanceFlags).GetValue($panel)
  [void]$displaysPageType.GetMethod('ApplyRefreshResult',$instanceFlags).Invoke($page,@($succeededResult.Invoke($null,@($fixture))))
  $panel.Content=$null
  $source=New-HiddenRuntimeHost -Root $content -Width $Width -Height $Height
  [void]$panelType.GetMethod('RequestPage',$instanceFlags).Invoke($panel,@([Enum]::Parse($pageType,'Displays')))
  try {
   Assert-HighContrastSurface -Root $content -Width $Width -Height $Height -Description 'English Displays production shell' -TextColor $windowText -HighlightColor $highlight -RequireHighlight
  } finally {
   $b=$page.TransformToAncestor($content).TransformBounds((New-Object System.Windows.Rect(0,0,$page.ActualWidth,$page.ActualHeight)))
   Write-Output ('ROOT=' + $content.RenderSize + ' PAGE_BOUNDS=' + $b + ' TRANSFORM=' + $page.RenderTransform.Value + ' DEVICE=' + $source.CompositionTarget.TransformToDevice)
  }
 }
 Write-Output 'MINIMAL_PASS'
} catch {
 Write-Output ('ERROR=' + $_.Exception.Message)
 Write-Output ('POSITION=' + $_.InvocationInfo.PositionMessage)
 exit 1
} finally {
 if ($null -ne $source) { $source.RootVisual=$null; $source.Dispose(); $panel.Content=$content }
 if ($null -ne $panel) { $panel.Close() }
 $scheduler.Dispose()
}
```

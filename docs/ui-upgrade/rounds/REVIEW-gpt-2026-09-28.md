# LumaDeck 独立只读审计 · 2026-09-28

审计源码：`71daa1adffee8d51d6e34ad3cdc4029f11198d68`。按 `REVIEW-task-gpt.md` 执行，不修改生产代码、根目录验证脚本、设计资产，不提交。

## 1. 结论摘要

当前实现具备进入人工发布验收的条件，但本次不能签署“完整可发布”：当前源码构建通过，静态矩阵 **344/344 PASS**；未确认新的产品 P0/P1，R01 的 F01–F07 在其原问题范围内已关闭。F08 的当前渲染覆盖已补齐，但历史归档完整性须单独判断：R07 仍缺 40 张清单内原图及报告声称的恢复记录。另确认两类验证资产缺陷：跨方法正则可误通过、动效真值表依赖未纳入的系统菜单动画设置。以下共记 **P0=0、P1=0、P2=3**，均为验收可靠性问题，不把它们冒充用户界面故障。真实窗口交互、Narrator、混合 DPI、硬件与性能仍需人工验收。

## 2. R01 问题逐条核对

行号均指本次当前文件；旧报告仅用来确定问题，不作为修复证据。

| 原问题 | 我的证据与判断依据 | 结论 |
|---|---|---|
| F01 / P0：失败恢复行 Restore 裁切 | `DisplaysPage.cs:2261` 改为纵向 StackPanel，错误说明单独一行；`:2297` 用 WrapPanel 放两个动作，`:2302` 将恢复区约束到 Grid 后四列。当前构建的英文亮暗常规图均完整；额外运行 R07 的紧凑验证，700×460、en/zh×light/dark 四例通过祖先裁切与焦点轮廓几何检查。两个按钮边界分别为 `(171.2,268.8,118.4,33.6)`、`(295.2,268.8,118.4,33.6)`，TabIndex=6/7，reachable=True。截图见 REVIEW 目录。没有实测按键或硬件重试。 | **已关闭**（原裁切问题） |
| F02 / P1：调用端 Padding 不进共享模板 | `Theme.cs:1673` 的 Chrome Border 通过 TemplateBinding 绑定 Control.Padding；`:1675` 的 ContentPresenter 没有再次绑定，因此没有重复计入。当前英文 About 紧凑亮暗图中 Open data folder 两侧有完整留白。 | **已关闭** |
| F03 / P1：暗色错误文字仍用旧红 | `Theme.cs:208`、`:209` 定义明暗错误文字；`:742` 根据主题赋值；`:1282`、`:1283` 危险按钮引用 ErrorBrush；`OpticalSignal.cs:213`、`:214` 失败数值及说明也使用该角色。对本次构建的实际画笔测量：亮色在 Bg/Surface/Card 上为 5.131/5.417/5.613:1，暗色为 8.162/7.511/6.851:1，均超过 4.5:1。不是只计算文档基色。 | **已关闭**（本机普通亮暗模式；未实测系统高对比） |
| F04 / P1：中性色和圆角元数据分叉 | `Theme.cs:176` 附近的明暗基色定义、`:303`/`:310`/`:315` 的 6/8/12，与 `DESIGN.md:8` 起的颜色及 `:56` 的圆角、`.impeccable/design.json:16`/`:22`/`:28` canonical 和 `:104` rounded 相符；组件预览按钮已为 6px。运行时仍按既有规则加 accent tint，不能把最终像素与未染色基值不同算漂移。 | **已关闭**（R01 列出的分叉） |
| F05 / P1：三套动效契约冲突 | `UiMotion.cs:13` 起的 0/60/80/120/140、1200 展示时长，与 `AGENTS.md:34`、`PRODUCT.md` Optical Geometry And Motion、`DESIGN.md`、sidecar `:96` 一致。`AGENTS.md:35` 明确允许颜色动画；`UiMotion.cs:94`/`:107` 合并用户、ClientAreaAnimation、MenuAnimation、高对比。实跑 motion-policy 的 16 组合和四种运行中禁用路径通过。 | **已关闭**；帧率/运动品质未测 |
| F06 / P2：字号角色不一 | `Theme.cs:54` 起六角色为 22/18/13/13/13/12；`:1234`/`:1235` 按钮消费 ActionLabel；`DESIGN.md:201` 起与 sidecar `:48` 起对应。`DisplaysPage.cs:1225` 的 13 对应紧凑身份标题，`TrayFlyoutRows.cs:217` 的 18 对应亮度数值；`SettingsPage.cs:79` 的 13 与显示页紧凑说明的 12 已有密度用途解释。`DESIGN.md:208` 明确未全局迁移页面字面量。 | **已关闭**（角色契约；不等于所有字面量已令牌化） |
| F07 / P2：骨架间距例外未说明 | `Theme.cs:212` 起将 10/14/3/10 命名，`:384`/`:450`/`:478`/`:513` 实际使用；`DESIGN.md:296` 起、sidecar `:105` 起逐项记录用途及数值。 | **已关闭** |
| F08 / P2：矩阵缺组合、留档缺图及清单 | 当前重新渲染与历史清单分别核对，见第 5 节。R05/R06 采用完整清单加选图，实存选图均匹配；但 R07/before 仅有 304 张清单内 PNG，另有 4 张补充图，缺 40 张 compact 原图，恢复记录也不存在。 | **未关闭**（历史归档完整性；不追认 R01 旧截图来源） |

## 3. 我独立发现的问题

### P2-01：R07 实存归档与完整恢复声明不符

- **现象与影响**：`docs/ui-upgrade/evidence/R07/before.sha256` 有 344 个唯一文件名，`before/` 实存 308 PNG，其中 304 张在清单中且哈希相符，4 张是补充失败态紧凑图；缺少清单内 40 张 compact-100。缺图分布：About 4、Displays 4、Quick 20、Settings 12。无法从该归档完整复查当次紧凑状态。
- **证据**：本次逐项 Test-Path/Get-FileHash 结果；`R07-report.md:62` 声称补回并引用 `baseline-archive-recovered.txt`，实际 `Test-Path docs/ui-upgrade/evidence/R07/baseline-archive-recovered.txt` 为 False。原清单仍完整；没有观察到现存图哈希造假或错配。
- **复现**：解析 `before.sha256` 每行 SHA256 后的文件名，对 `R07/before/<文件名>` 检查存在性；缺项全部以 `-compact-100.png` 结尾。例如 `page-about-default-en-light-compact-100.png`。
- **建议**：恢复原始可信归档及来源记录，或把交付明确标为“完整清单＋部分原图”。本轮不补写、覆盖历史证据。

### P2-02：源码正则可跨方法借用匹配，形成假阳性

- **现象与影响**：`verify-ui-consistency.ps1:22` 用 `BuildCaptionButtonTemplate.*?CornerRadiusProperty...ControlRadius()` 检查标题栏圆角；`:41` 加 `(?s)` 后允许跨越整个文件。标题栏本身不再使用令牌也可能通过。
- **证据与复现**：只在内存里，把 `Theme.cs:1190` 的 BuildCaptionButtonTemplate 方法中的 `ControlRadius()` 换成 `new CornerRadius(0)`，不改磁盘。原断言=True，突变后仍=True；匹配一直延伸到第 1532 行另一个方法内的 CornerRadiusProperty/ControlRadius。当前产品标题栏仍正确使用令牌；问题在断言辨别能力。
- **关联复核**：`18b214e` 新增的 `verify-luma-precision.ps1:36` 类级 AnimationsEnabled 搜索也只是存在性检查。内存中将 `UiMotion.cs:452` 的 `if (!MotionPolicy.Current.AnimationsEnabled)` 替换为 `if (false)` 后，该断言仍为 True，因为 `FinishWhenDisabled` 中仍有 AnimationsEnabled。独立 `verify-motion-policy.ps1` 的运行时用例提供了更强补充，因此不将整个动效验证称为空壳。
- **建议**：限定目标方法体，或断言实际模板/禁用终态；将上述反例纳入断言自身的负向验证。本轮没有修改任何源码或 verifier 来运行突变版本。

内存反例的核心操作可复现如下（`$theme` 是 Theme.cs 原文；仅改变字符串）：

```powershell
$start = $theme.IndexOf('private static ControlTemplate BuildCaptionButtonTemplate')
$end = $theme.IndexOf('internal static', $start + 20)
$body = $theme.Substring($start, $end - $start)
$mutated = $theme.Substring(0, $start) +
    $body.Replace('ControlRadius()', 'new CornerRadius(0)') +
    $theme.Substring($end)
$mutated -match '(?s)BuildCaptionButtonTemplate.*?CornerRadiusProperty\s*,\s*ControlRadius\s*\(\s*\)'
# True，尽管标题栏方法的令牌调用已被替换。
```

### P2-03：旧动效真值表遗漏 MenuAnimation 环境输入

- **现象与影响**：`verify-optical-ui-foundation.ps1:142`、`:143` 预期默认/用户开启且 ClientAreaAnimation=true、HighContrast=false 时必为 true；`:157` 调用的三参 `MotionPolicy.For` 在 `UiMotion.cs:77` 还读取真实 `SystemParameters.MenuAnimation`。系统关闭菜单动画时，实现正确禁用，旧测试却会误报。
- **证据**：上述直接调用链和布尔表达式。本机该脚本实际 PASS；本条是**源码确认的条件性误报**，不是声称本机跑出了失败。
- **复现条件**：在 MenuAnimation=false 的 Windows 会话运行该脚本，两个 Expected=true 用例实际返回 false。本轮未修改系统动画设置来触发条件。
- **建议**：真值表显式纳入四个输入，使用现有可注入 RefreshSystemPreferences；`verify-motion-policy.ps1:35` 起已经这样验证，不应让旧脚本与它对同一正确行为给出相反结论。

## 4. 验证资产可信度抽查

### 对 18b214e 三项修正的独立复核

| 修正 | 当前代码与实跑证据 | 判断 |
|---|---|---|
| luma-precision 状态动画执行位置 | `Theme.cs:630` 委托 WpfOpacityMotionAdapter，`:632` 传 StatusMilliseconds；`UiMotion.cs:452` 在执行器检查策略。源码脚本、独立 motion-policy 都 PASS。 | **修正方向正确**，不应恢复旧 Theme 内联检查；新增类级正则仍偏弱，见 P2-02。 |
| task-4 的 Width=560 改 MaxWidth=640 | `QuickBrightnessPage.cs:235`/`:236`、`AboutPage.cs:70`/`:71` 确为 MaxWidth=640 + Stretch。task-4 与 product-settings-pages 均 PASS；后者还拒绝旧固定宽度。 | **改得正确**；该正则本身不证明实际内容无裁切，需布局/截图验证。 |
| product-settings-pages 删除 accent != system 条件 | `Theme.cs:853` 的 FindCommandAccent 在对比度安全时允许原强调色直接返回；主题切换无需保证强调色改变。`:609` 起仍检查画笔引用稳定，`:612` 起检查背景/文字变化，`:616` 起检查模板子控件响应。当前探针 PASS；独立诊断得到 accent/raw 同为 #FFA9A9A9、背景与文字变化且引用稳定。 | **删除无效不等式正确**，没有把整个断言清空。安全色保留/危险色校准的系统性测试不是该不等式能提供的。 |

### 本次实际阅读和执行范围

| 脚本 | 阅读重点 | 本次执行及边界 |
|---|---|---|
| verify-luma-precision.ps1 | 全部源码正则、失败汇总 | PASS；只能证明模式存在，见 P2-02。 |
| verify-task-4-visual-system.ps1 | 全部正则、宽度与动效契约 | PASS；不等同逐组件运行验证。 |
| verify-product-settings-pages.ps1 | 入口、构建执行、主题断言、离屏交互及注入的快照/控制器路径 | PASS；是真实编译探针及 Expect，不是固定输出 PASS。没有逐行审完全部 3600 多行。 |
| verify-motion-policy.ps1 | 全脚本：16 组合、四种禁用入口、活动队列和终态/时钟 | PASS；使用离屏对象上的内部 RoutedEvent，不注入系统鼠标键盘；脚本自身声明不是帧率测试。 |
| verify-ui-consistency.ps1 | 全脚本，尤其跨方法正则 | PASS；内存反例确认 P2-02。 |
| verify-optical-ui-foundation.ps1 | 源码规则、反射真值表、零句柄 backdrop 路径 | PASS；存在 P2-03 的环境条件误报。 |
| verify-product-shell-accessibility.ps1 | 元数据、TabIndex、名称/状态/焦点样式、离屏构造 | PASS；不等于真实 Tab 遍历或 Narrator 验收。 |
| verify-static-ui-render.ps1 | 初始化、替身写入/快照、离屏 HWND、布局/字形/阴影/DPI、状态矩阵及清单生成 | 实跑结果见第 5 节；确实检查像素和几何，不是只数文件。 |
| evidence/R07/verify-compact.ps1 | 全脚本，复用矩阵帮助函数、祖先裁切边界及动作属性 | after 四例 PASS。其清理已限定补充失败态图，未重演 R06 的广泛通配删除。 |
| evidence/R07/inspect-theme.ps1 | 全脚本，反射实际画笔和 sRGB 对比度 | PASS；末尾“does not replace its FAIL result”是旧诊断固定文案，本次主探针实际 PASS，不将这句话算本次失败。 |

矩阵的重要边界：`verify-static-ui-render.ps1:313` 起主要将元素边界与根比较，不是普遍验证所有裁切祖先；`:2282` 起的 compact 条件仅覆盖 Displays ready，不含写入失败，所以本次另外跑了 compact 恢复脚本。`:850` 以 RenderTargetBitmap 设置 DPI，不等同真实窗口跨屏 DPI。`:2340` 起检查明暗差异，`:2372` 起检查预设五种状态视觉不同；这些有效，但不等于历史 golden 自动比较。344 数量来自当前循环，本脚本末尾输出计数而没有独立硬断言“必须 344”；本次另外核对数量和唯一文件名。

## 5. 矩阵与证据一致性

### 执行环境与源码关联

为避免 `verify-static-ui-render.ps1:23` 起清空仓库 runtime 旧矩阵，按 `git ls-files` 复制当前受版本管理文件到临时目录，在副本中使用原始 `build-exe.cmd` 构建并执行未修改脚本。没有停止或启动用户正在使用的 LumaDeck，没有覆盖仓库 LumaDeck.exe。

临时目录：`C:\Users\12547\AppData\Local\Temp\LumaDeck-review-6a7369a5090b42bf8dc9d9bb75b1db80`。构建/验证输入（C#、PowerShell、cmd、assets、Properties）共核对 130 个文件 SHA256，副本与工作区 **0 差异**。构建 exit 0，临时 exe SHA256 为 `1828DC3988ED06C1BB7CB3AC210A8BCBC9497D91392DF5516BFC57346C5EBE23`。此哈希标识本次产物，不假定相同源码的不同时间编译二进制必然同哈希。

实际命令（工作目录为上述临时副本）：

```powershell
cmd /c build-exe.cmd
powershell -NoProfile -ExecutionPolicy Bypass -File verify-static-ui-render.ps1
```

第 4 节其他脚本也均按 `powershell -NoProfile -ExecutionPolicy Bypass -File <脚本>` 实跑，exit 0；紧凑脚本另带 `-Phase after`。未传 `-InteractiveGui`、未调用系统输入注入。测试采用离屏控件/替身；内部调用按钮事件或设置控件属性不代表实际鼠标键盘测试。

### 本次完整矩阵结果

脚本实际退出码 **0**，输出摘要：

```text
PASS static production-control matrix rendered 344 cases
(15864105 bytes; manifest 335940E656EE0FF4AF116AAD04869C499035B4DFEC2FD90FB4C57928C4B22DCC)
without entering the visible virtual desktop, changing foreground focus,
injecting input, or reading monitor hardware.
METRIC static-flyout-corners samples=16 production-contract=required
```

执行后独立核对：344 PNG、344 唯一清单记录、逐图重算哈希错配 0；en-light/en-dark/zh-light/zh-dark 各 **86**。矩阵组合为 19 个常规表面/状态 × 2 语言 × 2 主题 × 4 DPI = 304，加 40 个紧凑组合 = 344；额外恢复区紧凑 4 例不混入该计数。

| 当前矩阵对照历史清单 | 配对 | 相同 | 变化 | 缺失 / 新增 |
|---|---:|---:|---:|---:|
| R05 before | 344 | 344 | 0 | 0 / 0 |
| R05 after | 344 | 344 | 0 | 0 / 0 |
| R06 before | 344 | 328 | 16 | 0 / 0 |
| R06 after | 344 | 344 | 0 | 0 / 0 |
| R07 before | 344 | 344 | 0 | 0 / 0 |

这证明本次环境中当前源码编译产物能重现这些哈希基线，且 F08 的“当前矩阵缺中文暗色”子问题已关闭；不证明历史缺失 PNG 当时已归档，也不证明其他 Windows 字体/强调色环境会逐像素相同。

### 历史清单与实存 PNG

以下通过解析每行文件名建立字典、检查重复、按名配对、重新计算实存 PNG 哈希得到，不引用报告自述作为结果。

| 历史清单（相对 evidence/） | 唯一记录数 | 实存清单内 PNG / 匹配 | 不在清单内补充 PNG | 清单内未留存 PNG |
|---|---:|---:|---:|---:|
| R05/before.sha256 | 344 | 8 / 8 | 0 | 336 |
| R05/after.sha256 | 344 | 8 / 8 | 0 | 336 |
| R06/before/static-matrix.sha256 | 344 | 16 / 16 | 4 | 328 |
| R06/after/static-matrix.sha256 | 344 | 16 / 16 | 4 | 328 |
| R07/before.sha256 | 344 | 304 / 304 | 4 | 40 |

五份清单均 344 行、无重复名；已留存且在清单中的图全部匹配。R05/R06 是选图归档，未将未留存的全矩阵图片一概算错。R06/R07 的 4 张额外图都是 `page-displays-write-failure-{en,zh}-{light,dark}-compact-100.png`，不属于原 344 例。R07 的问题是完整恢复声明与实存归档不符。

R05 before/after、R06 after、R07 before 四份清单本体 SHA256 均为 `335940E656EE0FF4AF116AAD04869C499035B4DFEC2FD90FB4C57928C4B22DCC`；R06 before 为 `1DAF1978CE06962261F1F679BF39AD1C3DF8DD51162A5174C79501B2CEA15B7D`。以 R06 after 按名比较，R06 before 仅 16 项不同，全部为 `page-displays-write-failure-{en,zh}-{light,dark}-{100,125,150,200}.png`；其余 328 项相同。轮次实际先后是 R06 在 R05 前，因此这些清单相同没有时间顺序矛盾。

### 本次目视证据

仅复制实际查看的 8 张图至 `docs/ui-upgrade/evidence/REVIEW/`；没有修改历史 before/after，也不把本次当前图称为新一轮 UI 前后对照。

| 图名 | SHA256 |
|---|---|
| page-about-default-en-dark-compact-100.png | 4885411DABBA182E0EB2EA6146BC54D1ADECB94AE045A46BE8B5C29704A24D37 |
| page-about-default-en-light-compact-100.png | 648F25B3EBB130C604515856CE9270F3A86E181E668871DF5A6ADB3F8C6ED7BF |
| page-displays-write-failure-en-dark-100.png | 708CADB07DA503A473E0B26D39E24334A2D7095BA2C44F28AD69B05F392455C2 |
| page-displays-write-failure-en-light-100.png | 4B6E7D7431E65B9D0AA419C591767CA0A706BFA3D5C2565F2F3C9AF8E96DD576 |
| page-displays-write-failure-en-dark-compact-100.png | 78F0D9419F620EAFCC83BF01871C2AFDE0C1387FF34F191F312845B866BF905E |
| page-displays-write-failure-en-light-compact-100.png | 29BC1EAF97432D6E00EAB7E972660580B32FA05CC45EA3FAD4A3A4514D139DE0 |
| page-displays-write-failure-zh-dark-compact-100.png | 3953E2DA9006972860C0C712960D5167BDDED69E212952E98D47F09D85E60D5F |
| page-displays-write-failure-zh-light-compact-100.png | B149124FB89F88D1B4ED460185804F856CDFA8573B2DEC525854EB8C3D480158 |

常规失败态 820×560、紧凑图 700×460，亮暗同尺寸。8 张是目视抽样，不能声称逐张目视检查所有矩阵状态。

## 6. 未做的部分、原因与交付边界

- **实际运行**：原构建入口；第 4 节列出的 8 个根目录 verifier 和 2 个 evidence 辅助脚本；实际画笔对比度；当前及历史清单逐名/逐图 SHA256 校验；只在内存中的两项正则负例；8 张原尺寸图目视核查。
- **只读代码判断**：R01 文档/令牌闭环；三个历史断言修正的调用链；MenuAnimation=false 下旧真值表的条件性误报。没有把“代码存在”当作真实键盘/屏幕阅读器或硬件通过。
- **没有执行**：`-InteractiveGui`、系统鼠标键盘注入、DDC/WMI 硬件发现和控制、真实窗口材料/工作区定位、混合 DPI/热插拔、系统文本大小、Narrator、真实焦点遍历、连续拖动帧时间/性能、系统高对比及系统菜单动画设置切换。前几项被本次任务禁止，其余不在离屏自动化能够证明的范围内。
- **没有跑全量 release/smoke/所有 verify**：任务要求抽查与矩阵，未把未审查的聚合脚本一并执行，也不声明全仓库所有测试通过。没有修复发现的问题，没有修改构建方式、依赖、生产源码、设计资产、根目录脚本或 AGENTS.md。
- **证据保存**：完整重渲染及构建产物留在上述临时副本；仓库只新增本报告与 `evidence/REVIEW/` 的 8 张截图。原有未跟踪 `evidence/sheets/` 保留。仓库历史证据和 runtime 矩阵没有被此次验证覆盖。
- **提交**：未暂存、未提交，无本轮 commit hash。交付前 `git diff --exit-code` 为 0；git status 仅显示原有 sheets、本报告及 REVIEW 截图目录。

建议后续先单独修正验证资产和归档声明，再按既有人工发布清单补齐真实窗口/辅助功能/硬件验收；本报告不授权或实施这些修改。

## 复核与结案（普瑞塞斯 · 2026-09-28 13:30）

本次独立查验由 GPT（Codex CLI `gpt-6-astra`）只读执行，137k tokens，未改代码、未提交。我对它结论的处理：

1. **采纳**：静态矩阵 344/344、R01 的 F01–F07 关闭、无新增产品 P0/P1 —— 与我 9/27 夜自己的复核（构建/冒烟/一致性全过、344 例配对 0 变化）**一致** ✓ 它对我修正的三处历史断言也判定"方向正确" ✓（含 `Width=560 → MaxWidth=640`、删掉 accent 无效不等式）
2. **已纠正**：P2-01 指出 `R07-report.md` 中"缺失原图已按哈希补回、清单见 `baseline-archive-recovered.txt`"**与事实不符**（该文件不存在，40 张 `-compact-100` 原图未找回）。我已在 R07 报告加**更正块**，如实描述为「**完整 SHA256 清单 ＋ 部分原图**」，并保留"清单未被篡改、现存图哈希全部相符"这一事实 ✓
3. **留作后续、本次未改**：**P2-02**（`verify-ui-consistency.ps1` 的跨方法正则可假阳性——它用内存突变证明；我在 `18b214e` 新增的类级 `AnimationsEnabled` 断言同样只是存在性检查 → 应限定到目标方法体或补负向用例）与 **P2-03**（`verify-optical-ui-foundation.ps1` 真值表漏了 `MenuAnimation` 输入 → 在关闭系统菜单动画的会话会误报）。两条都是**验证资产加固**，建议单独一轮，不在收尾里顺手改 ✓
4. **我只核到的**：它的产物（8 张证据 PNG 实存、与新清单哈希相符 ✓）与仓库未被污染（`git diff` 为 0、未提交 ✓）；它那次"临时副本重渲染"与内存突变实验**我未复跑** ✓

**结论**：LumaDeck 七轮交付**可进入人工发布验收**；已知未决项为 F08 历史归档完整性（已如实更正描述）与两条验证资产加固。


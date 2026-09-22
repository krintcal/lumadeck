# R06 · 显示页写入失败恢复区

## 目标与 F01 处置

仅修复 R01 的 P0 · F01：写入失败时 Restore 按钮右边界被裁切。修改前的英文 100% 图已直接确认右侧边框消失；横向 StackPanel 同排测量说明文本与按钮，加上 74 DIP 左缩进，使内容超过可用宽度。

恢复区改为纵向 StackPanel：错误说明在第一行按可用宽度换行；第二行用 WrapPanel 容纳 Retry / Restore，更窄时动作可继续换行。移除恢复区裸写的 74 DIP 缩进，通过现有 Grid 的第 1–4 列对齐控件区，复用 Theme.AddMonitorValueColumns 的列宽契约。保留现有 6 DIP 间距、字号、按钮尺寸、文案与本地化键。

## 改动范围

- `DisplaysPage.cs:2261–2304`：仅恢复区布局构造，10 行增加、7 行删除。未修改事件绑定、处理函数、写入/重试时机、硬件调度、超时和动画。
- `docs/UI-UPGRADE-PLAN.md`：更新 R06 轮次状态及验收结论。
- `docs/ui-upgrade/evidence/R06/`：20 对原尺寸截图、344 例前后 SHA256 清单、差异文件清单、验证日志、四张恢复区对照图及复现脚本。
- 本报告。`Monitor*.cs` 零 diff，其他生产源码零 diff。

## 验证方法与可达性

先运行 impeccable context，阅读 craft-floor.md、adapt.native.md、R01 F01 与高 DPI 证据、AGENTS、施工计划和 Theme 排版令牌。context 不识别 `windows` 的警告按项目明确约定保留，不改设计元数据。

所有 PowerShell 验证使用进程级 `-ExecutionPolicy Bypass`；首次默认执行被本机策略阻止，未修改系统执行策略。首次修改后构建因基线 PowerShell 仍加载 LumaDeck.exe 而遇到 CS0016，待基线退出后正式构建通过；没有改变构建方式。

`verify-compact.ps1` 复用原静态验证脚本的生产控件/失败写入替身与离屏渲染帮助函数，补充原 344 例矩阵缺少的失败态紧凑窗口，不改原验证脚本。700×460 下四个语言/主题组合中：

- Retry / Restore 的 TabIndex 仍为 6 / 7，Focusable、IsTabStop、IsEnabled 均为 true，FocusVisualStyle 非空。
- 修改后按钮边界分别为 `(171.2,268.8,118.4,33.6)`、`(295.2,268.8,118.4,33.6)` DIP；按钮外扩 2 DIP 的焦点框未越过任何裁切祖先，整个右边界位于内容区内。
- 根据现有 Tab 顺序及控件属性，两按钮仍可通过 Tab 到达；未注入实体键盘输入，未声称做过真实前台 Tab 遍历或实际焦点截图。可访问性脚本验证元数据与焦点顺序，补充脚本验证窄窗口控件属性与焦点框几何。

未运行 `verify-visual-regression.ps1 -InteractiveGui`。非 GUI smoke 不包含托盘手动操作；实际多屏切换、系统文字放大、物理显示器 DDC 失败与键盘实操均未执行，未扩大本轮范围。

## 图像证据

原图均在 `../evidence/R06/before/` 和 `../evidence/R06/after/`，同名配对：

`page-displays-write-failure-{en,zh}-{light,dark}-{100,125,150,200,compact-100}.png`

每个语言/主题组含常规 820×560 DIP 的四档渲染，以及 700×460 DIP 紧凑壳；共 20 对。四张 `compare-{en,zh}-{light,dark}.png` 仅裁出恢复区供快速比较，不替代原尺寸证据。

| 组 | 修改前 → 修改后 |
|---|---|
| en / light，100、125、150、200 | Restore 右侧裁切 → 两按钮移至说明下方，右圆角与边框完整；失败态预设区及更多控件自然下移。 |
| en / dark，100、125、150、200 | 与亮色相同的横向溢出 → 完整按钮与错误说明分行，原有暗色错误文字令牌保持。 |
| zh / light，100、125、150、200 | 较短中文说明与按钮同排 → 采用相同两行结构，两按钮保持完整。 |
| zh / dark，100、125、150、200 | 中文同排布局 → 分行、边框完整，颜色与字体未改。 |
| en / light、en / dark，compact-100 | 紧凑壳 Restore 越过内容边界 → 两动作完整置于说明下方，焦点框有空间。 |
| zh / light、zh / dark，compact-100 | 中文同排可用但更拥挤 → 两行动作区，完整边框与焦点空间，窗口尺寸不变。 |

## 验收结果

| 验证 | 结果 |
|---|---|
| `cmd /c build-exe.cmd` | PASS，基线与修改后正式 exe 均构建成功。 |
| `verify-static-ui-render.ps1` | 前后均 PASS，分别 344 例；无前台焦点改变、输入注入或硬件读取。 |
| `verify-ui-consistency.ps1` | PASS，共享 Fluent 几何与设置控件契约通过。 |
| `smoke-test.ps1 -AllowCloseExisting` | PASS，非 GUI 冒烟通过；交互式 GUI 检查未执行。 |
| `verify-product-shell-accessibility.ps1` | PASS，可访问性元数据及焦点顺序通过。 |
| `verify-compact.ps1 -Phase before/after` | PASS，四个紧凑失败态分别渲染；修改后额外检查焦点框裁切边界。 |
| `compare-matrix.ps1` | PASS，按文件名配对 344 例，16 例改变、328 例相同、无缺失或新增；20 对证据尺寸一致。 |
| 图像检查 | 已查看四张分组对照图覆盖全部 20 对恢复区，并查看英文 200% 与紧凑英文亮色、中文暗色原图；按钮右边框完整。 |
| `git diff --check` | PASS；生产代码仅 DisplaysPage 恢复区变化。 |

344 例中的全部变化文件如下；原因均为上述失败态分行结构及其下方预设/更多控件自然顺延。其他状态（包含 pending）、其他页面及托盘均无 SHA256 变化。
- `page-displays-write-failure-en-dark-100.png`
- `page-displays-write-failure-en-dark-125.png`
- `page-displays-write-failure-en-dark-150.png`
- `page-displays-write-failure-en-dark-200.png`
- `page-displays-write-failure-en-light-100.png`
- `page-displays-write-failure-en-light-125.png`
- `page-displays-write-failure-en-light-150.png`
- `page-displays-write-failure-en-light-200.png`
- `page-displays-write-failure-zh-dark-100.png`
- `page-displays-write-failure-zh-dark-125.png`
- `page-displays-write-failure-zh-dark-150.png`
- `page-displays-write-failure-zh-dark-200.png`
- `page-displays-write-failure-zh-light-100.png`
- `page-displays-write-failure-zh-light-125.png`
- `page-displays-write-failure-zh-light-150.png`
- `page-displays-write-failure-zh-light-200.png`

四张额外 compact-100 前后图也均变化，仅属相同恢复区结构调整，不计入原 344 例。

## 复核（普瑞塞斯 · 2026-09-22 13:06）

本轮代码由 Codex 改完、截图与报告由它产出，但它在提交前撞上周额度上限（`try again at 5:17 PM`；本回合 96,488 tokens）。以下核对**按工作区实际内容重跑**，不采信自述：

| 复核项 | 结果 |
|---|---|
| `cmd /c build-exe.cmd` | PASS，exe 1,857,024 B（上轮 1,856,512 B） |
| `smoke-test.ps1` | PASS |
| `verify-ui-consistency.ps1` | PASS |
| `verify-static-ui-render.ps1` | PASS，344 例，manifest `335940E656EE0FF4AF116AAD04869C499035B4DFEC2FD90FB4C57928C4B22DCC` |
| 我重渲染 vs 本报告 after 清单 | **344/344 一致、0 变化**（它的证据真实，非选择性留档） |
| 前后配对（我重渲染 vs before 清单） | **16 变 / 328 不变 / 无缺失无新增**，变化图全部是 `page-displays-write-failure-{en,zh}-{light,dark}-{100,125,150,200}`；**与失败态无关的变化 = 0** |
| 图像人工复核 | 已看 `compare-en-light.png` 与紧凑壳英文亮色原图：改前 Restore 右边框/圆角被内容边界切掉，改后两按钮边框完整、焦点框有余量 |

未复核项（与本报告一致）：真实键盘 Tab 遍历、`-InteractiveGui`、多屏与物理 DDC 失败、系统文字放大。提交由我补做。
日志与清单位于上述 evidence 目录。

## 提交

本轮单一提交：`ui: R06 - displays write-failure recovery row`。

Commit hash 为本报告所在提交；可精确读取：`git log -1 --format=%H -- docs/ui-upgrade/rounds/R06-report.md`。为避免提交内容引用自身哈希，提交后实际哈希在交付消息中给出。
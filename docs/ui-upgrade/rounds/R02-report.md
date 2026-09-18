# R02 报告 · 令牌与共享模板（Theme.cs）

**状态：代码改动完成并通过我（普瑞塞斯）的验后验证；提交由我补做。**
原因：Codex 在改完代码、正要提交与跑验证时**撞到周额度上限**（9/19 18:50 恢复），报告未写完、未 commit、未跑 verify。因此本报告由我据实际 diff 与实测结果补写——**凡是它没做的验证，我都标了"未执行"**。

## 本轮目标（见 `R02-task.md`）

收口 R01 的 F02 / F03 / F04 / F07，只动 `Theme.cs` 与令牌文档，不碰任何页面文件。

## 实际改动（3 个文件，67 insertions / 20 deletions）

| 文件 | 改动 |
|---|---|
| `Theme.cs` | F03：新增 `LightErrorText = #C42B1C` / `DarkErrorText = #FF99A4`，`ErrorRole` 按明暗取值，高对比分支保留 `SystemColors.WindowTextColor`（不退化）。F02：共享按钮模板的 Border 增加 `PaddingProperty` 的 `TemplateBinding`。F07：把骨架专用的 10/14/3/10 提为命名常量（`SkeletonCompactTrackInset`/`SkeletonControlsTopGap`/`SkeletonValueUnitGap`/`SkeletonDisclosureTopGap`），**数值一律未变**，并加注释说明"仅骨架使用"。 |
| `DESIGN.md` | 补记错误文字语义角色（明暗分开）与新命名常量说明。 |
| `.impeccable/design.json` | 中性色/圆角元数据改为与代码及 `DESIGN.md` 主文档一致（#F4F6F7 / #171A1C / #171A1C / 6·8·12），不再迁就旧 sidecar。 |

**页面文件零改动**：`git status` 只有上述 3 个文件；`DisplaysPage.cs`、`TrayFlyout.cs`、`SettingsPage.cs`、`AboutPage.cs`、`SegmentedBrightnessRail.cs` 均未出现（`AboutPage.cs:264` 的硬编码 Padding 由模板修正解决，不需要改调用端）。

## 验证（我实测）

| 项目 | 结果 |
|---|---|
| `cmd /c build-exe.cmd`（先停 LumaDeck） | **PASS**，exit 0，`LumaDeck.exe` 1,856,512 B @ 16:02 |
| `smoke-test.ps1` | **PASS** non-GUI smoke test passed |
| `verify-ui-consistency.ps1` | **PASS** UI geometry and settings controls use one shared Fluent system |
| `verify-static-ui-render.ps1` | **PASS** 344 cases 重新渲染（无 GUI、无抢焦点） |
| 对比度（自算，sRGB 相对亮度公式） | `#FF99A4` 对暗色画布 `#171A1C` = **8.61:1**、对 surface `#1E2225` = **7.89:1**、对 control `#252A2E` = **7.14:1**（均 ≥4.5:1）；亮色 `#C42B1C` 对 `#F4F6F7` = 5.22:1、对 `#FFFFFF` = 5.66:1。旧色在暗背景仅 2.56–3.09:1。 |
| `verify-visual-regression.ps1 -InteractiveGui` | **未执行**（本机抓不到分层窗口首帧，见规划文档第二节） |

### 前后证据（按**文件名**配对 sha256 清单，非整行 diff）

344 用例对 344 用例：**变化 211 / 完全没动 133 / 新增 0 / 消失 0**。
变化分布与预期一致：`page-about-default` 20、`page-settings-*` 80、`flyout-*` 32、`page-displays-write-failure` 15、`page-quick-*-error` 30、`page-displays-pending/ready` 24；其中 75 张属错误/失败/dirty 状态（F03、F02 的直接作用面）。
像素级抽查：`page-settings-default-zh-light-150` 差异 **0.15%**、`flyout-normal-zh-light-100` 差异 **0.38%**，尺寸均未变——属定向令牌/内边距变化，**无布局位移**。留档的 4 张基线图中 3 张变化、`page-displays-ready-zh-light-100` 完全未变（说明改动是定向的，不是整体重画）。
对比图：`cache/images/luma_R02_before_after_settings150.png`、`luma_R02_before_after_flyout100.png`、`luma_R02_after_failure_dark_crop.png`。

## 遗留 / 未做

- **F01（P0，显示页恢复按钮被裁切）本轮故意不修**，按 R01 建议留给 R06（动 `DisplaysPage.cs` 前要先立住令牌与排版契约）。
- 未做真实窗口/多屏/DPI 切换实测（归人工清单）。
- 未验证"运行中切换主题是否会残留过渡画笔"（属 R05 范畴）。
- 动效契约冲突**已在本轮之外解决**：`AGENTS.md` 改为以 `UiMotion.cs` 的 0/60/80/120/140ms 为准，颜色动画允许。

## 提交

信息：`ui: R02 - theme tokens and shared templates`（由我从工作区补提交）。

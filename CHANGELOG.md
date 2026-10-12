# Changelog

所有值得记录的版本变更写在本文件中。采用 [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) 格式和语义化版本；版本规则见 [VERSIONING](docs/VERSIONING.md)。

## [1.0.0] - 2026-10-12

### Added

- 托盘优先的 Windows 显示器亮度控制：逐屏滑块、直接输入数值和 1% 步进。
- 笔记本内屏通过 WMI 控制，支持的外屏通过 DDC/CI 控制；实际可用性取决于显示器和连接路径。
- 四个可编辑的快捷亮度值、亮度预设编辑入口及本地设置持久化。
- 本地日志、诊断信息和非 GUI 的 `--version`、`--help`、`--self-check` 支持命令。
- MIT 许可、构建与发布说明、贡献和支持入口、Windows CI 验证流程及 ZIP 打包脚本。

这是当前代码的初始版本记录；本条目不表示已完成公开发布、代码签名或全部真实硬件验收。

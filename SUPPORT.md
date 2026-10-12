# 支持与常见问题

普通问题请使用当前 GitHub 仓库的 **Issues → New issue → Bug report**。安全问题走 [SECURITY](SECURITY.md)。提交前准备 Windows 版本、显示拓扑（内外屏数量、分辨率、连接方式）、各屏缩放比例、LumaDeck 版本、复现步骤与期望/实际结果。

## 1. 显示器调不了亮度，或不支持 DDC/CI

在显示器 OSD 中确认 DDC/CI 已开启。外屏及其显卡驱动、线缆、扩展坞或转接器必须允许 DDC/CI 通信；不支持的显示器可能仅能显示状态。先用显示器自身菜单确认硬件亮度可调，再尝试直连、刷新显示器列表。LumaDeck 的控制能力以硬件报告为准。

## 2. 是否需要管理员权限

通常先以普通用户运行。提权不会让不支持 DDC/CI 的显示器变得可控。若受企业策略、驱动或目录写权限影响，请附诊断与错误信息；应用需要能写入自身目录下的 `runtime`，便携包应解压到当前用户可写的位置。

## 3. 笔记本内屏与外屏为什么行为不同

内屏走 Windows WMI 亮度接口，外屏走 DDC/CI；它们的发现能力、可写状态和响应速度可能不同。内屏驱动未暴露 WMI 接口或外屏不报告可控能力时，不能保证都能调整。

## 4. 遥控、远程桌面或串流时 DDC 可能失效吗

可能。远程/虚拟显示会改变本机可见的显示拓扑，串流、扩展坞和转接链也可能不能传递 DDC/CI。请比较本机直连与远程场景，报告连接方式、是否虚拟显示及具体失败步骤。

## 5. 如何导出诊断

在“关于”页面使用“复制诊断信息”，并从应用所在目录收集 `runtime/diagnostics` 中本次问题相关的文件。也可在应用目录执行：

```powershell
.\LumaDeck.exe --version
.\LumaDeck.exe --self-check
powershell -NoProfile -ExecutionPolicy Bypass -File .\diagnose-lumadeck.ps1
```

命令分别写出 `lumadeck-version.txt`、`lumadeck-self-check.json`、`lumadeck-diagnostics.json`。后者会读取本机显示器信息，宜在出现问题的本机运行；失败时保留错误文本，并先提供 self-check。补充 `runtime/logs/LumaDeck.log` 的相关片段。提交前检查路径、设备标识、截图和日志，移除不愿公开的信息；不要上传整个 `runtime/settings` 或私人配置。关于页的“复制”动作是剪贴板摘要，不等于导出了完整目录。

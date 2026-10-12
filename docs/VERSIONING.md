# 版本策略

LumaDeck 使用 `MAJOR.MINOR.PATCH` 语义化版本。破坏设置兼容性或既有对外行为的变更增加 MAJOR；兼容的新功能增加 MINOR；兼容的修复增加 PATCH。尚未验证的工作不能标为已发布版本。

## 版本源与对应关系

版本源为 `Properties/AssemblyInfo.cs`。正式版本 `a.b.c` 必须同时满足：

| 字段 | 正式版本规则 | 当前值 |
| --- | --- | --- |
| AssemblyVersion | `a.b.c.0` | `1.0.0.0` |
| AssemblyFileVersion | `a.b.c.0` | `1.0.0.0` |
| AssemblyInformationalVersion | `a.b.c` | `1.0.0` |
| CHANGELOG 条目 | `## [a.b.c] - YYYY-MM-DD` | `## [1.0.0] - 2026-10-12` |
| Git tag | `v` 加正式版本 | 正式发布时使用 `v1.0.0` |
| 发布包 | `lumadeck-a.b.c.zip` | `lumadeck-1.0.0.zip` |

目前三个程序集字段已经一致，本轮保持不动。第四段固定为 0，不另用它表达构建次数。下一轮发版时在授权范围内同步更新程序集元数据、CHANGELOG 和构建文档中的实际产物记录。现有验证中有针对 `1.0.0` 的断言，升级版本前须在独立轮次处理，不能在本轮改验证脚本。

## 打 tag 的时机

完成 [RELEASE](RELEASE.md) 中默认门禁、交互 GUI 和真实硬件验收，记录最终产物 SHA256、签名状态及已知问题，确认工作区干净并提交后，才创建对应的 annotated tag。tag 指向被验证并打包的源代码提交；不要为本地试包自动打 tag，也不要移动已经发布的 tag。若最终日期变化，应在发布提交中记录实际发布日期。

正式版本出现问题时停止分发；修复后增加 PATCH 并重新验收，不能用不同字节覆盖同一个正式版本包。

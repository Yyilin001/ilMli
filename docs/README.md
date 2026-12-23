# 文档入口

仓库文档按当前状态、架构设计与操作指南分开维护。

## 第一层：当前状态

| 想知道 | 看这里 |
| --- | --- |
| 系统由哪些组件组成、消息怎么流动、有哪些不变量 | [当前系统架构](current-system-map.md) |
| 现在有哪些能力、证据到什么等级、协议与 schema 政策 | [当前实现与发布证据](../infra/docs/implementation-status.md) |
| 各端如何注入服务器地址、签名与本地覆盖配置 | [客户端与服务端配置注入说明](configuration.md) |

这两份状态文档**不保留时间线**：任何变化都应直接更新正文，历史演进通过 Git 记录追溯。

## 架构与专题设计

- [iOS、Flutter 与 Android Compose 聊天底槽、键盘联动与消息列表避让架构方案](architecture/chat-dock-keyboard-sync.zh-CN.md)：三端单一真相几何公式与非重入状态机。
- [Android 原生客户端实施方案](proposals/android-native-libraries.md)：独立库复刻、Kotlin SDK 对齐、Compose 界面与交互对齐及跨端回归。
- [一对一音视频通话与媒体引擎替换方案](proposals/call-media-engine-design.md)：自托管 LiveKit、共享 Swift 边界与回滚条件。
- [会话列表优化设计](proposals/conversation-list-optimization-design.md) / [阿里云 OSS 接入方案](proposals/aliyun-oss-integration.md)。
- [会话偏好恢复合同](proposals/personal-preference-operation-contract.md) / [独立收藏快照](proposals/favorite-snapshots.md)。
- [Mac 原生交叉编译 Linux 服务端](guides/native-linux-release.md)：固定工具链与 glibc SDK、增量缓存与预编译镜像打包。
- [ADR 登记册](../infra/docs/ADR-REGISTER.md) / [开放风险登记表](../infra/docs/10-operations/residual-risk-register.md)。

## 各模块入口

- [Apple 原生客户端（iOS / macOS）](../IMApp/README.md)
- [Android 原生客户端（Jetpack Compose）](../compose-im/README.md)
- [Flutter 客户端（iOS / Android）](../flutter-im/app/README.md)
- [服务端与实时网关](../IMServer/README.md)
- [Web 管理后台](../IMAdminWeb/README.md)
- [LiveKit 音视频部署](../deploy/livekit/README.md)

## 文档校验

```sh
bash scripts/check_document_links.sh
bash scripts/check_document_structure.sh
```

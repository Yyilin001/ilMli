# 当前系统架构

本文描述仓库当前的多端与服务端整体实现。仓库内实现存在不等于生产发布批准；各模块的验证等级与外部未闭环项见 [当前实现与发布证据](../infra/docs/implementation-status.md) 与 [开放风险登记表](../infra/docs/10-operations/residual-risk-register.md)。

## 组件边界

| 组件 | 职责 | 不承担的职责 |
| --- | --- | --- |
| `Protocol/` | 跨平台共享的 Protobuf 二进制实时协议（`realtime.proto` + `protocol_version.txt`）与服务端内部 Actor 协议定义 | 绑定特定语言运行时或传输实现 |
| `IMCore` / `IMCompression` / `MessageSubstringSearch` / `RankedSortedMap` | Swift 领域 ID、18 字节分帧、zlib 帧压缩、本地子串搜索索引与有序映射核心库（Android 与 Flutter 端在各自工程内拥有对等的原生语言复刻模块） | 网络 I/O、数据库存储、UI、密钥托管 |
| `IMServer`（`Contracts` / `Application` / `Infrastructure` / `Gateway` / `HTTP`） | 服务端领域契约、应用编排、PostgreSQL/对象存储/LiveKit 基础设施、TLS 1.3 实时网关、账户/资源/管理 HTTP 与 Operator 回环控制面 | 将内存消息代理作为业务真相 |
| `IMActorContracts/Runtime/Cluster/Application` | 房间分片逻辑引用、PostgreSQL 咨询锁与有界租约激活、房间 FIFO Turn/回收、认证集群调用与应用生命周期 | 把内存 Actor 或在线成员态当作持久完成事实 |
| `IMClientKit` | Apple 客户端 SDK：Keychain 会话、GRDB SQLite 同步投影、持久化领域意图与 Outbox、`Network.framework` TLS 1.3 / `URLSession` HTTPS 传输、`MediaRangeCore` 分片媒体与 `CallSessionCoordinator` 通话协调 | SwiftUI 视图展示、直接访问服务端数据库 |
| `IMApp`（iOS / macOS） | 原生双端 SwiftUI 应用（`IMApp` iOS 端与 `IMAppMac` 纯原生 macOS 端）、推送富化扩展（`IMNotificationServiceExtension`）、CallKit/桌面悬浮来电与 LiveKit 音视频视图 | 直接持有裸 Bearer Token、绕过 `IMClientKit` 操作协议或数据库 |
| `compose-im`（Android） | Android 原生客户端：独立 Kotlin 基础库与 `:im-client` 同步引擎（Conscrypt TLS 1.3、SQLite 投影与 Outbox）、Jetpack Compose 界面、Coil 3 图片管线与 LiveKit Android 通话集成 | 跨平台 C ABI / FFI 业务运行时绑定 |
| `flutter-im`（iOS / Android） | Flutter 客户端：纯 Dart 实现的 `im_protocol` / `im_core` / `im_network` / `im_client_kit` SDK 与按特性目录（`chat/`、`contacts/`、`settings/`、`call/`）拆分的 UI 及 `livekit_client` 通话集成 | 跨语言原生 SDK 桥接或离线 Mock 假数据分支 |
| `IMAdminWeb` | React + TypeScript 运维与合规管理后台（配合独立 `IMAdminServerApp` 进程提供数据概览、服务监控、用户/设备治理、封禁审计与合规保全） | 面向普通终端聊天用户开放公网无白名单访问 |
| `infra/` 与 `deploy/livekit/` | PostgreSQL 16 当前 canonical schema（`infra/sql/schema.sql`）、隔离测试与本机一键账户栈 Compose、Prometheus 告警规则、运维手册，以及自托管 LiveKit SFU 部署配置模板 | 替代目标生产环境的密钥托管或容量审批 |

## 服务端模块边界

服务端将 `Contracts`、`Application`、`Infrastructure`、`Gateway`、`HTTP` 与 `IMActor*` 拆为独立 SwiftPM Target（源码边界由 `scripts/check_server_boundaries.py` 与 `scripts/check_actor_serialization_boundaries.py` 门禁强制校验）：

- `IMServerContracts`：领域请求/结果、错误与能力接口（含房间、账户、资源、管理与 `CallControlContracts` 通话控制契约），不暴露数据库连接或传输框架类型。
- `IMServerApplication`：资源、房间、恢复编排、`CallControlService` 通话状态机、纯策略和指标聚合，仅通过契约接口访问持久化与外部服务。
- `IMServerInfrastructure`：PostgreSQL 持久化、事务围栏、本地/阿里云 OSS 存储适配器、ClamAV 扫描、`LiveKitMediaProvider` 及数据库后台 Worker。
- `IMServerGateway`：SwiftNIO + TLS 1.3 长连接会话、18 字节分帧与 Protobuf 编解码、命令分派、实时唤醒推送与帧预算控制。
- `IMServerHTTP`：Vapor 5 HTTPS 路由、认证提取、账户/资源/LiveKit Webhook/管理后台接口调用及文件流映射。
- `IMServer` 与 `IMActorApplication`：可执行产物（`IMServerApp`、`IMAccountServerApp`、`IMOperatorServerApp`、`IMAdminServerApp`、`IMLocalGatewayProbe`）的进程配置、依赖装配与优雅启停。

传输层和基础设施单向依赖内层契约及应用逻辑；`RoomWrite` 的事务内路径借用连接，事务、提交结果分类及提交后内存状态/缓存处理由明确的所有者管理。

## 多端原生客户端对齐

iOS、macOS、Android Compose 与 Flutter 四端严格遵循“**统一协议合同、独立原生实现**”原则：

- **统一通信与编码合同**：各端共用 [`Protocol/im_realtime/realtime.proto`](../Protocol/im_realtime/realtime.proto)（当前版本见 [`protocol_version.txt`](../Protocol/im_realtime/protocol_version.txt)），在 TCP + TLS 1.3（默认端口 `7443`）上使用相同的 18 字节大端定长帧头（魔数 `0x494D`）、按需 `zlib` 帧压缩、16 字节二进制 UUID 与 32 字节 SHA-256 指纹编码。
- **对等本地持久化与同步**：Apple `IMClientKit`（GRDB SQLite）、Android `:im-client`（SQLite）与 Flutter `im_client_kit`（SQLite）各自独立维护持久化 Outbox、`(generation, applied_sequence)` 个人同步游标、按房间 `room_sequence` 事件游标以及本地子串搜索派生索引；支持单飞（Single-Flight）凭证刷新，避免多并发请求触发令牌轮换竞态。
- **一致的媒体与交互体验**：三端 UI 均以 iOS 为信息层级与交互基准，对齐多图相册网格收发、`ThumbHash` 模糊占位与渐进像素揭示、分片 Range 媒体读取，以及统一的聊天底槽与键盘/面板无跳动切换状态机（详见 [聊天底槽与键盘联动架构方案](architecture/chat-dock-keyboard-sync.zh-CN.md)）。
- **连接生命周期平台适配**：iOS 退后台（非通话态）主动回收实时 TCP 连接并交由 APNs 推送接管；macOS 桌面端在后台窗口或未聚焦状态下保持非阻塞长连接常驻，确保随时即时接收消息与桌面来电提醒。

## 账户网络与专属安全恢复

客户端账户 HTTP 请求共享统一的会话鉴权与执行器，按端点登记约束请求/响应大小、服务与权限边界。绝对请求期限覆盖凭据获取、排队及网络 I/O；认证恢复与推送条件意图各自维护独立 epoch 与本地日志，业务写入不由 HTTP 层盲目自动重放。

远程设备撤销独立于本机退出凭据兑换：页面读取最多 256 个目标的 120 秒基线，确认后先保存账户/当前设备绑定的安全元数据，再按原操作 ID 幂等执行或恢复核对，不会在重试中静默扩大目标集合。

`presencePublicationControl` 是有界容量的瞬时在线状态发布控制，不进入持久业务重放。后台连接初始发布模式为 `suppressed`；回到前台且用户隐私偏好允许时才恢复在线态发布，由服务端租约抑制态与实时隐私设置共同决定对外在线可见性。

## 消息与同步事实链

```mermaid
flowchart LR
    C["客户端本地 SQLite Outbox & 持久操作"] --> G["TLS 1.3 / TCP MessageSendOperation (submit / recover)"]
    G --> V["RoomRef / 分片路由"]
    C --> L["TLS Gateway 同步拉取 / 查询 / 瞬时控制"]
    L --> V
    V --> H["Room Core FIFO Turn"]
    H --> T["PostgreSQL 16 原子事务提交"]
    T --> R["公共房间日志 (messages / room_events)"]
    T --> P["个人状态事件流 & 可靠 Outbox"]
    P --> S["个人同步流 SyncPull / Snapshot"]
    S --> C
    R --> Q["房间事件游标 GroupEventPull"]
    Q --> C
    T -.-> N["Room Owner 签名直推 / Relay"]
    N -.-> A["SyncAvailable / GroupEventAvailable 唤醒"]
    A --> W["客户端连续快路径合并或恢复队列"]
    W --> Q
    C --> O["本地 SQLite 会话活动排序 & 子串搜索索引"]
```

- **强幂等发送与恢复**：客户端发送消息先落盘本地 Outbox，经已认证 TLS/TCP 提交 `MessageSendOperation`（携带 16 字节 `client_message_id`、首次提交截止时间与 32 字节 SHA-256 指纹），在 PostgreSQL 确认原子提交后返回 `MessageSendOperationResult`。断线未收到 ACK 时，客户端在截止期内通过 `MessageSendOperationRecover` 查询原结果，超期后显式 `CLOSE_IF_ABSENT`；成功、明确拒绝与显式关闭共用 `im.message_send_completions` 唯一身份键（并按活跃窗口自动归档至月度分区表 `im.message_send_completions_archive`），杜绝迟到重放产生重复消息。
- **分片 Room Core 与多网关扩展**：服务端按 `room_shard_id` 通过 PostgreSQL 会话咨询锁与有界 TTL 租约运行 Room Core（详见 [单活与分片 Room Core 部署](../IMServer/README.md#单活-room-core-部署)）。Room Core 可与 Gateway 同进程部署，也可由多台独立无状态 Gateway 通过认证集群传输调用。
- **双轨“唤醒 + 游标拉取”模型**：
  - 私聊和群聊公共时间线统一保存在公共房间日志，不再按群成员人数扇出复制个人消息副本；超过 500 人的超大群（`capacity_class = 'large'`）采用纯读扩散（零 `user_sync_log` 写放大，在线直推 + `@提及` 定向投递 + 批量 `RoomSyncStateBatch` / `RoomLatestVisibleBatch` 收敛）。
  - 个人同步流仅保存关系变更、成员变化、已读水位、会话置顶/免打扰偏好、单侧受限提示与收藏快照。
  - `SyncAvailable` 与 `GroupEventAvailable` 仅作为非权威实时唤醒（`GroupEventAvailable` 可内联附带连续 `live_events` 供在线零额外 RTT 快路径落库）；任何断档、丢包或重连始终以客户端持久游标拉取恢复。
  - 会话列表由各端 SQLite 根据本地有效活动事实独立排序与分页。

## 群聊、私聊与接收策略

- **群生命周期与权限**：建群将初始成员、房间与操作回执作为单次幂等事务写入；群主转让、群解散、成员邀请/审批、管理员任免与角色权限策略变更均携带单调递增的 `membership_revision` 或 `permission_revision`。公共事件的读取资格严格受当前成员关系与提交时可见性边界约束。
- **私聊与陌生人准入**：非好友可发起私聊，但服务端在持久化事务中强制执行拉黑检查、陌生人私信开关及滑动窗口配额（默认每发送者 24 小时最多 3 条）。
- **联系人与按需作者资料流**：联系人列表基于本地个人同步投影分页加载，名称与 `@handle` 包含搜索通过单字/双字 character-gram FTS5 索引在本地完成。聊天消息帧仅携带 16 字节 `sender_user_id`，发送者昵称、群昵称、备注名及短期头像下载授权通过强类型 `AuthorPresentationDelta` 增量流按可见兴趣窗口订阅、合并与提前续租。
- **幂等消息变更**：撤回（墓碑）、编辑（含 `message_edit_visibility` 历史可见性保护）、已读回执、群置顶、群公告、禁言/冻结与内容治理均通过独立、幂等、可同步的命令与投影处理；UI 始终以同步投影作为唯一真相（注：消息表情回应功能已整体移除，相关历史协议编号保留为 `reserved`）。

## 分页个人快照重置与日志裁剪

服务端以连续检查点驱动每用户投影。当新设备登录或长期离线设备的游标低于 `user_sync_log` 保留下限（retained floor）时，拉取会收到 `ResetRequired` 并进入分页个人快照恢复：客户端按稳定 keyset 分页拉取 `SnapshotPage` 逐页校验 SHA-256 `page_digest` 并写入 SQLite 影子表（shadow tables），全部完成后发送 `SnapshotAck` 并原子替换正式投影；中途崩溃可断点续传，不会导致游标与 UI 状态分叉。后台有界压缩器在确认有效令牌与最小重放窗口安全后分批裁剪历史日志前缀。

## 资源系统与媒体传输

- **客户端制备与去重账本**：发送端在设备侧制备缩略图、视频封面、`ThumbHash` 与双档（128 / 256 像素）头像，原件与变体分别校验字节长度与 SHA-256。业务消息只携带 `media_id` 与展示元数据，不固化物理存储 URL；服务端按消息、收藏快照或头像租约动态核验访问权限并签发短期 HTTP `PUT` / 分片 `PART_PUT` / `RANGE_GET` 传输计划。
- **分片校验播放与对象存储**：原生播放器与下载器通过 `MediaRangeCore`（Apple / Android / Flutter 三端各自实现）协调区间缓存与分块校验；后端存储支持本地文件系统（固定文件描述符防符号链接逃逸）与阿里云 OSS，并在生产资源模式下接入 ClamAV 病毒扫描与独立租约暂存回收 Worker（详见 [阿里云 OSS 接入方案](proposals/aliyun-oss-integration.md)）。

## 实时音视频通话（1v1 语音 / 视频）

端到端设计详见 [一对一音视频通话与媒体引擎方案](proposals/call-media-engine-design.md) 与 [LiveKit 部署说明](../deploy/livekit/README.md)：

- **信令与状态权威**：呼叫信令复用已认证 TLS 1.3 长连接（Protobuf `150..169` 命令族：`CallCreate`、`CallIncoming`、`CallAccept`、`CallReject`、`CallCancel`、`CallHangup`、`CallEnded`、`CallDismissed`、音视频升降级及 `CallSyncActive` 重连对账）。服务端 `CallControlService` 借助 PostgreSQL 维护权威呼叫生命周期，处理双端同时拨号撞车（Glare）自动合并、同账号多设备接听竞态裁决（其他设备秒收 `CallDismissed` 停止响铃）以及通话结束后的聊天室 `CallRecord` 消息自动落库。
- **自托管 LiveKit 媒体面与无 Webhook 兜底**：接听或撞车合并后，服务端签发绑定具体 `call_id` 与用户身份的短期 LiveKit 入房 `MediaGrant`；三端均默认启用最高 `1080p`（`1920×1080 @ 30fps`，`~3 Mbps`）Simulcast 自适应视频流，并在通话顶栏实时显示当前收发视频分辨率档位（`1080p` / `720p` / `540p` / `360p`）。当部署环境未配置 LiveKit Webhook 时，服务端超时回收任务会在裁定媒体超时前调用 LiveKit `RoomService/ListParticipants` 核验房间在场人数，双方已入房时自动推进为通话中状态，防止误杀正常通话。

## 管理后台与合规控制面

`IMAdminServerApp` 与 [`IMAdminWeb/`](../IMAdminWeb/README.md) 组成独立的运维与合规控制面（共享控制库与 Policy Owner，严禁无 IP 白名单直接暴露公网）：覆盖系统吞吐/在线指标看板、账号检索、设备会话强制吊销、带编号归档的临时/永久封禁与到期自动解封，以及具备双人独立审批、哈希链审计和证据保全锁定的合规调取中心（详见 [合规说明](../IMAdminWeb/COMPLIANCE.md)）。

## 文档导航

- 仓库文档与专题方案总索引：查看 [文档总入口](README.md)。
- 各端服务器地址、签名与本地覆盖配置：查看 [配置注入说明](configuration.md)。
- 当前各模块实现范围、协议/Schema 政策与验证门禁：查看 [当前实现与发布证据](../infra/docs/implementation-status.md)。
- 架构设计决定（ADR）与生产外部未闭环风险：查看 [ADR 登记册](../infra/docs/ADR-REGISTER.md) 与 [开放风险登记表](../infra/docs/10-operations/residual-risk-register.md)。
- 本地后端栈启动、数据库备份恢复与运维手册：查看 [基础设施与运维文档入口](../infra/docs/README.md) 及 [IMServer 说明](../IMServer/README.md)。

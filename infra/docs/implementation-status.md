# 当前实现与发布证据

当前合同核对：2026-12-24（协议、schema、多端客户端、音视频通话、管理后台与关键配置默认值；各专项验收仍以其实际运行记录为准）
适用范围：当前 `Protocol`（protocol 1）、`IMCore`、`IMServer`、`IMClientKit`、`IMApp`（iOS / macOS）、`compose-im`（Android Jetpack Compose）、`flutter-im`（Flutter iOS / Android）、`IMAdminWeb` 以及 `infra/`、`deploy/livekit/` 工具链。

本文件只登记当前生效合同和可重复验证证据，不保留追加式开发时间线。仓库内实现与本机测试通过不等于生产发布批准；需要真实凭据、生产设备集群、第三方供应商、容量压测或运维审批的项目统一单列在 [开放风险登记表](10-operations/residual-risk-register.md)。

> 本文件回答“现在有哪些能力、证据到什么等级”。架构与专题文档导航见 [文档总入口](../../docs/README.md)；基础设施运维手册见 [运维文档入口](README.md)。不要把过程记录追加回本文件。

## 证据等级

| 状态 | 含义 |
| --- | --- |
| 仓库内已实现 | 当前源码运行路径完整存在，且由相应层级的编译或自动化测试覆盖 |
| 本机集成已验证 | 使用一次性 PostgreSQL、容器、Simulator/Emulator、本机真机或本地 TLS 栈验证；不直接外推为生产高并发结论 |
| 外部未闭环 | 仍需要目标生产部署平台、正式商用推送/签名凭据、CDN/供应商、长周期容量报告或人工运维审批 |

## 当前账户网络与多端配置边界

- **零硬编码环境配置**：全仓默认不包含任何真实服务器 IP、生产域名、私钥或 Apple Team ID；`IMApp`（分层 `.xcconfig` + gitignored `Local.xcconfig`）、`compose-im`（Gradle `-P` 参数 + `local.properties`）、`flutter-im`（`--dart-define-from-file=config/env.local.json`）及服务端（`.env` / `infra/.env.local`）统一按 [配置注入说明](../../docs/configuration.md) 注入。
- **账户 HTTP 与实时 TLS 职责分离**：客户端账户 HTTP 复用会话鉴权与并发调度器（含单飞 Refresh Token 轮换），按端点限制请求/响应预算和绝对超时；实时握手、消息幂等提交与恢复、双轨同步、瞬时在线状态抑制（`presencePublicationControl`）及音视频呼叫信令均走已认证 TLS 1.3 长连接。普通消息提交和恢复固定采用 TCP-only，结果未知时按原操作身份恢复查询，不走 HTTPS 盲目自动重放。
- **远程设备撤销与本机退出隔离**：远程设备撤销读取最多 256 个目标的 120 秒基线并绑定原操作 ID 持久化元数据，重启或重试仅核对/关闭原操作，绝不静默扩大撤销范围；本机退出使用独立的撤销交接队列。

## 关键配置与自动化契约核对

[`scripts/check_protocol_documentation.py`](../../scripts/check_protocol_documentation.py) 自动核对本页声明的实时协议版本与 PostgreSQL canonical schema 编号是否与 [`Protocol/im_realtime/protocol_version.txt`](../../Protocol/im_realtime/protocol_version.txt)、[`infra/sql/schema.sql`](../sql/schema.sql)、[`SchemaReadiness.swift`](../../IMServer/Sources/IMServerInfrastructure/SchemaReadiness.swift) 及生成的 [`infra/scripts/current_schema_contract.sql`](../scripts/current_schema_contract.sql) 完全一致。实际 HTTP 挂载、模块依赖边界和文档链接完整性由对应门禁脚本校验。

## 当前兼容与 Schema 政策

- **协议单一基线（protocol 1）**：服务端与所有客户端（iOS、macOS、Android Compose、Flutter）统一运行于 [`Protocol/im_realtime/realtime.proto`](../../Protocol/im_realtime/realtime.proto) 定义的 protocol 1：
  - 全协议 128 位 UUID 字段统一编码为 16 字节 RFC 4122 大端 `bytes`，SHA-256 摘要与操作指纹统一编码为 32 字节原始 `bytes`，零内嵌 JSON；
  - 握手协商显式启用 TCP 消息发送操作能力（`MessageSendOperation` / `MessageSendOperationRecover` / `MessageSendOperationResult`，帧号 `127..129`，发送操作单帧上限放宽至 `1 MiB + 4 KiB`）；恢复请求通过 `action = 5` 区分 `QUERY` 与 `CLOSE_IF_ABSENT`；
  - 预留字段与帧号统一声明为 `reserved`，禁止复用；
  - 作者资料增量流使用帧 `137/138` 独立启动视图、`135/136` 申报可见兴趣集合、`133/134` 按批次确认接收，`121` 推送强类型 `AuthorPresentationDelta`（同用户的群聊、好友关系、私聊与入群审批上下文独立鉴权与短期租约续期）；
  - 设备房间消费水位确认使用帧 `131/132`（`DeviceRoomProgressReport` / `DeviceRoomProgressRecorded`），仅在客户端本地事务提交后上报；
  - 1v1 实时音视频通话信令使用帧 `150..169`（呼叫发起、来电推送、接听/拒接/取消/挂断、多端消铃 `CallDismissed`、音视频升降级协商、媒体令牌续期及重连 `CallSyncActive` 对账）。
- **PostgreSQL 权威结构（`im-current-1`）**：新环境统一从空数据库执行 [`infra/sql/schema.sql`](../sql/schema.sql)，当前结构标识为 `im-current-1`（管理后台与合规模块按需额外部署 [`admin-schema.sql`](../sql/admin-schema.sql) 与 [`compliance-schema.sql`](../sql/compliance-schema.sql)）：
  - **分片 Room Core 与无状态票据**：`im.room_core_writer` 按 `room_shard_id` 结合 PostgreSQL 会话咨询锁、有界 TTL 租约与会话排空围栏实现连接闪断自愈与崩溃接管；会话鉴权使用 `imst1.` HMAC-SHA256 无状态签名票据配合进程内吊销/封禁水位缓存，实时在线态租约收口至 64 分片内存 `InMemoryLivePresenceStore`；
  - **双轨同步与大群纯读扩散**：私聊与群聊公共事件统一以房间日志（`im.messages` / `im.room_events`）为权威副本；个人同步唤醒由事务提交后集群内存直推 `SyncAvailable`；500 人以上超大群（`capacity_class = 'large'`）采用纯读扩散（普通消息零 `user_sync_log` 写放大，在线直推 + `@提及` 定向投递 + 批量 `RoomSyncStateBatch` / `RoomLatestVisibleBatch` 收敛，在线成员分段基线支持上限 `100,000`）；
  - **发送完成台账分区归档**：`im.message_send_completions` 保存活跃窗口内的成功、明确拒绝与显式关闭回执，越过 14 天恢复时间窗且 CDC 房间投递追平后，按月归档至范围分区表 `im.message_send_completions_archive` 并按幂等保留期自动卸载历史分区；
  - **媒体、编辑可见性与推送富化**：全部同步与快照载荷采用二进制 `bytea` 存储；消息编辑在同事务内写入不可变 `message_edit_visibility` 保护历史可见边界；资源上传同时登记独立租约 Worker 暂存清理（见 [分片续传与暂存回收](../../docs/proposals/aliyun-oss-integration.md#分片续传与暂存回收)）；离线可见提醒通过 `account_notification_outbox` 以 APNs `alert` + `mutable-content: 1` 投递；
  - **通话会话存储**：`PostgresCallSessionStore` 持久化呼叫状态、响铃/媒体连接截止时间、撞车合并与结束原因，并在未配置 LiveKit Webhook 时配合 `LiveKitMediaProvider.listParticipantIdentities` 在超时回收前核验真实在场状态。
- **客户端本地 SQLite 与本地栈配置**：
  - Apple `IMClientKit`、Android `:im-client` 与 Flutter `im_client_kit` 各自按当前协议维护本地主 SQLite 投影与独立子串搜索索引，不背负旧版离线 Mock 或历史本地库兼容负担；
  - 本地 `infra/.env.local` 必须是由 `infra/scripts/run_local_account_stack.sh` 生成的 12 键私有配置；缺键、多键、弱值或陈旧数据卷均显式报错拒绝启动，详见 [服务端部署准备](../../IMServer/README.md#部署准备)。

## 当前能力矩阵

| 能力模块 | 当前实现范围 | 证据等级 | 仍需外部闭环 |
| --- | --- | --- | --- |
| TLS Gateway 与实时协议 | TLS 1.3、protocol 1 协商、18 字节定长帧 + 按需 `zlib`、全二进制 UUID/载荷、幂等消息发送操作、帧/深度/并发请求预算、心跳校时与优雅关闭 | 仓库内已实现；Swift/Kotlin/Dart 编解码与本地网关回归通过 | 生产 TLS 证书自动轮换、公网入口拓扑与多机房故障演练 |
| 账户、设备凭据与封禁恢复 | 独立 Account 服务、固定参数 Argon2id、跨副本限流、设备绑定短期 Assertion、90 天滑动刷新/吊销、临时与永久封禁及编号匹配解封（Passkey 仅留底层边界，UI 已隐藏） | 本机集成已验证 | 生产 HTTPS 代理与可信转发头审计；未来若启用 Passkey 需另补 WebAuthn RP 验签与真机验收 |
| 公开身份、联系人与作者资料流 | 精确 `@handle` 限时发现、本人资料强类型字段 Patch 与永久回执、好友申请/拉黑/陌生人配额、按上下文授权与提前续租的 `AuthorPresentationDelta` 增量流 | 仓库内已实现；PostgreSQL 聚焦回归与本地万人续期验证通过 | 生产多网关跨进程故障与弱网极端切换人工验收 |
| 分片 Room Core、私聊与超大群 | 按分片单写者 Room Core、房间 FIFO Turn、私聊/普通群统一房间日志、500+ 人超大群纯读扩散与批量状态收敛、群角色权限/转让/解散/禁言/置顶/公告/审批式邀请链接与二维码 | 仓库内已实现；PostgreSQL、Actor 集群与多端收发联调通过 | 5 万～10 万在线混合负载长周期（≥30 分钟跨检查点）容量报告与进程强杀演练 |
| Sync 与分页个人快照 | 每用户连续检查点投影、影子表逐页校验写入、`SnapshotAck` 后原子切换、有界日志裁剪与已吊销设备游标回收 | 本机 PostgreSQL 与客户端故障回归通过 | 生产重放窗口、磁盘告警阈值与长周期运行基线 |
| 媒体与对象存储 | 客户端图片/视频封面/`ThumbHash`/双档头像制备、结构化传输计划、`MediaRangeCore` 分块校验区间读取、本地存储与阿里云 OSS 适配、ClamAV 真实引擎扫描与暂存回收 Worker | 仓库内已实现；本地卷、OSS 与 Linux/macOS ClamAV 样本验证通过 | 生产容器病毒库热更新、服务挂载卷权限审计、CDN 分发与永久 Tombstone 容量盘点 |
| 1v1 实时音视频通话（LiveKit） | Protobuf `150..169` 通话信令、`CallControlService` 状态机（撞车合并、同账号多端消铃、`CallRecord` 消息落库、无 Webhook 下 `ListParticipants` 在场核验兜底）、自托管 LiveKit SFU、三端 `1080p @ 30fps` Simulcast 视频与实时分辨率档位角标 | 本机集成已验证；`CallControlServiceTests`、`CallSessionCoordinatorTests`、`CallNoticeFormatTest` 及真机/桌面端联调通过 | 生产 TURN/TLS 高可用部署、跨运营商弱网压测；群聊多人通话仍为 `GROUP_RESERVED` 预留 |
| Apple 原生客户端（`IMApp`：iOS / macOS） | SwiftUI + Swift 6 严格并发、iOS 与原生 `IMAppMac` 双端适配（含 iPhone Duo 折叠屏、macOS 后台常驻连接与分栏搜索栏）、多图并发暂存、APNs `NotificationServiceExtension` 富化、CallKit/国区横幅/桌面置顶来电 | Simulator/macOS 构建、单测/UI 测试与 iPhone/Mac 真机安装验证通过 | 生产 APNs/VoIP 正式证书闭环、App Store / 公证分发签名与完整无障碍人工验收 |
| Android 原生客户端（`compose-im`） | 独立 Kotlin 基础库与 `:im-client` SDK（Conscrypt TLS 1.3、SQLite 投影与 Outbox、子串搜索、`MediaRangeCore`）、Jetpack Compose 界面、统一底槽键盘联动、Coil 3 多图/OSS 图片管线与 LiveKit Android 通话 | 仓库内已实现；Gradle 编译、单元测试与模拟器/设备联调通过 | Release 正式签名配置、FCM/厂商离线推送通道及系统级 `TelecomManager` 杀进程锁屏来电唤醒 |
| Flutter 客户端（`flutter-im`） | 纯 Dart SDK（`im_protocol`、`im_core`、`im_network`、`im_client_kit` 单飞刷新与 SQLite 同步投影）、Feature-First 页面拆分（`chat/`、`contacts/`、`settings/`、`call/`）、多图共享元素缩放动画、群成员资料展示与 `livekit_client` 通话 | 仓库内已实现；`flutter analyze`、`im_client_kit` 集成单测与 iOS/Android 运行验证通过 | Android Release 签名与包命名空间收尾、后台离线推送唤醒及跨端自动化 UI 回归纳入 CI |
| Web 管理后台（`IMAdminWeb`） | 独立 `IMAdminServerApp` 服务 + React/TypeScript 管理台：核心指标监控、用户/设备会话管理、封禁审计及双人审批合规证据保全中心 | 仓库内已实现；`IMAdminTests` 集成测试与 `scripts/run_admin_local.py` 本地联调通过 | 生产反向代理 IP 白名单 / mTLS 强制隔离与合规审计归档策略 |
| 可观测与运维控制面 | 低基数 Prometheus 指标与容量告警规则、回环 Operator 重放/账号禁用服务、PostgreSQL 逻辑备份与物理 WAL 时间点恢复（PITR）演练脚本 | 本机脚本、告警规则单测与 PITR 恢复边界验证通过 | 生产 Alertmanager 接收端、堡垒机访问控制及跨区灾备 RPO/RTO 正式审批 |

## 本地验证门禁

受版本控制的后端与 Apple 核心总门禁入口：

```sh
bash scripts/verify.sh
```

该入口依次执行：

1. `IMCore`、`IMClientKit`、`IMServer` Swift Package 测试及本地环境契约校验；
2. Protobuf 生成物一致性、文档与协议/Schema 契约、PostgreSQL 空库初始化与 `pg_dump` 漂移检查、Schema Readiness 覆盖率、运行时环境变量示例与 Prometheus 规则校验；
3. 独立 PostgreSQL 实例上的完整服务端集成测试；
4. iOS 通用模拟器构建、`IMAppTests` 单元测试与未登录态 UI 测试。

多端客户端、管理后台与基础设施专项验证入口：

```sh
# macOS 原生客户端构建
xcodebuild -project IMApp/IMApp.xcodeproj -scheme IMAppMac -configuration Debug -destination 'platform=macOS' build

# Android Compose 编译与单元测试
(cd compose-im && ./gradlew :app:compileDebugKotlin :app:testDebugUnitTest)

# Flutter 静态分析与 Dart SDK 测试
(cd flutter-im/packages/im_client_kit && dart test)
(cd flutter-im/app && flutter analyze --no-pub)

# 管理后台 PostgreSQL 集成测试
bash scripts/test_admin.sh

# 数据库逻辑恢复、本地环境契约与文档结构门禁
bash scripts/test_postgres_schema_bootstrap.sh
bash infra/scripts/test_postgres_logical_restore.sh
bash infra/scripts/test_local_environment_contract.sh
python3 scripts/test_protocol_documentation.py
bash scripts/check_document_links.sh
bash scripts/check_document_structure.sh
```

高成本十万成员容量回归为显式 opt-in，见 [`standard-100k.md`](09-capacity/standard-100k.md)。单网关 50,000 在线、5,000 msg/s 私聊压测仅代表限定路径下的基线验证，不能替代分片 Room Core、混合媒体消息与多网关环境下的生产容量审批。

## 当前上线准备路线

1. 选定生产部署拓扑，交付 `Account` / `Gateway` / `Operator` / `Admin` / `LiveKit` 的最小权限编排、密钥托管、TLS 证书轮换、管理后台 IP 白名单与回滚演练。
2. 完成生产 APNs 正式凭据、Android 离线推送通道与 Alertmanager 告警通道接入；对已实现的阿里云 OSS、ClamAV 扫描与 LiveKit TURN/SFU 完成生产环境验收。
3. 在混合私聊、热点大群与媒体附件负载下完成至少 30 分钟跨检查点的多网关容量压测，批准连接池、准入限流与数据库归档阈值。
4. 执行生产规模的跨区物理备份 + WAL 时间点恢复（PITR）及网关/Room Core/数据库进程故障切换演练，正式签署 RPO/RTO。

所有尚未关闭的外部生产风险及其验证关闭条件统一以 [`residual-risk-register.md`](10-operations/residual-risk-register.md) 为准。

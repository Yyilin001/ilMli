# ilMli

**简体中文** | [English](README.en.md)

**ilMli** 是一个面向生产级工程实践的全栈多端即时通讯（IM）与实时音视频通话系统。项目围绕统一的 **18 字节二进制分帧 + Protobuf 强类型实时协议** 与 **PostgreSQL 16 权威持久化状态机**，在同一仓库内完整实现 **Swift 6 / Vapor 5 服务端集群**、**iOS / iPadOS / macOS 原生客户端（SwiftUI）**、**Android 原生客户端（Kotlin + Jetpack Compose）**、**Flutter 跨平台客户端（Dart）**、**自托管 LiveKit 实时音视频通话** 以及 **Web 运维与合规管理后台（React + TypeScript）**。

各端客户端均遵循所在平台的原生工程惯例，独立实现完整的协议栈、TLS 1.3 长连接传输、SQLite 本地同步投影、持久化发件箱（Outbox）、本地子串全文搜索与媒体区间缓存，**不依赖任何跨语言业务运行时、C ABI 或 FFI 胶水层**，同时在通信合同、离线恢复不变量、媒体渐进渲染与聊天输入底槽交互上保持严格的跨端一致。

[![iOS / iPadOS](https://img.shields.io/badge/iOS%20%2F%20iPadOS-18.0%2B%20%7C%20SwiftUI-000000?logo=apple&logoColor=white)](IMApp/README.md)
[![macOS](https://img.shields.io/badge/macOS-15.0%2B%20%7C%20Native-111827?logo=apple&logoColor=white)](IMApp/README.md)
[![Android](https://img.shields.io/badge/Android-Jetpack%20Compose%20%7C%20API%2026%2B-3DDC84?logo=android&logoColor=white)](compose-im/README.md)
[![Flutter](https://img.shields.io/badge/Flutter-Dart%203.14%2B-02569B?logo=flutter&logoColor=white)](flutter-im/app/README.md)
[![Admin Web](https://img.shields.io/badge/Admin%20Web-React%2019%20%7C%20TS-61DAFB?logo=react&logoColor=black)](IMAdminWeb/README.md)
[![Backend](https://img.shields.io/badge/Server-Swift%206.4.2%20%7C%20Vapor%205-F05138?logo=swift&logoColor=white)](IMServer/README.md)
[![Protocol](https://img.shields.io/badge/Protocol-Protobuf%20v1%20%7C%20TLS%201.3-2563EB)](Protocol/im_realtime/realtime.proto)
[![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16%20(im--current--1)-4169E1?logo=postgresql&logoColor=white)](infra/sql/schema.sql)
[![LiveKit](https://img.shields.io/badge/WebRTC-LiveKit%20SFU%201080p-6E56CF)](deploy/livekit/README.md)
[![License: MIT](https://img.shields.io/badge/License-MIT-22C55E.svg)](LICENSE)

---

## 目录

- [设计理念与跨端技术栈矩阵](#设计理念与跨端技术栈矩阵)
- [核心功能全景](#核心功能全景)
- [系统架构与核心协议设计](#系统架构与核心协议设计)
  - [1. 整体服务拓扑](#1-整体服务拓扑)
  - [2. TCP + TLS 1.3 二进制帧协议剖面](#2-tcp--tls-13-二进制帧协议剖面)
  - [3. 强幂等消息提交、跨房间合批与双轨同步链](#3-强幂等消息提交跨房间合批与双轨同步链)
  - [4. 分页个人快照重置与影子表原子切换](#4-分页个人快照重置与影子表原子切换)
- [客户端核心列表与交互引擎设计](#客户端核心列表与交互引擎设计)
  - [1. 万级会话 120Hz 高刷会话列表架构](#1-万级会话-120hz-高刷会话列表架构)
  - [2. 双向流式窗口与零跳动聊天消息列表架构](#2-双向流式窗口与零跳动聊天消息列表架构)
  - [3. 三端统一聊天底槽与键盘无跳动状态机](#3-三端统一聊天底槽与键盘无跳动状态机)
  - [4. 桌面端与折叠屏原生适配](#4-桌面端与折叠屏原生适配)
- [仓库目录与模块职责](#仓库目录与模块职责)
- [快速启动](#快速启动)
  - [环境要求](#环境要求)
  - [第一步：一键启动本地服务端栈](#第一步一键启动本地服务端栈)
  - [第二步：启动任意客户端](#第二步启动任意客户端)
  - [第三步：体验管理后台与音视频通话（可选）](#第三步体验管理后台与音视频通话可选)
- [配置注入与安全基线](#配置注入与安全基线)
- [构建、测试与 CI 质量门禁](#构建测试与-ci-质量门禁)
- [可观测性、运维控制面与容灾演练](#可观测性运维控制面与容灾演练)
- [实现边界与文档导航](#实现边界与文档导航)
- [开源协议](#开源协议)

---

## 设计理念与跨端技术栈矩阵

1. **单一协议合同，多端纯原生实现**：[`Protocol/im_realtime/realtime.proto`](Protocol/im_realtime/realtime.proto)（`protocol 1`）是全栈唯一线协议真源。Apple、Android 与 Flutter 各自以原生语言（Swift 6 / Kotlin 2.2 / Dart 3.14）实现完整客户端 SDK，避免跨语言桥接带来的内存拷贝、线程模型冲突、包体积膨胀与调试黑盒。
2. **PostgreSQL 唯一持久事实源，拒绝内存状态充当真相**：服务端无外部消息队列或缓存中间件依赖。所有消息受理、成员变更、幂等回执、策略水位与通话状态均以 PostgreSQL 16 事务提交为准；内存 Actor、在线状态与实时唤醒帧仅做低延迟加速，任何进程重启或丢包均可由客户端持久游标精确补齐。
3. **本地投影唯一驱动 UI**：所有客户端界面仅订阅本地 SQLite 同步投影，网络 ACK 仅代表服务端已受理，UI 不直接消费瞬时响应拼装状态，从根源上消除断网重连、乱序到达与多设备并发操作下的界面分叉。

| 架构层次 | 服务端 (`IMServer`) | Apple 原生 (`IMApp` · iOS / macOS) | Android 原生 (`compose-im`) | Flutter 跨平台 (`flutter-im`) | Web 管理后台 (`IMAdminWeb`) |
| --- | --- | --- | --- | --- | --- |
| **语言与运行时** | Swift 6.4.2（严格并发检查） | Swift 6.4.2（`@MainActor` / `actor`） | Kotlin 2.2 + Coroutines / Flow | Dart 3.14+ / Flutter Stable | TypeScript 7 + React 19 + Vite 8 |
| **实时长连接传输** | SwiftNIO + BoringSSL TLS 1.3 | `Network.framework` (`NWConnection`) 非阻塞状态流 | Socket + TLS 1.3（API 26–28 Conscrypt / API 29+ 平台原生） | `SecureSocket` (TLS 1.3) + 异步帧解码流 | —（纯管理控制面） |
| **HTTP / API 层** | Vapor 5 (`5.0.0-beta.7`) | `URLSession` + 端点预算调度器 | `HttpURLConnection` / TLS 会话绑定 | 纯 Dart HTTP 客户端 + 路由白名单 | 同源 `fetch` + `__Host-` Cookie |
| **协议与帧压缩** | SwiftProtobuf + `IMCompression` (`zlib`) | SwiftProtobuf + `IMCompression` | Protobuf Java Lite + `:im-compression` | `protobuf` + `im_compression` | REST JSON (`X-IM-Admin: 1`) |
| **持久化与同步存储** | PostgreSQL 16 (`im-current-1` / `PostgresNIO`) | `IMClientKit` (`GRDB` SQLite WAL + Keychain) | `:im-client` (Android SQLite WAL + Keystore) | `im_client_kit` (`sqlite3` FFI WAL) | PostgreSQL `im_admin` / `im_compliance` |
| **本地全文子串搜索** | —（客户端本地检索，零服务端隐私索引暴露） | `MessageSubstringSearch`（character-gram FTS5） | `:message-substring-search`（SQLite FTS5） | `im_message_search`（SQLite FTS5） | 管理审计与合规受控检索 |
| **会话列表与消息列表引擎** | — | `RankedSortedMap` (Arena Treap + 120Hz 行级 `@Observable`) · 非翻转 `UICollectionView` / `NSTableView` | `PersistentList` `RoomSections` · 双游标归并 `LazyColumn` + `SettledScroll` | GC 友好顺序统计 Treap `ConversationIndex` · 自定义双向锚点 Sliver `im_chat_list` | Ant Design Table + UUID 游标分页 |
| **媒体占位与分片流** | 本地安全卷（固定 `fd`）/ 阿里云 OSS + ClamAV | [`SwiftThumbHash`](https://github.com/Yyilin001/SwiftThumbHash) + [`ProgressivePixelReveal`](https://github.com/Yyilin001/ProgressivePixelReveal) + [`MediaRangeCore`](https://github.com/Yyilin001/MediaRangeCore) | `:thumbhash` + `:progressive-pixel-reveal` (AGSL) + `:media-range-core` + Coil 3 | `im_thumbhash` + `im_progressive_reveal` + `im_media_range` | 合规原件保全锁定（Hold） |
| **实时音视频通话** | `CallControlService` + `LiveKitMediaProvider` | `LiveKit` Swift SDK + CallKit / 桌面悬浮来电 | `livekit-android` + 前台通话服务 + `CallOverlay` | `livekit_client` + 原生通话音频通道桥接 | 24h 通话量与接通率监控 |

---

## 核心功能全景

### 1. 账户认证、设备凭据与会话安全
- **物理隔离的认证进程**：账户认证运行于独立的 `IMAccountServerApp` 进程，实时网关 `IMServerApp` 不持有密码断言密钥或重放信封密钥，仅接受已签发的设备访问凭据，不信任任何客户端自报的 `user_id`。
- **抗枚举 Argon2id 密码认证与恢复码**：密码采用固定参数 **Argon2id v19**（64 MiB 内存、3 轮迭代、16 字节随机盐、32 字节摘要，支持 12–1024 UTF-8 字节）；未知账号走相同计算成本的模拟验证防枚举攻击，并由全局有界 KDF 工作池配合 PostgreSQL 跨副本失败预算保护（超限返回 `429` / `503` 与 `Retry-After`）。支持离线恢复码（Recovery Codes）生成与密码重置（底层保留 Passkey/WebAuthn 传输契约边界，当前默认关闭 UI 入口）。
- **设备绑定断言与单飞（Single-Flight）刷新**：认证通过后签发 90 秒有效期、绑定本机 `device_id` 的短期断言并封装于 ChaChaPoly 防重放信封中换取访问/刷新令牌（90 天滑动有效期）；网关会话鉴权支持 `imst1.` HMAC-SHA256 无状态签名票据与进程内吊销/封禁水位缓存。三端 SDK 均实现**单飞并发凭证刷新**，彻底避免多请求同时遇 `401` 引发令牌轮换竞态。
- **远程设备撤销与受保护态安全退出**：支持查看账号下登录设备、实时在线态与客户端版本；远程踢下线最多一次读取 256 台目标设备的 120 秒基线并绑定原操作 ID 持久化，断线重试绝不静默扩大撤销范围；iOS 设备锁屏受保护数据不可用时退出登录会自动记录无敏删除意图，解锁后安全清理 Keychain。

### 2. 公开身份、社交关系与按需作者资料流
- **零内部 ID 暴露的精确 `@handle` 发现**：所有客户端添加好友、发起私聊、群 `@提及` 与二维码名片均基于不区分大小写的公开 `@handle`（客户端与界面全程不展示内部 UUID）。
- **完整社交图谱与陌生人风控**：支持好友申请（发起、接受、拒绝、撤回、删除）、联系人备注名（Contact Alias）、双向不可探测屏蔽（拉黑后目录查询与“账号不存在”返回完全等价结果，防止反向探测是否被拉黑）；支持关闭非好友私信，开启时服务端在持久化事务内强制执行陌生人滑动窗口配额（默认每发送者 24 小时最多 3 条）。
- **细粒度实时隐私控制**：独立同步私聊/群聊已读回执开关、在线状态与“正在输入”指示器开关；客户端退后台时通过 `presencePublicationControl` 将在线发布态置为 `suppressed`，仅在前台且隐私偏好允许时对外展示在线。
- **按可见窗口订阅的 `AuthorPresentationDelta` 增量流**：聊天消息帧仅携带 16 字节 `sender_user_id`；客户端按当前屏幕可见上下文（私聊、群聊、好友列表、入群审批）申报兴趣集合，服务端校验权限后通过帧 `121` 增量推送发送者显示名、群内昵称、备注名及短期头像下载租约，并支持提前续租，彻底消除大群全量成员资料同步风暴。

### 3. 全类型消息、富交互与本地全文子串搜索
- **丰富消息载荷**：支持富文本样式与链接/提及实体（单条上限 4,096 UTF-8 字节）、单图与**多图相册网格**、视频（设备侧自适应分辨率/码率阶梯与封面提取）、语音消息（时长与录制控制）、通用文件附件与受控文档流式阅读（Android 端使用 `android:isolatedProcess="true"` 的独立 `:pdf` 沙箱进程渲染 PDF 页面）、回复引用、多消息合并/逐条多目标转发。
- **幂等消息变更与会话治理**：支持消息编辑（同事务写入不可变 `im.message_edit_visibility` 记录，严防被移出群成员越权窥探后续编辑版本）、消息撤回（墓碑同步）、单聊已读水位与群聊已读成员分页名单（1,000 人窗口）、群消息置顶、群公告、会话置顶/归档/免打扰与本地历史清空屏障。
- **独立收藏快照（Favorite Snapshots）**：收藏消息时在服务端与本地生成独立快照（`im.account_favorite_snapshots` / `account_favorite_assets`），独立持有当时的正文、发送者展示快照与不可变媒体字节保留权；后续原消息编辑、撤回或删除均不影响已收藏副本，删除单份收藏也不影响原消息。
- **三端一致的本地全文子串搜索**：Swift `MessageSubstringSearch`、Kotlin `:message-substring-search` 与 Dart `im_message_search` 均在独立派生 SQLite 库上构建单字/双字 character-gram FTS5 索引，内置 NFKC 全角/半角与大小写归一化，支持中文、英文与 Emoji 任意子串毫秒级匹配、120 字符预览高亮区间、按会话/发送者/媒体与文件类型多维筛选及绑定同步水位的稳定游标分页，并严格遵守消息撤回墓碑与清屏版本屏障。

### 4. 群聊体系、邀请审批与 500+ 人超大群纯读扩散
- **完整群生命周期与权限模型**：单事务幂等建群、群主/管理员/普通成员三级角色权限矩阵、单调递增 `membership_revision` / `permission_revision`、群主转让、群解散、成员禁言（如 1 小时禁言）、带审计原因的管理员移除成员、群专属昵称与 128/256 双档群头像。
- **高安全群邀请链接与二维码审批**：邀请口令采用 43 字节 `[A-Za-z0-9_-]` 高熵密钥（`toString` 自动脱敏，服务端数据库仅存单向哈希摘要，明文永不落库），支持设置过期时间与可用次数上限、随时吊销、扫码/深链识别、待审批入群队列分页与原子批准。
- **超大群（`capacity_class = 'large'`）纯读扩散架构**：500 人以下普通群与私聊兼具房间日志与个人同步唤醒；超过 500 人的超大群自动采用**纯读扩散**——普通群消息对 `im.user_sync_log` **零写放大**，通过在线成员分段直推、`@提及` / `@all` 定向投递以及重连后批量 `RoomSyncStateBatch` / `RoomLatestVisibleBatch` 游标对账收敛，容量合同基线支持单群 `100,000` 成员（详见 [`standard-100k.md`](infra/docs/09-capacity/standard-100k.md)）。

### 5. 端到端媒体管线与对象存储安全
- **零固化 URL 的动态授权传输**：发送端在本地完成图片缩放、视频封面提取、`ThumbHash` 编码与原件/变体独立 SHA-256 计算；业务消息帧仅传递 16 字节 `media_id` 与尺寸/`ThumbHash` 元数据，**不存储任何静态物理 URL**。每次上传或下载均由服务端实时核验消息可见性、收藏归属或头像租约后，动态签发短期 HTTP `PUT` / 分片 `PART_PUT` / `RANGE_GET` 传输计划。
- **1 MiB 分块校验区间流与渐进像素揭示**：三端通过 `MediaRangeCore`（Swift 独立公开 SPM 包 [`MediaRangeCore 1.0.0`](https://github.com/Yyilin001/MediaRangeCore)、Kotlin `:media-range-core`、Dart `im_media_range`）合并重叠读取区间、计算缺失块并按 1 MiB 分块清单逐块校验 SHA-256；图片从 `ThumbHash` 占位平滑过渡至 `ProgressivePixelReveal` 渐进像素揭示着色器（Android API 33+ AGSL 着色器 / API 26–32 兼容回退），彻底消除大图加载闪烁与尺寸跳动。
- **双存储后端、ClamAV 病毒扫描与暂存回收**：支持本地文件系统（授权后固定文件描述符 `fd`，拒绝符号链接与非普通文件防目录逃逸）与**阿里云 OSS**（V4 签名与分片续传）；生产资源模式下强制经过 **ClamAV** 真实引擎扫描（启动自检干净样本与 EICAR 样本，扫描异常绝不放行），并由独立租约 Worker 定期清理超时未完成的分片暂存对象。

### 6. 1v1 实时音视频通话（自托管 LiveKit SFU）
- **全二进制呼叫信令与权威状态机**：复用已认证 TLS 1.3 长连接承载 Protobuf `150..169` 通话帧（`CallCreate`、`CallIncoming`、`CallAccept`、`CallReject`、`CallCancel`、`CallHangup`、`CallEnded`、`CallDismissed`、音视频模式切换及重连 `CallSyncActive` 对账）。服务端 `CallControlService` 基于 PostgreSQL 维护呼叫权威生命周期：
  - **双端同时呼叫撞车（Glare）自动合并**：双方几乎同时向对方发起同类型呼叫时自动合并为同一通会话并直接签发入房凭据；
  - **同账号多端秒级消铃**：任一登录设备接听或拒接后，同账号其余响铃设备立即收到 `CallDismissed` 停止响铃；
  - **结构化通话记录落库**：通话结束自动向聊天时间线写入 `CallRecord` 消息，按主叫/被叫视角精准展示“已取消 / 对方已取消 / 已拒绝 / 对方未接听 / 通话时长 `mm:ss`”。
- **1080p Simulcast 高清画质与无 Webhook 自愈兜底**：三端默认开启最高 **1080p（`1920×1080 @ 30fps`，`~3 Mbps`）** Simulcast 自适应视频发布，并在通话界面顶栏实时显示当前视频分辨率档位角标（`1080p` / `720p` / `540p` / `360p`）。当部署环境未配置 LiveKit Webhook 时，服务端超时回收器在判定媒体连接超时前会主动调用 LiveKit `RoomService/ListParticipants` 核验房间真实在场人数，双方均已入房时自动推进至 `active` 通话态，杜绝误挂断。
- **平台原生呼叫体验对齐**：iOS 端集成 CallKit（App 处于前台活跃态时自动走应用内来电卡片，避免系统全屏呼叫栏抢占打断当前操作；国区自动降级应用内横幅），macOS 端提供桌面置顶来电面板与独立通话控制，Android 与 Flutter 端集成前台电话服务、蓝牙/扬声器路由与画中画/悬浮通话层。

### 7. Web 运维管理后台与三权分立合规中心
- **日常运维管理台（`IMAdminWeb` + `IMAdminServerApp`）**：管理员账号独立于普通 IM 用户（Argon2id PHC 文件装配、`__Host-` 严格同源 Cookie、30 分钟绝对会话期限、`viewer` 只读与 `operator` 操作员角色分离）：
  - **核心指标与实时监控**：24 小时消息量、通话接通率、活跃物理媒体存储去重容量、网关在线人数，以及每 15 秒刷新的 PostgreSQL / Policy Owner / Account / Gateway TLS 协议握手 / Actor 集群健康探针；
  - **用户、设备与封禁审计**：按 UUID / `@handle` / 昵称子串检索用户与设备，支持乐观版本校验的设备强制下线，支持 1 小时 / 1 天 / 7 天 / 30 天 / 永久封禁（自动撤销设备凭据并隐藏头像，后台每 15 秒扫描到期封禁并以 `admin:system.expiry` 自动解封），全部写操作先登记操作 ID 形成不可篡改审计日志。
- **三权分立合规调取与证据保全中心**（默认关闭，需独立反向代理密钥 `X-IM-Compliance-Gate` 与防重放个人 TOTP 动态码，详见 [`IMAdminWeb/COMPLIANCE.md`](IMAdminWeb/COMPLIANCE.md)）：
  - 严格分离调查员（`investigator`）、审批员（`approver`，仅审批无正文查看权，服务端强拒自批）与审计员（`auditor`），且与普通后台管理员完全隔离；
  - 支持最多 31 天时间窗受控检索，或勾选**“仅保全、不授予正文查看权”**按消息 UUID 锁定证据；保全通过数据库触发器与 `im.compliance_media_held(uuid)` 固定原件与历史修订，直到最后一份案件保全经审批解除前严禁任何清理任务物理删除。

---

## 系统架构与核心协议设计

### 1. 整体服务拓扑

```mermaid
flowchart TB
    subgraph Clients["多端客户端与管理端"]
        IOS["IMApp (iOS / iPadOS / macOS)<br/>SwiftUI · IMClientKit · GRDB"]
        AND["compose-im (Android API 26+)<br/>Jetpack Compose · :im-client"]
        FLT["flutter-im (iOS / Android)<br/>Flutter · 纯 Dart im_client_kit"]
        WEB["IMAdminWeb<br/>React 19 · TypeScript · Ant Design"]
    end

    subgraph Edge["接入面与实时媒体面"]
        ACC["IMAccountServerApp (Vapor 5)<br/>Argon2id · 设备断言 · 资源传输计划"]
        ADM["IMAdminServerApp (Vapor 5)<br/>运维治理 · 双人审批合规中心"]
        GW["IMServerApp Realtime Gateway<br/>SwiftNIO · TLS 1.3 · 18B Frame + Protobuf"]
        LK["自托管 LiveKit SFU<br/>WebRTC 1080p Simulcast · TURN"]
    end

    subgraph Core["分片业务核心与回环控制面"]
        RC["Sharded Room Core (IMActor*)<br/>房间 FIFO Turn · 跨房间合批 · 通话状态机 · 作者资料路由"]
        OP["IMOperatorServerApp (Loopback)<br/>持久任务审计重放 · 账号禁用 · 暂存与归档清理"]
    end

    subgraph Storage["权威持久化与外部存储安全"]
        PG[("PostgreSQL 16<br/>im-current-1 · CDC 逻辑复制 · 月度归档分区")]
        OBJ[("本地安全文件卷 / 阿里云 OSS")]
        AV["ClamAV 真实病毒扫描引擎"]
    end

    IOS & AND & FLT -->|"HTTPS (认证 / 资料 / 媒体授权)"| ACC
    IOS & AND & FLT <-->|"TLS 1.3 长连接 (默认 7443)"| GW
    IOS & AND & FLT <-->|"WebRTC SRTP 媒体流"| LK
    WEB -->|"同源 HTTPS (强制 IP 白名单)"| ADM

    ACC -->|"Caller-Only mTLS Actor RPC"| RC
    ADM -->|"Policy Mutation Actor RPC"| RC
    GW <-->|"签名双向流 / 分批回执"| RC
    RC <-->|"ListParticipants / Webhook"| LK

    ACC & ADM & GW & RC & OP --> PG
    ACC & OP --> OBJ
    ACC --> AV
```

### 2. TCP + TLS 1.3 二进制帧协议剖面

实时连接默认运行于 `TCP + TLS 1.3`（端口 `7443`），彻底摒弃 JSON 文本协议，采用 **18 字节定长网络大端序（Big-Endian）帧头 + Protobuf 二进制载荷**：

```text
 0                   1                   2                   3
 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6 7 8 9 0 1
+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
|         Magic (0x494D)        |  Version (1B) |   Flags (1B)  |  Bytes 0..3
+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
|         Command (2B)          |     Request ID (High 16b)     |  Bytes 4..7
+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
|                     Request ID (Mid 32b)                      |  Bytes 8..11
+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
|     Request ID (Low 16b)      |     Payload Length (High 16b) |  Bytes 12..15
+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
|    Payload Length (Low 16b)   |   Protobuf Envelope Bytes...  |  Bytes 16..18+N
+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+-+
```

| 字节偏移 | 字段 | 长度与类型 | 说明 |
| --- | --- | --- | --- |
| `0..1` | `magic` | `2 Bytes` (`UInt16`) | 固定魔数 `"IM"`（`0x494D`），前缀不匹配立即断开连接 |
| `2` | `version` | `1 Byte` (`UInt8`) | 线协议版本（仅首个 `ClientHello` 协商帧为 `0`，协商完成后固定为 `1`） |
| `3` | `flags` | `1 Byte` (`UInt8`) | 位掩码：`0x01` 表示载荷经 RFC 1950 `zlib` 压缩（≥1 KiB 且压缩有效时启用）；`0x02` 表示 `GroupEventPage` 请求 ID 绑定；未知标志位直接拒绝 |
| `4..5` | `command` | `2 Bytes` (`UInt16`) | 命令码（握手/认证/心跳为 `1..6`，业务帧与 `Envelope.body` 字段号严格 1:1 交叉校验） |
| `6..13` | `request_id` | `8 Bytes` (`UInt64`) | 客户端请求使用单调非零关联 ID；服务端主动推送帧固定为 `0` |
| `14..17` | `payload_len` | `4 Bytes` (`UInt32`) | 紧随其后的 Protobuf 载荷字节长度（常规帧上限 `64 KiB`，幂等发送帧 `127..129` 上限 `1 MiB + 4 KiB` = `1,052,672 B`） |

- **全二进制紧凑类型与防解压炸弹预算**：全协议所有 128 位 UUID 均编码为 **16 字节 RFC 4122 大端 `bytes`**，所有 SHA-256 摘要与操作指纹均编码为 **32 字节原始 `bytes`**，零内嵌 JSON。`IMCompression` 在压缩与解压双向强制执行输入上限、输出上限及 **64 倍最大膨胀比**，在帧解码层直接阻断压缩炸弹攻击。

### 3. 强幂等消息提交、跨房间合批与双轨同步链

```mermaid
sequenceDiagram
    autonumber
    participant C as 客户端 (SQLite Outbox)
    participant GW as TLS 1.3 Gateway
    participant RC as 分片 Room Core (FIFO Turn)
    participant PG as PostgreSQL 16 (权威存储)
    participant R as 接收端客户端

    C->>C: 持久化发送意图 (client_message_id + 截止时间 + SHA-256 指纹)
    C->>GW: MessageSendOperation (cmd 127)
    GW->>RC: 签名 Actor RPC (支持跨私聊房间合批)
    RC->>PG: 单事务提交：房间序号推进 + im.messages + im.message_send_completions
    PG-->>RC: COMMIT 确认
    RC-->>GW: 流式分批回执 (首条即回 / 4条或1ms合批)
    GW-->>C: MessageSendOperationResult (cmd 129)
    C->>C: 推进本地 Outbox 与同步投影

    par 在线低延迟直推快路径
        RC--)GW: Room Owner 签名事件 / CDC 投递推进
        GW--)R: GroupEventAvailable (附带连续 live_events) / SyncAvailable
        R->>R: 序号连续则零额外 RTT 直接落库；有缺口则转入游标补拉
    and 断线 / ACK 丢失恢复路径
        C->>GW: 重连后发送 MessageSendOperationRecover (QUERY / CLOSE_IF_ABSENT)
        GW->>PG: 查询 im.message_send_completions 唯一完成台账
        PG-->>C: 返回原受理序号，或原子写入显式关闭记录（绝不重复产消息）
        R->>GW: SyncPull (个人状态流) + GroupEventPull (公共房间日志流)
    end
```

- **分片单写者与跨房间合批吞吐优化**：每个 `room_shard_id` 在 PostgreSQL 主库上通过会话咨询锁（Advisory Lock）与 15 秒有界租约（每 5 秒续租）选出唯一活跃写者，支持连接闪断自愈与故障后 `epoch` 递增安全接管。空闲写连接可从同一分片一次合并最多 `32` 个就绪普通私聊房间在同一 PostgreSQL 事务内批量落盘，大幅摊薄 `fsync` 延迟。
- **台账自动分区归档**：`im.message_send_completions` 保存 14 天恢复时间窗内的完成事实；越过恢复窗且逻辑复制（`pgoutput` CDC）房间投递水位确认追平后，后台归档任务按月将其迁入范围分区表 `im.message_send_completions_archive` 并按保留策略自动卸载过期历史分区。

### 4. 分页个人快照重置与影子表原子切换

当新设备首次登录，或长期离线设备的 `user_sync_sequence` 低于服务端日志裁剪下限（Retained Floor）时：
1. 服务端返回 `ResetRequired`，客户端拉取 `SnapshotManifest`（绑定 `base_user_sync_sequence`、`page_count` 与 32 字节 `root_digest`）；
2. 客户端按 `(projection_kind, entity_key)` 严格递增顺序逐页拉取二进制 `SnapshotPage`（魔数 `"IMSP"`、`schemaVersion = 1`，单页上限 `60 KiB` / `500` 条），逐页校验页面 SHA-256 与链式滚动摘要（`IM-SNAPSHOT` 域），并写入本地 SQLite **影子表（Shadow Tables）**；
3. 若中途断网或进程被杀，重启后直接从已校验页断点续传，正式表与当前 UI 毫发无损；
4. 全部页面与最终 `root_digest` 核对无误后，客户端在单个本地 SQLite 事务内原子切换正式投影并发送 `SnapshotAck`。

---

## 客户端核心列表与交互引擎设计

针对 IM 客户端最容易出现卡顿与视觉跳动的三大高频场景——**万级会话列表实时重排**、**聊天消息列表双向分页/新消息插入**以及**键盘与扩展面板切换**，三端均摒弃了朴素的全量数组刷新或倒置列表方案，按各自平台渲染管线实现了专门的高帧率引擎：

### 1. 万级会话 120Hz 高刷会话列表架构

全端会话列表统一遵循 `(isPinned DESC, lastActivity DESC, roomID ASC)` 严格全序规则（`roomID` 唯一打破同毫秒平局，与 SQLite 复合索引严格一致），且数据库通知仅按变更的 `roomIDs` 做**增量读取与增量资料补全**：

- **Apple 原生端（`IMApp` + 独立零依赖包 `RankedSortedMap`）**（详见 [会话列表性能优化方案](docs/proposals/conversation-list-optimization-design.md)）：
  - **Arena 顺序统计树（Order-Statistic Treap）**：以连续内存 `ContiguousArray<Node>` + `Int32` 下标 + `freeList` 复用槽位替代指针树节点，消除单节点堆分配与 ARC 开销；从 SQLite 有序集加载时走**单调栈笛卡尔树 $O(n)$ 线性时间构建**，单条跃升、置顶、删除与按排名随机访问均为 $O(\log n)$（10 万会话规模下写操作较有序数组快 **5 ～ 7.7 倍**）。
  - **后台 Actor 重排 + 结构与行内容解耦 + 120Hz 帧合并提交**：所有 Treap 更新与有序 ID 物化均在后台 `ConversationListIndexActor` 完成，主线程仅做 $O(1)$ 不可变集合引用交换；外层 `ForEach` 仅观察 `[RoomID]` 结构数组，`ConversationRowNodeStore` 仅对当前视口可见的 ~20 行按需挂载单行 `@Observable ConversationRowNode`。配合 80–120Hz `CADisplayLink` 按帧合并提交与**滚动排序冻结（`isOrderFrozen`）**，下滑浏览期间屏幕外会话无论如何高频更新，外层列表结构重算次数均为 **`structRevs = 0`**。在 **iPhone 17 Pro Max 真机 100,000 会话 + 1,000 条/秒持续写入**压测下实测帧率稳定在 **119.1 ～ 119.5 FPS（P95 帧耗时 `8.3 ms`）**。
- **Flutter 客户端（`flutter-im`：`ConversationIndex`）**：
  - 针对 Dart 分代追踪 GC 实现了单对象节点版**顺序统计 Treap**，支持 $O(n)$ 笛卡尔树重建、$O(\log n + K)$ 视口区间切片，以及**单遍遍历原地更新判定 `replaceOrRemove`**——当会话摘要更新后新排序键仍严格位于其中序前驱与后继之间时，直接原地替换节点载荷并返回 `reordered = false`，避免无意义的树旋转与外层 Sliver 结构刷新。
- **Android Jetpack Compose 客户端（`compose-im`：`RoomSections`）**：
  - 基于 `kotlinx.collections.immutable.PersistentList` 在每次收件箱快照提交时单遍惰性派生 `visible`（主收件箱）、`archived`（归档箱）与总未读数（无归档会话时零额外集合分配直接共享引用），配合稳定 `room.toString()` key 与不可变状态判等将 `LazyColumn` 重组收敛至实际变更行。

### 2. 双向流式窗口与零跳动聊天消息列表架构

聊天时间线需要同时应对“打开即锚定最新消息”、“向上滚动加载更早历史”、“从搜索结果空降任意历史窗口后双向翻页”、“新消息到达时不打断历史阅读位置”以及“异步图片加载/编辑/撤回引起行高变化”：

- **Apple 原生端（`IMApp` / `IMAppMac`：`ChatTimelineScroll`）**：
  - **非翻转（Non-Inverted）原生集合容器 + 纯 SwiftUI 行复用**：iOS / iPadOS 采用非翻转 **`UICollectionView` + `UIHostingConfiguration`**，macOS 采用非翻转 **`NSTableView` + `NSHostingView`**，双平台共享同一套纯 SwiftUI 气泡行视图与 **5 分支结构化差量更新策略（`ChatTimelineStructuralUpdate`）**，保留系统原生滚动条方向、VoiceOver 焦点顺序与桌面滚轮物理惯性。
  - **滑动期前缀暂存（`ChatHistoryBuffer`）与几何锚点像素级补偿（`ChatReadingAnchor`）**：手指拖拽或惯性滑行期间到达的历史页先暂存于 `ChatHistoryBuffer`，绝不在滚动画帧中途插入打断手势；滚动静止瞬间，按仍可见消息行的实测坐标关系 `row.minY = anchor.y * (viewport.height - row.height)` 精确回填偏移——即使窗口头部插入历史页的同时裁剪了尾部远端消息，用户正在阅读的气泡依然纹丝不动。
- **Flutter 客户端（`flutter-im`：独立零业务耦合包 `im_chat_list`）**：
  - **对称中心锚点双 Sliver 视口（`BidirectionalChatListView` + 自定义渲染层 `ChatReadingRenderViewport` / `ChatReadingRenderSliver`）**：基于 `CustomScrollView(center: _centerKey, reverse: true)` 拆分正负向双 `ChatReadingSliver`，并记录最后一个已布局子节点的精确几何边缘，彻底消除行高估算误差。
  - **$O(1)$ 精确跳转与负轴无感生长**：调用 `ChatListController.jumpToItem(key, alignment: 0.3)` 时直接将目标搜索命中消息提升为 `center` Sliver 原点，无需测量前置消息即可 $O(1)$ 精准落位；上翻阅读历史时自动锁定 `readingAnchor`，新到达的实时消息沿负轴 Sliver 自然向下延展并累加未读新消息气泡（`unseenNewerCount`）；键盘弹出、窗口缩放或视口上方消息因编辑/撤回改变高度时，`ChatReadingRenderViewport` 在布局阶段直接修正偏移保持顶部可见消息静止；消息不足一屏时自动切换顶对齐（`alignShortListToTop`）而非悬空贴底。
- **Android Jetpack Compose 客户端（`compose-im`：`ChatTimeline` + `ChatRoom`）**：
  - **$O(N + M)$ 双游标时间线归并**：`chatTimeline()` 将倒序 `RoomMessage` 列表与权限/系统提示 `TimelineNotice` 列表按 `timelineSequence` 单遍线性归并为携带稳定 `key` 与 `contentType`（`message` / `removed` / `notice`）的密封 `ChatEntry` 列表，确保 `LazyColumn` 精确复用不同类型行的组合槽位。
  - **阅读位置锚定恢复（`ReadingPosition` / `SettledScroll`）**：在加载更早分页、消息撤回/编辑及横竖屏配置变更时锁定当前可见锚点消息 ID 与像素偏移；多图网格与单图在布局阶段即按协议携带的原始宽高比锁定容器尺寸，配合 `ThumbHash` 与 `ProgressivePixelReveal` 实现图片加载全程零布局跳动。

### 3. 三端统一聊天底槽与键盘无跳动状态机

iOS、Android Compose 与 Flutter 共享同一套聊天输入底槽高度几何公式（`dockHeight = max(imeHeight, trayHeight + safeBottom)`）与单向非重入切换状态机（详见 [`chat-dock-keyboard-sync.zh-CN.md`](docs/architecture/chat-dock-keyboard-sync.zh-CN.md)）：
- 从“软键盘”切往“表情/更多面板”时预先托底目标面板高度并在下一帧收起键盘，从“自定义面板”切回“软键盘”时保留面板托底直至系统 IME 实际覆盖后再释放，实现原生 `curve 7` / `WindowInsetsAnimation` 级别的零空隙、零弹跳丝滑过渡。

### 4. 桌面端与折叠屏原生适配

- **折叠屏与平板自适应**：iOS 端完整适配 iPad 四向旋转与 **iPhone Duo 折叠屏**开合双栏自适应布局；多图查看器支持共享元素缩放过渡与手势下拉归位。
- **纯原生 macOS 桌面体验（`IMAppMac`）**：采用原生 AppKit/SwiftUI 多栏分栏架构与磨砂顶部搜索栏，窗口退至后台或未聚焦时保持非阻塞 TLS 1.3 长连接常驻与桌面置顶来电悬浮面板。

---

## 仓库目录与模块职责

```text
ilMli/
├── Protocol/                     # 跨语言唯一协议真源 (realtime.proto · protocol_version.txt = 1)
├── IMCore/                       # Swift 核心领域原语、强类型 ID、幂等操作指纹与 SnapshotProjection 编解码
├── IMCompression/                # Swift RFC 1950 zlib 帧压缩与 64x 解压炸弹防护库
├── MessageSubstringSearch/       # Swift 本地 character-gram FTS5 子串全文搜索库
├── RankedSortedMap/              # Swift O(log N) 有序会话列表索引数据结构
├── IMClientKit/                  # Apple 客户端 SDK（Keychain、GRDB SQLite 同步引擎、Outbox、TLS/HTTP 传输、通话协调）
├── IMApp/                        # iOS / iPadOS (IMApp) 与原生 macOS (IMAppMac) 客户端 + APNs 推送富化扩展
├── IMServer/                     # Swift 6.4 / Vapor 5 服务端集群
│   ├── Sources/
│   │   ├── IMServerContracts/    # 领域服务契约（零传输层/数据库类型泄漏）
│   │   ├── IMServerApplication/  # 房间、资源、同步与 CallControlService 通话状态机编排
│   │   ├── IMServerInfrastructure/# PostgreSQL 存储、事务围栏、本地/阿里云 OSS、ClamAV、LiveKit 适配
│   │   ├── IMServerGateway/      # SwiftNIO TLS 1.3 长连接网关、18B 分帧、流量控制与实时推送
│   │   ├── IMServerHTTP/         # Vapor 5 账户、媒体资源、LiveKit Webhook 与管理后台 HTTPS 路由
│   │   ├── IMActor*/             # 分布式房间虚拟 Actor 运行时、签名 mTLS 集群通信与分片租约宿主
│   │   ├── IMServerApp/          # 实时网关 & 分片 Room Core 主进程入口
│   │   ├── IMAccountServerApp/   # 独立账户认证与设备凭据签发服务进程
│   │   ├── IMOperatorServerApp/  # 仅回环监听的持久任务审计重放与运维控制进程
│   │   └── IMAdminServerApp/     # 独立运维管理后台与三权分立合规调取服务进程
├── compose-im/                   # Android 原生客户端工程 (Kotlin 2.2 · Jetpack Compose · API 26+)
│   ├── im-protocol/              # Protobuf Lite 生成、18B 帧编解码与 Swift 跨语言帧向量对拍测试
│   ├── im-compression/           # Kotlin zlib 帧压缩模块
│   ├── im-network/               # Conscrypt / 平台 TLS 1.3 长连接、心跳与重连通道
│   ├── im-client/                # Android 核心 SDK（Keystore 凭据库、SQLite 同步投影、Outbox、媒体与通话信令）
│   ├── thumbhash/                # Kotlin ThumbHash 编解码与固定向量验证
│   ├── progressive-pixel-reveal/ # Compose 渐进像素揭示组件（API 33+ AGSL 着色器 + 低版本回退）
│   ├── message-substring-search/ # Android SQLite FTS5 本地子串搜索库
│   └── app/                      # Compose 主应用（含独立 :pdf 隔离渲染进程与 LiveKit 通话层）
├── flutter-im/                   # Flutter 跨平台工程 (Dart 3.14+ · iOS / Android)
│   ├── packages/                 # 9 个解耦包：im_protocol · im_core · im_compression · im_media_range ·
│   │                             # im_thumbhash · im_progressive_reveal · im_message_search · im_chat_list · im_client_kit
│   └── app/                      # Feature-First 应用层 (chat/ · contacts/ · settings/ · call/)
├── IMAdminWeb/                   # Web 运维与合规管理后台 (React 19 · TypeScript 7 · Vite 8 · Ant Design 6 · Playwright)
├── infra/                        # 基础设施与数据库权威定义
│   ├── sql/                      # schema.sql (im-current-1) · admin-schema.sql · compliance-*.sql · room-dispatch-cdc.sql
│   ├── observability/prometheus/ # 低基数 Prometheus 告警规则、抓取模板与 promtool 单元测试
│   ├── scripts/                  # 本地一键栈、逻辑恢复、物理备份 + WAL PITR 演练、分片配置生成与环境校验脚本
│   └── docs/                     # 20+ 篇 ADR 架构决策记录、十万大群容量合同、运维手册与开放风险登记表
├── deploy/livekit/               # 自托管 LiveKit SFU 测试与生产部署模板
├── scripts/                      # 跨语言 Protobuf 生成、Schema 契约同步、架构依赖边界检查与统一验证总入口
└── docs/                         # 系统架构全景图、多端配置注入指南、专题技术方案与 Linux 原生交叉编译指南
```

---

## 快速启动

### 环境要求

| 组件 | 推荐开发环境 |
| --- | --- |
| **本地一键后端栈** | Docker + Docker Compose v2（容器内自带 PostgreSQL 16、Nginx 与 Swift 6.4.2 运行环境） |
| **服务端原生编译** | Swift `6.4.2` + PostgreSQL 16 `libpq` + `pkg-config` + `protobuf-compiler` |
| **Apple 客户端 (`IMApp` / `IMAppMac`)** | macOS + Xcode `27.2`（Swift `6.4.2`，目标系统 iOS `18.0+` / macOS `15.0+`） |
| **Android 客户端 (`compose-im`)** | JDK `17` + Android SDK `API 36`（支持 `minSdk 26`） |
| **Flutter 客户端 (`flutter-im`)** | Flutter Stable（Dart `^3.14.0`）+ 本机 SQLite 动态库（供 Dart FFI 单测使用） |
| **Web 管理后台 (`IMAdminWeb`)** | Node.js `22+` / `24` + npm |

---

### 第一步：一键启动本地服务端栈

```bash
# 1. 自动生成本机隔离密钥 (infra/.env.local) 与开发根证书，启动 PostgreSQL 16 + Room Core + Gateway + Account + Operator + Nginx
bash infra/scripts/run_local_account_stack.sh

# 2. 执行端到端黑盒冒烟验证（双临时账号 HTTPS 注册签发 -> TLS 1.3 握手认证 -> 私聊发送 -> SyncPull 接收核对）
bash infra/scripts/verify_local_account_stack.sh
```

启动成功后仅在宿主机回环网卡暴露两个安全端口（数据库、内部 HTTP 与指标端口均隔离在容器网络内部）：
- **Account HTTPS 入口**：`https://localhost:8443`
- **Realtime Gateway (TLS 1.3)**：`localhost:7443`
- **本机开发 CA 根证书**：`infra/local-ca/root.crt`（iOS 模拟器或真机连接本地栈前，导入并开启完全信任即可）。

---

### 第二步：启动任意客户端

#### 1. iOS / iPadOS / macOS 原生客户端（`IMApp`）

```bash
cp IMApp/Config/Local.xcconfig.example IMApp/Config/Local.xcconfig
```

编辑 `IMApp/Config/Local.xcconfig`（注意 Xcode `.xcconfig` 会将 `//` 解析为注释，URL 中的双斜杠须写为 `/$()/`）：

```xcconfig
IM_ACCOUNT_BASE_URL = https:/$()/localhost:8443
IM_GATEWAY_HOST = localhost
IM_GATEWAY_PORT = 7443
DEVELOPMENT_TEAM = YOUR_APPLE_TEAM_ID
```

使用 Xcode 打开 `IMApp/IMApp.xcodeproj`，选择 **`IMApp`**（iPhone / iPad）或 **`IMAppMac`**（原生 macOS 桌面端）运行。

#### 2. Android Jetpack Compose 原生客户端（`compose-im`）

```bash
cp compose-im/local.properties.example compose-im/local.properties
```

在 `compose-im/local.properties` 中配置服务地址（Android 模拟器访问宿主机回环地址使用 `10.0.2.2`）：

```properties
IM_ACCOUNT_BASE_URL=https://10.0.2.2:8443
IM_GATEWAY_HOST=10.0.2.2
IM_GATEWAY_PORT=7443
```

构建或安装 Debug 客户端：

```bash
cd compose-im
./gradlew :app:assembleDebug
```

#### 3. Flutter 跨平台客户端（`flutter-im`）

```bash
cd flutter-im/app
cp config/env.example.json config/env.local.json
# 若在 iOS 真机运行，同步配置签名 Team ID：
cp ios/Flutter/Local.xcconfig.example ios/Flutter/Local.xcconfig

flutter pub get
flutter run --dart-define-from-file=config/env.local.json
```

> 本地连接自签证书开发栈时，可在 `config/env.local.json` 中设置 `"IM_ALLOW_SELF_SIGNED_TLS": true`（仅对当前配置的 IM 域名/主机生效，不会放行外部第三方域名；生产环境保持默认 `false`）。

---

### 第三步：体验管理后台与音视频通话（可选）

#### 一键启动本地 Web 管理后台演示环境

本机已安装 PostgreSQL 16、Swift 6.4 与 Node.js 时，可直接拉起含真实数据库事务、Policy Owner 与演示数据的回环管理台：

```bash
python3 scripts/run_admin_local.py start
# 浏览器访问 http://127.0.0.1:5173（管理员随机密码保存在 gitignored 的 infra/local-admin/credentials.json）

# 体验完毕后停止
python3 scripts/run_admin_local.py stop
```

> **生产安全铁律**：线上部署 `IMAdminWeb` 与 `IMAdminServerApp` 时，必须在反向代理恢复严格的来源 IP / VPN 白名单（合规接口 `/admin/api/compliance/` 另须独立网关密钥与 TOTP 动态码），详见 [`IMAdminWeb/README.md`](IMAdminWeb/README.md) 与 [`IMAdminWeb/COMPLIANCE.md`](IMAdminWeb/COMPLIANCE.md)。

#### 启用自托管 LiveKit 1v1 音视频通话

按照 [`deploy/livekit/README.md`](deploy/livekit/README.md) 启动 LiveKit SFU 容器，并在服务端环境中注入 `IM_LIVEKIT_PUBLIC_URL`、`IM_LIVEKIT_INTERNAL_URL`、`IM_LIVEKIT_API_KEY` 与 `IM_LIVEKIT_API_SECRET` 即可开启三端 1080p 实时音视频通话。

---

## 配置注入与安全基线

全仓遵循**零硬编码环境配置**原则：版本库中不包含任何真实服务器公网 IP、生产域名、私钥、API Secret 或开发者签名 Team ID。

| 端 / 服务 | 本地覆盖文件（全部已加入 `.gitignore`） | 命令行 / CI 覆盖方式 | Release 构建保护机制 |
| --- | --- | --- | --- |
| **Apple (`IMApp` / `IMAppMac`)** | `IMApp/Config/Local.xcconfig` | `xcodebuild IM_ACCOUNT_BASE_URL=...` | 构建期脚本 `validate_network_configuration.sh` 强制拦截 `localhost`、裸 IP、HTTP 与未解析占位符 |
| **Android (`compose-im`)** | `compose-im/local.properties` | `./gradlew -PIM_ACCOUNT_BASE_URL=...` | Release 默认无内置地址，未注入合法地址时登录按钮自动禁用 |
| **Flutter (`flutter-im`)** | `flutter-im/app/config/env.local.json`<br/>`flutter-im/app/ios/Flutter/Local.xcconfig` | `--dart-define-from-file=...` | 默认强制校验系统根证书（`IM_ALLOW_SELF_SIGNED_TLS=false`） |
| **服务端 (`IMServer` / `infra`)** | `infra/.env.local`（12 键严格校验）或部署环境变量 | 环境变量注入（参考 `IMServer/*.env.example`） | 启动前强制执行配置完整性与 `SchemaReadiness` 157 张关系表 + 65 项契约检查，缺失即拒绝绑定端口 |

完整字段说明参见 **[客户端与服务端配置注入说明](docs/configuration.md)**。

---

## 构建、测试与 CI 质量门禁

### 全栈本地统一验证

```bash
# 一键运行后端 + PostgreSQL 集成 + 协议/文档契约 + Apple 客户端总门禁
bash scripts/verify.sh
```

### 按模块独立验证速查

```bash
# 1. 架构依赖边界、Protobuf 生成物、Schema 契约与文档结构检查
python3 scripts/sync_schema_contract.py --check
python3 scripts/check_server_boundaries.py
python3 scripts/check_actor_serialization_boundaries.py
python3 -m unittest discover -s scripts -p 'test_*.py'
bash scripts/check_protobuf_generated.sh
bash scripts/check_actor_protobuf_generated.sh
bash scripts/check_schema_readiness_tables.sh
bash scripts/check_runtime_env_examples.sh
bash scripts/check_document_links.sh
bash scripts/check_document_structure.sh

# 2. Swift 核心包与客户端 SDK 测试
swift test --disable-automatic-resolution --package-path IMCore
bash scripts/run_clientkit_native_tests.sh --disable-automatic-resolution --no-parallel

# 3. 服务端编译、PostgreSQL 空库漂移演练与管理后台数据库集成测试
swift build --disable-automatic-resolution --build-tests --package-path IMServer
bash scripts/test_postgres_schema_bootstrap.sh
bash scripts/test_admin.sh

# 4. iOS 通用模拟器测试包构建 & macOS 原生客户端构建
bash IMApp/Scripts/verify_generic_simulator_build.sh
xcodebuild -project IMApp/IMApp.xcodeproj -scheme IMAppMac -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build

# 5. Android Jetpack Compose 协议跨语言向量对拍、编译与单元测试
(cd compose-im && ./gradlew :im-protocol:test :im-network:test :app:compileDebugKotlin :app:testDebugUnitTest)

# 6. Flutter 全部 7 个纯 Dart SDK 包测试与全工程静态分析
for pkg in im_protocol im_core im_compression im_media_range im_message_search im_thumbhash im_client_kit; do
  (cd "flutter-im/packages/$pkg" && flutter pub get && dart test)
done
(cd flutter-im/app && flutter pub get && flutter analyze --no-pub)

# 7. Web 管理后台 TypeScript 类型检查、生产打包与 Playwright 端到端测试
(cd IMAdminWeb && npm ci && npm run build && npm test)
```

### GitHub Actions 持续集成（[`.github/workflows/verify.yml`](.github/workflows/verify.yml)）

每次推送与 Pull Request 默认在 GitHub 官方托管 Linux Runner 上并行执行 5 大全栈门禁任务：
1. **`swift-and-postgres`**：Swift 6.4.2 容器内编译全部服务端可执行产物（Debug + Release），并在 3 个 PostgreSQL 16 服务实例（主库 / 次库 / 控制库，开启 `wal_level=logical`）上执行完整数据库、Room Core 权威租约、CDC 逻辑复制、媒体扫描与管理后台集成测试；
2. **`operational-config`**：运行全部 Python 策略单测、Schema 契约同步校验、环境变量示例完整性、文档链接/结构门禁、`promtool` Prometheus 告警规则单测及本地 Compose 环境隔离测试；
3. **`android-compose`**：编译 `:im-protocol`、`:im-network`、`:im-client` 与 `:app` 并运行全部单元测试（含 115 组 Swift ↔ Kotlin 二进制协议帧对拍向量）；
4. **`flutter-client`**：运行 7 个 Dart SDK 核心包的全部单元/回环集成测试（含 SQLite FFI 与单飞凭证刷新）以及 Widget 包与主应用的 `flutter analyze`；
5. **`admin-web`**：Node.js 24 环境下执行 `tsc --noEmit` 严格类型检查与 Vite 生产构建。

> 另有 5 个依赖 macOS / Xcode 27.2 的 Apple 原生构建与 UI 测试任务（`swift-clientkit`、`macos-build`、`ios-build-for-testing`、`ios-unit-tests`、`ios-ui-tests`），当配置了自托管 Runner 并将仓库变量 `ENABLE_XCODE_27_RUNNER` 设为 `true` 时自动激活。

---

## 可观测性、运维控制面与容灾演练

- **低基数 Prometheus 指标与容量告警**：服务端导出连接数、分片写入吞吐、跨房间合批直方图、同步与作者资料路由状态、数据库五类连接池压力及永久台账增长指标；[`infra/observability/prometheus/`](infra/observability/prometheus/im-alerts.yml) 提供完整的告警规则与 `promtool test rules` 回归用例（详见 [可观测性说明](infra/docs/10-operations/observability.md)）。
- **受控回环运维重放（`IMOperatorServerApp`）**：针对异常暂停的持久化后台任务或紧急单账号禁用，通过仅监听 `127.0.0.1` 的独立控制面进程原子写入重放审计证据并推进恢复（详见 [运维重放手册](infra/docs/10-operations/durable-work-operator-replay.md) 与 [账户禁用手册](infra/docs/10-operations/account-disable-runbook.md)）。
- **数据库逻辑恢复与物理 WAL 时间点恢复（PITR）**：仓库内置可重复执行的 [`test_postgres_logical_restore.sh`](infra/scripts/test_postgres_logical_restore.sh) 与 [`test_postgres_pitr.py`](infra/scripts/test_postgres_pitr.py) 演练脚本，自动在隔离集群上验证基础物理备份、WAL 归档回放、目标时间点前后事务边界一致性与恢复后继续写入能力。
- **多网关在线水平扩容**：支持在不中断既有 Room Core 写入代次与活跃连接的前提下，通过 [`prepare_room_actor_configuration.py --extend-from`](IMServer/README.md#增加接入-gateway) 签发新节点 mTLS 凭据并热加载网关白名单。

---

## 实现边界与文档导航

本项目严格区分**“仓库内代码已实现并通过本机/容器自动化验证”**与**“正式商业生产环境上线批准”**：正式公网投产仍需外部闭环目标云环境拓扑与密钥托管、正式商用 APNs / Android 厂商离线推送凭据、跨机房长稳态混合负载容量压测报告及合规归档审批。所有未闭环外部事项均透明登记于 **[当前实现与发布证据](infra/docs/implementation-status.md)** 与 **[开放风险登记表](infra/docs/10-operations/residual-risk-register.md)**。

| 专题分类 | 核心文档入口 |
| --- | --- |
| **总览与状态** | [文档总入口](docs/README.md) · [当前系统架构全景](docs/current-system-map.md) · [当前实现与发布证据](infra/docs/implementation-status.md) · [配置注入说明](docs/configuration.md) |
| **跨端架构与专题方案** | [会话列表 120Hz 性能优化方案](docs/proposals/conversation-list-optimization-design.md) · [三端聊天底槽与键盘联动架构](docs/architecture/chat-dock-keyboard-sync.zh-CN.md) · [Actor 与 Protobuf 序列化边界](docs/architecture/actor-protobuf-boundaries.zh-CN.md) · [Android 原生实施方案](docs/proposals/android-native-libraries.md) · [1v1 LiveKit 通话设计](docs/proposals/call-media-engine-design.md) · [阿里云 OSS 与 ClamAV 方案](docs/proposals/aliyun-oss-integration.md) · [独立收藏快照设计](docs/proposals/favorite-snapshots.md) |
| **服务端与基础设施运维** | [IMServer 部署与扩容指南](IMServer/README.md) · [基础设施与运维手册总入口](infra/docs/README.md) · [ADR 架构决策登记册](infra/docs/ADR-REGISTER.md) · [十万成员超大群容量合同](infra/docs/09-capacity/standard-100k.md) · [Mac 交叉编译 Linux Release 指南](docs/guides/native-linux-release.md) |
| **各客户端与后台子工程** | [Apple 客户端 (`IMApp`)](IMApp/README.md) · [Android 客户端 (`compose-im`)](compose-im/README.md) · [Flutter 客户端 (`flutter-im`)](flutter-im/app/README.md) · [Web 管理后台 (`IMAdminWeb`)](IMAdminWeb/README.md) · [合规中心运行手册](IMAdminWeb/COMPLIANCE.md) · [LiveKit SFU 部署](deploy/livekit/README.md) |

---

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。各第三方依赖库沿用其上游仓库声明的开源许可证。

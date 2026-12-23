# 账号变化流与离线通知架构边界

状态：已纳入当前仓库实现（生产 APNs 正式凭据联调仍属外部未闭环项，见 [开放风险登记表](../10-operations/residual-risk-register.md)）。

## 设计目标与不变量

- **单房间写入者权威**：房间唯一 Actor 继续独占消息接受、成员权限校验与 `room_sequence` 分配，不引入第二个房间写入者；接受确认意味着消息与分发意图均已通过 PostgreSQL 持久化提交。
- **离线通知责任独立于在线态**：账号在没有任何在线设备、未建立房间实时订阅时，仍会产生持久化的账号变化与可见通知待办；离线提醒采用 APNs `alert`（`priority 10` + `mutable-content: 1`），静默唤醒仅作为前台加速手段，不作为消息正确性前提。
- **千房间快速重连**：多房间账号在普通断线重连时直接恢复账号通道与本地持久化增量游标，无需全量重新订阅所有房间 Owner；仅当前正在打开查看的会话保留详情与输入状态按需订阅。
- **权限与租约围栏**：多设备并发、退群/重入、设备吊销、租约过期、跨分片重试与旧实例迟到响应均受版本与租约围栏约束，绝不越权扩大可见历史或丢失投递任务。

## 持久化与异步分发边界

1. **房间提交与 CDC 分发**：
   - 房间事务将事件 ID、消息 ID、房间序号、成员修订、发送者、提及集合及创建时间原子写入权威表；Room Core 从已提交事实推进后续分发。
   - 异步分发严格按 `joined_revision <= membership_revision < left_revision` 的历史成员区间枚举（包含发送者自身以同步其名下其他登录设备），通过稳定事件与账号身份键幂等去重。
   - 500 人以上超大群采用纯读扩散：普通消息不扇出写入逐成员 `user_sync_log`，在线设备走前台直推与批量水位收敛；显式 `@提及` 与 `@所有人` 按历史受众生成定向提醒待办。
   - 房间非消息事件（编辑、撤回墓碑及群控制事件）同样通过 `room_events` 统一推进，日志裁剪严格保护仍在有效恢复窗口内的游标。

2. **账号日志与快照投影解耦**：
   - 账号追加仅按稳定的用户 UUID 顺序锁定 `user_sync_sequences`，在单次分片事务内批量核验幂等回执、分配连续 `user_sync_sequence`，并同步写入个人同步日志与 `account_notification_outbox`。
   - 快照投影消费者独立持有 `user_projection_checkpoints`，以 `user_projection_ready.revision` 作为短事务调度信号，不在快照折叠期间阻塞账号写入序号分配。

3. **客户端批量恢复与预编译语句复用**：
   - 客户端将 `room_head` 应用与个人同步游标放在同一 SQLite 事务内提交，并排入持久化房间补读队列（`room_head` 仅记录最高水位提示，不直接推进正文游标）。
   - 恢复引擎以有界房间批次并发重叠网络读取、在单事务内逐房间核验 generation / 成员资格 / Owner epoch 与序号连续性（任一校验异常整批回滚），并对高频固定 SQL 与触发器语句启用连接级预编译缓存（`cachedStatement`），降低千房间重连追平时的本地 SQLite 编译开销。

4. **推送投递语义**：
   - 持久化通知计划根据当前账号/设备吊销状态、会话免打扰偏好与已读水位动态裁定投递目标，不因单台桌面或平板设备在线而永久吞掉手机端提醒。
   - 离线通知载荷不含明文聊天正文，由客户端锁屏安全的 `NotificationServiceExtension` 凭设备绑定派生凭据拉取富化展示；APNs 投递采用至少一次重试语义，客户端按消息身份幂等去重呈现。

## 参考资料

- Apple 后台通知：https://developer.apple.com/documentation/usernotifications/pushing-background-updates-to-your-app
- Apple APNs 请求规范：https://developer.apple.com/documentation/usernotifications/sending-notification-requests-to-apns

# 基础设施与运维文档入口（`infra/`）

本目录维护服务端基础设施（PostgreSQL 权威 Schema、本机一键 Compose 栈、隔离测试容器与 Prometheus 监控规则）的架构决策（ADR）、容量基准与运维操作手册。本文档仅描述当前仓库实现与已验证边界，不构成生产发布或容量批准；全仓多端文档总导航见 [仓库文档总入口](../../docs/README.md)。

## 先读什么

| 目标 | 文档 |
| --- | --- |
| 了解全栈多端组件边界、消息同步与通话架构 | [当前系统架构](../../docs/current-system-map.md) |
| 判断全栈能力范围、验证证据等级与上线路线 | [当前实现与发布证据](implementation-status.md) |
| 查看仍需生产部署、真实凭据、容量或审批闭环的风险 | [开放风险登记表](10-operations/residual-risk-register.md) |
| 查找已接受或待批准的架构设计决定 | [设计决定登记册](ADR-REGISTER.md) |
| 构建 Vapor 5 服务与理解资源生命周期 | [Vapor 5 迁移说明](00-foundation/vapor5-migration.md) |
| 公共消息统一房间日志恢复决策 | [ADR-017](00-foundation/ADR-017-direct-room-event-log.md) |
| 设计单写者 Room Core 的房间写入、合批与反压 | [Single Writer 设计指导](09-capacity/room-core-single-writer-guide.md) · [Fan-in、合批与反压设计指导](09-capacity/room-core-fan-in-guide.md) |
| 使用 100k 成员配置或准备容量压测 | [十万成员容量合同](09-capacity/standard-100k.md) |
| 发布服务、回退配置或镜像、排查主机与数据库故障 | [部署与回滚手册](10-operations/single-node-performance-rollout-runbook.md) |
| 处理已暂停的持久化后台任务 | [运维重放手册](10-operations/durable-work-operator-replay.md) |
| 执行已批准的单账号禁用 | [账户禁用手册](10-operations/account-disable-runbook.md) |
| 查看监控指标、告警规则与容量保留观测 | [可观测性说明](10-operations/observability.md) |
| 配置静态用户分片与单库用户存储 | [用户分片与单库存储配置](10-operations/user-shard-migration-runbook.md) |
| 个人快照构建与恢复运维 | [个人快照运维手册](10-operations/personal-snapshot-runbook.md) |
| 核对私聊发送权限服务的启动与恢复 | [私聊发送策略缓存运维手册](10-operations/direct-send-policy-cache-runbook.md) |
| 用本地文件系统卷验证附件上传、扫描与下载 | [本地文件系统媒体测试](10-operations/local-filesystem-media-test.md) |
| 查看千会话真机私聊吞吐与本地 SQLite 追平验证记录 | [手机账号多会话压测记录](10-operations/phone-account-load-test.md) |

## 阅读约定

- **仓库内已实现**：源码中存在完整运行路径，并有相应层级的自动化测试或本机验证覆盖；不自动等同于生产高可用签收。
- **外部未闭环 / 待生产验证**：代码与协议边界已就位，但仍需目标云环境、正式推送/签名证书、CDN、长稳态压测或安全运维审批。
- **本地验证**：仅证明明确记录的本机容器、模拟器或单机回环测试环境，不直接外推为跨机房容灾或十万并发生产 SLO。

所有服务端配置、运行入口和本机隔离栈以 [服务端说明](../../IMServer/README.md)、[配置注入说明](../../docs/configuration.md) 与 `infra/` 下脚本为准；历史演进记录通过 Git 提交历史追溯，不在运行文档中追加时间线。

-- 连接业务数据库单独执行，CONCURRENTLY 不可放在事务或 psql --single-transaction 中。
-- 24 小时滑动窗口只需读时间索引。资源活跃行和设备已分别有部分索引及设备唯一索引。
CREATE INDEX CONCURRENTLY IF NOT EXISTS admin_messages_created_at_idx
    ON im.messages (created_at);
CREATE INDEX CONCURRENTLY IF NOT EXISTS admin_call_sessions_created_at_idx
    ON im.call_sessions (created_at) INCLUDE (connected_at);

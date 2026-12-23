-- 独立执行，不使用 --single-transaction。含撤回消息的房间分页，避免全库扫描。
CREATE INDEX CONCURRENTLY IF NOT EXISTS compliance_messages_room_seq_idx ON im.messages (room_id,room_sequence DESC);

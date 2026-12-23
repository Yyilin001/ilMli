-- 在同一控制库完成 compliance-schema.sql 后安装，启用前确认房间及媒体均在本库。
-- 不改变业务 schema 版本。停用入口时须保留本脚本的表、函数与触发器，直至所有案件释放。
BEGIN;
SET LOCAL lock_timeout = '5s';

CREATE TABLE IF NOT EXISTS im_compliance.legal_holds (
    id uuid PRIMARY KEY,
    case_id uuid NOT NULL REFERENCES im_compliance.cases(id),
    room_id uuid NOT NULL,
    message_id uuid NOT NULL,
    created_by text NOT NULL CHECK (created_by ~ '^admin:[a-z0-9._-]{3,64}$'),
    created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    released_by text CHECK (released_by ~ '^admin:[a-z0-9._-]{3,64}$'),
    released_at timestamptz,
    resource_count integer NOT NULL CHECK (resource_count >= 0),
    missing_count integer NOT NULL CHECK (missing_count BETWEEN 0 AND resource_count),
    UNIQUE (case_id, message_id),
    CHECK ((released_at IS NULL) = (released_by IS NULL))
);

-- 保全只固定业务表中的原文与原件，不另建明文消息库。释放后移除引用与摘要，保留操作事实。
CREATE TABLE IF NOT EXISTS im_compliance.held_messages (
    hold_id uuid PRIMARY KEY REFERENCES im_compliance.legal_holds(id),
    message_id uuid NOT NULL REFERENCES im.messages(message_id) ON DELETE RESTRICT,
    revision bigint NOT NULL,
    sent_at timestamptz NOT NULL,
    sender_id uuid NOT NULL,
    room_sequence bigint NOT NULL,
    withdrawn_at timestamptz,
    withdrawn_by uuid,
    reply_to uuid,
    forwarded_from uuid,
    forwarded_by uuid
);
CREATE INDEX IF NOT EXISTS held_messages_source_idx ON im_compliance.held_messages(message_id);

CREATE TABLE IF NOT EXISTS im_compliance.held_versions (
    hold_id uuid NOT NULL REFERENCES im_compliance.held_messages(hold_id) ON DELETE CASCADE,
    message_id uuid NOT NULL,
    revision bigint NOT NULL,
    content_sha256 bytea NOT NULL CHECK (octet_length(content_sha256) = 32),
    PRIMARY KEY (hold_id, revision)
);
CREATE INDEX IF NOT EXISTS held_versions_source_idx ON im_compliance.held_versions(message_id, revision);

CREATE TABLE IF NOT EXISTS im_compliance.held_resources (
    hold_id uuid NOT NULL REFERENCES im_compliance.held_messages(hold_id) ON DELETE CASCADE,
    media_id uuid NOT NULL,
    ordinal smallint NOT NULL,
    placement_id uuid REFERENCES im.resource_blob_placements(placement_id) ON DELETE RESTRICT,
    generation bigint,
    sha256 bytea,
    byte_count bigint,
    PRIMARY KEY (hold_id, media_id),
    CHECK ((placement_id IS NULL AND generation IS NULL AND sha256 IS NULL AND byte_count IS NULL)
        OR (placement_id IS NOT NULL AND generation IS NOT NULL AND sha256 IS NOT NULL AND
            octet_length(sha256) = 32 AND byte_count IS NOT NULL AND byte_count > 0))
);
CREATE INDEX IF NOT EXISTS held_resources_active_idx ON im_compliance.held_resources(media_id)
    WHERE placement_id IS NOT NULL;

CREATE OR REPLACE FUNCTION im_compliance.guard_hold() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog AS $$
BEGIN
    IF TG_TABLE_NAME = 'legal_holds' THEN
        IF TG_OP = 'UPDATE' AND OLD.released_at IS NULL AND NEW.released_at IS NOT NULL
            AND NEW.released_by <> OLD.created_by
            AND (to_jsonb(OLD) - 'released_at' - 'released_by') = (to_jsonb(NEW) - 'released_at' - 'released_by')
        THEN RETURN NEW; END IF;
    ELSIF TG_OP = 'DELETE' AND EXISTS (
        SELECT 1 FROM im_compliance.legal_holds WHERE id = OLD.hold_id AND released_at IS NOT NULL
    ) THEN RETURN OLD; END IF;
    RAISE EXCEPTION 'immutable preservation record';
END $$;

CREATE OR REPLACE FUNCTION im_compliance.release_pins() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog AS $$
BEGIN
    DELETE FROM im_compliance.held_messages WHERE hold_id = NEW.id;
    RETURN NEW;
END $$;
CREATE OR REPLACE TRIGGER compliance_legal_guard BEFORE UPDATE OR DELETE ON im_compliance.legal_holds
    FOR EACH ROW EXECUTE FUNCTION im_compliance.guard_hold();
CREATE OR REPLACE TRIGGER compliance_release AFTER UPDATE OF released_at ON im_compliance.legal_holds
    FOR EACH ROW EXECUTE FUNCTION im_compliance.release_pins();
CREATE OR REPLACE TRIGGER compliance_message_guard BEFORE UPDATE OR DELETE ON im_compliance.held_messages
    FOR EACH ROW EXECUTE FUNCTION im_compliance.guard_hold();
CREATE OR REPLACE TRIGGER compliance_version_guard BEFORE UPDATE OR DELETE ON im_compliance.held_versions
    FOR EACH ROW EXECUTE FUNCTION im_compliance.guard_hold();
CREATE OR REPLACE TRIGGER compliance_resource_guard BEFORE UPDATE OR DELETE ON im_compliance.held_resources
    FOR EACH ROW EXECUTE FUNCTION im_compliance.guard_hold();
-- TRUNCATE 不执行行级触发器，不能借由 CASCADE 绕开最后一份保全。
CREATE OR REPLACE TRIGGER compliance_legal_truncate BEFORE TRUNCATE ON im_compliance.legal_holds
    FOR EACH STATEMENT EXECUTE FUNCTION im_compliance.guard_record();
CREATE OR REPLACE TRIGGER compliance_message_truncate BEFORE TRUNCATE ON im_compliance.held_messages
    FOR EACH STATEMENT EXECUTE FUNCTION im_compliance.guard_record();
CREATE OR REPLACE TRIGGER compliance_version_truncate BEFORE TRUNCATE ON im_compliance.held_versions
    FOR EACH STATEMENT EXECUTE FUNCTION im_compliance.guard_record();
CREATE OR REPLACE TRIGGER compliance_resource_truncate BEFORE TRUNCATE ON im_compliance.held_resources
    FOR EACH STATEMENT EXECUTE FUNCTION im_compliance.guard_record();

-- 正常编辑、撤回仍写入业务版本表。仅校验已固定的旧版，并阻止后续清理该版。
CREATE OR REPLACE FUNCTION im_compliance.guard_source_revision() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $$
BEGIN
    IF TG_OP = 'TRUNCATE' THEN
        IF EXISTS (SELECT 1 FROM im_compliance.held_versions)
        THEN RAISE EXCEPTION 'preserved message revision'; END IF;
        RETURN NULL;
    ELSIF TG_TABLE_NAME = 'messages' THEN
        IF EXISTS (SELECT 1 FROM im_compliance.held_versions
                   WHERE message_id = OLD.message_id AND revision = OLD.content_revision)
           AND NOT EXISTS (SELECT 1 FROM im.message_content_versions
                   WHERE message_id = OLD.message_id AND message_revision = OLD.content_revision
                     AND text_body = OLD.text_body AND rich_entities = OLD.rich_entities)
        THEN RAISE EXCEPTION 'preserved message revision was not archived'; END IF;
    ELSIF EXISTS (SELECT 1 FROM im_compliance.held_versions
                  WHERE message_id = OLD.message_id AND revision = OLD.message_revision)
    THEN RAISE EXCEPTION 'preserved message revision'; END IF;
    IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
    RETURN NEW;
END $$;
CREATE OR REPLACE TRIGGER compliance_revision_archive AFTER UPDATE OF content_revision ON im.messages
    FOR EACH ROW WHEN (OLD.content_revision <> NEW.content_revision)
    EXECUTE FUNCTION im_compliance.guard_source_revision();
CREATE OR REPLACE TRIGGER compliance_revision_guard BEFORE UPDATE OR DELETE ON im.message_content_versions
    FOR EACH ROW EXECUTE FUNCTION im_compliance.guard_source_revision();
CREATE OR REPLACE TRIGGER compliance_revision_truncate BEFORE TRUNCATE ON im.message_content_versions
    FOR EACH STATEMENT EXECUTE FUNCTION im_compliance.guard_source_revision();

-- 网关清理任务只需要获知特定媒体是否被固定，无需授予访问案件的权限。
CREATE OR REPLACE FUNCTION im.compliance_media_held(target uuid) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog AS $$
    SELECT EXISTS (SELECT 1 FROM im_compliance.held_resources
                   WHERE media_id = target AND placement_id IS NOT NULL)
$$;

-- 物理删除必须先提交 expired。即使旧版清理任务或直接清理路径未预筛，也必须在删对象前中止事务。
CREATE OR REPLACE FUNCTION im_compliance.guard_original() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $$
BEGIN
    IF im.compliance_media_held(OLD.media_id) THEN RAISE EXCEPTION 'preserved media'; END IF;
    IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
    RETURN NEW;
END $$;
CREATE OR REPLACE TRIGGER compliance_media_guard BEFORE UPDATE OF state ON im.media_objects
    FOR EACH ROW WHEN (NEW.state = 'expired') EXECUTE FUNCTION im_compliance.guard_original();
CREATE OR REPLACE TRIGGER compliance_media_delete_guard BEFORE DELETE ON im.media_objects
    FOR EACH ROW EXECUTE FUNCTION im_compliance.guard_original();
CREATE OR REPLACE TRIGGER compliance_placement_guard BEFORE UPDATE OR DELETE ON im.resource_blob_placements
    FOR EACH ROW EXECUTE FUNCTION im_compliance.guard_original();
CREATE OR REPLACE TRIGGER compliance_catalog_guard
    BEFORE UPDATE OF generation, storage_purged_at, home_id, home_kind, usage_kind OR DELETE ON im.resource_catalog
    FOR EACH ROW EXECUTE FUNCTION im_compliance.guard_original();
COMMIT;

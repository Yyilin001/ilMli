-- 独立管理数据，不改变 IM 协议或 im schema 版本。仅显式安装一次。
BEGIN;
CREATE SCHEMA im_admin;
CREATE TABLE im_admin.schema_version (version integer PRIMARY KEY CHECK (version = 1));
INSERT INTO im_admin.schema_version VALUES (1);
CREATE TABLE im_admin.sessions (
    digest text PRIMARY KEY CHECK (digest ~ '^[a-f0-9]{64}$'),
    username text NOT NULL,
    credential_version text NOT NULL CHECK (credential_version ~ '^[a-f0-9]{64}$'),
    expires_at timestamptz NOT NULL
);
CREATE INDEX admin_sessions_expiry ON im_admin.sessions(expires_at);
CREATE TABLE im_admin.login_budgets (
    bucket text PRIMARY KEY,
    window_started_at timestamptz NOT NULL,
    attempts integer NOT NULL CHECK (attempts > 0)
);
CREATE TABLE im_admin.audit (
    sequence bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    operation_id uuid NOT NULL UNIQUE,
    principal text CHECK (principal ~ '^admin:[a-z0-9._-]{3,64}$'),
    action text NOT NULL CHECK (action IN ('login','logout','users_search','user_view','devices_search','account_disable','account_restore','device_revoke')),
    target_user_id uuid,
    reason text CHECK (reason IN ('user_requested','credential_compromise','policy_enforcement')),
    outcome text NOT NULL CHECK (outcome IN ('succeeded','rejected','forbidden','pending','disabled','already_disabled','restored','stale','revoked','already_revoked')),
    duration_seconds integer CHECK (duration_seconds BETWEEN 60 AND 31536000),
    disable_operation_id uuid,
    device_id uuid,
    session_version text CHECK (octet_length(session_version) BETWEEN 1 AND 128),
    occurred_at timestamptz NOT NULL,
    completed_at timestamptz,
    CONSTRAINT audit_intent_shape CHECK (
        (duration_seconds IS NULL OR action = 'account_disable')
        AND (disable_operation_id IS NULL OR action = 'account_restore')
        AND ((device_id IS NULL AND session_version IS NULL) OR
             (device_id IS NOT NULL AND session_version IS NOT NULL AND action = 'device_revoke'))
        AND (outcome <> 'pending' OR (
            target_user_id IS NOT NULL AND principal IS NOT NULL AND
            ((action = 'account_disable' AND reason IS NOT NULL)
             OR (action = 'account_restore' AND disable_operation_id IS NOT NULL)
             OR (action = 'device_revoke' AND device_id IS NOT NULL))
        ))
    ),
    CHECK ((outcome = 'pending') = (completed_at IS NULL)),
    CHECK (reason IS NULL OR (action = 'account_disable' AND target_user_id IS NOT NULL AND principal IS NOT NULL))
);
CREATE INDEX admin_audit_target ON im_admin.audit(target_user_id, sequence DESC);
CREATE INDEX admin_audit_principal ON im_admin.audit(principal, sequence DESC);
CREATE INDEX admin_audit_action ON im_admin.audit(action, outcome, sequence DESC);
CREATE INDEX admin_audit_time ON im_admin.audit(occurred_at DESC);
-- 待确认操作只可收敛一次，不可改写主体、目标、操作参数或已完成的记录。
CREATE OR REPLACE FUNCTION im_admin.protect_audit() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN RAISE EXCEPTION 'admin audit is append only'; END IF;
    IF OLD.outcome <> 'pending' OR NEW.completed_at IS NULL
       OR NOT ((OLD.action = 'account_disable' AND NEW.outcome IN ('disabled','already_disabled'))
            OR (OLD.action = 'account_restore' AND NEW.outcome IN ('restored','stale'))
            OR (OLD.action = 'device_revoke' AND NEW.outcome IN ('revoked','already_revoked','stale')))
       OR (to_jsonb(NEW) - 'outcome' - 'completed_at')
          IS DISTINCT FROM (to_jsonb(OLD) - 'outcome' - 'completed_at')
    THEN RAISE EXCEPTION 'immutable admin audit identity or result'; END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER protect_admin_audit BEFORE UPDATE OR DELETE ON im_admin.audit FOR EACH ROW EXECUTE FUNCTION im_admin.protect_audit();
COMMIT;

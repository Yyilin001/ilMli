-- 安装在管理服务的控制库。按需启用，先执行 admin-schema.sql。
BEGIN;
SET LOCAL lock_timeout = '5s';
DO $$ BEGIN
    IF (SELECT array_agg(version) FROM im_admin.schema_version) IS DISTINCT FROM ARRAY[1] THEN
        RAISE EXCEPTION 'requires im_admin schema';
    END IF;
END $$;
CREATE SCHEMA IF NOT EXISTS im_compliance;
REVOKE ALL ON SCHEMA im_compliance FROM PUBLIC;
CREATE TABLE IF NOT EXISTS im_compliance.schema_version (version integer PRIMARY KEY CHECK (version = 1));
INSERT INTO im_compliance.schema_version VALUES (1) ON CONFLICT DO NOTHING;

CREATE TABLE IF NOT EXISTS im_compliance.cases (
    id uuid PRIMARY KEY,
    sequence bigint GENERATED ALWAYS AS IDENTITY UNIQUE,
    reference text NOT NULL CHECK (length(reference) BETWEEN 3 AND 80),
    basis text NOT NULL CHECK (length(basis) BETWEEN 10 AND 500),
    applicant text NOT NULL CHECK (applicant ~ '^admin:[a-z0-9._-]{3,64}$'),
    created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    room_id uuid NOT NULL,
    first_user_id uuid,
    second_user_id uuid,
    CHECK ((first_user_id IS NULL AND second_user_id IS NULL) OR
           (first_user_id IS NOT NULL AND second_user_id IS NOT NULL AND first_user_id <> second_user_id)),
    sender_id uuid,
    from_at timestamptz NOT NULL,
    to_at timestamptz NOT NULL,
    allow_withdrawn boolean NOT NULL DEFAULT false,
    allow_history boolean NOT NULL DEFAULT false,
    allow_hold boolean NOT NULL DEFAULT false,
    hold_only boolean NOT NULL DEFAULT false CHECK (NOT hold_only OR allow_hold),
    status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected','closed')),
    reviewer text CHECK (reviewer ~ '^admin:[a-z0-9._-]{3,64}$' AND reviewer <> applicant),
    note text CHECK (length(note) BETWEEN 3 AND 300),
    expires_at timestamptz,
    CHECK (from_at < to_at AND to_at <= created_at AND to_at - from_at <= interval '744 hours'),
    CHECK (NOT allow_hold OR (allow_withdrawn AND allow_history)),
    CHECK ((status = 'pending' AND reviewer IS NULL AND note IS NULL AND expires_at IS NULL)
         OR (status <> 'pending' AND reviewer IS NOT NULL AND note IS NOT NULL
             AND (status IN ('approved','closed')) = (expires_at IS NOT NULL)))
);
CREATE INDEX IF NOT EXISTS compliance_cases_applicant_idx ON im_compliance.cases(applicant, sequence DESC);
CREATE TABLE IF NOT EXISTS im_compliance.audit (
    sequence bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    case_id uuid,
    principal text NOT NULL CHECK (principal ~ '^admin:[a-z0-9._-]{3,64}$'),
    action text NOT NULL CHECK (action IN ('cases','submit','approve','reject','close','messages','holds','hold','release','audit')),
    outcome text NOT NULL CHECK (outcome IN ('succeeded','denied')),
    occurred_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    result_count integer CHECK (result_count >= 0),
    message_id uuid,
    note text CHECK (length(note) <= 300),
    operation_id uuid,
    request_digest text CHECK (request_digest ~ '^[0-9a-f]{64}$'),
    CHECK ((operation_id IS NULL) = (request_digest IS NULL))
);
CREATE UNIQUE INDEX IF NOT EXISTS compliance_operation_idx ON im_compliance.audit(operation_id) WHERE operation_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS compliance_case_audit_idx ON im_compliance.audit(case_id, sequence DESC);
CREATE TABLE IF NOT EXISTS im_compliance.otp_steps (
    username text PRIMARY KEY,
    last_step bigint NOT NULL CHECK (last_step >= 0)
);
CREATE TABLE IF NOT EXISTS im_compliance.query_limits (
    principal text PRIMARY KEY,
    window_start timestamptz NOT NULL,
    attempts integer NOT NULL CHECK (attempts > 0)
);

CREATE OR REPLACE FUNCTION im_compliance.guard_record() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF TG_TABLE_NAME = 'cases' AND TG_OP = 'UPDATE' THEN
        IF (to_jsonb(NEW) - 'status' - 'reviewer' - 'note' - 'expires_at') =
           (to_jsonb(OLD) - 'status' - 'reviewer' - 'note' - 'expires_at')
           AND ((OLD.status = 'pending' AND NEW.status IN ('approved','rejected'))
             OR (OLD.status = 'approved' AND NEW.status = 'closed' AND NEW.expires_at = OLD.expires_at))
        THEN RETURN NEW; END IF;
    END IF;
    RAISE EXCEPTION 'immutable compliance record';
END;
$$;
DROP TRIGGER IF EXISTS compliance_case_guard ON im_compliance.cases;
CREATE TRIGGER compliance_case_guard BEFORE UPDATE OR DELETE ON im_compliance.cases
    FOR EACH ROW EXECUTE FUNCTION im_compliance.guard_record();
DROP TRIGGER IF EXISTS compliance_audit_guard ON im_compliance.audit;
CREATE TRIGGER compliance_audit_guard BEFORE UPDATE OR DELETE ON im_compliance.audit
    FOR EACH ROW EXECUTE FUNCTION im_compliance.guard_record();
DROP TRIGGER IF EXISTS compliance_audit_truncate_guard ON im_compliance.audit;
CREATE TRIGGER compliance_audit_truncate_guard BEFORE TRUNCATE ON im_compliance.audit
    FOR EACH STATEMENT EXECUTE FUNCTION im_compliance.guard_record();
COMMIT;

import { createContext, useContext, useEffect, useRef, useState, type ReactNode } from "react";
import { Alert, App, Button, Input, Modal, Select, Space, Typography } from "antd";
import { api, ApiError, errorMessage, type Audit, type Identity, type Reason } from "./api";
import {
  actionLabels,
  durations,
  durationLabel,
  outcomeLabels,
  pendingKey,
  readPending,
  reasonLabels,
  receiptMatches,
  recoverOperation,
  submitOperation,
  type Pending,
  type Request,
} from "./operations";
import { navigate } from "./routes";
import { CopyID } from "./shared";

type Target = { userID: string; publicHandle: string; displayName: string } & (
  | { action: "account_disable" }
  | { action: "account_restore"; disableOperationID: string }
  | { action: "device_revoke"; deviceID: string; sessionVersion: string }
);

const OperationContext = createContext<{
  operator: boolean;
  blocked: boolean;
  principal: string;
  revision: number;
  confirm: (target: Target) => void;
  resume: (row: Audit) => void;
} | null>(null);

export function useOperations() {
  const current = useContext(OperationContext);
  if (!current) throw new Error("管理操作缺少会话上下文");
  return current;
}

function Confirmation({
  target,
  onClose,
  onConfirm,
}: {
  target: Target;
  onClose: () => void;
  onConfirm: (intent: Request & { userID: string }) => void;
}) {
  const [reason, setReason] = useState<Reason>("policy_enforcement");
  const [duration, setDuration] = useState(86400);
  const [handle, setHandle] = useState("");
  const { action, publicHandle, userID } = target;
  const disabling = action === "account_disable";
  const restoring = action === "account_restore";
  const actionName = disabling ? "禁用" : restoring ? "解封" : "下线";
  const summary = disabling
    ? (duration === 0
        ? "永久封禁账户，直至管理员手动解封。"
        : "封禁期间该账户无法登录，到期后自动解封。") +
      "所有设备的登录凭据将被撤销。当前头像将被清除，解封后需重新设置。"
    : restoring
      ? "允许该账户重新登录。被撤销的设备凭据不会恢复，原有的资料可见性限制可能仍会保留。"
      : "将撤销这台设备的当前登录凭据。其他设备不受影响，该设备可重新登录。";
  function submit() {
    if (!publicHandle || handle !== publicHandle) return;
    switch (target.action) {
      case "account_disable":
        onConfirm({
          action: target.action,
          userID,
          reason,
          durationSeconds: duration || undefined,
        });
        break;
      case "account_restore":
        onConfirm({ action: target.action, userID, disableOperationID: target.disableOperationID });
        break;
      case "device_revoke":
        onConfirm({
          action: target.action,
          userID,
          deviceID: target.deviceID,
          sessionVersion: target.sessionVersion,
        });
        break;
    }
  }
  return (
    <Modal
      title={actionLabels[action]}
      open
      onCancel={onClose}
      onOk={submit}
      okText={"确认" + actionName}
      cancelText="取消"
      okButtonProps={{ danger: !restoring, disabled: !publicHandle || handle !== publicHandle }}
    >
      <Alert type={restoring ? "info" : "warning"} showIcon title={summary} />
      <div className="operation-info">
        <strong>{target.displayName}</strong> @{publicHandle}
        <div>
          {action === "device_revoke" ? "设备 ID" : "用户 ID"}{" "}
          <CopyID value={action === "device_revoke" ? target.deviceID : userID} />
        </div>
      </div>
      {disabling && (
        <>
          <label htmlFor="disable-reason">处理原因</label>
          <Select
            id="disable-reason"
            className="field"
            value={reason}
            onChange={setReason}
            options={Object.entries(reasonLabels).map(([value, label]) => ({ label, value }))}
          />
          <label htmlFor="disable-duration">封禁时长</label>
          <Select
            id="disable-duration"
            className="field"
            value={duration}
            onChange={setDuration}
            options={[
              ...Object.entries(durations).map(([seconds, label]) => ({
                label,
                value: Number(seconds),
              })),
              { value: 0, label: "永久" },
            ]}
          />
        </>
      )}
      <label htmlFor="confirm-handle">输入公开账号「{publicHandle}」确认</label>
      <Input
        id="confirm-handle"
        value={handle}
        onChange={(event) => setHandle(event.target.value)}
        autoComplete="off"
        className="field"
      />
    </Modal>
  );
}

export function OperationCenter({
  identity,
  children,
}: {
  identity: Identity;
  children: ReactNode;
}) {
  const { message } = App.useApp();
  const operator = identity.role === "operator";
  const principal = "admin:" + identity.username;
  const key = pendingKey(principal);
  const [confirmedTarget, setTarget] = useState<Target>();
  const [pending, setPending] = useState(() => readPending(principal));
  const [operating, setOperating] = useState(false);
  const [error, setError] = useState("");
  const [revision, setRevision] = useState(0);
  const active = useRef<AbortController | null>(null);
  useEffect(() => () => active.current?.abort(), []);

  function finish(intent: Pending, result: Audit) {
    const current = readPending(principal);
    if (current?.operationID !== intent.operationID) {
      setPending(current);
      return;
    }
    if (!receiptMatches(intent, result)) {
      setError("返回的审计记录与原操作不符，请核对操作编号。");
      return;
    }
    if (result.outcome === "pending") {
      setError("操作结果尚未确认。重试将使用原操作编号。");
      return;
    }
    sessionStorage.removeItem(key);
    setPending(null);
    setError("");
    setRevision((value) => value + 1);
    const label = outcomeLabels[result.outcome];
    if (result.outcome === "stale")
      void message.warning("目标已发生变化，本次操作未执行。请检查最新状态。");
    else if (!label || ["forbidden", "rejected"].includes(result.outcome))
      void message.warning(label ?? "请在操作审计中核对结果");
    else void message.success(label);
  }

  async function run(intent: Pending, mode: "submit" | "check") {
    if (active.current || intent.principal !== principal || (!operator && mode === "submit"))
      return;
    const controller = new AbortController();
    active.current = controller;
    setOperating(true);
    setError("");
    try {
      const result =
        mode === "submit"
          ? await submitOperation(intent, controller.signal)
          : await api<Audit>("/audit/" + intent.operationID, undefined, controller.signal);
      if (!controller.signal.aborted) finish(intent, result);
    } catch (err) {
      if (controller.signal.aborted) return;
      if (mode === "check" && err instanceof ApiError && err.status === 404)
        setError("服务端尚未登记该操作。可重试原操作。");
      else setError(errorMessage(err));
    } finally {
      active.current = null;
      if (!controller.signal.aborted) setOperating(false);
    }
  }
  function remember(intent: Pending, submit: boolean) {
    if (pending || !operator || active.current || intent.principal !== principal) return;
    try {
      sessionStorage.setItem(key, JSON.stringify(intent));
    } catch {
      void message.error("浏览器无法保存操作编号，请允许此站点使用会话存储后重试。");
      return;
    }
    setError("");
    setPending(intent);
    setTarget(undefined);
    window.scrollTo(0, 0);
    if (submit) void run(intent, "submit");
  }
  function resume(row: Audit) {
    const intent = recoverOperation(row, principal);
    if (intent) remember(intent, false);
  }
  const blocked = !!pending || operating;
  return (
    <OperationContext.Provider
      value={{ operator, blocked, principal, revision, confirm: setTarget, resume }}
    >
      {pending && (
        <Alert
          showIcon
          type="warning"
          className="operation-alert"
          title={
            pending.action === "account_disable"
              ? "有一项禁用操作需要确认结果"
              : actionLabels[pending.action] + "操作等待确认"
          }
          description={
            <>
              <div className="mono">{pending.operationID}</div>
              <Typography.Text>目标用户 {pending.userID}</Typography.Text>
              {pending.action === "device_revoke" && <div>设备 {pending.deviceID}</div>}
              {pending.action === "account_disable" && (
                <div>封禁时长 {durationLabel(pending.durationSeconds)}</div>
              )}
              {error && <p role="alert">{error}</p>}
              <div className="operation-buttons">
                <Space wrap>
                  <Button
                    aria-label="查询结果"
                    loading={operating}
                    disabled={operating}
                    onClick={() => void run(pending, "check")}
                  >
                    查询结果
                  </Button>
                  {operator && (
                    <Button
                      aria-label="重试原操作"
                      loading={operating}
                      disabled={operating}
                      onClick={() => void run(pending, "submit")}
                    >
                      重试原操作
                    </Button>
                  )}
                  <Button onClick={() => navigate("audit", { userID: pending.userID })}>
                    查看审计
                  </Button>
                </Space>
              </div>
            </>
          }
        />
      )}
      {children}
      {operator && confirmedTarget && (
        <Confirmation
          target={confirmedTarget}
          onClose={() => setTarget(undefined)}
          onConfirm={(intent) =>
            remember({ ...intent, operationID: crypto.randomUUID(), principal }, true)
          }
        />
      )}
    </OperationContext.Provider>
  );
}

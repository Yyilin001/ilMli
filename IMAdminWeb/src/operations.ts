import { api, type Audit, type Reason } from "./api";
import { uuidPattern } from "./shared";

export const durations = {
  3600: "1 小时",
  86400: "1 天",
  604800: "7 天",
  2592000: "30 天",
};
export function durationLabel(value?: number) {
  if (value === undefined) return "永久";
  return durations[value as keyof typeof durations] ?? value + " 秒";
}
export const reasonLabels: Record<Reason, string> = {
  user_requested: "用户本人请求",
  credential_compromise: "凭据疑似泄漏",
  policy_enforcement: "违反平台规则",
};
export const actionLabels: Record<string, string> = {
  login: "管理员登录",
  logout: "管理员退出",
  users_search: "用户查询",
  user_view: "查看用户",
  devices_search: "设备查询",
  account_disable: "禁用账户",
  account_restore: "解封账户",
  device_revoke: "强制下线",
};
export const outcomeLabels: Record<string, string> = {
  succeeded: "已完成",
  rejected: "登录被拒绝",
  forbidden: "无操作权限",
  pending: "结果待确认",
  disabled: "已禁用",
  already_disabled: "此前已禁用",
  restored: "已解封",
  revoked: "已下线",
  already_revoked: "此前已下线",
  stale: "目标已变化",
};

export type Request =
  | { action: "account_disable"; reason: Reason; durationSeconds?: number }
  | { action: "account_restore"; disableOperationID: string }
  | { action: "device_revoke"; deviceID: string; sessionVersion: string };

export type Pending = Request & {
  operationID: string;
  userID: string;
  principal: string;
};

export const pendingKey = (principal: string) => "im-admin-pending-disable:" + principal;

export function readPending(principal: string): Pending | null {
  try {
    const stored = JSON.parse(sessionStorage.getItem(pendingKey(principal)) ?? "null");
    if (!stored || stored.principal !== principal) return null;
    return recoverOperation(
      {
        ...stored,
        action: stored.action ?? "account_disable",
        targetUserID: stored.userID,
        outcome: "pending",
      },
      principal,
    );
  } catch {
    return null;
  }
}

// 从审计记录或本地保存的意图恢复，参数不完整时绝不降级成另一种操作。
export function recoverOperation(row: Audit, principal: string): Pending | null {
  const {
    targetUserID: userID,
    operationID,
    action,
    deviceID,
    sessionVersion,
    reason,
    durationSeconds,
    disableOperationID,
  } = row;
  if (
    row.principal !== principal ||
    row.outcome !== "pending" ||
    typeof userID !== "string" ||
    typeof operationID !== "string" ||
    !uuidPattern.test(userID) ||
    !uuidPattern.test(operationID)
  )
    return null;
  const base = { operationID, userID, principal };
  if (
    action === "account_disable" &&
    typeof reason === "string" &&
    Object.hasOwn(reasonLabels, reason) &&
    (durationSeconds === undefined ||
      (typeof durationSeconds === "number" &&
        Number.isSafeInteger(durationSeconds) &&
        durationSeconds >= 60 &&
        durationSeconds <= 31536000))
  ) {
    return { ...base, action, reason, durationSeconds };
  }
  if (
    action === "account_restore" &&
    typeof disableOperationID === "string" &&
    uuidPattern.test(disableOperationID)
  )
    return { ...base, action, disableOperationID };
  if (
    action === "device_revoke" &&
    typeof deviceID === "string" &&
    uuidPattern.test(deviceID) &&
    typeof sessionVersion === "string" &&
    /^[0-9a-f]{16}$/.test(sessionVersion)
  ) {
    return { ...base, action, deviceID, sessionVersion };
  }
  return null;
}

export function submitOperation(intent: Pending, signal: AbortSignal) {
  const userPath = "/users/" + intent.userID;
  const { operationID } = intent;
  switch (intent.action) {
    case "account_disable":
      return api<Audit>(
        userPath + "/disable",
        { operationID, reason: intent.reason, durationSeconds: intent.durationSeconds },
        signal,
      );
    case "account_restore":
      return api<Audit>(
        userPath + "/restore",
        { operationID, disableOperationID: intent.disableOperationID },
        signal,
      );
    case "device_revoke":
      return api<Audit>(
        userPath + "/devices/" + intent.deviceID + "/revoke",
        { operationID, sessionVersion: intent.sessionVersion },
        signal,
      );
  }
}

export function receiptMatches(intent: Pending, row: Audit) {
  if (
    row.operationID?.toLowerCase() !== intent.operationID.toLowerCase() ||
    row.targetUserID?.toLowerCase() !== intent.userID.toLowerCase() ||
    row.principal !== intent.principal ||
    row.action !== intent.action
  )
    return false;
  switch (intent.action) {
    case "account_disable":
      return row.reason === intent.reason && row.durationSeconds === intent.durationSeconds;
    case "account_restore":
      return row.disableOperationID?.toLowerCase() === intent.disableOperationID.toLowerCase();
    case "device_revoke":
      return (
        row.deviceID?.toLowerCase() === intent.deviceID.toLowerCase() &&
        row.sessionVersion === intent.sessionVersion
      );
  }
}

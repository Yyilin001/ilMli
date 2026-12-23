export type Identity = {
  username: string;
  role: "viewer" | "operator" | "investigator" | "approver" | "auditor";
  expiresAt: string;
};
export type User = {
  userID: string;
  publicHandle: string;
  displayName: string;
  state: string;
  accountKind: string;
  createdAt: string;
  disabledAt?: string;
  disabledUntil?: string;
  disableOperationID?: string;
  disableReason?: Reason;
  activeDevices: number;
};
export type Overview = {
  sampledAt: string;
  registeredUsers: number;
  onlineUsers?: number;
  activeDevices: number;
  messageCount: number;
  resourceBytes: number;
  callAttempts: number;
  connectedCalls: number;
};
export type Device = {
  deviceID: string;
  userID: string;
  publicHandle: string;
  displayName: string;
  platform: string;
  clientVersion?: string;
  status: "active" | "revoked" | "expired";
  sessionVersion: string;
  createdAt: string;
  lastActiveAt: string;
  sessionExpiresAt: string;
  revokedAt?: string;
  online?: boolean;
};
export type DevicePage = { items: Device[]; next?: string };
export type Reason = "user_requested" | "credential_compromise" | "policy_enforcement";
export type Audit = {
  sequence: string;
  operationID: string;
  principal?: string;
  action: string;
  targetUserID?: string;
  reason?: Reason;
  deviceID?: string;
  sessionVersion?: string;
  durationSeconds?: number;
  disableOperationID?: string;
  outcome: string;
  occurredAt: string;
  completedAt?: string;
};
export class ApiError extends Error {
  constructor(
    public status: number,
    public code: string,
  ) {
    super(code);
  }
}
const messages: Record<string, string> = {
  unauthorized: "账号、密码或动态码不正确，请检查后重试。",
  forbidden: "当前账号没有执行此操作的权限。",
  invalid_input: "输入格式不正确，请检查后重试。",
  not_found: "未找到对应记录。",
  operation_conflict: "操作编号与既有记录冲突，请查看操作审计。",
  rate_limited: "登录尝试过于频繁，请在一分钟后重试。",
  unavailable: "管理服务暂时不可用，请稍后重试。",
};
export function errorMessage(error: unknown) {
  return error instanceof ApiError
    ? (messages[error.code] ?? "请求未完成，请稍后重试。")
    : "网络连接中断，请检查连接后重试。";
}
export async function api<T>(path: string, body?: unknown, signal?: AbortSignal): Promise<T> {
  const timeout = AbortSignal.timeout(20_000);
  const response = await fetch(`/admin/api${path}`, {
    method: body === undefined ? "GET" : "POST",
    credentials: "same-origin",
    redirect: "error",
    referrerPolicy: "strict-origin",
    cache: "no-store",
    headers: {
      "X-IM-Admin": "1",
      ...(body !== undefined ? { "Content-Type": "application/json" } : {}),
    },
    body: body === undefined ? undefined : JSON.stringify(body),
    signal: signal ? AbortSignal.any([signal, timeout]) : timeout,
  });
  if (!response.ok) {
    const data = await response.json().catch(() => ({ code: "unavailable" }));
    if (
      !signal?.aborted &&
      response.status === 401 &&
      path !== "/login" &&
      path !== "/compliance/login" &&
      path !== "/session"
    )
      window.dispatchEvent(new Event("admin-session-expired"));
    throw new ApiError(response.status, data.code ?? "unavailable");
  }
  return response.status === 204 ? (undefined as T) : response.json();
}

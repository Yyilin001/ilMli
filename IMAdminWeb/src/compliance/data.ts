import { useEffect, useRef, useState } from "react";
import { api, ApiError, errorMessage } from "../api";

export type Page<T> = { items: T[]; next?: string };
export type Ticket = {
  id: string;
  sequence: string;
  reference: string;
  basis: string;
  applicant: string;
  createdAt: string;
  status: "pending" | "approved" | "rejected" | "closed" | "expired";
  scope: {
    roomID: string;
    firstUserID?: string;
    secondUserID?: string;
    senderID?: string;
    from: string;
    to: string;
    allowWithdrawn: boolean;
    allowHistory: boolean;
    allowHold: boolean;
    holdOnly: boolean;
  };
  expiresAt?: string;
  reviewer?: string;
  note?: string;
};
export type Evidence = {
  id: string;
  messageID: string;
  createdAt: string;
  releasedAt?: string;
  resourceCount: number;
  missingCount: number;
};
export type Entry = {
  id: string;
  sequence: string;
  senderID: string;
  createdAt: string;
  text: string;
  revision: string;
  withdrawnAt?: string;
  attachmentCount: number;
  history: { revision: string; text: string; archivedAt: string }[];
  historyTruncated: boolean;
};
export type Log = {
  sequence: string;
  caseID?: string;
  principal: string;
  action: string;
  outcome: string;
  occurredAt: string;
  count?: number;
  messageID?: string;
  note?: string;
};
export type ReadAction = "cases" | "messages" | "holds" | "audit";
type WriteAction = "submit" | "decide" | "hold" | "release";

function failure(error: unknown) {
  if (error instanceof ApiError) {
    if (error.status === 409) return "工单或保全状态已变更，请先刷新并核对操作结果。";
    if (error.status === 429) return "操作过于频繁，请稍后再试。";
    if (error.status === 403) return "无权操作或授权已失效，请重新核对工单。";
  }
  return errorMessage(error);
}

export function request<T>(action: ReadAction | WriteAction, body: object, signal: AbortSignal) {
  return api<T>("/compliance/" + action, body, signal);
}

// 请求体只保存在当前组件内存内。查询条件改变时立即撤下旧结果，并中断在途请求。
export function useRead<T>(action: ReadAction, body: object | null) {
  const [revision, setRevision] = useState(0);
  const [state, setState] = useState<{ key: string; data?: T; error?: string }>();
  const payload = JSON.stringify(body);
  const key = action + ":" + revision + ":" + payload;
  const enabled = body !== null;
  useEffect(() => {
    setState(undefined);
    if (!enabled) return;
    const controller = new AbortController();
    request<T>(action, JSON.parse(payload), controller.signal).then(
      (data) => {
        if (!controller.signal.aborted) setState({ key, data });
      },
      (error) => {
        if (!controller.signal.aborted) setState({ key, error: failure(error) });
      },
    );
    return () => controller.abort();
  }, [key, action, payload, enabled]);
  const current = enabled && state?.key === key ? state : undefined;
  return {
    loading: enabled && !current,
    data: current?.data,
    error: current?.error,
    reload: () => setRevision((v) => v + 1),
  };
}

// 客户端不确定写入结果时，原参数和操作号一起重试，不在浏览器持久化调取信息。
export function useWrite<T>(action: WriteAction, onSuccess: (result: T) => void) {
  const [pending, setPending] = useState<object>();
  const [error, setError] = useState<string>();
  const [busy, setBusy] = useState(false);
  const controller = useRef<AbortController | null>(null);
  useEffect(() => () => controller.current?.abort(), []);
  async function submit(fields: object) {
    if (controller.current) return;
    const intent = pending ?? { ...fields, operationID: crypto.randomUUID() };
    const task = new AbortController();
    controller.current = task;
    setBusy(true);
    setError(undefined);
    try {
      const result = await request<T>(action, intent, task.signal);
      if (!task.signal.aborted) onSuccess(result);
    } catch (err) {
      if (task.signal.aborted) return;
      const uncertain = !(err instanceof ApiError) || err.status >= 500;
      setPending(uncertain ? intent : undefined);
      setError(
        uncertain ? "操作结果暂时无法确认。请重试原操作，或返回列表刷新核对。" : failure(err),
      );
    } finally {
      if (!task.signal.aborted) setBusy(false);
      controller.current = null;
    }
  }
  return { busy, error, retry: pending ? () => void submit(pending) : undefined, submit };
}

export function effectiveStatus(ticket: Ticket, now = Date.now()): Ticket["status"] {
  return ticket.status === "approved" && !(Date.parse(ticket.expiresAt ?? "") > now)
    ? "expired"
    : ticket.status;
}

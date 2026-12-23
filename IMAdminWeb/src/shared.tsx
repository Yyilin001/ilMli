import { useEffect, useState, type ReactNode } from "react";
import { ReloadOutlined } from "@ant-design/icons";
import { Alert, Button, Typography } from "antd";
import { api, errorMessage } from "./api";

export const uuidPattern = /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
export const date = (value?: string) =>
  value ? new Date(value).toLocaleString("zh-CN", { hour12: false }) : "—";

export function CopyID({ value }: { value: string }) {
  return (
    <Typography.Text copyable className="mono">
      {value}
    </Typography.Text>
  );
}

// 每次翻页或筛选都取消旧请求，避免旧响应（包括 401）污染新的页面或会话。
export function useQuery<T>(path: string, revision = 0) {
  const [refresh, setRefresh] = useState(0);
  const key = [path, revision, refresh].join(":");
  const [result, setResult] = useState<{ key: string; data?: T; error?: string }>();
  useEffect(() => {
    const controller = new AbortController();
    api<T>(path, undefined, controller.signal).then(
      (data) => {
        if (!controller.signal.aborted) setResult({ key, data });
      },
      (error) => {
        if (!controller.signal.aborted) setResult({ key, error: errorMessage(error) });
      },
    );
    return () => controller.abort();
  }, [key, path]);
  const loading = result?.key !== key;
  return {
    loading,
    data: loading ? undefined : result.data,
    error: loading ? undefined : result.error,
    reload: () => setRefresh((x) => x + 1),
  };
}

export function PageHeading({
  title,
  subtitle,
  reload,
  loading,
}: {
  title: string;
  subtitle: ReactNode;
  reload: () => void;
  loading: boolean;
}) {
  return (
    <div className="page-heading">
      <div>
        <Typography.Title level={2}>{title}</Typography.Title>
        <Typography.Text type="secondary">{subtitle}</Typography.Text>
      </div>
      <Button icon={<ReloadOutlined />} loading={loading} onClick={reload}>
        {title === "数据概览" ? "刷新数据" : "刷新列表"}
      </Button>
    </div>
  );
}

export function QueryError({ error, reload }: { error?: string; reload: () => void }) {
  return error ? (
    <Alert
      className="block-gap"
      type="error"
      showIcon
      title={error}
      action={<Button onClick={reload}>重试</Button>}
    />
  ) : null;
}

export const pageSize = 25;
export function usePaging() {
  const [pages, setPages] = useState<string[]>([]);
  return {
    cursor: pages.at(-1),
    reset: () => setPages([]),
    previous: () => setPages((xs) => xs.slice(0, -1)),
    page: pages.length + 1,
    forward: (cursor: string) => setPages((xs) => [...xs, cursor]),
  };
}

export function Pagination({
  paging,
  next,
  loading,
}: {
  paging: ReturnType<typeof usePaging>;
  next?: string;
  loading: boolean;
}) {
  return (
    <div className="pagination">
      <Button disabled={!paging.cursor || loading} onClick={paging.previous}>
        上一页
      </Button>
      <Typography.Text type="secondary">第 {paging.page} 页</Typography.Text>
      <Button disabled={!next || loading} onClick={() => next && paging.forward(next)}>
        下一页
      </Button>
    </div>
  );
}

import { useState } from "react";
import {
  Alert,
  Button,
  Card,
  Empty,
  Form,
  Input,
  Select,
  Space,
  Spin,
  Tag,
  Watermark,
  theme,
} from "antd";
import { ArrowLeftOutlined, FileProtectOutlined, SearchOutlined } from "@ant-design/icons";
import { date, Pagination, QueryError, usePaging } from "../shared";
import { uuidRule } from "./Forms";
import { useRead, type Ticket, type Entry, type Evidence, type Page } from "./data";

interface Criteria {
  keyword?: string;
  senderID?: string;
  status?: "active" | "edited" | "withdrawn";
  messageID?: string;
}

function History({ entry }: { entry: Entry }) {
  return (
    <details className="message-history">
      <summary>历史版本（{entry.history.length}）</summary>
      {entry.history.map((version) => (
        <div key={version.revision}>
          <span className="secondary">
            版本 {version.revision} · 存档于 {date(version.archivedAt)}
          </span>
          <p className="entry-text" dir="auto">
            {version.text || "（无文本）"}
          </p>
        </div>
      ))}
      {entry.historyTruncated && (
        <Alert type="warning" title="仅展示最近 20 个版本，仍有更早版本。" />
      )}
    </details>
  );
}

export function Messages({
  ticket,
  username,
  hold,
  records,
}: {
  ticket: Ticket;
  username: string;
  hold: (id: string) => void;
  records?: Evidence[];
}) {
  const { token } = theme.useToken();
  const { scope } = ticket;
  const [form] = Form.useForm<Criteria>();
  const [criteria, setCriteria] = useState<Criteria>();
  const [focus, setFocus] = useState<{ around: string } | { messageID: string }>();
  const paging = usePaging();
  const id = Form.useWatch("messageID", form);
  const payload = focus ?? (criteria ? { ...criteria, before: paging.cursor } : null);
  const results = useRead<Page<Entry>>("messages", payload && { caseID: ticket.id, ...payload });
  const entries =
    results.data?.items.filter(
      (entry) =>
        (scope.allowWithdrawn || !entry.withdrawnAt) &&
        (!scope.senderID || entry.senderID.toLowerCase() === scope.senderID.toLowerCase()),
    ) ?? [];
  const exact = payload && "messageID" in payload && !!payload.messageID;
  const around = focus && "around" in focus ? focus.around : undefined;
  function query(fields: Criteria) {
    setFocus(undefined);
    paging.reset();
    setCriteria(
      fields.messageID
        ? { messageID: fields.messageID }
        : {
            keyword: fields.keyword?.trim() || undefined,
            senderID: fields.senderID || undefined,
            status: fields.status,
          },
    );
    results.reload();
  }
  function reset() {
    setCriteria(undefined);
    setFocus(undefined);
    paging.reset();
    form.resetFields();
  }
  const title = around ? "会话上下文" : exact ? "消息详情" : "消息调取";
  return (
    <Card
      className="case-section message-reader"
      title={title}
      extra={
        focus ? (
          <Button
            aria-label="返回结果"
            type="text"
            icon={<ArrowLeftOutlined />}
            onClick={() => setFocus(undefined)}
          >
            返回结果
          </Button>
        ) : (
          <Button type="text" onClick={reset}>
            清空内容
          </Button>
        )
      }
    >
      {!focus && (
        <Form
          form={form}
          className="message-query"
          layout="vertical"
          onFinish={query}
          autoComplete="off"
        >
          <Form.Item label="消息 ID" name="messageID" rules={[uuidRule]}>
            <Input
              placeholder={scope.allowHistory ? "精确查询可查看历史版本" : "精确查询消息 UUID"}
              allowClear
            />
          </Form.Item>
          {!id && (
            <>
              <Form.Item
                label="关键词"
                name="keyword"
                rules={[
                  {
                    validator: (_, v) =>
                      new TextEncoder().encode(v?.trim() ?? "").length > 80
                        ? Promise.reject(new Error("关键词最多 80 字节"))
                        : Promise.resolve(),
                  },
                ]}
              >
                <Input placeholder="当前版本的原文片段" allowClear />
              </Form.Item>
              {!scope.senderID && (
                <Form.Item label="发送人 ID" name="senderID" rules={[uuidRule]}>
                  <Input placeholder="指定用户 UUID" allowClear />
                </Form.Item>
              )}
              <Form.Item name="status" label="消息状态">
                <Select
                  allowClear
                  placeholder="全部授权状态"
                  options={[
                    { value: "active", label: "未撤回" },
                    { value: "edited", label: "已编辑" },
                    ...(scope.allowWithdrawn ? [{ value: "withdrawn", label: "已撤回" }] : []),
                  ]}
                />
              </Form.Item>
            </>
          )}
          <Button
            aria-label="调取消息"
            htmlType="submit"
            type="primary"
            loading={results.loading}
            icon={<SearchOutlined />}
          >
            调取消息
          </Button>
          {scope.allowHold && id && (
            <Button
              disabled={
                !records || records.some((row) => row.messageID.toLowerCase() === id.toLowerCase())
              }
              onClick={() =>
                void form.validateFields(["messageID"]).then(
                  ({ messageID }) => {
                    if (messageID) hold(messageID);
                  },
                  () => {},
                )
              }
            >
              仅保全此消息
            </Button>
          )}
        </Form>
      )}
      <QueryError error={results.error} reload={results.reload} />
      {results.loading ? (
        <div className="monitor-loading">
          <Spin />
        </div>
      ) : results.data ? (
        <div className="message-results">
          <div className="result-meta">
            <strong>本次返回 {entries.length} 条</strong>
            <span className="secondary">
              {around
                ? "授权范围内前后各最多 5 条，按时间正序"
                : exact
                  ? "按消息 ID 精确调取"
                  : "按会话序号倒序"}
            </span>
          </div>
          {!entries.length ? (
            <Empty
              image={Empty.PRESENTED_IMAGE_SIMPLE}
              description="授权范围内没有符合条件的消息"
            />
          ) : (
            <Watermark
              content={["仅限合规调取 · " + username, "工单 #" + ticket.sequence]}
              font={{ fontSize: 13, color: token.colorTextQuaternary }}
              gap={[100, 65]}
              zIndex={3}
            >
              {entries.map((entry) => {
                const target = entry.id === around;
                const receipt = records?.find((row) => row.messageID === entry.id);
                return (
                  <article
                    key={entry.id}
                    className={"case-entry" + (target ? " context-target" : "")}
                  >
                    <div className="result-meta">
                      <Space wrap size={6}>
                        <strong>#{entry.sequence}</strong>
                        {target && <Tag color="blue">目标消息</Tag>}
                        {entry.withdrawnAt && <Tag color="orange">已撤回</Tag>}
                        {!entry.withdrawnAt && entry.revision !== "1" && <Tag>已编辑</Tag>}
                        {entry.attachmentCount > 0 && <Tag>附件 {entry.attachmentCount}</Tag>}
                        {receipt &&
                          (receipt.releasedAt ? (
                            <Tag>已解除保全</Tag>
                          ) : (
                            <Tag color="green">已保全</Tag>
                          ))}
                      </Space>
                      <span className="secondary">{date(entry.createdAt)}</span>
                    </div>
                    <div className="secondary">
                      发送人 <span className="mono">{entry.senderID}</span>
                    </div>
                    <p className="entry-text" dir="auto">
                      {entry.text || "（无文本）"}
                    </p>
                    {entry.withdrawnAt && (
                      <div className="secondary">撤回于 {date(entry.withdrawnAt)}</div>
                    )}
                    <div className="secondary">
                      消息 <span className="mono">{entry.id}</span> · 版本 {entry.revision}
                    </div>
                    {scope.allowHistory && exact && entry.history.length > 0 && (
                      <History entry={entry} />
                    )}
                    <Space wrap className="entry-actions">
                      {!exact && (
                        <Button type="link" onClick={() => setFocus({ messageID: entry.id })}>
                          {scope.allowHistory ? "详情与历史" : "查看详情"}
                        </Button>
                      )}
                      {!around && (
                        <Button type="link" onClick={() => setFocus({ around: entry.id })}>
                          查看上下文
                        </Button>
                      )}
                      {scope.allowHold && !receipt && (
                        <Button
                          aria-label="保全证据"
                          icon={<FileProtectOutlined />}
                          disabled={!records}
                          onClick={() => hold(entry.id)}
                        >
                          保全证据
                        </Button>
                      )}
                    </Space>
                  </article>
                );
              })}
            </Watermark>
          )}
          {!focus && !exact && (
            <Pagination paging={paging} next={results.data.next} loading={results.loading} />
          )}
        </div>
      ) : (
        !results.error && (
          <Alert
            type="info"
            showIcon
            title="仅调取工单范围内的消息。查看正文、上下文和历史版本均会记入审计。"
          />
        )
      )}
    </Card>
  );
}

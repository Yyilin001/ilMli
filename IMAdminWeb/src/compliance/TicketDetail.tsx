import { useEffect, useState } from "react";
import {
  Alert,
  App,
  Button,
  Card,
  Descriptions,
  Empty,
  Grid,
  Form,
  Input,
  Space,
  Spin,
  Tag,
  Typography,
} from "antd";
import { ArrowLeftOutlined, FileProtectOutlined, ReloadOutlined } from "@ant-design/icons";
import type { Identity } from "../api";
import { date, QueryError } from "../shared";
import { effectiveStatus, request, useRead, type Evidence, type Page, type Ticket } from "./data";
import { Review, uuidRule, type Action } from "./Forms";
import { Messages } from "./Messages";

const labels = {
  approved: "已批准",
  pending: "待审批",
  rejected: "已驳回",
  closed: "已关闭",
  expired: "已到期",
};
const colors = {
  approved: "green",
  pending: "gold",
  rejected: "red",
  closed: "default",
  expired: "default",
};

export function Status({ ticket }: { ticket: Ticket }) {
  const state = effectiveStatus(ticket);
  return <Tag color={colors[state]}>{labels[state]}</Tag>;
}

function Records({
  records,
  release,
}: {
  records: Evidence[];
  release?: (messageID: string) => void;
}) {
  return records.length === 0 ? (
    <Empty image={Empty.PRESENTED_IMAGE_SIMPLE} description="该工单暂无保全记录" />
  ) : (
    records.map((record) => (
      <article key={record.id} className="hold-row">
        <div>
          <Space wrap>
            {record.releasedAt ? <Tag>已解除</Tag> : <Tag color="green">保全中</Tag>}
            <span>保全于 {date(record.createdAt)}</span>
            {record.releasedAt && <span>解除于 {date(record.releasedAt)}</span>}
          </Space>
          <div className="secondary">
            消息 <span className="mono">{record.messageID}</span>
          </div>
          <div>
            资源 {record.resourceCount} 项{" "}
            {record.missingCount > 0 && <Tag color="orange">缺失 {record.missingCount} 项</Tag>}
          </div>
        </div>
        {!record.releasedAt && release && (
          <Button danger onClick={() => release(record.messageID)}>
            解除保全
          </Button>
        )}
      </article>
    ))
  );
}

function Scope({ ticket }: { ticket: Ticket }) {
  const { scope } = ticket;
  const span = Grid.useBreakpoint().lg ? 2 : 1;
  return (
    <Descriptions
      className="scope-details"
      column={span}
      size="small"
      items={[
        { key: "reference", label: "文书或工单编号", children: ticket.reference },
        { key: "applicant", label: "申请人", children: ticket.applicant },
        { key: "id", label: "工单 ID", children: <span className="mono">{ticket.id}</span> },
        { key: "created", label: "提交时间", children: date(ticket.createdAt) },
        { key: "basis", label: "调取依据与理由", span, children: ticket.basis },
        { key: "room", label: "会话 ID", children: <span className="mono">{scope.roomID}</span> },
        {
          key: "sender",
          label: "发送人",
          children: scope.senderID ? (
            <span className="mono">{scope.senderID}</span>
          ) : (
            "会话内所有发送人"
          ),
        },
        ...(scope.firstUserID && scope.secondUserID
          ? [
              {
                key: "first",
                label: "私聊用户 A",
                children: <span className="mono">{scope.firstUserID}</span>,
              },
              {
                key: "second",
                label: "私聊用户 B",
                children: <span className="mono">{scope.secondUserID}</span>,
              },
            ]
          : []),
        {
          key: "range",
          label: "消息时间",
          span,
          children: date(scope.from) + " 至 " + date(scope.to) + "（不含结束时间）",
        },
        {
          key: "fields",
          label: "调取范围",
          span,
          children: scope.holdOnly ? (
            <Tag color="blue">仅保全，不授予正文查看权</Tag>
          ) : (
            <Space wrap size={[4, 6]}>
              <Tag>消息正文</Tag>
              {scope.allowWithdrawn && <Tag>撤回原文</Tag>}
              {scope.allowHistory && <Tag>历史版本</Tag>}
              {scope.allowHold && <Tag icon={<FileProtectOutlined />}>证据保全</Tag>}
            </Space>
          ),
        },
        ...(ticket.reviewer
          ? [{ key: "reviewer", label: "处理人", children: ticket.reviewer }]
          : []),
        ...(ticket.expiresAt
          ? [{ key: "expires", label: "授权截止", children: date(ticket.expiresAt) }]
          : []),
        ...(ticket.note ? [{ key: "note", label: "处理意见", span, children: ticket.note }] : []),
      ]}
    />
  );
}

export function TicketDetail({
  identity,
  ticket: initial,
  back,
}: {
  identity: Identity;
  ticket: Ticket;
  back: () => void;
}) {
  const { message } = App.useApp();
  const [ticket, setTicket] = useState(initial);
  const [dialog, setDialog] = useState<{ action: Action; messageID?: string }>();
  const [error, setError] = useState(false);
  const [revision, setRevision] = useState(0);
  const [refreshing, setRefreshing] = useState(false);
  const status = effectiveStatus(ticket);
  const approval = identity.role === "approver";
  const mine = ticket.applicant === "admin:" + identity.username;
  const authorized = !error && identity.role === "investigator" && mine && status === "approved";
  const records = useRead<Evidence[]>(
    "holds",
    ticket.scope.allowHold && status !== "pending" && status !== "rejected" && !error
      ? { caseID: ticket.id }
      : null,
  );

  useEffect(() => {
    if (!authorized) return;
    const timer = setTimeout(
      () => {
        setDialog(undefined);
        setTicket((current) => ({ ...current, status: "expired" }));
      },
      Math.max(0, Date.parse(ticket.expiresAt!) - Date.now()),
    );
    return () => clearTimeout(timer);
  }, [authorized, ticket.expiresAt]);

  // 其他审批人关闭工单、账号失效或复核失败时，立即卸载阅读器。复核不重发任何消息查询。
  useEffect(() => {
    const controller = new AbortController();
    let timer: number | undefined;
    const check = async () => {
      try {
        const result = await request<Page<Ticket>>(
          "cases",
          { caseID: initial.id },
          controller.signal,
        );
        if (controller.signal.aborted) return;
        const current = result.items.find((row) => row.id === initial.id);
        if (!current) throw new Error();
        setTicket(current);
        setError(false);
        if (effectiveStatus(current) === "approved" || current.status === "pending")
          timer = window.setTimeout(check, 15000);
      } catch {
        if (!controller.signal.aborted) {
          setDialog(undefined);
          setError(true);
        }
      } finally {
        if (!controller.signal.aborted) setRefreshing(false);
      }
    };
    void check();
    return () => {
      controller.abort();
      clearTimeout(timer);
    };
  }, [initial.id, revision]);

  function refresh() {
    setRefreshing(true);
    setRevision((n) => n + 1);
    records.reload();
  }

  const ownReview = approval && !mine;
  const canDecide = ownReview && status === "pending";
  const canClose = ownReview && (status === "approved" || status === "expired");
  const canHold = authorized && ticket.scope.allowHold;
  const permitDialog =
    dialog &&
    (dialog.action === "hold"
      ? canHold
      : dialog.action === "release"
        ? ownReview
        : dialog.action === "close"
          ? canClose
          : canDecide);
  return (
    <>
      <Button type="text" className="case-back" icon={<ArrowLeftOutlined />} onClick={back}>
        返回工单列表
      </Button>
      {error ? (
        <Alert
          type="error"
          title="工单授权复核失败，调取内容已清除。"
          showIcon
          action={<Button onClick={refresh}>重新核验</Button>}
        />
      ) : (
        <>
          <div className="case-heading">
            <Typography.Title level={2}>
              调取工单 #{ticket.sequence} <Status ticket={ticket} />
            </Typography.Title>
            <Space wrap>
              <Button icon={<ReloadOutlined />} loading={refreshing} onClick={refresh}>
                刷新工单
              </Button>
              {canDecide && (
                <>
                  <Button onClick={() => setDialog({ action: "reject" })}>驳回申请</Button>
                  <Button type="primary" onClick={() => setDialog({ action: "approve" })}>
                    {ticket.scope.holdOnly ? "批准保全" : "批准调取"}
                  </Button>
                </>
              )}
              {canClose && (
                <Button danger onClick={() => setDialog({ action: "close" })}>
                  关闭工单
                </Button>
              )}
            </Space>
          </div>
          <Card>
            <Scope ticket={ticket} />
          </Card>
          {authorized && !ticket.scope.holdOnly && (
            <Messages
              ticket={ticket}
              username={identity.username}
              records={records.data}
              hold={(messageID) => setDialog({ action: "hold", messageID })}
            />
          )}
          {(status === "expired" || status === "closed") && (
            <Alert
              className="block-gap"
              type="info"
              showIcon
              title="工单已停止调取。已保全的证据需由审批员另行解除。"
            />
          )}
          {ticket.scope.allowHold && status !== "pending" && status !== "rejected" && (
            <Card className="case-section" title="证据保全">
              {canHold && ticket.scope.holdOnly && (
                <>
                  <Alert
                    type="info"
                    title="仅可按已知消息 ID 保全撤回原文、历史版本和可用附件。此授权不允许查看消息内容。"
                  />
                  <Form
                    autoComplete="off"
                    className="case-filter"
                    onFinish={({ messageID }) => setDialog({ action: "hold", messageID })}
                  >
                    <Form.Item
                      name="messageID"
                      rules={[
                        { required: true, message: "请填写消息 ID" },
                        uuidRule,
                        {
                          validator: (_, v) =>
                            v &&
                            records.data?.some(
                              (row) => row.messageID.toLowerCase() === v.toLowerCase(),
                            )
                              ? Promise.reject(new Error("此工单已处理过该消息，请核对保全记录"))
                              : Promise.resolve(),
                        },
                      ]}
                    >
                      <Input aria-label="消息 ID" placeholder="输入消息 UUID" />
                    </Form.Item>
                    <Button type="primary" htmlType="submit" disabled={!records.data}>
                      仅保全此消息
                    </Button>
                  </Form>
                </>
              )}
              <QueryError error={records.error} reload={records.reload} />
              {records.loading ? (
                <Spin />
              ) : (
                records.data && (
                  <Records
                    records={records.data}
                    release={
                      ownReview
                        ? (messageID) => setDialog({ action: "release", messageID })
                        : undefined
                    }
                  />
                )
              )}
            </Card>
          )}
          {permitDialog && (
            <Review
              ticket={ticket}
              {...dialog}
              cancel={() => {
                setDialog(undefined);
                refresh();
              }}
              done={() => {
                setDialog(undefined);
                void message.success("已处理，操作已记入合规审计。");
                refresh();
              }}
            />
          )}
        </>
      )}
    </>
  );
}

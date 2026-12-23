import { useEffect, useState, useSyncExternalStore } from "react";
import { App, Button, Card, Form, Grid, Input, Space, Table, Tag, Typography } from "antd";
import { PlusOutlined, ReloadOutlined } from "@ant-design/icons";
import type { Identity } from "../api";
import { date, PageHeading, Pagination, QueryError, usePaging } from "../shared";
import { useRead, type Ticket, type Log, type Page } from "./data";
import { NewTicket, uuidRule } from "./Forms";
import { Status, TicketDetail } from "./TicketDetail";
import "./compliance.css";

const actions: Record<string, string> = {
  cases: "查看工单",
  submit: "提交申请",
  approve: "批准调取",
  reject: "驳回申请",
  close: "关闭工单",
  messages: "调取消息",
  holds: "查看保全",
  hold: "保全证据",
  release: "解除保全",
  audit: "查阅审计",
};
function Logs() {
  const [scope, setScope] = useState("");
  const paging = usePaging();
  const compact = Grid.useBreakpoint().md === false;
  const result = useRead<Page<Log>>("audit", { caseID: scope || undefined, before: paging.cursor });
  function outcome(value: string) {
    return (
      <Tag color={value === "succeeded" ? "green" : "red"}>
        {value === "succeeded" ? "成功" : value === "denied" ? "拒绝" : value}
      </Tag>
    );
  }
  const detail = (row: Log) => (
    <div className="audit-scope">
      {row.caseID && (
        <div>
          工单 <span className="mono">{row.caseID}</span>
        </div>
      )}
      {row.messageID && (
        <div>
          消息 <span className="mono">{row.messageID}</span>
        </div>
      )}
      {row.count !== undefined && <div>记录数 {row.count}</div>}
      {row.note && <div>{row.note}</div>}
      {!row.caseID && !row.messageID && row.count === undefined && !row.note && "—"}
    </div>
  );
  return (
    <>
      <PageHeading
        title="合规审计"
        subtitle="核对工单访问、调取结果和保全操作。仅展示审计记录。"
        reload={result.reload}
        loading={result.loading}
      />
      <QueryError error={result.error} reload={result.reload} />
      <Card className="data-card">
        <Form
          className="case-filter"
          autoComplete="off"
          onFinish={({ caseID }) => {
            paging.reset();
            setScope(caseID || "");
            result.reload();
          }}
        >
          <Form.Item name="caseID" rules={[uuidRule]}>
            <Input aria-label="工单 ID" placeholder="按工单 UUID 筛选" allowClear />
          </Form.Item>
          <Button htmlType="submit" type="primary">
            查询
          </Button>
        </Form>
        <Table<Log>
          rowKey="sequence"
          dataSource={result.data?.items ?? []}
          loading={result.loading}
          pagination={false}
          columns={
            compact
              ? [
                  {
                    title: "操作记录",
                    render: (_, row) => (
                      <div className="compact-log">
                        <div>
                          <strong>{actions[row.action] ?? row.action}</strong>{" "}
                          {outcome(row.outcome)}
                        </div>
                        <span>
                          {row.principal} · {date(row.occurredAt)}
                        </span>
                        {detail(row)}
                      </div>
                    ),
                  },
                ]
              : [
                  { title: "时间", render: (_, row) => date(row.occurredAt) },
                  { title: "操作人", dataIndex: "principal" },
                  { title: "操作", render: (_, row) => actions[row.action] ?? row.action },
                  { title: "结果", dataIndex: "outcome", render: outcome },
                  { title: "关联记录", render: (_, row) => detail(row), width: "38%" },
                ]
          }
        />
        <Pagination paging={paging} next={result.data?.next} loading={result.loading} />
      </Card>
    </>
  );
}

function Cases({ identity }: { identity: Identity }) {
  const { message } = App.useApp();
  const [creating, setCreating] = useState(false);
  const [detail, setDetail] = useState<Ticket>();
  const [form] = Form.useForm();
  const [scope, setScope] = useState("");
  const paging = usePaging();
  const result = useRead<Page<Ticket>>(
    "cases",
    detail ? null : { caseID: scope || undefined, before: paging.cursor },
  );
  const compact = Grid.useBreakpoint().md === false;
  const investigate = identity.role === "investigator";
  useEffect(() => {
    window.scrollTo(0, 0);
  }, [detail]);
  if (detail)
    return (
      <TicketDetail
        key={detail.id}
        identity={identity}
        ticket={detail}
        back={() => setDetail(undefined)}
      />
    );
  const subtitle = investigate
    ? "仅列出本人申请。获批后可在 30 分钟内按授权范围调取或保全。"
    : identity.role === "approver"
      ? "核对申请依据与调取范围，独立审批并管理保全。"
      : "查阅工单及其处理记录，核对授权范围。";
  const reference = (ticket: Ticket) => (
    <div className="case-reference">
      <strong>{ticket.reference}</strong> {ticket.scope.holdOnly && <Tag color="blue">仅保全</Tag>}
      <div className="secondary">
        工单 #{ticket.sequence} · {ticket.applicant}
      </div>
    </div>
  );
  const range = (ticket: Ticket) => (
    <div className="case-range">
      <span>{date(ticket.scope.from)}</span> 至 <span>{date(ticket.scope.to)}</span>
    </div>
  );
  const inspect = (ticket: Ticket) => <Button onClick={() => setDetail(ticket)}>查看工单</Button>;
  return (
    <>
      <div className="case-heading">
        <div>
          <Typography.Title level={2}>调取工单</Typography.Title>
          <Typography.Text type="secondary">{subtitle}</Typography.Text>
        </div>
        {investigate && (
          <Button
            aria-label="新建申请"
            type="primary"
            icon={<PlusOutlined />}
            onClick={() => setCreating(true)}
          >
            新建申请
          </Button>
        )}
      </div>
      <Card className="data-card">
        <Form
          className="case-filter"
          autoComplete="off"
          form={form}
          onFinish={({ caseID }) => {
            paging.reset();
            setScope(caseID || "");
            result.reload();
          }}
        >
          <Form.Item name="caseID" rules={[uuidRule]}>
            <Input aria-label="工单 ID" placeholder="按工单 UUID 筛选" allowClear />
          </Form.Item>
          <Button htmlType="submit">查询</Button>
          <Button
            type="text"
            loading={result.loading}
            icon={<ReloadOutlined />}
            aria-label="刷新工单列表"
            onClick={result.reload}
          />
        </Form>
        <QueryError error={result.error} reload={result.reload} />
        <Table<Ticket>
          rowKey="id"
          pagination={false}
          loading={result.loading}
          dataSource={result.data?.items ?? []}
          locale={{ emptyText: "没有符合条件的工单" }}
          columns={
            compact
              ? [
                  {
                    title: "工单记录",
                    render: (_, ticket) => (
                      <div className="compact-log">
                        {reference(ticket)}
                        <span className="secondary">提交于 {date(ticket.createdAt)}</span>
                        <div className="result-meta">
                          <Status ticket={ticket} />
                          {inspect(ticket)}
                        </div>
                      </div>
                    ),
                  },
                ]
              : [
                  {
                    title: "文书或工单编号",
                    render: (_, ticket) => reference(ticket),
                    width: "27%",
                  },
                  { title: "消息时间范围", render: (_, ticket) => range(ticket) },
                  { title: "提交时间", render: (_, ticket) => date(ticket.createdAt) },
                  { title: "状态", render: (_, ticket) => <Status ticket={ticket} /> },
                  { title: "操作", render: (_, ticket) => inspect(ticket), width: 120 },
                ]
          }
        />
        <Pagination paging={paging} next={result.data?.next} loading={result.loading} />
      </Card>
      {creating && (
        <NewTicket
          cancel={() => {
            setCreating(false);
            result.reload();
          }}
          done={(ticket) => {
            setCreating(false);
            setDetail(ticket);
            void message.success("已提交，等待独立审批。");
          }}
        />
      )}
    </>
  );
}

function subscribe(listener: () => void) {
  document.addEventListener("visibilitychange", listener);
  return () => document.removeEventListener("visibilitychange", listener);
}

// 标签页离开前台时撤下当前调取结果，不依赖后台定时器。
export default function Center({ identity, audit }: { identity: Identity; audit: boolean }) {
  const visible = useSyncExternalStore(subscribe, () => !document.hidden);
  if (!visible) return null;
  return (
    <div className="compliance-center">
      {audit && identity.role === "auditor" ? <Logs /> : <Cases identity={identity} />}
    </div>
  );
}

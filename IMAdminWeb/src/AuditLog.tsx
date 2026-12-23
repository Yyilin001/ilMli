import {
  Button,
  Card,
  DatePicker,
  Descriptions,
  Empty,
  Form,
  Grid,
  Input,
  Select,
  Table,
  Tag,
} from "antd";
import dayjs, { type Dayjs } from "dayjs";
import type { Audit } from "./api";
import { useOperations } from "./OperationCenter";
import {
  actionLabels,
  durationLabel,
  outcomeLabels,
  reasonLabels,
  recoverOperation,
} from "./operations";
import { navigate, queryString } from "./routes";
import {
  CopyID,
  date,
  PageHeading,
  pageSize,
  Pagination,
  QueryError,
  usePaging,
  useQuery,
  uuidPattern,
} from "./shared";

const options = (labels: Record<string, string>) =>
  Object.entries(labels).map(([value, label]) => ({ value, label }));
const resultColor = (value: string) =>
  value === "pending" || value === "stale"
    ? "gold"
    : ["forbidden", "rejected"].includes(value)
      ? "red"
      : "green";

function Details({ row }: { row: Audit }) {
  const { operator, blocked, principal, resume } = useOperations();
  return (
    <Descriptions
      size="small"
      column={{ xs: 1, sm: 1, md: 2 }}
      items={[
        { key: "operation", label: "操作编号", children: <CopyID value={row.operationID} /> },
        { key: "completed", label: "完成时间", children: date(row.completedAt) },
        ...(row.reason
          ? [{ key: "reason", label: "处理原因", children: reasonLabels[row.reason] }]
          : []),
        ...(row.action === "account_disable"
          ? [{ key: "duration", label: "封禁时长", children: durationLabel(row.durationSeconds) }]
          : []),
        ...(row.deviceID
          ? [{ key: "device", label: "目标设备", children: <CopyID value={row.deviceID} /> }]
          : []),
        ...(row.disableOperationID
          ? [
              {
                key: "disable",
                label: "原封禁编号",
                children: <CopyID value={row.disableOperationID} />,
              },
            ]
          : []),
        ...(operator && recoverOperation(row, principal)
          ? [
              {
                key: "resume",
                label: "结果恢复",
                children: (
                  <Button disabled={blocked} onClick={() => resume(row)}>
                    接续原操作
                  </Button>
                ),
              },
            ]
          : []),
      ]}
    />
  );
}

type Fields = {
  userID?: string;
  principal?: string;
  action?: string;
  outcome?: string;
  from?: Dayjs;
  to?: Dayjs;
};
export default function AuditLog({ params }: { params: URLSearchParams }) {
  const { revision } = useOperations();
  const compact = Grid.useBreakpoint().md === false;
  const paging = usePaging();
  const filters = {
    userID: params.get("userID") ?? "",
    principal: params.get("principal") ?? "",
    action: params.get("action") ?? "",
    outcome: params.get("outcome") ?? "",
    from: params.get("from") ?? "",
    to: params.get("to") ?? "",
  };
  const list = useQuery<Audit[]>(
    "/audit" + queryString({ ...filters, limit: String(pageSize), before: paging.cursor }),
    revision,
  );
  const from = filters.from && dayjs(filters.from).isValid() ? dayjs(filters.from) : undefined;
  const to =
    filters.to && dayjs(filters.to).isValid() ? dayjs(filters.to).subtract(1, "day") : undefined;
  function apply(value: Fields) {
    paging.reset();
    const selection = queryString({
      userID: value.userID?.trim(),
      principal: value.principal?.trim(),
      action: value.action,
      outcome: value.outcome,
      from: value.from?.startOf("day").toISOString(),
      // 界面包含截止日，接口使用不含尾端的半开区间。
      to: value.to?.startOf("day").add(1, "day").toISOString(),
    });
    if (location.hash === "#audit" + selection) list.reload();
    else location.hash = "audit" + selection;
  }
  return (
    <section aria-label="操作审计">
      <PageHeading
        title="操作审计"
        subtitle="按登记时间从新到旧排列。展开记录可核对操作编号，接续本人尚未完成的操作。"
        {...list}
      />
      <QueryError {...list} />
      <Card className="data-card">
        <Form<Fields>
          className="audit-filters"
          layout="vertical"
          onFinish={apply}
          initialValues={{
            ...filters,
            action: filters.action || undefined,
            outcome: filters.outcome || undefined,
            from,
            to,
          }}
        >
          <Form.Item
            label="目标用户"
            name="userID"
            rules={[
              {
                pattern: uuidPattern,
                transform: (value: string) => value?.trim(),
                message: "请输入有效的用户 ID",
              },
            ]}
          >
            <Input aria-label="按用户筛选审计" allowClear placeholder="用户 ID" />
          </Form.Item>
          <Form.Item label="管理员" name="principal">
            <Input allowClear placeholder="管理员账号" maxLength={70} />
          </Form.Item>
          <Form.Item label="操作类型" name="action">
            <Select allowClear placeholder="全部类型" options={options(actionLabels)} />
          </Form.Item>
          <Form.Item label="操作结果" name="outcome">
            <Select allowClear placeholder="全部结果" options={options(outcomeLabels)} />
          </Form.Item>
          <Form.Item label="开始日期" name="from">
            <DatePicker format="YYYY-MM-DD" inputReadOnly />
          </Form.Item>
          <Form.Item
            label="截止日期"
            name="to"
            dependencies={["from"]}
            rules={[
              ({ getFieldValue }) => ({
                validator(_, end?: Dayjs) {
                  const start = getFieldValue("from");
                  return start && end?.isBefore(start, "day")
                    ? Promise.reject(new Error("截止日期不能早于开始日期"))
                    : Promise.resolve();
                },
              }),
            ]}
          >
            <DatePicker format="YYYY-MM-DD" inputReadOnly />
          </Form.Item>
          <div className="audit-actions">
            <Button type="primary" htmlType="submit">
              筛选
            </Button>
            <Button onClick={() => navigate("audit")} htmlType="reset">
              重置
            </Button>
          </div>
        </Form>
        <Table<Audit>
          rowKey="sequence"
          dataSource={list.data}
          loading={list.loading}
          pagination={false}
          showHeader={!compact}
          scroll={compact ? undefined : { x: 870 }}
          expandable={{ expandedRowRender: (row) => <Details row={row} /> }}
          locale={{ emptyText: <Empty description="没有符合条件的操作记录" /> }}
          columns={
            compact
              ? [
                  {
                    key: "summary",
                    render: (_, row) => (
                      <div className="compact-record">
                        <div>
                          <strong>{actionLabels[row.action] ?? row.action}</strong>
                          <Tag color={resultColor(row.outcome)}>
                            {outcomeLabels[row.outcome] ?? row.outcome}
                          </Tag>
                        </div>
                        <span>{row.principal ?? "未认证"}</span>
                        <span className="secondary">{date(row.occurredAt)}</span>
                        {row.targetUserID && (
                          <span>
                            目标用户　
                            <CopyID value={row.targetUserID} />
                          </span>
                        )}
                      </div>
                    ),
                  },
                ]
              : [
                  { title: "时间", dataIndex: "occurredAt", width: 180, render: date },
                  {
                    title: "管理员",
                    dataIndex: "principal",
                    width: 180,
                    render: (value) => value ?? "未认证",
                  },
                  {
                    title: "操作",
                    dataIndex: "action",
                    width: 128,
                    render: (value) => actionLabels[value] ?? value,
                  },
                  {
                    title: "目标用户",
                    dataIndex: "targetUserID",
                    width: 215,
                    render: (value) => (value ? <CopyID value={value} /> : "—"),
                  },
                  {
                    title: "结果",
                    dataIndex: "outcome",
                    width: 128,
                    render: (value) => (
                      <Tag color={resultColor(value)}>{outcomeLabels[value] ?? value}</Tag>
                    ),
                  },
                ]
          }
        />
        <Pagination
          paging={paging}
          loading={list.loading}
          next={list.data?.length === pageSize ? list.data.at(-1)?.sequence : undefined}
        />
      </Card>
    </section>
  );
}

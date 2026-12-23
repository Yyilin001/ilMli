import { useState } from "react";
import {
  Alert,
  Avatar,
  Button,
  Card,
  Descriptions,
  Drawer,
  Empty,
  Grid,
  Input,
  Select,
  Skeleton,
  Space,
  Table,
  Tag,
  Typography,
} from "antd";
import { type User } from "./api";
import { useOperations } from "./OperationCenter";
import { reasonLabels } from "./operations";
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
} from "./shared";

const accountKinds: Record<string, string> = {
  regular: "普通用户",
  system: "系统账户",
  customer_support: "客服账户",
};
const states: Record<string, string> = {
  active: "正常",
  hidden: "隐藏",
  suspended: "已暂停",
  deleted: "已删除",
  disabled: "已封禁",
  temporary: "临时封禁",
  permanent: "永久封禁",
};

function status(user: User) {
  if (user.disabledAt)
    return (
      <Tag color={user.disabledUntil ? "orange" : "red"}>
        {user.disabledUntil ? "临时封禁" : "永久封禁"}
      </Tag>
    );
  return (
    <Tag color={user.state === "active" ? "green" : "default"}>
      {states[user.state] ?? user.state}
    </Tag>
  );
}

function UserActions({
  user,
  detail = false,
  onClose,
}: {
  user: User;
  detail?: boolean;
  onClose?: () => void;
}) {
  const { operator, blocked, confirm } = useOperations();
  if (!operator) return null;
  const { userID, displayName, publicHandle, disableOperationID } = user;
  function showConfirmation() {
    onClose?.();
    const target = { userID, displayName, publicHandle };
    if (user.disabledAt) {
      if (disableOperationID) confirm({ ...target, action: "account_restore", disableOperationID });
    } else confirm({ ...target, action: "account_disable" });
  }
  if (user.disabledAt)
    return (
      <Button
        type={detail ? "default" : "link"}
        disabled={blocked || !disableOperationID}
        onClick={showConfirmation}
      >
        {detail ? "解封此账户" : "解封"}
      </Button>
    );
  return (
    <Button
      type={detail ? "default" : "link"}
      danger
      disabled={blocked || user.state === "deleted"}
      onClick={showConfirmation}
    >
      {detail ? "禁用此账户" : "禁用"}
    </Button>
  );
}

function Details({ id, onClose }: { id: string; onClose: () => void }) {
  const { revision } = useOperations();
  const request = useQuery<User>("/users/" + id, revision);
  const user = request.data;
  return (
    <Drawer title="用户详情" open onClose={onClose} size="large">
      <QueryError {...request} />
      {request.loading && <Skeleton active />}
      {user && (
        <>
          <div className="detail-identity">
            <Avatar size={50}>{Array.from(user.displayName)[0]}</Avatar>
            <div>
              <Typography.Title level={3}>{user.displayName}</Typography.Title>
              <Typography.Text type="secondary">@{user.publicHandle}</Typography.Text>
            </div>
          </div>
          {user.disabledAt && (
            <Alert
              showIcon
              type="warning"
              className="block-gap"
              title={user.disabledUntil ? "临时封禁至 " + date(user.disabledUntil) : "永久封禁中"}
              description={
                "处理原因　" + (user.disableReason ? reasonLabels[user.disableReason] : "未记录")
              }
            />
          )}
          <Descriptions
            bordered
            className="user-facts"
            column={1}
            items={[
              { key: "id", label: "用户 ID", children: <CopyID value={user.userID} /> },
              { key: "state", label: "状态", children: status(user) },
              {
                key: "kind",
                label: "账户类型",
                children: accountKinds[user.accountKind] ?? user.accountKind,
              },
              { key: "devices", label: "有效设备", children: user.activeDevices },
              { key: "created", label: "注册时间", children: date(user.createdAt) },
              ...(user.disabledAt
                ? [{ key: "disabled", label: "封禁时间", children: date(user.disabledAt) }]
                : []),
            ]}
          />
          <Space className="block-gap" wrap>
            <Button onClick={() => navigate("devices", { userID: id })}>查看设备</Button>
            <Button onClick={() => navigate("audit", { userID: id })}>查看相关审计</Button>
            <UserActions user={user} detail onClose={onClose} />
          </Space>
        </>
      )}
    </Drawer>
  );
}

export default function Users({
  params,
  disabledOnly,
}: {
  params: URLSearchParams;
  disabledOnly: boolean;
}) {
  const { revision, operator } = useOperations();
  const [selected, setSelected] = useState<string>();
  const paging = usePaging();
  const compact = Grid.useBreakpoint().md === false;
  const section = disabledOnly ? "disabled" : "users";
  const filters = {
    q: params.get("q") ?? "",
    state: params.get("state") ?? (disabledOnly ? "disabled" : ""),
    kind: params.get("kind") ?? "",
  };
  if (disabledOnly && !["temporary", "permanent", "disabled"].includes(filters.state))
    filters.state = "disabled";
  const [term, setTerm] = useState(filters.q);
  const list = useQuery<User[]>(
    "/users" + queryString({ ...filters, limit: String(pageSize), after: paging.cursor }),
    revision,
  );
  const update = (changes: Partial<typeof filters>) => {
    paging.reset();
    navigate(section, { ...filters, q: term.trim(), ...changes });
  };
  const options = Object.entries(states).filter(
    ([key]) => !disabledOnly || ["temporary", "permanent", "disabled"].includes(key),
  );
  const title = disabledOnly ? "封禁管理" : "用户管理";
  const subtitle = disabledOnly
    ? "核对封禁原因与期限。解封后，用户需要重新登录。"
    : "按公开账号、用户 ID 或显示名称查找用户，查看设备和账号状态。";
  function identity(user: User) {
    return (
      <div className="identity-row">
        <Avatar>{Array.from(user.displayName)[0]}</Avatar>
        <div>
          <Button
            type="link"
            className="name-button"
            title={user.displayName}
            onClick={() => setSelected(user.userID)}
          >
            {user.displayName}
          </Button>
          <div className="secondary-handle">@{user.publicHandle}</div>
        </div>
      </div>
    );
  }
  function actions(user: User) {
    return (
      <div className="row-actions">
        <Button type="link" onClick={() => setSelected(user.userID)}>
          详情
        </Button>
        <UserActions user={user} />
      </div>
    );
  }
  return (
    <section aria-label={title}>
      <PageHeading title={title} subtitle={subtitle} {...list} />
      <QueryError {...list} />
      <Card className="data-card">
        <div className="table-toolbar">
          <Input.Search
            aria-label="搜索用户"
            placeholder="公开账号、用户 ID 或显示名称"
            allowClear
            value={term}
            onChange={(event) => setTerm(event.target.value)}
            enterButton="查询"
            onSearch={(value) => update({ q: value.trim() })}
          />
          <Select
            aria-label="账号状态"
            value={filters.state}
            onChange={(state) => update({ state })}
            options={[
              ...(disabledOnly ? [] : [{ label: "全部状态", value: "" }]),
              ...options.map(([value, label]) => ({
                value,
                label: value === "disabled" ? "全部封禁" : label,
              })),
            ]}
          />
          <Select
            aria-label="账户类型"
            value={filters.kind}
            onChange={(kind) => update({ kind })}
            options={[
              { label: "全部类型", value: "" },
              ...Object.entries(accountKinds).map(([value, label]) => ({ value, label })),
            ]}
          />
          <Button
            onClick={() => {
              setTerm("");
              navigate(section);
            }}
            disabled={!params.size && !term}
          >
            重置
          </Button>
        </div>
        <Table<User>
          rowKey="userID"
          dataSource={list.data}
          loading={list.loading}
          pagination={false}
          showHeader={!compact}
          scroll={compact ? undefined : { x: disabledOnly ? 990 : 910 }}
          locale={{
            emptyText: (
              <Empty
                description={
                  disabledOnly ? "没有符合条件的封禁记录" : "没有找到用户，请调整查询条件"
                }
              />
            ),
          }}
          columns={
            compact
              ? [
                  {
                    key: "summary",
                    render: (_, user) => (
                      <div className="compact-record">
                        <div>
                          {identity(user)}
                          {status(user)}
                        </div>
                        <div>
                          <span className="secondary">
                            {disabledOnly
                              ? user.disableReason
                                ? reasonLabels[user.disableReason]
                                : "原因未记录"
                              : (accountKinds[user.accountKind] ?? user.accountKind) +
                                " · " +
                                user.activeDevices +
                                " 台有效设备"}
                          </span>
                          {actions(user)}
                        </div>
                        {disabledOnly && user.disabledUntil && (
                          <span className="secondary">{date(user.disabledUntil)} 到期</span>
                        )}
                      </div>
                    ),
                  },
                ]
              : [
                  {
                    title: "用户",
                    key: "user",
                    width: 198,
                    fixed: "start",
                    render: (_, user) => identity(user),
                  },
                  { title: "状态", key: "state", width: 108, render: (_, user) => status(user) },
                  ...(disabledOnly
                    ? [
                        {
                          title: "处理原因",
                          dataIndex: "disableReason",
                          render: (value?: User["disableReason"]) =>
                            value ? reasonLabels[value] : "未记录",
                        },
                        { title: "封禁时间", dataIndex: "disabledAt", render: date },
                        {
                          title: "到期时间",
                          dataIndex: "disabledUntil",
                          render: (value?: string) => (value ? date(value) : "永久"),
                        },
                      ]
                    : [
                        {
                          title: "账户类型",
                          dataIndex: "accountKind",
                          width: 104,
                          render: (value: string) => accountKinds[value] ?? value,
                        },
                        {
                          title: "有效设备",
                          key: "device",
                          width: 98,
                          render: (_: unknown, user: User) => (
                            <Button
                              type="link"
                              aria-label={"查看 " + user.publicHandle + " 的设备"}
                              onClick={() => navigate("devices", { userID: user.userID })}
                            >
                              {user.activeDevices}
                            </Button>
                          ),
                        },
                        { title: "注册时间", dataIndex: "createdAt", width: 166, render: date },
                      ]),
                  {
                    title: "用户 ID",
                    dataIndex: "userID",
                    width: 202,
                    render: (value) => <CopyID value={value} />,
                  },
                  {
                    title: "操作",
                    key: "actions",
                    width: operator ? 112 : 76,
                    fixed: "end",
                    render: (_, user) => actions(user),
                  },
                ]
          }
        />
        <Pagination
          paging={paging}
          loading={list.loading}
          next={list.data?.length === pageSize ? list.data.at(-1)?.userID : undefined}
        />
      </Card>
      {selected && <Details id={selected} onClose={() => setSelected(undefined)} />}
    </section>
  );
}

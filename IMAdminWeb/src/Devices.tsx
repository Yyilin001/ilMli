import { useState } from "react";
import { Button, Card, Empty, Grid, Input, Select, Table, Tag, Typography } from "antd";
import { DesktopOutlined, MobileOutlined } from "@ant-design/icons";
import type { Device, DevicePage } from "./api";
import { useOperations } from "./OperationCenter";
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

const platformNames: Record<string, string> = {
  ios: "iOS",
  ipados: "iPadOS",
  mac: "macOS",
  macos: "macOS",
  android: "Android",
};
function deviceStatus(device: Device) {
  switch (device.status) {
    case "active":
      return <Tag color="green">有效</Tag>;
    case "expired":
      return <Tag>已过期</Tag>;
    case "revoked":
      return <Tag color="orange">已撤销</Tag>;
  }
}

export default function Devices({ params }: { params: URLSearchParams }) {
  const { revision, operator, blocked, confirm } = useOperations();
  const compact = Grid.useBreakpoint().md === false;
  const paging = usePaging();
  const filters = {
    userID: params.get("userID") ?? "",
    q: params.get("q") ?? "",
    status: params.get("status") ?? "",
  };
  const [term, setTerm] = useState(filters.q);
  const list = useQuery<DevicePage>(
    "/devices" + queryString({ ...filters, limit: String(pageSize), after: paging.cursor }),
    revision,
  );
  const update = (changes: Partial<typeof filters>) => {
    paging.reset();
    navigate("devices", { ...filters, q: term.trim(), ...changes });
  };
  function identity(device: Device) {
    const platform = device.platform.toLowerCase();
    return (
      <div className="identity-row">
        <span className="device-icon">
          {platform.startsWith("mac") ? <DesktopOutlined /> : <MobileOutlined />}
        </span>
        <div>
          <strong>{device.displayName || "未命名设备"}</strong>
          <div className="secondary-handle">
            {platformNames[platform] ?? device.platform} ·{" "}
            {device.clientVersion ? "v" + device.clientVersion : "版本未上报"}
          </div>
        </div>
      </div>
    );
  }
  function account(device: Device) {
    return <a href={"#users" + queryString({ q: device.userID })}>@{device.publicHandle}</a>;
  }
  function online(device: Device) {
    return device.online == null ? (
      <Typography.Text type="secondary">未知</Typography.Text>
    ) : device.online ? (
      <Tag color="green">在线</Tag>
    ) : (
      <Tag>离线</Tag>
    );
  }
  function actions(device: Device) {
    return (
      <div className="row-actions">
        <Button type="link" onClick={() => navigate("audit", { userID: device.userID })}>
          审计
        </Button>
        {operator && (
          <Button
            type="link"
            danger
            disabled={blocked || device.status !== "active" || !device.sessionVersion}
            onClick={() => confirm({ ...device, action: "device_revoke" })}
          >
            强制下线
          </Button>
        )}
      </div>
    );
  }
  return (
    <section aria-label="设备管理">
      <PageHeading
        title="设备管理"
        subtitle="登录凭据与网关连接分别显示。未取得连接信息时，在线状态显示为未知。"
        {...list}
      />
      <QueryError {...list} />
      <Card className="data-card">
        <div className="table-toolbar">
          <Input.Search
            aria-label="搜索设备"
            placeholder="公开账号、设备名称或 ID"
            allowClear
            value={term}
            onChange={(event) => setTerm(event.target.value)}
            enterButton="查询"
            onSearch={(value) => update({ q: value.trim() })}
          />
          <Select
            aria-label="凭据状态"
            value={filters.status}
            onChange={(status) => update({ status })}
            options={[
              { value: "", label: "全部凭据" },
              { value: "active", label: "有效" },
              { value: "expired", label: "已过期" },
              { value: "revoked", label: "已撤销" },
            ]}
          />
          <Button
            onClick={() => {
              setTerm("");
              navigate("devices");
            }}
            disabled={!params.size && !term}
          >
            重置
          </Button>
        </div>
        {filters.userID && (
          <div className="filter-summary">
            <Tag closable onClose={() => update({ userID: "" })}>
              用户 ID　{filters.userID}
            </Tag>
          </div>
        )}
        <Table<Device>
          rowKey={(device) => device.userID + device.deviceID}
          dataSource={list.data?.items}
          loading={list.loading}
          pagination={false}
          showHeader={!compact}
          scroll={compact ? undefined : { x: 975 }}
          locale={{ emptyText: <Empty description="没有符合条件的设备" /> }}
          expandable={{
            expandedRowRender: (device) => (
              <div className="detail-grid">
                <div>
                  设备 ID　
                  <CopyID value={device.deviceID} />
                </div>
                <div>
                  用户 ID　
                  <CopyID value={device.userID} />
                </div>
                <div>登记时间　{date(device.createdAt)}</div>
                {compact && <div>凭据到期　{date(device.sessionExpiresAt)}</div>}
                {device.revokedAt && <div>撤销时间　{date(device.revokedAt)}</div>}
              </div>
            ),
          }}
          columns={
            compact
              ? [
                  {
                    key: "summary",
                    render: (_, device) => (
                      <div className="compact-record">
                        <div>
                          {identity(device)}
                          {online(device)}
                        </div>
                        <div>
                          {account(device)}
                          <span>登录凭据　{deviceStatus(device)}</span>
                        </div>
                        <span className="secondary">最近活跃　{date(device.lastActiveAt)}</span>
                        {actions(device)}
                      </div>
                    ),
                  },
                ]
              : [
                  {
                    title: "设备",
                    key: "device",
                    width: 194,
                    render: (_, device) => identity(device),
                  },
                  {
                    title: "公开账号",
                    key: "user",
                    width: 124,
                    render: (_, device) => account(device),
                  },
                  {
                    title: "连接状态",
                    key: "online",
                    width: 100,
                    render: (_, device) => online(device),
                  },
                  {
                    title: "登录凭据",
                    key: "session",
                    width: 100,
                    render: (_, device) => deviceStatus(device),
                  },
                  { title: "最近活跃", dataIndex: "lastActiveAt", width: 146, render: date },
                  { title: "凭据到期", dataIndex: "sessionExpiresAt", width: 146, render: date },
                  {
                    title: "操作",
                    key: "action",
                    width: operator ? 142 : 80,
                    fixed: "end",
                    render: (_, device) => actions(device),
                  },
                ]
          }
        />
        <Pagination paging={paging} loading={list.loading} next={list.data?.next} />
      </Card>
    </section>
  );
}

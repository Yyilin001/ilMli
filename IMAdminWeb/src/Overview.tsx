import {
  ArrowRightOutlined,
  CloudOutlined,
  DesktopOutlined,
  MessageOutlined,
  PhoneOutlined,
  TeamOutlined,
  WifiOutlined,
} from "@ant-design/icons";
import { Alert, Card, Progress, Skeleton, Tag, Typography } from "antd";
import type { Overview as Snapshot } from "./api";
import { useMonitoring } from "./ServiceMonitoring";
import { date, PageHeading, QueryError, useQuery } from "./shared";
import { useOperations } from "./OperationCenter";

const format = (n?: number) => (n === undefined || n === null ? "未知" : n.toLocaleString("zh-CN"));
function size(bytes: number) {
  const units = ["B", "KiB", "MiB", "GiB", "TiB", "PiB"];
  let power = 0;
  while (bytes >= 1024 && power < units.length - 1) {
    bytes /= 1024;
    power++;
  }
  return bytes.toLocaleString("zh-CN", { maximumFractionDigits: 2 }) + " " + units[power];
}

function Metrics({ data }: { data: Snapshot }) {
  const cards = [
    {
      title: "注册用户",
      value: format(data.registeredUsers),
      icon: <TeamOutlined />,
      hint: "含已封禁的普通账号",
      href: "#users?kind=regular",
    },
    {
      title: "在线用户",
      value: format(data.onlineUsers),
      icon: <WifiOutlined />,
      hint: data.onlineUsers == null ? "暂未取得在线数据" : "当前连接网关的用户",
    },
    {
      title: "有效设备",
      value: format(data.activeDevices),
      icon: <DesktopOutlined />,
      hint: "登录凭据仍然有效",
      href: "#devices?status=active",
    },
    {
      title: "资源占用",
      value: size(data.resourceBytes),
      icon: <CloudOutlined />,
      hint: "活跃资源总大小",
    },
  ];
  return (
    <div className="metric-grid">
      {cards.map(({ title, value, icon, hint, href }) => {
        const body = (
          <>
            <div className="metric-label">
              {icon}
              {title}
              {href && <ArrowRightOutlined />}
            </div>
            <strong>{value}</strong>
            <span>{hint}</span>
          </>
        );
        return href ? (
          <a className="metric" key={title} href={href}>
            {body}
          </a>
        ) : (
          <div className="metric" key={title}>
            {body}
          </div>
        );
      })}
    </div>
  );
}

function Activity({ data }: { data: Snapshot }) {
  const rate =
    data.callAttempts > 0
      ? Math.round((1000 * data.connectedCalls) / data.callAttempts) / 10
      : null;
  return (
    <Card title="通信情况" extra={<Tag>近 24 小时</Tag>} className="activity">
      <div className="activity-item">
        <span>
          <MessageOutlined /> 消息量
        </span>
        <strong>{format(data.messageCount)}</strong>
      </div>
      <div className="activity-item">
        <div>
          <span>
            <PhoneOutlined /> 通话次数
          </span>
          <strong>{format(data.callAttempts)}</strong>
          <div className="secondary">已接通 {format(data.connectedCalls)} 次</div>
        </div>
        <div className="call-rate">
          <Progress
            type="circle"
            size={94}
            percent={rate ?? 0}
            strokeColor="var(--accent)"
            format={() => (rate === null ? "—" : rate + "%")}
          />
          <div className="secondary">{rate === null ? "暂无通话" : "接通率"}</div>
        </div>
      </div>
    </Card>
  );
}

export function Overview() {
  const { revision } = useOperations();
  const summary = useQuery<Snapshot>("/overview", revision);
  const { loading, refresh, stale, snapshot, currentServices, healthy, pendingAvailable, clock } =
    useMonitoring();
  const unavailable = stale || !snapshot;
  return (
    <section aria-label="数据概览">
      <PageHeading
        title="数据概览"
        subtitle={
          summary.data
            ? "业务数据采集于 " + date(summary.data.sampledAt)
            : "注册、连接与近 24 小时通信情况"
        }
        loading={summary.loading || loading}
        reload={() => {
          summary.reload();
          void refresh();
        }}
      />
      <QueryError {...summary} />
      {summary.loading && (
        <Card>
          <Skeleton active paragraph={{ rows: 2 }} />
        </Card>
      )}
      {summary.data && <Metrics data={summary.data} />}
      <div className="overview-panels">
        {summary.data && <Activity data={summary.data} />}
        <Card
          title="服务状态"
          extra={
            <a href="#monitoring">
              查看监控 <ArrowRightOutlined />
            </a>
          }
        >
          {unavailable ? (
            loading ? (
              <Skeleton active />
            ) : (
              <Alert type="warning" showIcon title="暂时无法确认服务状态" />
            )
          ) : (
            <>
              <div className="service-summary">
                <Typography.Text type="secondary">
                  已接入的服务中有 {healthy} / {currentServices.length} 项正常
                </Typography.Text>
                <Typography.Text type="secondary">{date(snapshot.sampledAt)}</Typography.Text>
              </div>
              <div className="check-list">
                {snapshot.services.map((item) => {
                  const status =
                    item.status !== "not_deployed" &&
                    item.checkedAt &&
                    clock - Date.parse(item.checkedAt) > 30000
                      ? "unavailable"
                      : item.status;
                  return (
                    <div key={item.id}>
                      <span className={"dot " + status} />
                      {item.name}
                      <span className="secondary">
                        {
                          {
                            healthy: "正常",
                            unhealthy: "异常",
                            not_deployed: "未部署",
                            unavailable: "未知",
                          }[status]
                        }
                      </span>
                    </div>
                  );
                })}
              </div>
            </>
          )}
          <a className="pending-link" href="#audit?action=account_disable&outcome=pending">
            待确认的禁用操作 <b>{pendingAvailable ? snapshot?.pendingDisables : "未知"}</b>
            <ArrowRightOutlined />
          </a>
        </Card>
      </div>
    </section>
  );
}

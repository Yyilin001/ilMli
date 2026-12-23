import { lazy, Suspense, useEffect, useState, type ReactNode } from "react";
import { App, Avatar, Button, Drawer, Menu, Spin, Tag } from "antd";
import {
  AppstoreOutlined,
  AuditOutlined,
  CloudServerOutlined,
  FileProtectOutlined,
  DesktopOutlined,
  LogoutOutlined,
  MenuOutlined,
  SafetyOutlined,
  TeamOutlined,
} from "@ant-design/icons";
import { api, errorMessage, type Identity } from "./api";
import { OperationCenter } from "./OperationCenter";
import { navigate, titles, useAdminRoute, type Section } from "./routes";
import { date } from "./shared";
import { Overview } from "./Overview";

import { ServiceMonitoring as Monitoring } from "./ServiceMonitoring";
const Users = lazy(() => import("./Users"));
const Devices = lazy(() => import("./Devices"));
const Compliance = lazy(() => import("./compliance/Center"));
const AuditLog = lazy(() => import("./AuditLog"));

const icons: Record<Section, ReactNode> = {
  overview: <AppstoreOutlined />,
  monitoring: <CloudServerOutlined />,
  users: <TeamOutlined />,
  devices: <DesktopOutlined />,
  disabled: <SafetyOutlined />,
  audit: <AuditOutlined />,
  cases: <FileProtectOutlined />,
  complianceAudit: <AuditOutlined />,
};

const roles: Record<Identity["role"], string> = {
  viewer: "只读",
  operator: "操作员",
  investigator: "调查员",
  approver: "审批员",
  auditor: "审计员",
};

const regularGroups: { label: string; keys: Section[] }[] = [
  { label: "工作台", keys: ["overview", "monitoring"] },
  { label: "用户中心", keys: ["users", "devices", "disabled"] },
  { label: "安全管理", keys: ["audit"] },
];

function Page({ section, params }: ReturnType<typeof useAdminRoute>) {
  switch (section) {
    case "overview":
      return <Overview />;
    case "monitoring":
      return <Monitoring />;
    case "users":
    case "disabled":
      return <Users disabledOnly={section === "disabled"} params={params} />;
    case "devices":
      return <Devices params={params} />;
    case "audit":
      return <AuditLog params={params} />;
  }
}

export default function Workspace({
  identity,
  onLogout,
  toggle,
}: {
  identity: Identity;
  onLogout: () => void;
  toggle: ReactNode;
}) {
  const { message } = App.useApp();
  const route = useAdminRoute();
  const compliance = ["investigator", "approver", "auditor"].includes(identity.role);
  const groups: typeof regularGroups = compliance
    ? [
        {
          label: "合规中心",
          keys: identity.role === "auditor" ? ["cases", "complianceAudit"] : ["cases"],
        },
      ]
    : regularGroups;
  const section = groups.some((group) => group.keys.includes(route.section))
    ? route.section
    : groups[0].keys[0];
  const [showMenu, setShowMenu] = useState(false);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    if (section !== route.section || (compliance && route.hash.includes("?"))) {
      location.replace("#" + section);
    }
    document.title = titles[section] + " · IM 管理中心";
    window.scrollTo(0, 0);
    return () => {
      document.title = "IM 管理中心";
    };
  }, [route.hash, route.section, compliance, section]);

  const menu = (
    <>
      <a
        className="sidebar-brand"
        href={"#" + groups[0].keys[0]}
        onClick={() => setShowMenu(false)}
      >
        <span className="brand-mark small">IM</span>管理中心
      </a>
      <Menu
        mode="inline"
        selectedKeys={[section]}
        items={groups.map((group) => ({
          type: "group",
          label: group.label,
          children: group.keys.map((key) => ({ key, label: titles[key], icon: icons[key] })),
        }))}
        onClick={({ key }) => {
          navigate(key as Section);
          setShowMenu(false);
        }}
      />
      <div className="sidebar-foot">
        会话到期时间
        <br />
        {date(identity.expiresAt)}
      </div>
    </>
  );

  async function logout() {
    setBusy(true);
    try {
      await api("/logout", {});
      onLogout();
    } catch (error) {
      void message.error(errorMessage(error));
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="workspace">
      <aside className="sidebar">{menu}</aside>
      <Drawer
        open={showMenu}
        onClose={() => setShowMenu(false)}
        placement="left"
        size={246}
        destroyOnHidden
        className="menu-drawer"
        title="导航"
      >
        {menu}
      </Drawer>
      <div className="work-area">
        <header className="topbar">
          <Button
            className="menu-toggle"
            type="text"
            aria-label="打开导航"
            icon={<MenuOutlined />}
            onClick={() => setShowMenu(true)}
          />
          <div className="breadcrumb">
            {groups.find((g) => g.keys.includes(section))?.label}
            <span>/</span>
            <strong>{titles[section]}</strong>
          </div>
          <div className="top-actions">
            {toggle}
            <div className="profile" title={"会话到期时间 " + date(identity.expiresAt)}>
              <Avatar size={30}>{identity.username[0].toUpperCase()}</Avatar>
              <span className="account-name">{identity.username}</span>
              <Tag variant="filled">{roles[identity.role]}</Tag>
            </div>
            <Button
              type="text"
              icon={<LogoutOutlined />}
              aria-label="退出"
              loading={busy}
              onClick={() => void logout()}
            >
              退出
            </Button>
          </div>
        </header>
        <main className="content">
          <Suspense
            fallback={
              <div className="monitor-loading">
                <Spin />
              </div>
            }
          >
            {compliance ? (
              <Compliance key={section} identity={identity} audit={section === "complianceAudit"} />
            ) : (
              <OperationCenter identity={identity}>
                <Page
                  key={route.hash}
                  section={section}
                  hash={route.hash}
                  params={section === route.section ? route.params : new URLSearchParams()}
                />
              </OperationCenter>
            )}
          </Suspense>
        </main>
      </div>
    </div>
  );
}

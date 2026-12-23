import { lazy, Suspense, useEffect, useState } from "react";
import { createRoot } from "react-dom/client";
import { Alert, App, Button, ConfigProvider, Spin, Typography, theme } from "antd";
import { MoonOutlined, SunOutlined } from "@ant-design/icons";
import zhCN from "antd/locale/zh_CN";
import "dayjs/locale/zh-cn";
import dayjs from "dayjs";
import { api, ApiError, errorMessage, type Identity } from "./api";
import { Login } from "./Login";
import "./style.css";

const Workspace = lazy(() => import("./Workspace"));
dayjs.locale("zh-cn");

const themeKey = "im-admin-theme";

function initialDarkMode() {
  try {
    const saved = localStorage.getItem(themeKey);
    if (saved === "light" || saved === "dark") return saved === "dark";
  } catch {
    /* 禁用本地存储时仍可手动切换。 */
  }
  return window.matchMedia("(prefers-color-scheme: dark)").matches;
}

function Root() {
  const [dark, setDark] = useState(initialDarkMode);
  const [identity, setIdentity] = useState<Identity | null>(null);
  const [expired, setExpired] = useState(false);
  const [checking, setChecking] = useState(true);
  const [startupError, setStartupError] = useState("");

  useEffect(() => {
    const mode = dark ? "dark" : "light";
    document.documentElement.dataset.theme = mode;
    try {
      localStorage.setItem(themeKey, mode);
    } catch {
      /* 本次会话仍保留外观设置。 */
    }
  }, [dark]);

  function endSession(hasExpired: boolean) {
    setIdentity(null);
    setExpired(hasExpired);
    // 共享工作台只保留栏目，不向下一位管理员带入上一位的筛选条件。
    if (location.hash.includes("?")) location.replace(location.hash.split("?")[0]);
  }

  async function check() {
    setChecking(true);
    setStartupError("");
    try {
      setIdentity(await api<Identity>("/session"));
    } catch (error) {
      if (!(error instanceof ApiError && error.status === 401))
        setStartupError(errorMessage(error));
    } finally {
      setChecking(false);
    }
  }

  useEffect(() => {
    void check();
    const expire = () => endSession(true);
    window.addEventListener("admin-session-expired", expire);
    return () => window.removeEventListener("admin-session-expired", expire);
  }, []);
  useEffect(() => {
    if (!identity) return;
    const timer = setTimeout(
      () => endSession(true),
      Math.max(0, Date.parse(identity.expiresAt) - Date.now()),
    );
    return () => clearTimeout(timer);
  }, [identity]);

  const toggle = (
    <Button
      shape="circle"
      type="text"
      icon={dark ? <SunOutlined /> : <MoonOutlined />}
      aria-label={dark ? "切换至浅色模式" : "切换至深色模式"}
      title={dark ? "切换至浅色模式" : "切换至深色模式"}
      onClick={() => setDark((d) => !d)}
    />
  );
  return (
    <ConfigProvider
      locale={zhCN}
      button={{ autoInsertSpace: false }}
      theme={{
        algorithm: dark ? theme.darkAlgorithm : theme.defaultAlgorithm,
        token: {
          colorPrimary: dark ? "#46c6a5" : "#116859",
          colorLink: dark ? "#51d5b8" : "#116859",
          colorText: dark ? "#ebf2f0" : "#192f2c",
          colorTextSecondary: dark ? "#a3b6b3" : "#576e69",
          colorBgLayout: dark ? "#101817" : "#f4f7f6",
          colorBgContainer: dark ? "#192423" : "#fff",
          colorBorderSecondary: dark ? "#2d3b39" : "#e5ebe9",
          borderRadius: 8,
          borderRadiusLG: 14,
          controlHeight: 36,
          fontFamily: 'Inter, -apple-system, BlinkMacSystemFont, "PingFang SC", sans-serif',
        },
        components: {
          Menu: { itemHeight: 44, itemSelectedBg: dark ? "#1f413a" : "#e4f4ef" },
          Table: { headerBg: dark ? "#202e2b" : "#f7f9f8", headerSplitColor: "transparent" },
        },
      }}
    >
      <App message={{ maxCount: 1 }}>
        {!identity && <div className="login-theme">{toggle}</div>}
        {checking ? (
          <main className="loading-page">
            <Spin size="large" />
            <Typography.Text>正在检查登录状态…</Typography.Text>
          </main>
        ) : startupError ? (
          <main className="loading-page">
            <Alert type="error" title="无法连接管理服务" description={startupError} />
            <Button onClick={() => void check()}>重新连接</Button>
          </main>
        ) : identity ? (
          <Suspense
            fallback={
              <div className="loading-page">
                <Spin />
              </div>
            }
          >
            <Workspace
              key={identity.username}
              identity={identity}
              toggle={toggle}
              onLogout={() => endSession(false)}
            />
          </Suspense>
        ) : (
          <Login
            onLogin={(user) => {
              setExpired(false);
              setIdentity(user);
            }}
            expired={expired}
          />
        )}
      </App>
    </ConfigProvider>
  );
}
createRoot(document.getElementById("root")!).render(<Root />);

import { useState } from "react";
import { Alert, Button, Card, Form, Input, Typography } from "antd";
import { api, errorMessage, type Identity } from "./api";

const { Title, Text, Paragraph } = Typography;
export function Login({
  onLogin,
  expired,
}: {
  onLogin: (identity: Identity) => void;
  expired: boolean;
}) {
  const [otpEnabled, setOtpEnabled] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  return (
    <main className="login-page">
      <div className="login-intro">
        <div className="brand-mark">IM</div>
        <Text className="eyebrow">管理中心</Text>
        <Title>IM 管理工作台</Title>
        <Paragraph>查看服务运行情况，管理账号与设备，追踪操作结果。</Paragraph>
      </div>
      <Card className="login-card">
        <Title level={3}>管理员登录</Title>
        <Paragraph type="secondary">请输入管理员凭据，普通 IM 账号无法登录。</Paragraph>
        {expired && !error && (
          <Alert type="info" showIcon title="管理会话已失效，请重新登录" className="block-gap" />
        )}
        {error && <Alert type="error" showIcon title={error} className="block-gap" />}
        <Form
          layout="vertical"
          onFinish={async (values: { username: string; password: string; otp?: string }) => {
            setBusy(true);
            setError("");
            try {
              onLogin(
                await api<Identity>(otpEnabled ? "/compliance/login" : "/login", {
                  username: values.username.trim(),
                  password: values.password,
                  ...(otpEnabled ? { otp: values.otp } : {}),
                }),
              );
            } catch (error) {
              setError(errorMessage(error));
            } finally {
              setBusy(false);
            }
          }}
        >
          <Form.Item
            label="管理员账号"
            name="username"
            rules={[{ required: true, whitespace: true, message: "请输入管理员账号" }]}
          >
            <Input autoComplete="username" autoFocus maxLength={64} placeholder="输入管理员账号" />
          </Form.Item>
          <Form.Item
            label="密码"
            name="password"
            rules={[{ required: true, message: "请输入密码" }]}
          >
            <Input.Password
              autoComplete="current-password"
              maxLength={1024}
              placeholder="输入密码"
            />
          </Form.Item>
          <Button
            type="link"
            style={{ padding: 0, marginBottom: 12 }}
            aria-expanded={otpEnabled}
            onClick={() => setOtpEnabled((visible) => !visible)}
          >
            {otpEnabled ? "收起动态码" : "使用动态码登录合规中心"}
          </Button>
          {otpEnabled && (
            <Form.Item
              name="otp"
              label="动态码"
              preserve={false}
              rules={[{ required: true, pattern: /^[0-9]{6}$/, message: "请输入 6 位动态码" }]}
            >
              <Input
                inputMode="numeric"
                autoComplete="one-time-code"
                maxLength={6}
                placeholder="验证器中的 6 位数字"
              />
            </Form.Item>
          )}
          <Button
            aria-label="登录工作台"
            type="primary"
            htmlType="submit"
            loading={busy}
            block
            size="large"
          >
            登录工作台
          </Button>
        </Form>
        <Text type="secondary" className="login-note">
          登录及管理操作会留存审计记录。
        </Text>
      </Card>
    </main>
  );
}

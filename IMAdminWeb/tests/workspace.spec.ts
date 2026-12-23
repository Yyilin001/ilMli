import { test, expect, type Page } from "@playwright/test";
import type { Audit, Device, User } from "../src/api";

const userID = "c8569cf8-7d11-48be-aea5-c5ae2fae6624";
const operationID = "e618f4c3-23e7-42e5-8d0d-07f3b4dbccd4";
const now = () => new Date().toISOString();
const future = () => new Date(Date.now() + 86400000).toISOString();
async function preview(page: Page, name: string) {
  if (name.endsWith("restore") || name.endsWith("revoke")) {
    await page.getByRole("dialog").getByRole("button", { name: "取消", exact: true }).hover();
  }
  await page.screenshot({
    path: "test-results/admin-" + name + "-preview.png",
    animations: "disabled",
    fullPage: true,
  });
}
const user: User = {
  userID,
  publicHandle: "alice",
  displayName: "林小雨",
  state: "active",
  accountKind: "regular",
  createdAt: "2026-11-15T06:22:56Z",
  activeDevices: 2,
};
const device: Device = {
  userID,
  deviceID: "18d68fb8-b6a3-4f89-a92b-773c32f37778",
  sessionVersion: "0000000000000034",
  publicHandle: "alice",
  displayName: "小雨的 iPhone",
  platform: "ios",
  clientVersion: "1.3.2",
  status: "active",
  online: true,
  createdAt: user.createdAt,
  lastActiveAt: now(),
  sessionExpiresAt: future(),
};

async function workspace(page: Page, role: "viewer" | "operator" = "operator") {
  const changes: { path: string; body: any }[] = [];
  const audits: Audit[] = [];
  let current = { ...user };
  let currentDevice = { ...device };
  const queries: URL[] = [];
  await page.route("**/admin/api/**", async (route) => {
    const request = route.request();
    const url = new URL(request.url());
    const query = url.searchParams;
    const path = url.pathname.slice("/admin/api".length);
    const reply = (json: unknown, status = 200) => route.fulfill({ json, status });
    expect(request.headers()["x-im-admin"]).toBe("1");
    if (request.method() === "POST") {
      expect(role).toBe("operator");
      const body = request.postDataJSON();
      changes.push({ path, body });
      const receipt: Audit = {
        principal: "admin:ops.primary",
        sequence: String(changes.length),
        targetUserID: userID,
        operationID: body.operationID,
        occurredAt: now(),
        completedAt: now(),
        action: "",
        outcome: "",
        ...body,
      };
      if (path === "/users/" + userID + "/disable") {
        receipt.action = "account_disable";
        receipt.outcome = "disabled";
        current = {
          ...current,
          state: "suspended",
          disabledAt: now(),
          disabledUntil: future(),
          disableOperationID: body.operationID,
          disableReason: body.reason,
        };
      } else if (path === "/users/" + userID + "/restore") {
        receipt.action = "account_restore";
        receipt.outcome = "restored";
        current = { ...user };
      } else if (path === "/users/" + userID + "/devices/" + device.deviceID + "/revoke") {
        receipt.action = "device_revoke";
        receipt.outcome = "revoked";
        receipt.deviceID = device.deviceID;
        currentDevice = { ...device, revokedAt: now(), status: "revoked", online: false };
      } else return reply({ code: "invalid_input" }, 400);
      const pending = audits.findIndex((row) => row.operationID === receipt.operationID);
      if (pending < 0) audits.unshift(receipt);
      else audits[pending] = receipt;
      return reply(receipt);
    }
    queries.push(url);
    switch (path) {
      case "/session":
        return reply({ role, username: "ops.primary", expiresAt: future() });
      case "/overview":
        return reply({
          sampledAt: now(),
          registeredUsers: 7820,
          activeDevices: 211,
          messageCount: 38264,
          resourceBytes: 1729832448,
          callAttempts: 50,
          connectedCalls: 47,
        });
      case "/monitoring":
        return reply({
          mode: "deployment",
          sampledAt: now(),
          startedAt: now(),
          pendingDisables: "2",
          services: [
            "管理 API",
            "PostgreSQL",
            "策略服务",
            "账户服务",
            "消息网关",
            "Actor 集群",
          ].map((name, i) => ({
            id: String(i),
            name,
            status: i === 2 ? "unavailable" : "healthy",
            detail: "测试",
            checkedAt: now(),
          })),
        });
      case "/users":
        return reply(query.get("state") === "disabled" && !current.disabledAt ? [] : [current]);
      case "/users/" + userID:
        return reply(current);
      case "/devices":
        return reply({
          items: [
            currentDevice,
            {
              ...device,
              deviceID: "1ea2d49e-90ec-4f02-bd65-c95d66f30a5d",
              platform: "android",
              displayName: "Pixel",
              clientVersion: undefined,
              status: "expired",
              online: undefined,
            },
          ],
        });
      case "/audit":
        return reply(audits);
      default:
        return reply({ code: "not_found" }, 404);
    }
  });
  return { changes, queries, audits };
}

test("概览使用真实响应，缺失在线数不补零，跳转待确认审计保留筛选条件", async ({ page }) => {
  const { queries } = await workspace(page);
  await page.goto("/");
  await expect(page.getByRole("heading", { name: "数据概览" })).toBeVisible();
  await expect(page.getByText("在线用户").locator("..")).toContainText("未知");
  await expect(page.getByText("94%")).toBeVisible();
  await expect(page.getByText("38,264")).toBeVisible();
  await expect(page.getByText("5 / 6", { exact: false })).toBeVisible();
  await preview(page, "overview");
  await page.getByRole("link", { name: /待确认的禁用操作/ }).click();
  await expect(page.getByText("没有符合条件的操作记录")).toBeVisible();
  const latest = queries.at(-1)!;
  expect(latest.searchParams.get("action")).toBe("account_disable");
  expect(latest.searchParams.get("outcome")).toBe("pending");
  await page.getByLabel("管理员", { exact: true }).fill("ops.primary");
  await page.getByRole("button", { name: "筛选", exact: true }).click();
  await expect.poll(() => queries.at(-1)?.searchParams.get("principal")).toBe("ops.primary");
  await page.reload();
  await expect(page.getByLabel("管理员", { exact: true })).toHaveValue("ops.primary");
  await page.getByRole("button", { name: "重置", exact: true }).click();
  await expect(page).toHaveURL(/#audit$/);
  await expect.poll(() => queries.at(-1)?.searchParams.has("outcome")).toBe(false);
});

test("临时封禁和解封均需输入公开账号，解封精确指向原封禁", async ({ page }) => {
  const { changes } = await workspace(page);
  await page.goto("/#users");
  await page.getByRole("button", { name: "禁用", exact: true }).click();
  const dialog = page.getByRole("dialog");
  await expect(dialog).toContainText("1 天");
  await expect(dialog).toContainText("当前头像将被清除，解封后需重新设置。");
  await dialog.getByLabel("输入公开账号「alice」确认").fill("alice");
  await dialog.getByRole("button", { name: "确认禁用" }).click();
  await expect(page.getByText("临时封禁", { exact: true })).toBeVisible();
  expect(changes[0].body).toMatchObject({ reason: "policy_enforcement", durationSeconds: 86400 });
  await page.getByRole("menuitem", { name: "封禁管理" }).click();
  await expect(page.getByText("违反平台规则")).toBeVisible();
  await page.getByRole("button", { name: "解封", exact: true }).click();
  await expect(dialog.getByRole("button", { name: "确认解封" })).toBeDisabled();
  await expect(dialog).toContainText("原有的资料可见性限制可能仍会保留。");
  await preview(page, "restore");
  await dialog.getByLabel("输入公开账号「alice」确认").fill("alice");
  await dialog.getByRole("button", { name: "确认解封" }).click();
  await expect(page.getByText("没有符合条件的封禁记录")).toBeVisible();
  expect(changes).toHaveLength(2);
  expect(changes[1].body.disableOperationID).toBe(changes[0].body.operationID);
  expect(changes[1].body.operationID).not.toBe(changes[0].body.operationID);
});

test("设备按用户查询，强制下线绑定设备版本，未上报信息保持未知", async ({ page }) => {
  const { queries, changes } = await workspace(page);
  await page.goto("/#users");
  await page.getByRole("button", { name: "详情", exact: true }).click();
  await expect(page.getByRole("button", { name: "查看设备", exact: true })).toBeVisible();
  await preview(page, "detail");
  await page.getByRole("button", { name: "查看设备", exact: true }).click();
  await expect(page.getByText(device.displayName)).toBeVisible();
  expect(queries.at(-1)?.searchParams.get("userID")).toBe(userID);
  await expect(page.getByText("iOS · v1.3.2")).toBeVisible();
  await expect(page.getByText("Android · 版本未上报")).toBeVisible();
  await expect(page.getByText("未知", { exact: true })).toBeVisible();
  await expect(
    page.getByRole("row").filter({ hasText: "Pixel" }).getByRole("button", { name: "强制下线" }),
  ).toBeDisabled();
  await page
    .getByRole("row")
    .filter({ hasText: device.displayName })
    .getByRole("button", { name: "强制下线" })
    .click();
  const dialog = page.getByRole("dialog");
  await expect(dialog.getByRole("button", { name: "确认下线" })).toBeDisabled();
  await preview(page, "revoke");
  await dialog.getByLabel("输入公开账号「alice」确认").fill("alice");
  await dialog.getByRole("button", { name: "确认下线" }).click();
  await expect(page.getByText("已撤销")).toBeVisible();
  expect(changes).toHaveLength(1);
  expect(changes[0].path).toBe("/users/" + userID + "/devices/" + device.deviceID + "/revoke");
  expect(changes[0].body.sessionVersion).toEqual(device.sessionVersion);
});

test("审计恢复只允许本人重试同一设备、同一版本、同一操作号的下线", async ({ page }) => {
  const { changes, audits } = await workspace(page);
  const pending: Audit = {
    sequence: "1",
    operationID,
    action: "device_revoke",
    principal: "admin:ops.primary",
    targetUserID: userID,
    deviceID: device.deviceID,
    sessionVersion: device.sessionVersion,
    occurredAt: now(),
    outcome: "pending",
  };
  audits.push(pending, { ...pending, principal: "admin:other", sequence: "2" });
  await page.goto("/#audit");
  await expect(page.getByText("结果待确认")).toHaveCount(2);
  for (const btn of await page.locator("button.ant-table-row-expand-icon").all()) await btn.click();
  await page.getByRole("button", { name: "接续原操作" }).click();
  await page.reload();
  await page.getByRole("button", { name: "重试原操作" }).click();
  await expect(page.getByRole("button", { name: "重试原操作" })).toHaveCount(0);
  expect(changes).toEqual([
    {
      path: "/users/" + userID + "/devices/" + device.deviceID + "/revoke",
      body: { operationID, sessionVersion: device.sessionVersion },
    },
  ]);
});

test("手机宽度可切换主题和页面，只读角色没有设备下线和封禁权限", async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 810 });
  await page.emulateMedia({ colorScheme: "light" });
  const { changes } = await workspace(page, "viewer");
  await page.goto("/");
  await page.getByRole("button", { name: "切换至深色模式" }).click();
  await page.reload();
  await expect(page.getByRole("button", { name: "切换至浅色模式" })).toBeVisible();
  await expect(page.getByText("94%")).toBeVisible();
  await preview(page, "mobile");
  await page.getByRole("button", { name: "打开导航" }).click();
  await page.getByRole("menuitem", { name: "设备管理" }).click();
  await expect(page.getByText(device.displayName)).toBeVisible();
  await expect(page.getByRole("button", { name: "强制下线" })).toHaveCount(0);
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(390);
  expect(changes).toHaveLength(0);
});

test("窄屏可在详情中核对并解封，再从设备列表下线，确认对话框不溢出", async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 810 });
  const { changes } = await workspace(page);
  const dialog = page.getByRole("dialog");
  await page.goto("/#users");
  await page.getByRole("button", { name: "禁用", exact: true }).click();
  await dialog.getByLabel("输入公开账号「alice」确认").fill("alice");
  await dialog.getByRole("button", { name: "确认禁用" }).click();
  await expect(page.getByText("临时封禁", { exact: true })).toBeVisible();
  await page.getByRole("button", { name: "详情", exact: true }).click();
  await expect(dialog).toContainText("违反平台规则");
  await preview(page, "mobile-detail");
  await dialog.getByRole("button", { name: "解封此账户" }).click();
  await expect(dialog.getByRole("button", { name: "确认解封" })).toBeInViewport();
  await preview(page, "mobile-restore");
  await dialog.getByLabel("输入公开账号「alice」确认").fill("alice");
  await dialog.getByRole("button", { name: "确认解封" }).click();
  await expect(page.getByText("正常", { exact: true })).toBeVisible();
  await page.goto("/#devices");
  const activeRow = page.getByRole("row").filter({ hasText: device.displayName });
  const revoke = activeRow.getByRole("button", { name: "强制下线" });
  await expect(revoke).toBeInViewport();
  await preview(page, "mobile-devices");
  await revoke.click();
  await expect(dialog.getByRole("button", { name: "确认下线" })).toBeInViewport();
  await expect(dialog).toContainText(device.deviceID);
  await preview(page, "mobile-revoke");
  await dialog.getByLabel("输入公开账号「alice」确认").fill("alice");
  await dialog.getByRole("button", { name: "确认下线" }).click();
  await expect(revoke).toBeDisabled();
  expect(changes).toHaveLength(3);
  await activeRow.getByRole("button", { name: "审计", exact: true }).click();
  await expect(page.getByText("已下线", { exact: true })).toBeVisible();
  await expect(page.getByRole("row").filter({ hasText: "已下线" }).first()).toContainText(userID);
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(390);
});

test("设备回执版本不符时保留原操作，查询到目标已变更后不再下线", async ({ page }) => {
  await workspace(page);
  let receipt: Audit | undefined;
  let writes = 0;
  await page.route("**/admin/api/users/*/devices/*/revoke", async (route) => {
    writes++;
    const body = route.request().postDataJSON();
    receipt = {
      ...body,
      targetUserID: userID,
      action: "device_revoke",
      principal: "admin:ops.primary",
      sequence: "9",
      deviceID: device.deviceID,
      occurredAt: now(),
      outcome: "stale",
    };
    await route.fulfill({
      json: { ...receipt, sessionVersion: "0000000000000035", outcome: "revoked" },
    });
  });
  await page.route("**/admin/api/audit/*", async (route) => {
    expect(route.request().url()).toMatch("/audit/" + receipt?.operationID);
    await route.fulfill({ json: receipt });
  });
  await page.goto("/#devices");
  const revoke = page
    .getByRole("row")
    .filter({ hasText: device.displayName })
    .getByRole("button", { name: "强制下线" });
  await revoke.click();
  const dialog = page.getByRole("dialog");
  await dialog.getByLabel("输入公开账号「alice」确认").fill("alice");
  await dialog.getByRole("button", { name: "确认下线" }).click();
  await expect(page.getByText("返回的审计记录与原操作不符", { exact: false })).toBeVisible();
  await expect(revoke).toBeDisabled();
  await page.getByRole("button", { name: "查询结果" }).click();
  await expect(page.getByText("目标已发生变化", { exact: false })).toBeVisible();
  await expect(page.getByRole("button", { name: "重试原操作" })).toHaveCount(0);
  await expect(revoke).toBeEnabled();
  expect(writes).toBe(1);
});

test("审计日期按浏览器本地时区覆盖起止当天，逆序日期不会发起查询", async ({ page }) => {
  const { queries } = await workspace(page);
  await page.goto("/#audit");
  await expect(page.getByText("没有符合条件的操作记录")).toBeVisible();
  const [first, last] = await page.evaluate(() => {
    const today = new Date();
    return [
      new Date(today.getFullYear(), today.getMonth(), 8).toISOString(),
      new Date(today.getFullYear(), today.getMonth(), 13).toISOString(),
    ];
  });
  async function pick(label: string, day: string) {
    await page.getByLabel(label, { exact: true }).click();
    const calendar = page.locator(".ant-picker-dropdown:visible");
    await calendar.locator(".ant-picker-cell-in-view").getByText(day, { exact: true }).click();
    await expect(calendar).toHaveCount(0);
  }
  await pick("开始日期", "8");
  await pick("截止日期", "7");
  await page.getByRole("button", { name: "筛选", exact: true }).click();
  await expect(page.getByText("截止日期不能早于开始日期")).toBeVisible();
  expect(queries.filter((url) => url.pathname.endsWith("/audit"))).toHaveLength(1);
  await pick("截止日期", "12");
  await page.getByRole("button", { name: "筛选", exact: true }).click();
  await expect.poll(() => queries.at(-1)?.searchParams.get("from")).toBe(first);
  expect(queries.at(-1)?.searchParams.get("to")).toBe(last);
});

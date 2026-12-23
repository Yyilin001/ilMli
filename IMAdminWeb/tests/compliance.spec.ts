import { test, expect, type Page } from "@playwright/test";
import type { Identity } from "../src/api";
import type { Evidence, Ticket } from "../src/compliance/data";

const user = "f7c8fd5d-d32a-49a1-a16f-75f1aacaa3a1";
const peer = "3190e427-8645-41c9-a4df-e21428811729";
const messageID = "67562cf7-8820-4c84-afde-36f13a373b46";
const room = "395d670a-57b4-4db3-9f32-4a5893ff722c";
const caseID = "d585bd6e-f119-4ac1-9faf-ac6c460cea5d";
const time = (offset = 0) => new Date(Date.now() + offset).toISOString();
const now = "2026-09-23T14:02:00Z";

async function fixture(
  page: Page,
  role: Identity["role"],
  state: Ticket["status"] = "approved",
  startup = true,
) {
  const calls: { action: string; body: Record<string, unknown> }[] = [];
  const identity = { username: role + ".trial", role, expiresAt: time(1_800_000) };
  const ticket: Ticket = {
    id: caseID,
    sequence: "328",
    reference: "试运行-2026-058",
    basis: "测试环境工单，核验调取范围与授权流程。",
    applicant: "admin:investigator.trial",
    createdAt: now,
    status: state,
    scope: {
      roomID: room,
      from: "2026-09-20T12:00:00Z",
      to: now,
      allowWithdrawn: true,
      allowHistory: true,
      allowHold: true,
      holdOnly: false,
    },
    ...(state === "approved"
      ? { expiresAt: time(1_800_000), reviewer: "admin:approver.trial", note: "已核查工单内容" }
      : {}),
  };
  const holds: Evidence[] = [];
  const record = { id: peer, messageID, createdAt: now, resourceCount: 2, missingCount: 1 };
  const options = { failLogin: false, failFirstWrite: false };
  await page.route("**/admin/api/**", async (route) => {
    const req = route.request();
    const u = new URL(req.url());
    const reply = (json: unknown, status = 200) => route.fulfill({ json, status });
    if (u.pathname === "/admin/api/session")
      return startup ? reply(identity) : reply({ code: "unauthorized" }, 401);
    if (u.pathname === "/admin/api/overview") return reply({}, 503);
    if (u.pathname === "/admin/api/monitoring") return reply({}, 503);
    expect(u.pathname.startsWith("/admin/api/compliance/")).toBeTruthy();
    expect(u.search).toBe("");
    expect(req.method()).toBe("POST");
    expect(req.headers()["x-im-admin"]).toBe("1");
    expect(req.headers().origin).toBe("http://127.0.0.1:5173");
    const action = u.pathname.split("/").at(-1)!;
    const body = req.postDataJSON();
    calls.push({ action, body });
    switch (action) {
      case "login":
        return options.failLogin ? reply({ code: "unauthorized" }, 401) : reply(identity);
      case "cases":
        return reply({ items: [ticket] });
      case "submit":
        if (options.failFirstWrite) {
          options.failFirstWrite = false;
          return reply({ code: "unavailable" }, 503);
        }
        ticket.reference = body.reference;
        ticket.scope.holdOnly = !!body.holdOnly;
        ticket.scope.firstUserID = body.firstUserID;
        ticket.scope.secondUserID = body.secondUserID;
        ticket.status = "pending";
        return reply(ticket);
      case "decide":
        ticket.status =
          body.decision === "approve"
            ? "approved"
            : body.decision === "reject"
              ? "rejected"
              : "closed";
        ticket.expiresAt = time(1_800_000);
        return reply(ticket);
      case "messages":
        expect(role).toBe("investigator");
        return reply({
          items: [
            {
              id: messageID,
              senderID: user,
              sequence: "64",
              revision: "3",
              createdAt: now,
              text: "测试消息，周六下午三点见。",
              withdrawnAt: now,
              attachmentCount: 2,
              history: body.messageID
                ? [{ revision: "1", text: "原始版本，周五下午三点见。", archivedAt: now }]
                : [],
              historyTruncated: !!body.messageID,
            },
          ],
        });
      case "holds":
        return reply(holds);
      case "hold":
        holds.push(record);
        return reply(record);
      case "release":
        holds[0].releasedAt = now;
        return reply(holds[0]);
      case "audit":
        return reply({
          items: [
            {
              sequence: "100",
              caseID,
              messageID,
              principal: "admin:investigator.trial",
              action: "hold",
              outcome: "succeeded",
              occurredAt: now,
              note: "申请保全测试记录",
            },
          ],
        });
      default:
        return reply({ code: "not_found" }, 404);
    }
  });
  return { identity, ticket, calls, options, holds, record };
}

const button = (page: Page, name: string) => page.getByRole("button", { name, exact: true });
const label = (page: Page, name: string) => page.getByLabel(name, { exact: true });
async function review(page: Page, action: string) {
  await button(page, action).click();
  await label(page, "处理意见").fill("已核对相关材料和授权范围");
  await button(page, "确认" + action).click();
  await expect(page.getByRole("dialog")).not.toBeVisible();
}
async function shot(page: Page, file: string) {
  await page.evaluate(() => window.scrollTo(0, 0));
  await page.screenshot({
    path: "test-results/compliance-" + file + ".png",
    fullPage: true,
    animations: "disabled",
  });
}

test("动态码仅发送至独立合规登录入口，校验失败不降级普通登录", async ({ page }) => {
  const { calls, options } = await fixture(page, "investigator", "pending", false);
  await page.goto("/#users");
  await label(page, "管理员账号").fill("investigator.trial");
  await label(page, "密码").fill("fixture-password");
  await button(page, "使用动态码登录合规中心").click();
  await label(page, "动态码").fill("1234");
  await button(page, "登录工作台").click();
  await expect(page.getByText("请输入 6 位动态码")).toBeVisible();
  expect(calls).toHaveLength(0);
  options.failLogin = true;
  await label(page, "动态码").fill("012345");
  await button(page, "登录工作台").click();
  await expect(page.getByText(/动态码不正确/)).toBeVisible();
  expect(calls).toHaveLength(1);
  expect(calls[0]).toMatchObject({ action: "login", body: { otp: "012345" } });
  options.failLogin = false;
  await button(page, "登录工作台").click();
  await expect(page.getByRole("heading", { name: "调取工单" })).toBeVisible();
  await expect(page.getByText("用户管理")).toHaveCount(0);
});

test("普通操作员无法通过地址访问合规工作台", async ({ page }) => {
  const { calls } = await fixture(page, "operator");
  await page.goto("/#cases");
  await expect(page.getByRole("heading", { name: "数据概览" })).toBeVisible();
  await expect(page.getByText("调取工单")).toHaveCount(0);
  await expect(page.getByText("合规审计")).toHaveCount(0);
  expect(calls).toHaveLength(0);
});

test("按私聊双方申请保全会同时申请历史和撤回，失败保留原操作号", async ({ page }) => {
  const { calls, options } = await fixture(page, "investigator");
  options.failFirstWrite = true;
  await page.goto("/");
  await page.setViewportSize({ width: 1280, height: 940 });
  await button(page, "新建申请").click();
  await label(page, "文书或工单编号").fill("TRIAL-2026-0042");
  await label(page, "调取依据与理由").fill("调取测试用例，核查申请和审批状态。");
  await page.getByText("指定私聊双方").click();
  await label(page, "用户 A ID").fill(user);
  await label(page, "用户 B ID").fill(peer);
  await label(page, "起始时间（含）").fill("2025-09-21T00:00:00");
  await label(page, "结束时间（不含）").fill("2025-09-24T00:00:00");
  await label(page, "证据保全").check();
  await expect(label(page, "历史版本")).toBeChecked();
  await expect(label(page, "撤回原文")).toBeDisabled();
  await shot(page, "submit");
  await button(page, "提交审批").click();
  await button(page, "重试原操作").click();
  await expect(page.getByText("待审批", { exact: true })).toBeVisible();
  const writes = calls.filter((c) => c.action === "submit");
  expect(writes).toHaveLength(2);
  expect(writes[0].body).toEqual(writes[1].body);
  expect(writes[0].body).toMatchObject({
    firstUserID: user,
    secondUserID: peer,
    allowHistory: true,
    allowWithdrawn: true,
    allowHold: true,
  });
  expect(writes[0].body).not.toHaveProperty("roomID");
  await expect(page.getByText(peer, { exact: true })).toBeVisible();
  await expect(button(page, "调取消息")).toHaveCount(0);
});

test("已批准的工单才可显式调取，关键词和上下文不进入地址或存储，保全提示缺失资源", async ({
  page,
}) => {
  const { calls } = await fixture(page, "investigator");
  await page.goto("/#cases");
  await button(page, "查看工单").click();
  expect(calls.some((c) => c.action === "messages")).toBe(false);
  await label(page, "关键词").fill("测试消息");
  await button(page, "调取消息").click();
  await expect(page.getByText("测试消息，周六下午三点见。")).toBeVisible();
  await button(page, "查看上下文").click();
  await expect(page.getByText("目标消息")).toBeVisible();
  await button(page, "详情与历史").click();
  await page.locator("summary").click();
  await expect(page.getByText("原始版本，周五下午三点见。")).toBeVisible();
  await expect(page.getByText(/仍有更早版本/)).toBeVisible();
  await shot(page, "messages");
  expect(calls.filter((c) => c.action === "messages").map((c) => c.body)).toEqual([
    { caseID, keyword: "测试消息" },
    { caseID, around: messageID },
    { caseID, messageID },
  ]);
  const persisted = await page.evaluate(
    () => location.href + JSON.stringify(localStorage) + JSON.stringify(sessionStorage),
  );
  for (const value of [caseID, messageID, room, "测试消息", "原始版本"])
    expect(persisted).not.toContain(value);
  await review(page, "保全证据");
  await expect(page.getByText("缺失 1 项")).toBeVisible();
  await expect(button(page, "解除保全")).toHaveCount(0);
  await button(page, "返回结果").click();
  await button(page, "清空内容").click();
  await expect(page.getByText("测试消息，周六下午三点见。")).toHaveCount(0);
});

test("审批员可独立审批、关闭和解除保全，无法调取正文", async ({ page }) => {
  const { holds, record, calls } = await fixture(page, "approver", "pending");
  holds.push(record);
  await page.goto("/#cases");
  await button(page, "查看工单").click();
  await review(page, "批准调取");
  await expect(button(page, "调取消息")).toHaveCount(0);
  await review(page, "关闭工单");
  await expect(page.getByText("已关闭", { exact: true })).toBeVisible();
  await review(page, "解除保全");
  await expect(page.getByText("已解除", { exact: true })).toBeVisible();
  expect(calls.filter((c) => c.action === "decide").map((c) => c.body.decision)).toEqual([
    "approve",
    "close",
  ]);
  expect(calls.some((c) => c.action === "messages")).toBe(false);
});

test("审计员只读工单和合规日志，窄屏不溢出", async ({ page }) => {
  const { calls } = await fixture(page, "auditor");
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto("/#cases");
  await button(page, "查看工单").click();
  await expect(button(page, "批准调取")).toHaveCount(0);
  await expect(button(page, "调取消息")).toHaveCount(0);
  await expect(button(page, "解除保全")).toHaveCount(0);
  await button(page, "打开导航").click();
  await page.getByRole("menuitem", { name: "合规审计" }).click();
  await label(page, "工单 ID").fill(caseID);
  await button(page, "查询").click();
  await expect(page.getByText("申请保全测试记录")).toBeVisible();
  expect(calls.filter((c) => c.action === "audit").at(-1)?.body).toEqual({ caseID });
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(390);
});

test("授权到期及时清除正文和查询表单，窄屏可操作", async ({ page }) => {
  const { ticket } = await fixture(page, "investigator");
  await page.clock.install({ time: new Date() });
  ticket.expiresAt = time(60000);
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto("/");
  await button(page, "查看工单").click();
  await button(page, "调取消息").click();
  await expect(page.getByText("测试消息，周六下午三点见。")).toBeVisible();
  await shot(page, "narrow");
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(390);
  await page.clock.fastForward(61000);
  await expect(page.getByText("已到期", { exact: true })).toBeVisible();
  await expect(page.getByText("测试消息，周六下午三点见。")).toHaveCount(0);
  await expect(button(page, "调取消息")).toHaveCount(0);
});

test("授权复核发现工单被关闭，自动清除已显示的调取结果", async ({ page }) => {
  const { ticket } = await fixture(page, "investigator");
  await page.clock.install({ time: new Date() });
  await page.goto("/");
  await button(page, "查看工单").click();
  await button(page, "调取消息").click();
  await expect(page.getByText("测试消息，周六下午三点见。")).toBeVisible();
  ticket.status = "closed";
  await page.clock.fastForward(16000);
  await expect(page.getByText("已关闭", { exact: true })).toBeVisible();
  await expect(page.getByText("测试消息，周六下午三点见。")).toHaveCount(0);
});

test("越权入口隐藏，服务端撤回原文意外返回时也不显示", async ({ page }) => {
  const { ticket } = await fixture(page, "investigator");
  ticket.scope.allowHistory = ticket.scope.allowHold = ticket.scope.allowWithdrawn = false;
  await page.goto("/#complianceAudit");
  await button(page, "查看工单").click();
  await button(page, "调取消息").click();
  await expect(page.getByText("本次返回 0 条")).toBeVisible();
  await expect(page.getByText("测试消息，周六下午三点见。")).toHaveCount(0);
  await expect(button(page, "保全证据")).toHaveCount(0);
  await expect(page.getByText("合规审计")).toHaveCount(0);
});

test("工单允许保全时，可按已知消息 ID 直接保全，无需查看正文", async ({ page }) => {
  const { calls } = await fixture(page, "investigator");
  await page.goto("/");
  await button(page, "查看工单").click();
  await label(page, "消息 ID").fill(messageID);
  await button(page, "仅保全此消息").click();
  await label(page, "处理意见").fill("按文书范围保全指定消息");
  await button(page, "确认保全证据").click();
  await expect(page.getByText("缺失 1 项")).toBeVisible();
  expect(calls.some((c) => c.action === "messages")).toBe(false);
  expect(calls.find((c) => c.action === "hold")?.body).toMatchObject({ caseID, messageID });
  await expect(button(page, "仅保全此消息")).toBeDisabled();
});

test("仅保全申请独立标明无正文权限，获批后只可按消息 ID 保全", async ({ page }) => {
  const { ticket, calls } = await fixture(page, "investigator");
  await page.goto("/");
  await button(page, "新建申请").click();
  await label(page, "文书或工单编号").fill("HOLD-2026-1024");
  await label(page, "调取依据与理由").fill("测试仅保全文书，固定指定消息版本。");
  await label(page, "会话 ID").fill(room);
  await label(page, "起始时间（含）").fill("2026-01-02T00:00:00");
  await label(page, "结束时间（不含）").fill("2026-01-04T00:00:00");
  await label(page, "证据保全").check();
  await label(page, "仅保全，不授予正文查看权").check();
  await button(page, "提交审批").click();
  await expect(page.getByText("待审批", { exact: true })).toBeVisible();
  expect(calls.find((c) => c.action === "submit")?.body).toMatchObject({
    roomID: room,
    holdOnly: true,
    allowHold: true,
    allowWithdrawn: true,
    allowHistory: true,
  });
  ticket.status = "approved";
  ticket.expiresAt = time(600000);
  await page.getByRole("button", { name: /刷新工单/ }).click();
  await label(page, "消息 ID").fill(messageID);
  await expect(button(page, "调取消息")).toHaveCount(0);
  await expect(label(page, "关键词")).toHaveCount(0);
  await button(page, "仅保全此消息").click();
  await label(page, "处理意见").fill("仅固定文书指定消息及附件");
  await button(page, "确认保全证据").click();
  await expect(page.getByText("保全中", { exact: true })).toBeVisible();
  await expect(page.getByText("缺失 1 项")).toBeVisible();
  expect(calls.some((c) => c.action === "messages")).toBe(false);
  await page.setViewportSize({ width: 390, height: 844 });
  await expect(page.getByText("仅保全，不授予正文查看权", { exact: true })).toBeVisible();
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(390);
  await shot(page, "hold-only");
});

test("审批确认明确标记仅保全范围，不能使用普通调取审批文案", async ({ page }) => {
  const { ticket, calls } = await fixture(page, "approver", "pending");
  ticket.scope.holdOnly = true;
  await page.goto("/");
  await button(page, "查看工单").click();
  await expect(button(page, "批准调取")).toHaveCount(0);
  await button(page, "批准保全").click();
  await expect(page.getByRole("dialog")).toContainText("无法调取正文");
  await expect(page.getByRole("dialog")).toContainText("仅保全，不授予正文查看权");
  await label(page, "处理意见").fill("仅同意保全指定消息");
  await button(page, "确认批准保全").click();
  await expect(page.getByText("已批准", { exact: true })).toBeVisible();
  expect(calls.find((c) => c.action === "decide")?.body).toMatchObject({
    caseID,
    decision: "approve",
  });
  await expect(button(page, "调取消息")).toHaveCount(0);
});

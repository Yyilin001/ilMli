import { Alert, Checkbox, Form, Input, Modal, Radio, Typography } from "antd";
import { useWrite, type Ticket } from "./data";
import { uuidPattern, date } from "../shared";

export const uuidRule = { pattern: uuidPattern, message: "请输入完整的 UUID" };
const required = { required: true, whitespace: true, message: "请填写此项" };
function utc(value: string) {
  return new Date(value).toISOString().replace(".000Z", "Z");
}

type Submission = {
  reference: string;
  basis: string;
  source: "room" | "pair";
  roomID?: string;
  firstUserID?: string;
  secondUserID?: string;
  senderID?: string;
  from: string;
  to: string;
  allowWithdrawn?: boolean;
  allowHistory?: boolean;
  allowHold?: boolean;
  holdOnly?: boolean;
};

export function NewTicket({
  cancel,
  done,
}: {
  cancel: () => void;
  done: (ticket: Ticket) => void;
}) {
  const [form] = Form.useForm<Submission>();
  const source = Form.useWatch("source", form);
  const hold = Form.useWatch("allowHold", form);
  const holdOnly = Form.useWatch("holdOnly", form);
  const write = useWrite<Ticket>("submit", done);
  function submit(fields: Submission) {
    const {
      reference,
      basis,
      roomID,
      firstUserID,
      secondUserID,
      senderID,
      allowWithdrawn,
      allowHistory,
      allowHold,
    } = fields;
    void write.submit({
      reference: reference.trim(),
      basis: basis.trim(),
      ...(fields.source === "room"
        ? { roomID: roomID?.trim() }
        : { firstUserID: firstUserID?.trim(), secondUserID: secondUserID?.trim() }),
      senderID: senderID?.trim() || undefined,
      from: utc(fields.from),
      to: utc(fields.to),
      allowWithdrawn: !!allowWithdrawn,
      allowHistory: !!allowHistory,
      allowHold: !!allowHold,
      holdOnly: !!allowHold && !!fields.holdOnly,
    });
  }
  return (
    <Modal
      open
      title={holdOnly ? "申请证据保全" : "申请消息调取"}
      width={610}
      centered
      styles={{ body: { maxHeight: "calc(100dvh - 168px)", overflowY: "auto", paddingInline: 4 } }}
      okText={write.retry ? "重试原操作" : "提交审批"}
      okButtonProps={{ "aria-label": write.retry ? "重试原操作" : "提交审批" }}
      confirmLoading={write.busy}
      onOk={write.retry ?? form.submit}
      onCancel={cancel}
      mask={{ closable: false }}
      cancelButtonProps={{ disabled: write.busy }}
      closable={!write.busy}
      keyboard={!write.busy}
    >
      <Form
        layout="vertical"
        autoComplete="off"
        form={form}
        onFinish={submit}
        className="ticket-form"
        disabled={write.busy || !!write.retry}
        initialValues={{ source: "room" }}
        onValuesChange={(fields) => {
          if (fields.allowHold) form.setFieldsValue({ allowWithdrawn: true, allowHistory: true });
          if (fields.allowHold === false)
            form.setFieldsValue({ allowWithdrawn: false, allowHistory: false, holdOnly: false });
        }}
      >
        <Form.Item
          name="reference"
          label="文书或工单编号"
          rules={[
            required,
            {
              min: 3,
              max: 80,
              transform: (s: string) => s?.trim(),
              message: "请输入 3 至 80 个字符",
            },
          ]}
        >
          <Input maxLength={80} placeholder="填写已核验的文书或内部审批编号" />
        </Form.Item>
        <Form.Item
          name="basis"
          label="调取依据与理由"
          rules={[
            required,
            {
              min: 10,
              max: 500,
              transform: (s: string) => s?.trim(),
              message: "请输入 10 至 500 个字符",
            },
          ]}
        >
          <Input.TextArea
            rows={2}
            maxLength={500}
            showCount
            placeholder="说明合法依据、调取目的与必要范围，避免填写无关个人信息"
          />
        </Form.Item>
        <Form.Item name="source" label="定位会话">
          <Radio.Group
            optionType="button"
            buttonStyle="solid"
            options={[
              { value: "room", label: "指定会话" },
              { value: "pair", label: "指定私聊双方" },
            ]}
          />
        </Form.Item>
        {source === "pair" ? (
          <div className="ticket-columns">
            <Form.Item
              name="firstUserID"
              label="用户 A ID"
              rules={[required, uuidRule]}
              preserve={false}
            >
              <Input placeholder="用户 UUID" />
            </Form.Item>
            <Form.Item
              name="secondUserID"
              label="用户 B ID"
              rules={[
                required,
                uuidRule,
                ({ getFieldValue }) => ({
                  validator: (_, v) =>
                    v && v.toLowerCase() === getFieldValue("firstUserID")?.toLowerCase()
                      ? Promise.reject(new Error("请指定两个不同用户"))
                      : Promise.resolve(),
                }),
              ]}
              dependencies={["firstUserID"]}
              preserve={false}
            >
              <Input placeholder="用户 UUID" />
            </Form.Item>
          </div>
        ) : (
          <Form.Item name="roomID" label="会话 ID" rules={[required, uuidRule]} preserve={false}>
            <Input placeholder="单聊或群聊会话 UUID" />
          </Form.Item>
        )}
        <Form.Item
          name="senderID"
          label="限定发送人"
          dependencies={["source", "firstUserID", "secondUserID"]}
          rules={[
            uuidRule,
            ({ getFieldValue }) => ({
              validator: (_, v) =>
                v &&
                source === "pair" &&
                ![
                  getFieldValue("firstUserID")?.toLowerCase(),
                  getFieldValue("secondUserID")?.toLowerCase(),
                ].includes(v.toLowerCase())
                  ? Promise.reject(new Error("发送人须为私聊双方之一"))
                  : Promise.resolve(),
            }),
          ]}
        >
          <Input placeholder="可选，仅限该用户发出的消息，填写用户 UUID" />
        </Form.Item>
        <div className="ticket-columns">
          <Form.Item name="from" label="起始时间（含）" rules={[required]}>
            <Input type="datetime-local" step={1} />
          </Form.Item>
          <Form.Item
            name="to"
            label="结束时间（不含）"
            dependencies={["from"]}
            rules={[
              required,
              ({ getFieldValue }) => ({
                validator: (_, v) => {
                  if (!v) return Promise.resolve();
                  const end = Date.parse(v);
                  const span = end - Date.parse(getFieldValue("from"));
                  if (end > Date.now()) return Promise.reject(new Error("不能晚于当前时间"));
                  if (span <= 0 || span > 31 * 86400000)
                    return Promise.reject(new Error("请选择不超过 31 天的有效区间"));
                  return Promise.resolve();
                },
              }),
            ]}
          >
            <Input type="datetime-local" step={1} />
          </Form.Item>
        </div>
        <Typography.Paragraph type="secondary">
          按本地时间选择，最长 31 天。审批通过后授权有效期为 30 分钟。
        </Typography.Paragraph>
        <div className="ticket-capabilities">
          <Form.Item name="allowWithdrawn" valuePropName="checked">
            <Checkbox disabled={!!hold || write.busy || !!write.retry}>撤回原文</Checkbox>
          </Form.Item>
          <Form.Item name="allowHistory" valuePropName="checked">
            <Checkbox disabled={!!hold || write.busy || !!write.retry}>历史版本</Checkbox>
          </Form.Item>
          <Form.Item name="allowHold" valuePropName="checked">
            <Checkbox>证据保全</Checkbox>
          </Form.Item>
        </div>
        {hold && (
          <>
            <Form.Item name="holdOnly" valuePropName="checked" preserve={false}>
              <Checkbox>仅保全，不授予正文查看权</Checkbox>
            </Form.Item>
            <Typography.Paragraph type="secondary">
              {holdOnly
                ? "保全包含撤回原文、历史版本和可用附件。获批后仅可按已知消息 ID 保全，无法查看消息内容。"
                : "可调取并保全撤回原文和历史版本。若文书仅授权保全，请勾选上方选项。"}
            </Typography.Paragraph>
          </>
        )}
      </Form>
      {write.error && <Alert type="error" title={write.error} showIcon />}
    </Modal>
  );
}

export type Action = "approve" | "reject" | "close" | "hold" | "release";
const prompts: Record<Action, [string, string]> = {
  approve: ["批准调取", "批准后仅申请人可在 30 分钟内按下列范围读取消息。"],
  reject: ["驳回申请", "申请人将收到驳回意见，不会获得消息访问权限。"],
  close: ["关闭工单", "关闭后该工单不能再调取消息。已保全的证据仍需独立解除。"],
  hold: ["保全证据", "保全该消息的现存版本及可用附件。已清理的资源无法恢复。"],
  release: ["解除保全", "解除该工单对消息和附件的保护。其他工单的保全仍有效。"],
};

export function Review({
  ticket,
  action,
  messageID,
  cancel,
  done,
}: {
  ticket: Ticket;
  action: Action;
  messageID?: string;
  cancel: () => void;
  done: () => void;
}) {
  const [form] = Form.useForm<{ note: string }>();
  const preservation = action === "hold" || action === "release";
  const write = useWrite(preservation ? action : "decide", done);
  const [title, description] =
    ticket.scope.holdOnly && action === "approve"
      ? ["批准保全", "申请人可在 30 分钟内按消息 ID 保全证据，无法调取正文、上下文或历史版本。"]
      : prompts[action];
  return (
    <Modal
      open
      title={title}
      okText={write.retry ? "重试原操作" : "确认" + title}
      okButtonProps={{
        "aria-label": write.retry ? "重试原操作" : "确认" + title,
        danger: action === "release" || action === "close",
      }}
      confirmLoading={write.busy}
      onOk={write.retry ?? form.submit}
      onCancel={cancel}
      mask={{ closable: false }}
      cancelButtonProps={{ disabled: write.busy }}
      closable={!write.busy}
      keyboard={!write.busy}
    >
      <p>{description}</p>
      <div className="review-scope">
        <strong>{ticket.reference}</strong>
        <div>
          会话 <span className="mono">{ticket.scope.roomID}</span>
        </div>
        {ticket.scope.firstUserID && ticket.scope.secondUserID && (
          <>
            <div>
              私聊双方 <span className="mono">{ticket.scope.firstUserID}</span>
            </div>
            <div>
              与 <span className="mono">{ticket.scope.secondUserID}</span>
            </div>
          </>
        )}
        {messageID ? (
          <div>
            消息 <span className="mono">{messageID}</span>
          </div>
        ) : (
          <>
            <div>
              {date(ticket.scope.from)} 至 {date(ticket.scope.to)}（不含）
            </div>
            <div>
              发送人 <span className="mono">{ticket.scope.senderID ?? "会话内所有发送人"}</span>
            </div>
            <div>
              {ticket.scope.holdOnly
                ? "仅保全，不授予正文查看权"
                : [
                    "消息正文",
                    ticket.scope.allowWithdrawn && "撤回原文",
                    ticket.scope.allowHistory && "历史版本",
                    ticket.scope.allowHold && "证据保全",
                  ]
                    .filter(Boolean)
                    .join(" · ")}
            </div>
          </>
        )}
      </div>
      <Form
        form={form}
        layout="vertical"
        autoComplete="off"
        disabled={write.busy || !!write.retry}
        onFinish={({ note }) =>
          void write.submit({
            caseID: ticket.id,
            note: note.trim(),
            ...(preservation ? { messageID } : { decision: action }),
          })
        }
      >
        <Form.Item
          label="处理意见"
          name="note"
          rules={[
            required,
            {
              min: 3,
              max: 300,
              transform: (s: string) => s?.trim(),
              message: "请输入 3 至 300 个字符",
            },
          ]}
        >
          <Input.TextArea
            maxLength={300}
            rows={3}
            showCount
            placeholder="记录依据，勿粘贴消息原文"
          />
        </Form.Item>
      </Form>
      {write.error && <Alert type="error" title={write.error} showIcon />}
    </Modal>
  );
}

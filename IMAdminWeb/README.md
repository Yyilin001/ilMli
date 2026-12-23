# IM 管理后台

React / TypeScript / Vite / Ant Design 管理页面，与独立的 `IMAdminServerApp` 配合运行。
登录后默认进入数据概览，可切换服务监控、用户管理、设备管理、封禁管理和操作审计。支持窄屏导航与浅色、深色主题。

> [!WARNING]
> **上线风险｜测试环境临时开放公网访问，生产环境禁止沿用。**
> 测试环境的 `/admin/` 和 `/admin/api/` 不限制来源 IP。HTTPS、管理员登录、角色校验和审计仍然生效，但任何人都能尝试登录，增加撞库和账号被盗风险。
>
> **上线前必须恢复并验证白名单。** 检查生产部署模板和 Nginx 生效配置，移除页面和 API 两处的 `allow all;`，仅放行指定公网 IP 或 VPN 网段，规则末尾保留 `deny all;`。生产环境使用独立凭据，已复用的测试密码须更换。
> 从白名单外访问页面和 API 均应返回 `403`。从白名单内应能打开登录页，未登录时携带 `X-IM-Admin: 1` 请求 `GET /admin/api/session` 应返回 `401`，无法读取管理数据。

## 合规中心

[工单审批、消息调取与证据保全](COMPLIANCE.md)使用独立受限入口和动态码。普通管理员不能读取消息。该入口默认关闭，部署时必须单独配置白名单。普通后台测试期间放开 IP 限制的决定不适用于合规接口。

## 本地直接体验

本机已安装 PostgreSQL 16、Swift 6.4 和 Node.js 时，可运行：

```sh
python3 scripts/run_admin_local.py start
```

访问 `http://127.0.0.1:5173`。脚本创建独立 PostgreSQL 集群，初始化真实管理接口与进程内 Policy Owner，生成测试管理员 `local.admin`，并准备 `demo_alice`、`demo_bob`、`demo_verify` 三个测试用户。管理员随机密码位于 `infra/local-admin/credentials.json`，文件仅当前系统用户可读，整个运行目录被 Git 忽略。再次启动保留数据和操作记录。脚本可升级上版演示库，到期的临时封禁会在管理服务启动后自动处理。

```sh
python3 scripts/run_admin_local.py stop
```

停止后数据仍保留。该模式仅监听回环地址，显式使用 `--local-demo`；它复用真实认证、数据库审计和 Policy Owner 封禁、解封事务，但不启动远程 Actor 集群、IM 网关或客户端投影消费者，因此不验证跨节点撤销通知。普通启动仍要求下述完整部署配置。

## 服务准备

### 数据库初始化

管理服务要求已安装业务库（`infra/sql/schema.sql`）与管理库（`infra/sql/admin-schema.sql`）。下列路径相对于仓库根目录，使用设为目标库的 `psql` 连接，遇错立即停止：

| 步骤 | 执行方式 |
| --- | --- |
| 初始化业务库 | 在空数据库安装 `psql -v ON_ERROR_STOP=1 -f infra/sql/schema.sql` |
| 初始化管理库 | `psql -v ON_ERROR_STOP=1 -f infra/sql/admin-schema.sql` |

在同一控制库单独运行 `psql -v ON_ERROR_STOP=1 -f infra/sql/admin-insight-indexes.sql`。该脚本并发创建时间索引，不能使用外层事务。生产进程不会自动建表；确认策略服务就绪后再开放管理写入。

### 管理服务配置

1. 按 `IMServer/admin.env.example` 注入配置。服务固定监听 `127.0.0.1`；数据库策略与现有服务一致。独立 caller-only Actor 身份需要加入既有信任与 `policyMutation` 权限配置，并匹配已部署的 Policy Owner placement。不要复用普通用户 token 或将 Operator bearer 提供给浏览器。
2. 生成管理员密码哈希：

```sh
swift build --package-path IMServer --product IMAdminServerApp
python3 -c 'import getpass; print(getpass.getpass("管理员密码："))' \
  | IMServer/.build/debug/IMAdminServerApp --hash-password
```

密码要求 12–1024 UTF-8 字节。只将输出的 Argon2id PHC 串写入部署的私有 JSON 文件，不把密码写入 shell 历史。该文件结构为：

```json
[
  { "username": "ops.primary", "passwordHash": "替换为生成的 Argon2id PHC 串", "role": "operator" },
  { "username": "support.reader", "passwordHash": "替换为另一个账号的 PHC 串", "role": "viewer" }
]
```

将 `IM_ADMIN_ACCOUNTS_FILE` 指向此文件，限制文件读取权限；文件不应提交 Git。
用户名仅支持 3–64 位小写字母、数字、点、下划线和短横线，最多 100 个管理员。`system.expiry` 保留给到期任务。
配置从部署文件加载，修改密码、删除账号或更改角色后重启所有管理服务副本；新配置会拒绝旧会话。

```sh
# 先由运行环境注入 admin.env.example 中的变量及真实密钥文件
swift run --package-path IMServer IMAdminServerApp
```

## 本地前端

```sh
cd IMAdminWeb
npm ci
npm run dev
```

本地设置 `IM_ADMIN_ORIGIN=http://127.0.0.1:5173`，使用 Vite 输出的同一地址访问。
Vite 将 `/admin/api` 转发给 `127.0.0.1:9446`。只有显式 loopback HTTP origin 使用本地开发 Cookie；其他 origin 必须是 HTTPS，并使用 `__Host-`、Secure、HttpOnly、SameSite=Strict Cookie。开发模式不产生默认管理员，不提供模拟登录。

## 生产入口

`npm run build` 输出 `dist/`，由 HTTPS 代理托管。参考 `deploy/nginx.conf.example`，将域名和证书换成部署值，`IM_ADMIN_ORIGIN` 必须与浏览器 origin 完全一致且不含尾斜杠。前端和 API 保持同域，不开放 CORS。
管理入口面向受控管理网络；如需面向公网员工访问，应在入口接入组织 SSO/MFA 等访问控制。普通后台使用独立管理员密码登录，合规中心另需 TOTP 动态码。两者均未接入组织 SSO。

## 行为合同

- 常规后台分为 `viewer`、`operator` 两种角色；两者均可查看六个页面，只有 `operator` 可封禁、解封或强制设备下线。服务端执行权限检查。
- 登录会撤销该管理员既有会话，并创建 30 分钟绝对期限的新会话。数据库只存高熵令牌的 SHA-256 摘要；退出立即撤销。角色或密码摘要变化使旧会话无效。
- 所有 API 请求需要 `X-IM-Admin: 1`；所有 POST 同时要求精确匹配 Origin。登录使用现有 Argon2id 有界工作器，全局每分钟最多 60 次、每个配置账号（或共享未知账号桶）最多 5 次，预算跨副本共享。
- 用户查询支持精确 UUID、公开账号（可带 `@`）和显示名称字面子串，可按账号类型、资料状态与封禁期限筛选。设备查询支持用户或设备 UUID、公开账号和设备名。每页最多 50 条，按 UUID 游标翻页。管理接口不返回密码、令牌或消息内容。
- 设备页区分实时在线和登录凭据有效、过期、已撤销三种状态。iOS、macOS 和 Android 在注册设备时通过可选请求头 `X-IM-Client-Version` 上报应用版本，缺失或不合法时显示未知。版本仅供诊断。下线绑定用户、设备和签发记录，提交时再次核对版本，已变化的目标返回 `stale`，其他设备不受影响。
- 封禁可选 1 小时、1 天、7 天、30 天或永久。接口接收 60 至 31,536,000 秒，省略期限表示永久。封禁沿用 Policy Owner 的账号停用事务，撤销原设备凭据并清除当前头像。解封后头像需重新设置。解封绑定当前封禁操作 ID，后续的新封禁不会被旧请求解除。解封后必须重新登录。
- 新封禁在资料修订未改变时恢复原有可见性。历史封禁缺少原始状态时，只在能证明对应暂停修订的情况下恢复为隐藏，证据不足则保留暂停。若解封后资料仍受限，需人工核查，避免自动公开原先隐藏的用户。
- 管理服务启动时、运行中约每 15 秒扫描到期封禁，按批处理，故障后重试。停机或策略服务不可用会延迟解封，在实际提交前继续限制登录。到期任务以 `admin:system.expiry` 记入审计，所有副本复用同一操作编号。
- 写入前先登记操作 ID、管理员、目标与参数。网络中断时通过审计查结果或重试原操作，不生成新编号。参数或主体变化返回 409。已完成的审计记录禁止修改和删除。审计可按目标 UUID、操作人、动作、结果和时间筛选，起点包含、终点不包含。审计读取本身不新增事件。

## 数据概览与在线状态

概览共享在途查询，成功缓存 60 秒，采集失败退避 5 秒。注册用户包含已封禁的普通账号，有效设备排除过期和已撤销的凭据。消息量和通话按最近 24 小时创建的记录统计，有接通时间的通话计入接通率。资源按当前活跃的物理存储副本合计字节，不按消息引用数累加。统计范围为管理服务连接的业务库，独立分库数据未汇总。

在线人数和设备在线状态来自网关已认证连接。仅在单网关与管理服务共享回环网络时，给两者注入相同的 `IM_ADMIN_PRESENCE_SECRET_BASE64`（独立随机 32 字节的 Base64 编码），网关 `IM_METRICS_HOST` 设为 `127.0.0.1`，管理端 `IM_ADMIN_PRESENCE_PORT` 设为网关的 `IM_METRICS_PORT`。请勿向外部代理 `/internal/admin/presence`。多网关未汇总时应保持关闭。未配置、请求超时或本地演示时，页面显示未知。

## 验证

在仓库根目录运行：

```sh
bash scripts/test_admin.sh
cd IMAdminWeb
npm run build
npm test # 使用本机 Google Chrome
```

数据库脚本在本机创建一次性 PostgreSQL 16 集群并自动清理，不使用现有业务数据库。
`IM_ADMIN_TEST_PG_BIN` 可指定 PostgreSQL bin 路径。测试使用真实数据库和进程内 Policy Owner，覆盖 HTTP 完整流程、权限、概览统计、凭据撤销、临时封禁、解封、审计筛选、丢失响应恢复及审计不可变性；它不替代远程 Actor 部署的多节点验收。
前端 Playwright 测试使用固定接口夹具验证交互、失败恢复与只读角色，不连接生产账户。

## 服务监控

从导航栏进入“服务监控”（`#monitoring`），只读与操作员均可访问。页面每 15 秒刷新一次；离开页面后停止采集，隐藏标签页暂停自动刷新。后端共享并缓存 5 秒采集结果，避免并发页面放大查询。

- 管理 API：表示已认证请求正在被管理进程处理，不代表全部业务服务健康。
- PostgreSQL：执行有 2 秒语句期限的审计表只读聚合，返回 pending 禁用操作数量与最早登记时间；失败时数量为未知。连接与连接池期限由进程数据库配置控制，本地演示均为 2 秒。
- Policy Owner：通过已认证的 Actor RPC 读取每个配置宿主的策略目录，汇总实例数和在途操作数。目录关闭显示异常，任一宿主未响应时计数未知。本地演示直接读取同一组目录指标。
- 账户服务：向 `IM_ADMIN_ACCOUNT_ORIGIN` 的身份接口发送匿名 HTTPS 请求，核对预期的 401 和业务错误响应。消息网关：向 `IM_ADMIN_GATEWAY_HOST` / `IM_ADMIN_GATEWAY_PORT` 发起经过证书验证的 TLS 握手并校验 IM 协议协商结果。
- Actor 集群：对各分片读取经 Raft 多数派确认的快照，核对每个 Room Host 的活动进程身份与发现结果。每次远程检查独立设置超时。演示模式的远程服务仍显示“未部署”。
- 采集失败或快照超过 30 秒时，历史绿色状态变为“状态待确认”，待确认操作数量显示“—”；正常计数 0 与采集缺失明确区分。
- `GET /admin/api/monitoring` 需要有效管理员会话与管理请求头，返回 `no-store`，不暴露内部地址、凭据或原始错误。会话认证也依赖数据库；数据库完全不可达时整个请求可能失败，页面会显示采集失败，不绕过认证。

本地监控不是独立告警系统，当前未保存历史时间序列。

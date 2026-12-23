# 客户端与服务端配置注入说明

仓库默认不包含任何真实服务器 IP、私钥或 Apple 开发者 Team ID。各客户端与服务端均通过 gitignored 的本地覆盖文件或命令行构建参数注入环境配置。

## 统一配置项

| 配置键 | 说明 | 默认值（无本地覆盖时） |
| --- | --- | --- |
| `IM_ACCOUNT_BASE_URL` | 账号与 HTTP API 服务根地址（HTTPS） | Debug: `https://localhost`；Release: 占位/空（必须显式覆盖） |
| `IM_GATEWAY_HOST` | 实时长连接网关主机名或 IP | Debug: `localhost`；Release: 占位/空（必须显式覆盖） |
| `IM_GATEWAY_PORT` | 实时网关端口 | `7443` |
| `IM_PUSH_ENVIRONMENT` | Apple 推送环境（`development` / `production`，仅 iOS/macOS） | Debug: `development`；Release: `production` |
| `IM_ALLOW_SELF_SIGNED_TLS` | 是否允许对当前配置的 IM 主机信任自签证书（仅 Flutter，默认 `false`） | `false` |

> **安全提醒**：不要将真实服务器 IP、生产域名、API Secret、私钥或签名凭据提交到 Git 仓库。

---

## 1. Apple 原生客户端（iOS / macOS：`IMApp`）

`IMApp` 使用分层 `.xcconfig`：
- `IMApp/Config/Base.xcconfig`：共享端口与空签名 Team 默认值
- `IMApp/Config/Debug.xcconfig`：Debug 默认指向 `https://localhost` / `localhost:7443`，末尾可选引入 `Local.xcconfig`
- `IMApp/Config/Release.xcconfig`：Release 默认指向占位域名（构建脚本会强制拦截未覆盖的占位地址），末尾可选引入 `Local.xcconfig`

### 本地配置步骤

```bash
cp IMApp/Config/Local.xcconfig.example IMApp/Config/Local.xcconfig
```

编辑 `IMApp/Config/Local.xcconfig`（已在 `.gitignore` 中忽略；注意 `.xcconfig` 中 `//` 会被识别为注释，URL 必须写为 `https:/$()/...`）：

```xcconfig
IM_ACCOUNT_BASE_URL = https:/$()/your-server.example.com
IM_GATEWAY_HOST = your-server.example.com
IM_GATEWAY_PORT = 7443
DEVELOPMENT_TEAM = YOUR_TEAM_ID
```

也可以通过命令行临时覆盖（优先级高于 `Local.xcconfig`）：

```bash
xcodebuild -project IMApp/IMApp.xcodeproj -scheme IMApp \
  IM_ACCOUNT_BASE_URL='https://your-server.example.com' \
  IM_GATEWAY_HOST='your-server.example.com' \
  IM_GATEWAY_PORT=7443
```

---

## 2. Android 原生客户端（Jetpack Compose：`compose-im`）

`compose-im/app/build.gradle.kts` 按以下优先级读取配置：
1. Gradle 命令行参数 `-P...`（最高优先级，适合 CI 与联调脚本）
2. `compose-im/local.properties`（已由 `.gitignore` 忽略，适合本机开发）
3. 默认回退：Debug 为 `https://localhost` / `localhost:7443`；Release 为空（缺省禁用登录按钮）

### 本地配置步骤

```bash
cp compose-im/local.properties.example compose-im/local.properties
```

在 `compose-im/local.properties` 中填写：

```properties
IM_ACCOUNT_BASE_URL=https://your-server.example.com
IM_GATEWAY_HOST=your-server.example.com
IM_GATEWAY_PORT=7443
```

或通过命令行参数构建：

```bash
cd compose-im
./gradlew :app:assembleDebug \
  -PIM_ACCOUNT_BASE_URL=https://your-server.example.com \
  -PIM_GATEWAY_HOST=your-server.example.com \
  -PIM_GATEWAY_PORT=7443
```

---

## 3. Flutter 客户端（`flutter-im`）

`ImServerEnvironment.fromEnvironment()` 从编译期 `--dart-define` / `--dart-define-from-file` 读取服务端配置；默认指向 `https://localhost` / `localhost:7443` 且关闭自签证书信任（`IM_ALLOW_SELF_SIGNED_TLS=false`）。

### 本地配置步骤

1. **服务端配置**：

```bash
cp flutter-im/app/config/env.example.json flutter-im/app/config/env.local.json
```

编辑 `flutter-im/app/config/env.local.json`（已在 `.gitignore` 中忽略）：

```json
{
  "IM_ENV_NAME": "自建服务器",
  "IM_ACCOUNT_BASE_URL": "https://your-server.example.com",
  "IM_GATEWAY_HOST": "your-server.example.com",
  "IM_GATEWAY_PORT": 7443,
  "IM_GATEWAY_USE_TLS": true,
  "IM_ALLOW_SELF_SIGNED_TLS": false
}
```

> 若连接自签证书测试服，仅在开发阶段显式设置 `"IM_ALLOW_SELF_SIGNED_TLS": true`，其信任范围严格限定在当前配置的 `IM_ACCOUNT_BASE_URL` / `IM_GATEWAY_HOST`，不会放行第三方对象存储或外部域名。

运行或打包时传入：

```bash
cd flutter-im/app
flutter run --dart-define-from-file=config/env.local.json
# 或构建 APK
flutter build apk --debug --dart-define-from-file=config/env.local.json
```

2. **Flutter iOS 真机签名 Team ID**：

```bash
cp flutter-im/app/ios/Flutter/Local.xcconfig.example flutter-im/app/ios/Flutter/Local.xcconfig
```

在 `flutter-im/app/ios/Flutter/Local.xcconfig` 中填写 `DEVELOPMENT_TEAM = YOUR_TEAM_ID`。

---

## 4. 服务端与 LiveKit SFU（`IMServer` / `deploy/livekit`）

- 服务端环境变量：复制 `IMServer/.env.example`（以及 `account.env.example` / `admin.env.example` / `operator-replay.env.example`）为本地私有环境文件后填写 PostgreSQL 16、TLS 证书、对象存储与可选的 `IM_LIVEKIT_*` 配置。
- LiveKit 媒体面：参考 [deploy/livekit/README.md](../deploy/livekit/README.md)，复制 `deploy/livekit/livekit.test.yaml` 或 `livekit.prod.yaml.example` 为 gitignored 的 `deploy/livekit/livekit.yaml` 后替换公网 IP 与密钥。

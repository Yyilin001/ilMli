# ComposeIM

Android 原生客户端，基于 Kotlin 与 Jetpack Compose，接入统一服务端账号 API 与实时网关协议（`Protocol/im_realtime/`）。

## 服务配置

Debug 默认指向 `https://localhost` 与 `localhost:7443`（与 iOS 调试默认一致）。Release 不带默认地址，缺失服务地址时登录按钮禁用。可在 gitignored 的 `compose-im/local.properties`（参考 [local.properties.example](local.properties.example)）或通过命令行 `-PIM_ACCOUNT_BASE_URL=https://主机`、`-PIM_GATEWAY_HOST=主机`、`-PIM_GATEWAY_PORT=7443` 注入（`-P` 优先级高于 `local.properties`），主机须为合法 ASCII 域名或 IPv4 地址。详见 [配置注入说明](../docs/configuration.md)。

实时网关使用 TLS 1.3：API 26–28 通过 Conscrypt 建立连接，API 29 起使用平台实现；账号 HTTPS 沿用系统实现。

## 模块结构

- `:im-protocol`：从 `Protocol/im_realtime/` 生成 Protobuf Lite 类型与协议版本，处理帧编解码与 UUID。
- `:im-network`：TLS 长连接会话、请求应答、服务端推送流、心跳与重连。
- `:im-client`：账号凭证、恢复码、同步引擎、联系人、资料、隐私、群管理、单群聊、多目标转发、FTS5 搜索、收藏、分片传输与单聊通话信令。
- `:thumbhash` / `:im-compression` / `:media-range-core` / `:progressive-pixel-reveal` / `:message-substring-search`：独立基础库。
- `:app`：Compose 客户端界面，涵盖 [NativeModel](app/src/main/java/com/composeim/NativeModel.kt)、[NativeApp](app/src/main/java/com/composeim/NativeApp.kt)、[ChatRoom](app/src/main/java/com/composeim/ChatRoom.kt)、[GroupPanel](app/src/main/java/com/composeim/GroupPanel.kt) 及 LiveKit 音视频通话 [CallOverlay](app/src/main/java/com/composeim/CallOverlay.kt)。

### 远程推送

默认构建未指定通道，不请求推送令牌，也不显示远程推送开关。接入时由 Application 实现或委托 [RemotePushChannel](im-client/src/main/kotlin/PushEndpoints.kt)。

## 构建与验证

```bash
# 运行单元测试
./gradlew :app:testDebugUnitTest --console=plain

# 打包 Debug APK
./gradlew :app:assembleDebug
```

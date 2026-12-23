# Flutter IM 客户端（iOS / Android）

与原生 Apple（`IMApp`）和 Android Compose（`compose-im`）共享实时通信协议（`Protocol/im_realtime/`）与服务端接口的 Flutter 客户端，支持账号登录、私聊与群聊、多图/视频/语音/文件附件、实时同步、收藏、搜索以及 LiveKit 音视频通话。

## 目录结构

- `packages/im_protocol`：Protobuf 实时帧与 HTTP 路由白名单
- `packages/im_core`：领域模型、UUID 编解码与指纹校验
- `packages/im_client_kit`：账号认证、TLS 实时网关客户端、SQLite 本地缓存、媒体传输与通话状态机
- `packages/im_chat_list` / `im_message_search` / `im_thumbhash` / `im_progressive_reveal` / `im_compression` / `im_media_range`：列表、搜索与媒体辅助库
- `app/`：Flutter 应用主工程（iOS & Android）

## 配置与运行

服务端地址与 iOS 签名 Team ID 通过本地覆盖文件注入，详见 [配置注入说明](../../docs/configuration.md)。

```bash
cp config/env.example.json config/env.local.json
flutter pub get
flutter run --dart-define-from-file=config/env.local.json
```

## 验证

```bash
cd ../packages/im_protocol && dart run test
cd ../im_client_kit && dart run test
cd ../../app && flutter analyze
```

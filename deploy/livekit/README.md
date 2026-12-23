# LiveKit SFU 部署说明（IM 音视频媒体面）

## 1. 测试环境（裸 IP，例如 `203.0.113.10`）

1. 在 ECS 安全组放行以下端口：
   - `7880/TCP`：LiveKit WebSocket 信令（仅 Debug 测试；正式上线后改由 Nginx 反代 `wss://rtc.<domain>` 并关闭公网 7880）
   - `7881/TCP`：WebRTC ICE over TCP 兜底
   - `3478/UDP`：内置 TURN/UDP 穿透
   - `50000-50200/UDP`：WebRTC 媒体流端口段
2. 复制并编辑配置：
   ```bash
   cp livekit.test.yaml livekit.yaml
   # 将 YOUR_SERVER_PUBLIC_IP 替换为服务器公网 IP
   # 将 REPLACE_WITH_STRONG_LIVEKIT_API_SECRET 替换为 openssl rand -hex 32 生成的密钥
   # 确认 webhook.urls 指向 IMServerApp 的 IM_METRICS_PORT（默认 9100）
   ```
3. 启动容器：
   ```bash
   docker compose up -d
   ```
4. 在 `IMServer` 环境变量中开启通话控制面：
   ```env
   IM_LIVEKIT_PUBLIC_URL=ws://YOUR_SERVER_PUBLIC_IP:7880
   IM_LIVEKIT_INTERNAL_URL=http://127.0.0.1:7880
   IM_LIVEKIT_API_KEY=im_dev_key
   IM_LIVEKIT_API_SECRET=<与 livekit.yaml 完全一致的密钥>
   ```

## 2. 正式上线（切域名，客户端免发版）

1. 使用 `livekit.prod.yaml.example` 配置 `rtc.yourdomain.com` 与 `turn.yourdomain.com`；
2. 将 `IMServer` 环境变量 `IM_LIVEKIT_PUBLIC_URL` 切换为 `wss://rtc.yourdomain.com` 并重启服务端即可。

# ilMli

[简体中文](README.md) | **English**

**ilMli** is a production-architecture, full-stack multi-platform Instant Messaging (IM) and real-time audio/video calling monorepo. Built around a unified **18-byte binary framing + strongly-typed Protobuf wire protocol** and an **authoritative PostgreSQL 16 state machine**, it delivers a **Swift 6 / Vapor 5 backend cluster**, **native Apple clients for iOS, iPadOS, and macOS (SwiftUI)**, a **native Android client (Kotlin + Jetpack Compose)**, a **cross-platform Flutter client (Dart)**, **self-hosted LiveKit 1v1 audio/video calling**, and a **Web Operations & Compliance Console (React + TypeScript)**.

Every client platform implements its own idiomatic SDK, TLS 1.3 persistent transport, local SQLite sync projection, durable Outbox, local character-gram substring search index, and block-verified media range coordinator **natively in its platform language—with zero cross-language business runtime, C ABI, or FFI glue**—while maintaining strict cross-platform parity in wire semantics, offline recovery invariants, progressive media rendering, and chat composer dock physics.

[![iOS / iPadOS](https://img.shields.io/badge/iOS%20%2F%20iPadOS-18.0%2B%20%7C%20SwiftUI-000000?logo=apple&logoColor=white)](IMApp/README.md)
[![macOS](https://img.shields.io/badge/macOS-15.0%2B%20%7C%20Native-111827?logo=apple&logoColor=white)](IMApp/README.md)
[![Android](https://img.shields.io/badge/Android-Jetpack%20Compose%20%7C%20API%2026%2B-3DDC84?logo=android&logoColor=white)](compose-im/README.md)
[![Flutter](https://img.shields.io/badge/Flutter-Dart%203.14%2B-02569B?logo=flutter&logoColor=white)](flutter-im/app/README.md)
[![Admin Web](https://img.shields.io/badge/Admin%20Web-React%2019%20%7C%20TS-61DAFB?logo=react&logoColor=black)](IMAdminWeb/README.md)
[![Backend](https://img.shields.io/badge/Server-Swift%206.4.2%20%7C%20Vapor%205-F05138?logo=swift&logoColor=white)](IMServer/README.md)
[![Protocol](https://img.shields.io/badge/Protocol-Protobuf%20v1%20%7C%20TLS%201.3-2563EB)](Protocol/im_realtime/realtime.proto)
[![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16%20(im--current--1)-4169E1?logo=postgresql&logoColor=white)](infra/sql/schema.sql)
[![LiveKit](https://img.shields.io/badge/WebRTC-LiveKit%20SFU%201080p-6E56CF)](deploy/livekit/README.md)
[![License: MIT](https://img.shields.io/badge/License-MIT-22C55E.svg)](LICENSE)

---

## Table of Contents

- [Architectural Philosophy & Cross-Platform Stack](#architectural-philosophy--cross-platform-stack)
- [Comprehensive Feature Highlights](#comprehensive-feature-highlights)
- [System Architecture & Core Protocol Design](#system-architecture--core-protocol-design)
  - [1. Service Topology](#1-service-topology)
  - [2. TCP + TLS 1.3 Binary Wire Frame Layout](#2-tcp--tls-13-binary-wire-frame-layout)
  - [3. Idempotent Message Delivery, Cross-Room Batching & Dual-Track Sync](#3-idempotent-message-delivery-cross-room-batching--dual-track-sync)
  - [4. Paginated Personal Snapshot Reset & Atomic Shadow-Table Swap](#4-paginated-personal-snapshot-reset--atomic-shadow-table-swap)
- [Client List Engines & Interactive UX Architecture](#client-list-engines--interactive-ux-architecture)
  - [1. 100k-Scale 120Hz Conversation List Architecture](#1-100k-scale-120hz-conversation-list-architecture)
  - [2. Bidirectional Windowed & Anchor-Pinned Chat Message Timeline](#2-bidirectional-windowed--anchor-pinned-chat-message-timeline)
  - [3. Unified Chat Composer Dock & Keyboard Transition FSM](#3-unified-chat-composer-dock--keyboard-transition-fsm)
  - [4. Native Desktop & Foldable Adaptations](#4-native-desktop--foldable-adaptations)
- [Repository Layout](#repository-layout)
- [Quick Start](#quick-start)
  - [Prerequisites](#prerequisites)
  - [Step 1: Boot the Local Backend Stack](#step-1-boot-the-local-backend-stack)
  - [Step 2: Launch Any Client](#step-2-launch-any-client)
  - [Step 3: Try the Admin Console & LiveKit Calling (Optional)](#step-3-try-the-admin-console--livekit-calling-optional)
- [Zero-Hardcoded Configuration Injection](#zero-hardcoded-configuration-injection)
- [Build, Verification & CI Quality Gates](#build-verification--ci-quality-gates)
- [Observability, Operator Control Plane & Disaster Recovery](#observability-operator-control-plane--disaster-recovery)
- [Implementation Scope & Documentation Map](#implementation-scope--documentation-map)
- [License](#license)

---

## Architectural Philosophy & Cross-Platform Stack

1. **One Wire Contract, 100% Native Implementations**: [`Protocol/im_realtime/realtime.proto`](Protocol/im_realtime/realtime.proto) (`protocol 1`) is the single source of truth across the entire stack. Apple, Android, and Flutter each implement their own native client SDKs in Swift 6, Kotlin 2.2, and Dart 3.14—eliminating FFI marshalling overhead, threading mismatches, binary bloat, and opaque debugging boundaries.
2. **PostgreSQL as the Sole Durable Authority**: The backend runs without external message brokers or cache middleware as business truth. Every accepted message, membership mutation, idempotent completion receipt, policy watermark, and call session transition is authoritative only upon PostgreSQL 16 transaction commit. In-memory sharded Room Actors, live presence leases, and push wake signals act strictly as low-latency accelerators—every disconnect, packet drop, or process restart converges deterministically via durable client cursors.
3. **Local SQLite Projection Drives All UI**: Client views never mutate UI state directly from transient network responses. Outgoing mutations persist to a local Outbox first, and views observe local SQLite sync projections exclusively—preventing state divergence across offline retries, out-of-order frames, and multi-device concurrency.

| Layer | Backend (`IMServer`) | Apple Native (`IMApp` · iOS / macOS) | Android Native (`compose-im`) | Flutter Client (`flutter-im`) | Admin Web (`IMAdminWeb`) |
| --- | --- | --- | --- | --- | --- |
| **Language & Concurrency** | Swift 6.4.2 (Strict Concurrency) | Swift 6.4.2 (`@MainActor` / `actor`) | Kotlin 2.2 + Coroutines / Flow | Dart 3.14+ / Flutter Stable | TypeScript 7 + React 19 + Vite 8 |
| **Realtime TLS Transport** | SwiftNIO + BoringSSL TLS 1.3 | `Network.framework` (`NWConnection`) non-blocking stream | Socket + TLS 1.3 (Conscrypt on API 26–28 / Platform on 29+) | `SecureSocket` (TLS 1.3) + framed stream decoder | — (Control plane only) |
| **HTTP / REST Layer** | Vapor 5 (`5.0.0-beta.7`) | `URLSession` + per-endpoint budget scheduler | `HttpURLConnection` / pinned TLS context | Pure Dart HTTP client + route registry | Same-origin `fetch` + `__Host-` Cookie |
| **Serialization & Compression** | SwiftProtobuf + `IMCompression` (`zlib`) | SwiftProtobuf + `IMCompression` | Protobuf Java Lite + `:im-compression` | `protobuf` + `im_compression` | REST JSON (`X-IM-Admin: 1`) |
| **Persistence & Sync Store** | PostgreSQL 16 (`im-current-1` / `PostgresNIO`) | `IMClientKit` (`GRDB` SQLite WAL + Keychain) | `:im-client` (Android SQLite WAL + Keystore) | `im_client_kit` (`sqlite3` FFI WAL) | PostgreSQL `im_admin` / `im_compliance` |
| **Local Substring Search** | — (100% client-local indexing) | `MessageSubstringSearch` (character-gram FTS5) | `:message-substring-search` (SQLite FTS5) | `im_message_search` (SQLite FTS5) | Audit & scoped compliance query |
| **Conversation & Chat List Engines** | — | `RankedSortedMap` (Arena Treap + 120Hz per-row `@Observable`) · non-inverted `UICollectionView` / `NSTableView` | `PersistentList` `RoomSections` · dual-cursor merged `LazyColumn` + `SettledScroll` | GC-tuned order-statistic Treap `ConversationIndex` · custom dual-sliver `im_chat_list` | Ant Design Table + UUID cursor pagination |
| **Media & Range Streaming** | Local fd-pinned storage / Aliyun OSS + ClamAV | [`SwiftThumbHash`](https://github.com/Yyilin001/SwiftThumbHash) + [`ProgressivePixelReveal`](https://github.com/Yyilin001/ProgressivePixelReveal) + [`MediaRangeCore`](https://github.com/Yyilin001/MediaRangeCore) | `:thumbhash` + `:progressive-pixel-reveal` (AGSL) + `:media-range-core` + Coil 3 | `im_thumbhash` + `im_progressive_reveal` + `im_media_range` | Legal hold media pinning |
| **1v1 Audio/Video Calling** | `CallControlService` + `LiveKitMediaProvider` | `LiveKit` Swift SDK + CallKit / macOS floating call bar | `livekit-android` + Foreground Service + `CallOverlay` | `livekit_client` + native call audio channel | 24h call volume & answer-rate metrics |

---

## Comprehensive Feature Highlights

### 1. Account Authentication, Device Credentials & Session Security
- **Process-Isolated Auth Boundary**: Authentication runs inside a dedicated `IMAccountServerApp` process. The realtime gateway (`IMServerApp`) never holds password assertion keys or replay-envelope secrets and never trusts client-supplied `user_id` fields.
- **Enumeration-Resistant Argon2id & Offline Recovery Codes**: Passwords use fixed-parameter **Argon2id v19** (`64 MiB` memory, 3 iterations, 16-byte random salt, 32-byte digest; 12–1024 UTF-8 bytes). Unknown accounts execute an identical dummy KDF verification to defeat timing enumeration, guarded by a bounded KDF worker pool (`503 Retry-After` under saturation) and cross-replica PostgreSQL login-attempt budgets (`429 Retry-After`). Offline recovery codes are supported for self-service password reset (WebAuthn/Passkey transport boundaries exist in `IMClientKit` / `IMServer`, with UI entry hidden until a production RP verifier is enabled).
- **Device-Bound Assertions & Single-Flight Token Rotation**: Verified factors mint a 90-second `device_id`-bound assertion wrapped in a ChaChaPoly anti-replay envelope to issue 90-day sliding refresh credentials. Gateway handshakes validate stateless `imst1.` HMAC-SHA256 session tickets backed by an in-memory revocation/ban watermark cache. All three client SDKs implement **single-flight credential refresh**, coalescing concurrent token rotations into one request.
- **Bounded Remote Device Revocation & Lock-Screen Safe Sign-Out**: Users can inspect active sessions and revoke up to 256 target devices against a frozen 120-second baseline bound to an idempotent operation ID (retries never silently expand the revocation set). On iOS, signing out while protected Keychain data is unavailable persists a credential-free deletion marker and finishes wiping secrets upon unlock.

### 2. Public Identity (`@handle`), Social Graph & Scoped Author Presentation Stream
- **Zero Raw UUID Exposure**: Friend discovery, direct-chat creation, `@mentions`, and QR cards operate exclusively on case-normalized public `@handle` identifiers; internal user UUIDs are never exposed in client UI.
- **Social Graph & Stranger Rate Limiting**: Full friend-request lifecycle (send, accept, decline, cancel, remove), contact aliases, and symmetric non-discoverable user blocking (blocked lookups are indistinguishable from non-existent handles). Non-friend direct messaging can be disabled; when enabled, PostgreSQL enforces a transactional sliding-window stranger quota (default: 3 messages per sender per 24 hours).
- **Granular Live Privacy Controls**: Synchronized preferences for direct/group read receipts, online presence, and typing indicators. Backgrounded connections immediately set `presencePublicationControl` to `suppressed`, publishing online status only while foregrounded and permitted by user policy.
- **Interest-Scoped `AuthorPresentationDelta` Stream**: Message frames carry only a 16-byte `sender_user_id`. Clients declare visible context interests (direct chat, group room, friend list, join-request review), and the gateway pushes strongly-typed `AuthorPresentationDelta` updates (frame `121`) with display names, room nicknames, aliases, and short-lived avatar download leases—eliminating full-roster profile fan-out in large groups.

### 3. Rich Messaging, Independent Favorite Snapshots & Local Substring Search
- **Rich Message Payloads**: Styled rich text with link/mention entities (up to 4,096 UTF-8 bytes), single images and **multi-image album grids**, videos (adaptive resolution/bitrate ladder + poster extraction), voice messages, generic file attachments with safe streaming document preview (Android renders PDFs inside an `android:isolatedProcess="true"` sandboxed `:pdf` service), contextual replies, and multi-message / multi-target forwarding.
- **Idempotent Mutations & Room Governance**: Message editing (atomically recording immutable `im.message_edit_visibility` rows so removed members cannot inspect post-removal edits), message withdrawal tombstones, direct read watermarks, paginated group read-receipt reader lists (1,000-member window), pinned room messages, group announcements, conversation pin/archive/mute states, and local history clear barriers.
- **Independent Favorite Snapshots**: Favoriting a message captures an immutable server-and-client snapshot (`im.account_favorite_snapshots` / `account_favorite_assets`) with independent text, author display metadata, and media byte retention—unaffected if the original chat message is later edited or withdrawn.
- **Zero-Latency Local Substring Search**: Swift `MessageSubstringSearch`, Kotlin `:message-substring-search`, and Dart `im_message_search` maintain an isolated SQLite FTS5 index using unigram/bigram character-grams with NFKC fullwidth/halfwidth and case normalization—supporting instant CJK, Latin, and Emoji substring queries, 120-character highlighted snippets, multi-dimensional filters (room, sender, attachment type), watermark-bound cursor pagination, and strict tombstone/clear-barrier enforcement.

### 4. Group Administration, Invite Approval & 500+ Mega-Group Read-Diffusion
- **Role-Based Group Lifecycle**: Atomic group creation, Owner / Admin / Member permission matrix with monotonic `membership_revision` and `permission_revision` fencing, ownership transfer, group dissolution, member muting, audited member removal, per-room nicknames, and dual-resolution (128px / 256px) group avatars.
- **43-Byte High-Entropy Invite Links & QR Approval**: Invite secrets use 43-byte `[A-Za-z0-9_-]` tokens (redacted in `toString()`, stored solely as cryptographic digests in PostgreSQL—plaintext tokens never hit disk), supporting expiration, max-use limits, instant revocation, QR/deep-link parsing, and paginated join-request approval queues.
- **Pure Read-Diffusion for 500+ Member Mega-Groups**: Direct chats and standard groups combine room logs with personal sync wakeups. Groups exceeding 500 members (`capacity_class = 'large'`) switch to **pure read-diffusion**—incurring **zero `im.user_sync_log` write amplification** for regular messages, combining segmented online push, targeted `@mention` / `@all` delivery, and batched `RoomSyncStateBatch` / `RoomLatestVisibleBatch` catch-up up to a `100,000`-member baseline contract (see [`standard-100k.md`](infra/docs/09-capacity/standard-100k.md)).

### 5. End-to-End Media Pipeline & Object Storage Security
- **Zero Hardcoded Storage URLs**: Senders prepare thumbnails, video posters, `ThumbHash` previews, and SHA-256 digests locally. Messages reference only a 16-byte `media_id` and display metadata—never static storage URLs. Every upload or download dynamically authorizes room/favorite/avatar access before issuing short-lived HTTP `PUT`, multipart `PART_PUT`, or `RANGE_GET` transfer plans.
- **1 MiB Block-Verified Range Streaming & Progressive Pixel Reveal**: All three clients use `MediaRangeCore` (standalone public Swift package [`MediaRangeCore 1.0.0`](https://github.com/Yyilin001/MediaRangeCore), Kotlin `:media-range-core`, Dart `im_media_range`) to coalesce overlapping byte ranges, compute missing gaps, and verify 1 MiB block SHA-256 manifests on the fly. Images transition smoothly from `ThumbHash` placeholders through `ProgressivePixelReveal` shaders (AGSL on Android API 33+ with API 26–32 fallback) without layout jumps.
- **Dual Storage Backends, ClamAV Malware Scanning & Staging GC**: Supports local filesystem storage (pinned file descriptors rejecting symlinks and non-regular files) and **Aliyun OSS** (V4 signing & resumable multipart uploads). Production resource mode enforces **ClamAV** daemon scanning (verifying clean + EICAR fixtures at startup and failing closed on scan errors) alongside a leased background worker that reclaims expired multipart staging objects.

### 6. 1v1 Real-Time Audio & Video Calling (Self-Hosted LiveKit SFU)
- **Binary Call Signaling & Authoritative State Machine**: Call signaling multiplexes over the authenticated TLS 1.3 connection via Protobuf frames `150..169` (`CallCreate`, `CallIncoming`, `CallAccept`, `CallReject`, `CallCancel`, `CallHangup`, `CallEnded`, `CallDismissed`, media-mode upgrade/downgrade, and reconnect `CallSyncActive` reconciliation). `CallControlService` + PostgreSQL coordinate:
  - **Automatic Glare Resolution**: Simultaneous mutual calls between two peers automatically merge into a single active session;
  - **Instant Multi-Device Ring Dismissal**: Accepting or rejecting on one device immediately dispatches `CallDismissed` to silence all sibling devices on the same account;
  - **Perspective-Aware `CallRecord` Persistence**: Ended calls write a structured `CallRecord` timeline item formatted accurately for caller vs. callee (Canceled, Declined, Missed, or `mm:ss` duration).
- **1080p Simulcast & Webhook-Less Liveness Fallback**: Clients publish up to **1080p (`1920×1080 @ 30fps`, `~3 Mbps`)** adaptive Simulcast video with a live resolution tier badge (`1080p` / `720p` / `540p` / `360p`) in the call header. When LiveKit Webhooks are not configured, the timeout reaper queries LiveKit `RoomService/ListParticipants` before expiring a connecting call—automatically promoting sessions where both peers are present in the SFU room.
- **Native Call UX**: iOS integrates CallKit (suppressing the system full-screen call bar when the app is already active in the foreground, with automatic in-app banner fallback where CallKit is restricted), macOS provides an always-on-top desktop incoming-call panel, and Android/Flutter integrate foreground phone-call services, audio-route switching, and floating call overlays.

### 7. Web Operations Console & Three-Role Compliance Center
- **Operations Console (`IMAdminWeb` + `IMAdminServerApp`)**: Dedicated admin identities (Argon2id PHC config, `__Host-` `SameSite=Strict` cookies, 30-minute absolute sessions, `viewer` vs. `operator` RBAC):
  - **Overview & Live Service Probing**: 24h message throughput, call volume & answer rate, deduplicated physical media bytes, live online presence, and 15-second health probes across PostgreSQL, Policy Owner, Account HTTPS, Gateway TLS protocol handshake, and Actor cluster;
  - **User, Device & Ban Governance**: Cursor-paginated search by UUID, `@handle`, or display-name substring; version-checked remote device sign-out; 1h / 1d / 7d / 30d / permanent account bans with 15-second automated expiry (`admin:system.expiry`) and append-only pre-registered operation audit logs.
- **Three-Role Legal Hold & Compliance Center** (disabled by default; requires reverse-proxy secret `X-IM-Compliance-Gate` + replay-protected per-user TOTP, see [`IMAdminWeb/COMPLIANCE.md`](IMAdminWeb/COMPLIANCE.md)):
  - Strictly separates `investigator`, `approver` (approval/release only, zero message-body access, self-approval rejected by server), and `auditor`—completely isolated from regular ops admins;
  - Supports bounded 31-day time-window queries or **"Hold-Only (No Body Access)"** evidence pinning by message UUID; database triggers and `im.compliance_media_held(uuid)` prevent physical deletion of held revisions and media until the final hold is formally released.

---

## System Architecture & Core Protocol Design

### 1. Service Topology

```mermaid
flowchart TB
    subgraph Clients["Clients & Admin Console"]
        IOS["IMApp (iOS / iPadOS / macOS)<br/>SwiftUI · IMClientKit · GRDB"]
        AND["compose-im (Android API 26+)<br/>Jetpack Compose · :im-client"]
        FLT["flutter-im (iOS / Android)<br/>Flutter · Pure Dart im_client_kit"]
        WEB["IMAdminWeb<br/>React 19 · TypeScript · Ant Design"]
    end

    subgraph Edge["Edge & Real-Time Media Plane"]
        ACC["IMAccountServerApp (Vapor 5)<br/>Argon2id · Assertions · Media Plans"]
        ADM["IMAdminServerApp (Vapor 5)<br/>Ops Governance · Compliance Center"]
        GW["IMServerApp Realtime Gateway<br/>SwiftNIO · TLS 1.3 · 18B Frame + Protobuf"]
        LK["Self-Hosted LiveKit SFU<br/>WebRTC 1080p Simulcast · TURN"]
    end

    subgraph Core["Sharded Domain Core & Loopback Control Plane"]
        RC["Sharded Room Core (IMActor*)<br/>FIFO Room Turns · Cross-Room Batching · Call FSM · Profile Routing"]
        OP["IMOperatorServerApp (Loopback)<br/>Audited Durable-Work Replay · Account Disable · GC Workers"]
    end

    subgraph Storage["Authoritative Persistence & Object Security"]
        PG[("PostgreSQL 16<br/>im-current-1 · Logical CDC · Monthly Archive Partitions")]
        OBJ[("Pinned Local Volume / Aliyun OSS")]
        AV["ClamAV Malware Scanner"]
    end

    IOS & AND & FLT -->|"HTTPS (Auth / Profile / Media Plans)"| ACC
    IOS & AND & FLT <-->|"TLS 1.3 Persistent Socket (7443)"| GW
    IOS & AND & FLT <-->|"WebRTC SRTP Media"| LK
    WEB -->|"Same-Origin HTTPS (IP Allowlist Required)"| ADM

    ACC -->|"Caller-Only mTLS Actor RPC"| RC
    ADM -->|"Policy Mutation Actor RPC"| RC
    GW <-->|"Signed Streaming RPC / Batched Receipts"| RC
    RC <-->|"ListParticipants / Webhook"| LK

    ACC & ADM & GW & RC & OP --> PG
    ACC & OP --> OBJ
    ACC --> AV
```

### 2. TCP + TLS 1.3 Binary Wire Frame Layout

The realtime gateway runs over `TCP + TLS 1.3` (default port `7443`) using a deterministic **18-byte big-endian fixed header** followed by a binary Protobuf `Envelope`:

| Byte Offset | Field | Size | Description |
| --- | --- | --- | --- |
| `0..1` | `magic` | `2 Bytes` (`UInt16`) | Constant `"IM"` (`0x494D`); frames with any other prefix are rejected immediately |
| `2` | `version` | `1 Byte` (`UInt8`) | Wire protocol version (`0` exclusively for `ClientHello`; `1` after negotiation) |
| `3` | `flags` | `1 Byte` (`UInt8`) | Bitmask (`0x01` = RFC 1950 `zlib`-compressed payload; `0x02` = `GroupEventPage` request-ID binding; unknown bits rejected) |
| `4..5` | `command` | `2 Bytes` (`UInt16`) | Frame command code (`1..6` for handshake/auth/heartbeat, or 1:1 cross-checked `Envelope.body` field number) |
| `6..13` | `request_id` | `8 Bytes` (`UInt64`) | Monotonic non-zero correlation ID for client requests; `0` for server-initiated pushes |
| `14..17` | `payload_len` | `4 Bytes` (`UInt32`) | Exact byte length of the following raw or `zlib`-compressed Protobuf payload |

- **Zero Embedded JSON & Decompression-Bomb Protection**: Every 128-bit UUID on the wire is encoded as **16-byte RFC 4122 big-endian `bytes`**, and every SHA-256 digest / operation fingerprint is **32 raw `bytes`**. Standard control frames are capped at `64 KiB` (`1 MiB + 4 KiB` for `MessageSendOperation` frames `127..129`), and `IMCompression` enforces strict input size, decompressed output size, and **64× maximum expansion ratio** limits.

### 3. Idempotent Message Delivery, Cross-Room Batching & Dual-Track Sync

```mermaid
sequenceDiagram
    autonumber
    participant C as Client (SQLite Outbox)
    participant GW as TLS 1.3 Gateway
    participant RC as Sharded Room Core (FIFO Turn)
    participant PG as PostgreSQL 16 (Authority)
    participant R as Recipient Client

    C->>C: Persist send intent (client_message_id + deadline + SHA-256 fingerprint)
    C->>GW: MessageSendOperation (cmd 127)
    GW->>RC: Signed Actor RPC (supports cross-room batching)
    RC->>PG: Atomic TX: advance room_sequence + im.messages + im.message_send_completions
    PG-->>RC: COMMIT confirmed
    RC-->>GW: Streaming micro-batched receipts (first-ready immediate, then 4 items / 1ms)
    GW-->>C: MessageSendOperationResult (cmd 129)
    C->>C: Advance local Outbox & SQLite projection

    par Online Fast-Path Push
        RC--)GW: Signed Room Owner push / pgoutput CDC dispatch
        GW--)R: GroupEventAvailable (with contiguous live_events) / SyncAvailable
        R->>R: Apply contiguous live_events in 0 extra RTT, or enqueue cursor pull on gap
    and Disconnect / Lost-ACK Recovery
        C->>GW: MessageSendOperationRecover (QUERY within deadline / CLOSE_IF_ABSENT after)
        GW->>PG: Lookup authoritative im.message_send_completions ledger
        PG-->>C: Return original accepted sequence or atomically seal closed (zero duplicates)
        R->>GW: SyncPull (personal state log) + GroupEventPull (shared room event log)
    end
```

- **Single-Writer Shard Leases & Cross-Room Commit Batching**: Each `room_shard_id` elects a single writer via PostgreSQL session advisory locks paired with a 15-second TTL lease (renewed every 5s) and epoch fencing. Idle writer connections can coalesce up to `32` ready direct-chat room turns into a single PostgreSQL transaction (`IM_MESSAGE_WRITE_CROSS_ROOM_LIMIT`), amortizing WAL commit latency under high concurrency.
- **Partitioned Completion-Ledger Archival**: `im.message_send_completions` retains active idempotency records across a 14-day recovery window; once older than 14 days and confirmed dispatched past the logical-replication (`pgoutput`) CDC watermark, records archive automatically into monthly range partitions (`im.message_send_completions_archive`).

### 4. Paginated Personal Snapshot Reset & Atomic Shadow-Table Swap

When a new device signs in or a long-offline device's `user_sync_sequence` falls below the compacted `user_sync_log` floor:
1. The server replies with `ResetRequired`, and the client fetches `SnapshotManifest` (binding `base_user_sync_sequence`, `page_count`, and the 32-byte `root_digest`).
2. Pages stream in strictly ascending `(projection_kind, entity_key)` order using the deterministic `"IMSP"` (`schemaVersion = 1`) binary page format (max `60 KiB` / `500` items per page). Each page's SHA-256 digest and rolling hash chain (`IM-SNAPSHOT` domain) are verified before inserting into SQLite **shadow tables**.
3. Interrupted imports resume from the last verified page without corrupting live tables or active UI.
4. Once every page and the final `root_digest` verify, a single SQLite transaction atomically swaps the live projection and sends `SnapshotAck`.

---

## Client List Engines & Interactive UX Architecture

To eliminate jank and layout jumps across the three most performance-critical surfaces of an IM client—**high-frequency conversation list reordering**, **bidirectional chat timeline pagination & live insertions**, and **keyboard/tray transitions**—each platform engineers dedicated data structures and viewport containers tailored to its rendering pipeline:

### 1. 100k-Scale 120Hz Conversation List Architecture

All clients enforce the same strict total ordering `(isPinned DESC, lastActivity DESC, roomID ASC)` (where `roomID` breaks same-millisecond ties deterministically, matching the SQLite composite index) and perform **incremental SQLite reads scoped strictly to mutated `roomIDs`**:

- **Apple Native (`IMApp` + zero-dependency `RankedSortedMap`)** (see [Conversation List Optimization Design](docs/proposals/conversation-list-optimization-design.md)):
  - **Arena-Allocated Order-Statistic Treap**: Replaces pointer-chasing heap nodes with a contiguous `ContiguousArray<Node>`, `Int32` indices, and a `freeList` allocator—eliminating per-node heap allocations and ARC traffic while maximizing CPU cache locality. Initial loads from sorted SQLite rows build in **$O(n)$ linear time via a monotonic-stack Cartesian tree**, while dynamic promotions, pin toggles, deletions, and rank lookups run in $O(\log n)$ (**5× to 7.7× faster** than sorted arrays at 100,000 conversations).
  - **Background Actor Reordering + Decoupled Structure vs. Per-Row `@Observable` Nodes + 120Hz Frame Coalescing**: All Treap mutations and ordered-ID materialization run off the main thread inside `ConversationListIndexActor`, publishing an $O(1)$ immutable `ConversationListCollection` reference swap to `@MainActor`. Outer `ForEach` binds solely to `[RoomID]` structure, while `ConversationRowNodeStore` mounts `@Observable ConversationRowNode` instances on demand only for the ~20 visible rows. Combined with an 80–120Hz ProMotion `CADisplayLink` frame driver and **scroll-order freezing (`isOrderFrozen`)**, off-screen message bursts trigger **`0` outer list structure recomputations (`structRevs = 0`)** while scrolling—sustaining **119.1–119.5 FPS (P95 frame time `8.3 ms`)** on an iPhone 17 Pro Max across **100,000 conversations at 1,000 updates/sec**.
- **Flutter Client (`flutter-im`: `ConversationIndex`)**:
  - Implements a single-cell **Order-Statistic Treap** tuned for Dart's generational tracing GC, supporting $O(n)$ Cartesian tree bulk builds, $O(\log n + K)$ viewport slicing, and a **single-pass in-place `replaceOrRemove` fast path**—when an updated conversation's sort key remains strictly between its inorder predecessor and successor, the node updates in place (`reordered = false`) with zero tree rotations or list structure rebuilds.
- **Android Jetpack Compose (`compose-im`: `RoomSections`)**:
  - Derives `visible` (inbox), `archived`, and aggregate unread counts in a single lazy pass over `kotlinx.collections.immutable.PersistentList` per snapshot (reusing the backing list with zero extra allocation when no rooms are archived), pairing stable `room.toString()` keys with structural equality to confine `LazyColumn` recomposition to mutated rows.

### 2. Bidirectional Windowed & Anchor-Pinned Chat Message Timeline

Chat timelines must simultaneously support opening at the latest message, prepending older pages while scrolling up, jumping directly into arbitrary historical windows from search hits, receiving live messages while reading history without shifting the viewport, and absorbing height changes from edits or withdrawals:

- **Apple Native (`IMApp` / `IMAppMac`: `ChatTimelineScroll`)**:
  - **Non-Inverted Native Host Containers + Shared SwiftUI Rows**: Rather than using inverted scroll views (which invert scrollbars, trackpad momentum, and accessibility traversal), iOS/iPadOS hosts pure SwiftUI row builders inside a non-inverted **`UICollectionView` + `UIHostingConfiguration`**, and macOS uses a non-inverted **`NSTableView` + `NSHostingView`**, driven by a shared **5-case `ChatTimelineStructuralUpdate` diffing strategy**.
  - **Momentum-Scroll Prefix Staging (`ChatHistoryBuffer`) & Pixel-Exact Reading Anchor (`ChatReadingAnchor`)**: Older pages arriving during finger drag or deceleration are staged inside `ChatHistoryBuffer` rather than mutating layout mid-gesture. Once scrolling settles, `ChatReadingAnchor` restores the exact visual position of a retained visible row (`row.minY = anchor.y * (viewport.height - row.height)`)—keeping the user's reading line pixel-stationary even when prepending older rows simultaneously evicts tail rows from the active window.
- **Flutter Client (`flutter-im`: standalone `im_chat_list` package)**:
  - **Dual-Sliver Center-Anchored Viewport (`BidirectionalChatListView` + custom `ChatReadingRenderViewport` / `ChatReadingRenderSliver`)**: Built on `CustomScrollView(center: _centerKey, reverse: true)` with custom render slivers that record exact laid-out child geometry rather than relying on estimated item extents.
  - **$O(1)$ Exact Item Jump & Zero-Shift Negative-Sliver Growth**: `ChatListController.jumpToItem(key, alignment: 0.3)` promotes any target message key directly to the `center` sliver origin for instant $O(1)$ search-hit positioning without measuring preceding items. While reading older history, locking `readingAnchor` lets newly arriving live messages grow downward in the negative sliver (incrementing `unseenNewerCount`) while `ChatReadingRenderViewport` compensates layout deltas from keyboard resizing or above-viewport edits/withdrawals so the top-visible message never shifts; short conversations automatically top-align (`alignShortListToTop`) instead of floating at the bottom.
- **Android Jetpack Compose (`compose-im`: `ChatTimeline` + `ChatRoom`)**:
  - **$O(N + M)$ Dual-Cursor Timeline Merge**: `chatTimeline()` merges newest-first `RoomMessage` items with `TimelineNotice` restriction/system notices by `timelineSequence` in a single linear pass into typed `ChatEntry` items with stable `key` and `contentType` (`message` / `removed` / `notice`) for optimal `LazyColumn` slot reuse.
  - **Anchor-Bound Scroll Restoration (`ReadingPosition` / `SettledScroll`)**: Preserves reading anchor message ID and pixel offset across older-page prepends, message edits/withdrawals, and screen rotations; single-image bubbles and multi-image grids lock aspect-ratio geometry upfront from wire metadata, pairing `ThumbHash` placeholders with `ProgressivePixelReveal` shaders for zero layout shift during media downloads.

### 3. Unified Chat Composer Dock & Keyboard Transition FSM

iOS, Android Compose, and Flutter share a single bottom-dock geometry invariant (`dockHeight = max(imeHeight, trayHeight + safeBottom)`) and non-reentrant transition FSM (see [`chat-dock-keyboard-sync.zh-CN.md`](docs/architecture/chat-dock-keyboard-sync.zh-CN.md)):
- Switching from the soft keyboard to the emoji/attachment tray pre-stages the target tray height before dismissing the keyboard on the next frame; switching back holds the tray floor until the system IME physically covers it—achieving zero gap flash and zero composer bounce.

### 4. Native Desktop & Foldable Adaptations

- **Foldable & Tablet Layouts**: `IMApp` adapts cleanly across four-orientation iPad layouts and **iPhone Duo foldable** dual-pane postures, with shared-element hero zoom transitions in the multi-image gallery.
- **True Native macOS Client (`IMAppMac`)**: Built as a dedicated macOS target (not Mac Catalyst) with split-column navigation, vibrancy search toolbar, persistent non-blocking background TLS 1.3 connectivity when unfocused, and an always-on-top desktop incoming-call HUD.

---

## Repository Layout

```text
ilMli/
├── Protocol/                     # Single source of truth for Protobuf wire contracts (protocol_version.txt = 1)
├── IMCore/                       # Swift domain primitives, strong IDs, operation fingerprints & SnapshotProjection codec
├── IMCompression/                # Swift RFC 1950 zlib framing codec with 64x decompression-bomb protection
├── MessageSubstringSearch/       # Swift character-gram SQLite FTS5 local substring search engine
├── RankedSortedMap/              # Swift O(log N) ranked sorted map for conversation list ordering
├── IMClientKit/                  # Apple client SDK (Keychain, GRDB SQLite sync engine, Outbox, TLS/HTTP, Call coordinator)
├── IMApp/                        # Native iOS/iPadOS (IMApp) & macOS (IMAppMac) SwiftUI apps + NotificationServiceExtension
├── IMServer/                     # Swift 6.4 / Vapor 5 backend services
│   ├── Sources/
│   │   ├── IMServerContracts/    # Transport- and DB-agnostic domain contracts
│   │   ├── IMServerApplication/  # Room, resource, sync & CallControlService state-machine orchestration
│   │   ├── IMServerInfrastructure/# PostgreSQL stores, fencing, local/Aliyun OSS, ClamAV & LiveKit adapters
│   │   ├── IMServerGateway/      # SwiftNIO TLS 1.3 gateway, 18B framing, backpressure & push fan-out
│   │   ├── IMServerHTTP/         # Vapor 5 Account, Media, LiveKit Webhook & Admin HTTPS routes
│   │   ├── IMActor*/             # Custom signed mTLS distributed virtual-actor runtime & shard host
│   │   ├── IMServerApp/          # Realtime TLS Gateway & Sharded Room Core executable
│   │   ├── IMAccountServerApp/   # Isolated account authentication & credential-issuance executable
│   │   ├── IMOperatorServerApp/  # Loopback-only durable-work replay & operator control executable
│   │   └── IMAdminServerApp/     # Loopback-only ops administration & compliance server executable
├── compose-im/                   # Native Android client (Kotlin 2.2 · Jetpack Compose · API 26+)
│   ├── im-protocol/              # Protobuf Lite codegen, 18B codec & 115 Swift↔Kotlin frame interop vectors
│   ├── im-compression/           # Kotlin zlib frame compression module
│   ├── im-network/               # Conscrypt / Platform TLS 1.3 persistent connection, heartbeat & reconnect
│   ├── im-client/                # Android SDK (Keystore vault, SQLite sync & Outbox, media range & call signaling)
│   ├── thumbhash/                # Kotlin ThumbHash encoder/decoder
│   ├── progressive-pixel-reveal/ # Compose progressive reveal shader (API 33+ AGSL + API 26–32 fallback)
│   ├── message-substring-search/ # Android SQLite FTS5 local substring search library
│   └── app/                      # Compose UI app (including sandboxed :pdf process & LiveKit CallOverlay)
├── flutter-im/                   # Flutter cross-platform workspace (Dart 3.14+ · iOS / Android)
│   ├── packages/                 # 9 modular packages: im_protocol · im_core · im_compression · im_media_range ·
│   │                             # im_thumbhash · im_progressive_reveal · im_message_search · im_chat_list · im_client_kit
│   └── app/                      # Feature-First app UI (chat/ · contacts/ · settings/ · call/)
├── IMAdminWeb/                   # Web Operations & Compliance Console (React 19 · TypeScript 7 · Vite 8 · Ant Design 6)
├── infra/                        # Infrastructure, authoritative SQL & operational tooling
│   ├── sql/                      # schema.sql (im-current-1) · admin-schema.sql · compliance-*.sql · room-dispatch-cdc.sql
│   ├── observability/prometheus/ # Low-cardinality Prometheus alert rules, scrape configs & promtool unit tests
│   ├── scripts/                  # Local stack runner, logical restore, physical WAL PITR drill & shard config generators
│   └── docs/                     # 20+ ADRs, 100k mega-group capacity contract, runbooks & residual risk register
├── deploy/livekit/               # Self-hosted LiveKit SFU test and production configuration templates
├── scripts/                      # Protobuf codegen, schema contract sync, architectural boundary gates & verify.sh
└── docs/                         # System architecture map, configuration injection guide, proposals & Linux cross-compile guide
```

---

## Quick Start

### Prerequisites

| Target | Recommended Toolchain |
| --- | --- |
| **Local Backend Stack** | Docker + Docker Compose v2 (bundles PostgreSQL 16, Nginx, and Swift 6.4.2 containers) |
| **Native Backend Build** | Swift `6.4.2` + PostgreSQL 16 `libpq` + `pkg-config` + `protobuf-compiler` |
| **Apple Clients (`IMApp` / `IMAppMac`)** | macOS + Xcode `27.2` (Swift `6.4.2`, deployment target iOS `18.0+` / macOS `15.0+`) |
| **Android Client (`compose-im`)** | JDK `17` + Android SDK `API 36` (`minSdk 26`) |
| **Flutter Client (`flutter-im`)** | Flutter Stable (Dart `^3.14.0`) + system SQLite shared library (for Dart FFI tests) |
| **Admin Console (`IMAdminWeb`)** | Node.js `22+` / `24` + npm |

---

### Step 1: Boot the Local Backend Stack

```bash
# 1. Generate local-only secrets (infra/.env.local) & dev root CA, and start PostgreSQL 16 + Room Core + Gateway + Account + Operator + Nginx
bash infra/scripts/run_local_account_stack.sh

# 2. Run black-box end-to-end smoke verification (ephemeral HTTPS account registration -> TLS 1.3 auth -> direct message send -> SyncPull verification)
bash infra/scripts/verify_local_account_stack.sh
```

Only two loopback endpoints are published to the host (PostgreSQL, metrics, and internal HTTP listeners stay isolated inside the Docker network):
- **Account HTTPS Endpoint**: `https://localhost:8443`
- **Realtime Gateway (TLS 1.3)**: `localhost:7443`
- **Local Development Root CA**: `infra/local-ca/root.crt` (install and enable full trust on your iOS Simulator or test device before connecting to `https://localhost:8443`).

---

### Step 2: Launch Any Client

#### 1. Apple Native Clients (`IMApp` for iOS/iPadOS & `IMAppMac` for macOS)

```bash
cp IMApp/Config/Local.xcconfig.example IMApp/Config/Local.xcconfig
```

Edit `IMApp/Config/Local.xcconfig` (note: Xcode `.xcconfig` treats `//` as a comment, so escape URL slashes as `/$()/`):

```xcconfig
IM_ACCOUNT_BASE_URL = https:/$()/localhost:8443
IM_GATEWAY_HOST = localhost
IM_GATEWAY_PORT = 7443
DEVELOPMENT_TEAM = YOUR_APPLE_TEAM_ID
```

Open `IMApp/IMApp.xcodeproj` in Xcode and run either **`IMApp`** (iPhone / iPad) or **`IMAppMac`** (native macOS).

#### 2. Android Jetpack Compose Client (`compose-im`)

```bash
cp compose-im/local.properties.example compose-im/local.properties
```

Configure `compose-im/local.properties` (`10.0.2.2` routes from the Android Emulator to the host's loopback interface):

```properties
IM_ACCOUNT_BASE_URL=https://10.0.2.2:8443
IM_GATEWAY_HOST=10.0.2.2
IM_GATEWAY_PORT=7443
```

Assemble or install the Debug APK:

```bash
cd compose-im
./gradlew :app:assembleDebug
```

#### 3. Flutter Cross-Platform Client (`flutter-im`)

```bash
cd flutter-im/app
cp config/env.example.json config/env.local.json
# Optional for physical iOS device signing:
cp ios/Flutter/Local.xcconfig.example ios/Flutter/Local.xcconfig

flutter pub get
flutter run --dart-define-from-file=config/env.local.json
```

> When testing against the self-signed local stack, set `"IM_ALLOW_SELF_SIGNED_TLS": true` in `config/env.local.json` (scoped strictly to the configured IM host; defaults to `false`).

---

### Step 3: Try the Admin Console & LiveKit Calling (Optional)

#### One-Command Local Admin Console Demo

With PostgreSQL 16, Swift 6.4, and Node.js installed locally, spin up an isolated loopback PostgreSQL cluster + `IMAdminServerApp` + Vite dev server pre-seeded with demo accounts:

```bash
python3 scripts/run_admin_local.py start
# Open http://127.0.0.1:5173 (generated admin credentials are written to gitignored infra/local-admin/credentials.json)

# Stop when finished
python3 scripts/run_admin_local.py stop
```

> **Production Security Requirement**: Never expose `/admin/` or `/admin/api/` to the public internet without strict reverse-proxy IP / VPN allowlists (and dedicated `X-IM-Compliance-Gate` + TOTP for compliance endpoints). See [`IMAdminWeb/README.md`](IMAdminWeb/README.md) and [`IMAdminWeb/COMPLIANCE.md`](IMAdminWeb/COMPLIANCE.md).

#### Enable Self-Hosted LiveKit 1v1 Audio/Video Calling

Follow [`deploy/livekit/README.md`](deploy/livekit/README.md) to start the LiveKit SFU container and set `IM_LIVEKIT_PUBLIC_URL`, `IM_LIVEKIT_INTERNAL_URL`, `IM_LIVEKIT_API_KEY`, and `IM_LIVEKIT_API_SECRET` in the server environment.

---

## Zero-Hardcoded Configuration Injection

The repository contains **zero hardcoded server IPs, production domains, private keys, API secrets, or Apple Team IDs**. Every target injects environment configuration via gitignored local override files or build flags:

| Target | Gitignored Local Override | CLI / CI Override | Release Build Safeguard |
| --- | --- | --- | --- |
| **Apple (`IMApp` / `IMAppMac`)** | `IMApp/Config/Local.xcconfig` | `xcodebuild IM_ACCOUNT_BASE_URL=...` | `validate_network_configuration.sh` fails the build on `localhost`, raw IPs, HTTP, or unresolved placeholders |
| **Android (`compose-im`)** | `compose-im/local.properties` | `./gradlew -PIM_ACCOUNT_BASE_URL=...` | Release builds ship an empty default endpoint and disable Sign In until configured |
| **Flutter (`flutter-im`)** | `flutter-im/app/config/env.local.json`<br/>`flutter-im/app/ios/Flutter/Local.xcconfig` | `--dart-define-from-file=...` | Enforces system root CA validation by default (`IM_ALLOW_SELF_SIGNED_TLS=false`) |
| **Backend (`IMServer` / `infra`)** | `infra/.env.local` (strict 12-key contract) | Environment variables (`IMServer/*.env.example`) | Refuses to bind listeners unless all required env vars and `SchemaReadiness` (157 relations + 65 SQL checks) pass |

See **[Configuration Injection Guide](docs/configuration.md)** for full details.

---

## Build, Verification & CI Quality Gates

### Unified Full-Stack Local Gate

```bash
# Runs Swift packages, PostgreSQL integration, protocol/schema/doc contracts, and iOS build/tests
bash scripts/verify.sh
```

### Per-Module Verification Commands

```bash
# 1. Architectural boundaries, Protobuf codegen, Schema contract & documentation gates
python3 scripts/sync_schema_contract.py --check
python3 scripts/check_server_boundaries.py
python3 scripts/check_actor_serialization_boundaries.py
python3 -m unittest discover -s scripts -p 'test_*.py'
bash scripts/check_protobuf_generated.sh
bash scripts/check_actor_protobuf_generated.sh
bash scripts/check_schema_readiness_tables.sh
bash scripts/check_runtime_env_examples.sh
bash scripts/check_document_links.sh
bash scripts/check_document_structure.sh

# 2. Swift core & Apple ClientKit test suites
swift test --disable-automatic-resolution --package-path IMCore
bash scripts/run_clientkit_native_tests.sh --disable-automatic-resolution --no-parallel

# 3. Backend build, PostgreSQL clean-bootstrap drift check & Admin DB integration tests
swift build --disable-automatic-resolution --build-tests --package-path IMServer
bash scripts/test_postgres_schema_bootstrap.sh
bash scripts/test_admin.sh

# 4. iOS generic simulator test-bundle build & native macOS client build
bash IMApp/Scripts/verify_generic_simulator_build.sh
xcodebuild -project IMApp/IMApp.xcodeproj -scheme IMAppMac -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build

# 5. Android Jetpack Compose protocol interop vectors, build & unit tests
(cd compose-im && ./gradlew :im-protocol:test :im-network:test :app:compileDebugKotlin :app:testDebugUnitTest)

# 6. Flutter 7 pure-Dart SDK test suites & full static analysis
for pkg in im_protocol im_core im_compression im_media_range im_message_search im_thumbhash im_client_kit; do
  (cd "flutter-im/packages/$pkg" && flutter pub get && dart test)
done
(cd flutter-im/app && flutter pub get && flutter analyze --no-pub)

# 7. Admin Web TypeScript check, production bundle & Playwright tests
(cd IMAdminWeb && npm ci && npm run build && npm test)
```

### Continuous Integration ([`.github/workflows/verify.yml`](.github/workflows/verify.yml))

Every push and pull request runs 5 parallel Linux jobs on GitHub-hosted runners by default:
1. **`swift-and-postgres`**: Builds all server products (Debug + Release) inside `swift:6.4.2-jammy` and executes full PostgreSQL 16 integration suites across 3 service instances (primary, secondary, control with `wal_level=logical`), covering Room Core leases, `pgoutput` CDC, media scanning, and Admin routes.
2. **`operational-config`**: Runs Python policy & contract unit tests, schema synchronization checks, runtime `.env.example` coverage, Markdown link/structure gates, `promtool` Prometheus alert unit tests, and local Docker Compose isolation checks.
3. **`android-compose`**: Compiles `:im-protocol`, `:im-network`, `:im-client`, and `:app` and executes unit tests (including 115 Swift ↔ Kotlin binary frame interop vectors).
4. **`flutter-client`**: Runs unit and loopback integration tests across all 7 pure-Dart SDK packages (including SQLite FFI and single-flight credential refresh) plus `flutter analyze` across widget packages and `app`.
5. **`admin-web`**: Runs `tsc --noEmit` and `vite build` on Node.js 24.

> Five additional macOS / Xcode 27.2 jobs (`swift-clientkit`, `macos-build`, `ios-build-for-testing`, `ios-unit-tests`, `ios-ui-tests`) activate automatically when a self-hosted `xcode-27` runner is attached and repository variable `ENABLE_XCODE_27_RUNNER` is set to `true`.

---

## Observability, Operator Control Plane & Disaster Recovery

- **Low-Cardinality Prometheus Metrics & Tested Alert Rules**: Exports active connections, shard write throughput, cross-room batch commit histograms, sync/profile routing health, 5-pool DB saturation, and completion-ledger growth metrics, backed by `promtool`-verified alert rules in [`infra/observability/prometheus/`](infra/observability/prometheus/im-alerts.yml) (see [Observability Guide](infra/docs/10-operations/observability.md)).
- **Loopback Operator Replay (`IMOperatorServerApp`)**: Provides an audited, `127.0.0.1`-only control plane for replaying paused durable background work and executing emergency account disables (see [Operator Replay Runbook](infra/docs/10-operations/durable-work-operator-replay.md) and [Account Disable Runbook](infra/docs/10-operations/account-disable-runbook.md)).
- **PostgreSQL Logical Restore & Physical WAL PITR Drills**: Versioned scripts ([`test_postgres_logical_restore.sh`](infra/scripts/test_postgres_logical_restore.sh) and [`test_postgres_pitr.py`](infra/scripts/test_postgres_pitr.py)) verify clean physical base backups, archived WAL replay, exact pre-/post-target transaction boundaries, and post-recovery write readiness on ephemeral PostgreSQL 16 clusters.
- **Zero-Downtime Gateway Scale-Out**: Add stateless edge Gateways online without disturbing active Room Core writer epochs via [`prepare_room_actor_configuration.py --extend-from`](IMServer/README.md#增加接入-gateway).

---

## Implementation Scope & Documentation Map

This repository distinguishes strictly between **"implemented in-repo and verified via automated local/container suites"** and **"production launch sign-off"** (which additionally requires target cloud secret management, commercial APNs / Android push credentials, multi-gateway long-duration mixed-workload soak reports, and operational RPO/RTO sign-off). All external launch gates are tracked transparently in **[Implementation Status & Release Evidence](infra/docs/implementation-status.md)** and **[Residual Risk Register](infra/docs/10-operations/residual-risk-register.md)**.

| Category | Key Documents (Chinese Authoritative Docs) |
| --- | --- |
| **Overview & Status** | [Documentation Index](docs/README.md) · [Current System Architecture](docs/current-system-map.md) · [Implementation Status & Evidence](infra/docs/implementation-status.md) · [Configuration Injection Guide](docs/configuration.md) |
| **Cross-Platform & Proposals** | [120Hz Conversation List Optimization](docs/proposals/conversation-list-optimization-design.md) · [Chat Dock & Keyboard Sync Architecture](docs/architecture/chat-dock-keyboard-sync.zh-CN.md) · [Actor & Protobuf Serialization Boundaries](docs/architecture/actor-protobuf-boundaries.zh-CN.md) · [Android Native Implementation Plan](docs/proposals/android-native-libraries.md) · [1v1 LiveKit Calling Design](docs/proposals/call-media-engine-design.md) · [Aliyun OSS & ClamAV Integration](docs/proposals/aliyun-oss-integration.md) · [Favorite Snapshots Design](docs/proposals/favorite-snapshots.md) |
| **Backend & Operations** | [IMServer Deployment & Scaling](IMServer/README.md) · [Infrastructure & Runbooks Index](infra/docs/README.md) · [ADR Register](infra/docs/ADR-REGISTER.md) · [100k Mega-Group Capacity Contract](infra/docs/09-capacity/standard-100k.md) · [Native Linux Release Cross-Compilation](docs/guides/native-linux-release.md) |
| **Subproject Guides** | [Apple Client (`IMApp`)](IMApp/README.md) · [Android Client (`compose-im`)](compose-im/README.md) · [Flutter Client (`flutter-im`)](flutter-im/app/README.md) · [Admin Console (`IMAdminWeb`)](IMAdminWeb/README.md) · [Compliance Center Runbook](IMAdminWeb/COMPLIANCE.md) · [LiveKit SFU Deployment](deploy/livekit/README.md) |

---

## License

Released under the [MIT License](LICENSE). Third-party dependencies remain subject to their respective upstream licenses.

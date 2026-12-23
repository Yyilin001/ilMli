import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fixnum/fixnum.dart';
import 'package:im_client_kit/im_client_kit.dart';
import 'package:im_core/im_core.dart';
import 'package:im_media_range/im_media_range.dart';
import 'package:im_protocol/im_protocol.dart' as proto;
import 'package:im_protocol/src/generated/im_realtime/realtime.pb.dart'
    as wire;
import 'package:test/test.dart';

final class _FakePlatformBridge extends ImNativeCallPlatformBridge {
  final List<String> events = <String>[];

  @override
  Future<void> reportIncomingCall({
    required CallId callId,
    required String callerDisplayName,
    required bool isVideo,
  }) async {
    events.add('incoming:${callId.rawValue}:$isVideo');
  }

  @override
  Future<void> reportOutgoingCallStarted({
    required CallId callId,
    required String calleeDisplayName,
    required bool isVideo,
  }) async {
    events.add('outgoing:${callId.rawValue}:$isVideo');
  }

  @override
  Future<void> reportCallConnected(
    CallId callId, {
    bool isOutgoing = true,
    bool speakerOn = false,
  }) async {
    events.add('connected:${callId.rawValue}');
  }

  @override
  Future<void> reportCallEnded(CallId callId, CallEndReason reason) async {
    events.add('ended:${callId.rawValue}:${reason.name}');
  }
}

final class _FakeArbitrator implements ImVoiceAudioArbitrator {
  int suspendCount = 0;
  int resumeCount = 0;

  @override
  Future<void> suspendVoiceMessagingForCall() async => suspendCount++;

  @override
  Future<void> resumeVoiceMessagingAfterCall() async => resumeCount++;
}

void main() {
  test('HttpImAuthRepository executes full register -> issue -> profile -> signOut flow against loopback server', () async {
    final userId = UuidBytesCodec.generateV4();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    server.listen((HttpRequest req) async {
      final rawBody = await utf8.decoder.bind(req).join();
      final body = rawBody.isEmpty
          ? const <String, Object?>{}
          : (jsonDecode(rawBody) as Map<String, Object?>);

      req.response.headers.contentType = ContentType.json;
      if (req.uri.path == '/api/account-auth/password/register') {
        req.response.write(jsonEncode({'accountAssertion': 'assert-token-1'}));
      } else if (req.uri.path == '/api/device-credentials') {
        final cancellation = body['cancellation']! as Map<String, Object?>;
        final nestedDevice = cancellation['deviceID']! as Map<String, Object?>;
        expect(nestedDevice['rawValue'], body['deviceID']);
        req.response.write(
          jsonEncode({
            'userID': userId,
            'deviceID': body['deviceID'],
            'accessToken': 'access-token-1',
            'accessTokenExpiresAtMilliseconds':
                DateTime.now().add(const Duration(minutes: 15)).millisecondsSinceEpoch,
            'refreshCredential': 'refresh-token-1',
            'revocationCredential': 'im-revoke-v1.test',
            'revocationCredentialExpiresAtMilliseconds':
                DateTime.now().add(const Duration(days: 30)).millisecondsSinceEpoch,
            'registrationCancellation': body['cancellation'],
          }),
        );
      } else if (req.uri.path == '/api/devices/revoke-current') {
        req.response.write(jsonEncode({'revoked': true}));
      } else {
        req.response.statusCode = 404;
      }
      await req.response.close();
    });

    final env = proto.ImServerEnvironment(
      name: 'Loopback',
      accountBaseUri: Uri.parse('http://127.0.0.1:${server.port}'),
      gatewayHost: '127.0.0.1',
      gatewayPort: 7443,
      useTls: false,
    );
    final credStore = InMemorySecureCredentialStore();
    final repo = HttpImAuthRepository(credentialStore: credStore);

    final session = await repo.registerWithPassword(
      environment: env,
      accountHandle: 'alice_dev',
      password: 'super_secure_password_123',
      publicHandle: PublicHandle('@Alice_Dev'),
      displayName: 'Alice Dev',
    );
    expect(session.identity.userId.rawValue, userId);
    expect(session.identity.handle.rawValue, 'alice_dev');
    expect((await credStore.loadCredentials())?.accessToken, 'access-token-1');

    await repo.signOut(session);
    expect(await credStore.loadCredentials(), isNull);
  });

  test('TlsRealtimeClient + ImCallStateMachine complete handshake, CallCreate, audio activation, and CallSyncActive', () async {
    final userId = UserId(UuidBytesCodec.generateV4());
    final deviceId = DeviceId(UuidBytesCodec.generateV4());
    final roomId = RoomId(UuidBytesCodec.generateV4());
    final peerId = UserId(UuidBytesCodec.generateV4());
    final callId = CallId(UuidBytesCodec.generateV4());

    final serverSocket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(serverSocket.close);

    serverSocket.listen((Socket client) {
      final decoder = FrameDecoder(
        limits: FrameLimits(
          maximumPayloadBytes: 256 * 1024,
          acceptedVersions: const {0, proto.imRealtimeProtocolVersion},
        ),
      );
      client.listen((Uint8List data) {
        for (final frame in decoder.append(data)) {
          final env = proto.Envelope.fromBuffer(frame.payload);
          late proto.Envelope reply;
          late FrameCommand replyCmd;
          var replyVersion = proto.imRealtimeProtocolVersion;

          switch (env.whichBody()) {
            case proto.Envelope_Body.clientHello:
              replyVersion = 0;
              replyCmd = FrameCommand.serverHello;
              reply = proto.Envelope(
                requestId: Int64(frame.requestId),
                protocolVersion: 0,
                serverHello: proto.ServerHello(
                  selectedProtocolVersion: proto.imRealtimeProtocolVersion,
                  selectedCapabilityProfile: 'im-client-v1',
                  selectedFrameCompression:
                      proto.FrameCompression.FRAME_COMPRESSION_ZLIB,
                  supportsMessageSendOperations: true,
                  maximumMessageSendPayloadBytes:
                      FrameLimits.defaultMaximumMessageSendPayloadBytes,
                ),
              );
            case proto.Envelope_Body.authenticate:
              replyCmd = FrameCommand.authenticated;
              reply = proto.Envelope(
                requestId: Int64(frame.requestId),
                protocolVersion: proto.imRealtimeProtocolVersion,
                authenticated: proto.Authenticated(
                  userId: UuidBytesCodec.encode(userId.rawValue),
                  deviceId: UuidBytesCodec.encode(deviceId.rawValue),
                  selectedCapabilityProfile: 'im-client-v1',
                  selectedFrameCompression:
                      proto.FrameCompression.FRAME_COMPRESSION_ZLIB,
                  supportsMessageSendOperations: true,
                ),
              );
            case proto.Envelope_Body.callCreate:
              replyCmd = FrameCommand.callCreated;
              reply = proto.Envelope(
                requestId: Int64(frame.requestId),
                protocolVersion: proto.imRealtimeProtocolVersion,
                callCreated: proto.CallCreated(
                  callId: UuidBytesCodec.encode(callId.rawValue),
                ),
              );
            case proto.Envelope_Body.callCancel:
              replyCmd = FrameCommand.callEnded;
              reply = proto.Envelope(
                requestId: Int64(frame.requestId),
                protocolVersion: proto.imRealtimeProtocolVersion,
                callEnded: proto.CallEnded(
                  callId: UuidBytesCodec.encode(callId.rawValue),
                  reason: wire.CallEndReason.CALL_END_REASON_CANCELLED,
                ),
              );
            case proto.Envelope_Body.callSyncActive:
              replyCmd = FrameCommand.callActiveState;
              reply = proto.Envelope(
                requestId: Int64(frame.requestId),
                protocolVersion: proto.imRealtimeProtocolVersion,
                callActiveState: proto.CallActiveState(
                  activeCall: proto.CallSessionSnapshot(
                    callId: UuidBytesCodec.encode(callId.rawValue),
                    roomId: UuidBytesCodec.encode(roomId.rawValue),
                    callerUserId: UuidBytesCodec.encode(peerId.rawValue),
                    initialKind: wire.CallKind.CALL_KIND_VIDEO,
                    currentKind: wire.CallKind.CALL_KIND_VIDEO,
                    state: wire.CallState.CALL_STATE_RINGING,
                  ),
                ),
              );
            default:
              continue;
          }

          client.add(
            FrameEncoder.encode(
              ImFrame(
                version: replyVersion,
                flags: FrameFlags.headerBoundRequestId,
                command: replyCmd,
                requestId: frame.requestId,
                payload: reply.writeToBuffer(),
              ),
            ),
          );
        }
      });
    });

    final env = proto.ImServerEnvironment(
      name: 'LoopbackGW',
      accountBaseUri: Uri.parse('http://127.0.0.1:8080'),
      gatewayHost: '127.0.0.1',
      gatewayPort: serverSocket.port,
      useTls: false,
    );
    final realtime = TlsRealtimeClient(environment: env);
    addTearDown(realtime.dispose);

    final handshake = await realtime.connectAndAuthenticate(
      ImStoredCredentials(
        userId: userId,
        deviceId: deviceId,
        accessToken: 'tok',
        accessTokenExpiresAtMs:
            DateTime.now().add(const Duration(minutes: 10)).millisecondsSinceEpoch,
        refreshCredential: 'ref',
        revocationCredential: 'rev',
        revocationCredentialExpiresAtMs:
            DateTime.now().add(const Duration(days: 30)).millisecondsSinceEpoch,
      ),
    );
    expect(handshake.protocolVersion, 1);
    expect(handshake.compressionEnabled, isTrue);

    final bridge = _FakePlatformBridge();
    final arbitrator = _FakeArbitrator();
    final callMachine = ImCallStateMachine(
      realtimeClient: realtime,
      platformBridge: bridge,
      audioArbitrator: arbitrator,
    );
    addTearDown(callMachine.dispose);

    final outgoing = await callMachine.startOutgoingCall(
      roomId: roomId,
      peerUserId: peerId,
      peerDisplayName: 'Bob',
      kind: CallKind.audio,
    );
    expect(outgoing.callId, callId);
    expect(outgoing.audioSessionActivated, isFalse);
    expect(arbitrator.suspendCount, 1);

    callMachine.onPlatformAudioSessionActivated();
    expect(callMachine.currentCall!.audioSessionActivated, isTrue);

    await callMachine.endOrRejectCall();
    expect(callMachine.currentCall, isNull);
    expect(arbitrator.resumeCount, 1);

    // Reconnect sync recovers missed ringing call.
    await callMachine.syncActiveCallAfterReconnect();
    expect(callMachine.currentCall?.callId, callId);
    expect(callMachine.currentCall?.kind, CallKind.video);
    expect(bridge.events.last, startsWith('incoming:${callId.rawValue}:true'));
  });

  test('SqliteImLocalStore persists rooms, slot mapping, outbox, and FTS5 search', () {
    final store = SqliteImLocalStore.open(
      databasePath: ':memory:',
      searchIndexPath: ':memory:',
      accountScopeId: 'acct-1',
    );
    addTearDown(store.close);

    final roomId = RoomId(UuidBytesCodec.generateV4());
    final senderId = UserId(UuidBytesCodec.generateV4());
    final slot = store.upsertRoom(
      roomId: roomId,
      kind: RoomKind.direct,
      title: 'ECS Bob',
      lastSequence: 10,
      lastPreview: 'hello',
      updatedAtMs: 1000,
    );
    expect(store.roomIdForSlot(slot), roomId);
    expect(store.slotForRoomId(roomId), slot);

    store.enqueueOutbox(
      PendingOutboxOperation(
        clientMessageId: 'client-msg-1',
        roomId: roomId,
        textBody: '发送中的消息',
        createdAtMs: 1100,
      ),
    );
    expect(store.listPendingOutbox(), hasLength(1));

    // Committing message with matching clientMessageId clears the outbox automatically.
    store.upsertMessages([
      StoredMessageRecord(
        messageId: MessageId(UuidBytesCodec.generateV4()),
        roomId: roomId,
        clientMessageId: 'client-msg-1',
        sequence: 11,
        senderUserId: senderId,
        kind: MessageKind.text,
        textBody: '欢迎来到 FlutterIM 测试房间',
        isMine: true,
        createdAtMs: 1200,
      ),
    ]);
    expect(store.listPendingOutbox(), isEmpty);
    expect(store.loadMessagesBefore(roomId: roomId), hasLength(1));

    final hits = store.searchMessages('测试房间', roomId: roomId);
    expect(hits, hasLength(1));
    expect(hits.first.text, contains('FlutterIM'));
  });

  test('ImMediaCacheManager enforces block verification, local thumbnail reuse, and cleanup windows', () async {
    final tempDir = await Directory.systemTemp.createTemp('im-media-cache-test-');
    addTearDown(() => tempDir.delete(recursive: true));

    final cache = ImMediaCacheManager(
      rootDirectory: tempDir,
      accountScopeId: 'acct-1',
    );
    final mediaId = MediaId(UuidBytesCodec.generateV4());
    final bytes = Uint8List.fromList(List<int>.generate(4096, (i) => i & 0xFF));
    final hasher = ResourceBlockHasher()..update(bytes);
    final manifest = hasher.finalize();

    // Write `large` preview with valid manifest.
    await cache.writeVerifiedBytes(
      mediaId: mediaId,
      tier: MediaCacheTier.large,
      bytes: bytes,
      extension: 'jpg',
      manifest: manifest,
    );

    // Thumbnail request reuses existing `large` file without needing a separate thumbnail.
    final resolved = await cache.resolveLocalDisplayFile(
      mediaId,
      requestedTier: MediaCacheTier.thumbnail,
    );
    expect(resolved, isNotNull);
    expect(resolved!.path, contains('large'));
    expect(await cache.computeCacheByteCount(), 4096);

    final freed = await cache.clearCache(CacheCleanupWindow.all);
    expect(freed, 4096);
    expect(await cache.computeCacheByteCount(), 0);
  });

  test('ImLiveSyncService sends valid frame flags and receives single, batched, wake-pull, and SyncAvailable room_head messages', () async {
    final userId = UserId(UuidBytesCodec.generateV4());
    final peerId = UserId(UuidBytesCodec.generateV4());
    final deviceId = DeviceId(UuidBytesCodec.generateV4());
    final roomId = RoomId(UuidBytesCodec.generateV4());
    final roomBytes = UuidBytesCodec.encode(roomId.rawValue);
    final peerBytes = UuidBytesCodec.encode(peerId.rawValue);

    proto.GroupEvent makeMsgEvent(int seq, String text) {
      return proto.GroupEvent(
        sourceEventId: UuidBytesCodec.encode(UuidBytesCodec.generateV4()),
        roomSequence: Int64(seq),
        payload: proto.RoomEventPayload(
          messageAccepted: proto.RoomMessageAcceptedPayload(
            roomId: roomBytes,
            messageId: UuidBytesCodec.encode(UuidBytesCodec.generateV4()),
            roomSequence: Int64(seq),
            timelineSequence: Int64(seq),
            messageRevision: Int64(1),
            senderUserId: peerBytes,
            text: text,
            serverCreatedAtMs: Int64(1700000000000 + seq * 1000),
          ),
        ),
      );
    }

    var syncPullCount = 0;
    final roomPullLog = <int>[];
    final invalidFlagsSeen = <int>[];
    Socket? clientSocket;

    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);

    server.listen((socket) {
      clientSocket = socket;
      final decoder = FrameDecoder(
        limits: FrameLimits(
          maximumPayloadBytes: 256 * 1024,
          acceptedVersions: const <int>{0, proto.imRealtimeProtocolVersion},
        ),
      );
      socket.listen((chunk) {
        for (final frame in decoder.append(chunk)) {
          if (frame.flags.contains(FrameFlags.headerBoundRequestId)) {
            invalidFlagsSeen.add(frame.command.rawValue);
          }
          final env = proto.Envelope.fromBuffer(frame.payload);
          late final proto.Envelope reply;
          late final FrameCommand replyCmd;
          const replyVersion = proto.imRealtimeProtocolVersion;

          switch (env.whichBody()) {
            case proto.Envelope_Body.clientHello:
              replyCmd = FrameCommand.serverHello;
              reply = proto.Envelope(
                requestId: env.requestId,
                protocolVersion: proto.imRealtimeProtocolVersion,
                serverHello: proto.ServerHello(
                  selectedProtocolVersion: proto.imRealtimeProtocolVersion,
                  selectedCapabilityProfile: 'base',
                  selectedFrameCompression:
                      proto.FrameCompression.FRAME_COMPRESSION_UNSPECIFIED,
                  supportsMessageSendOperations: true,
                ),
              );
            case proto.Envelope_Body.authenticate:
              replyCmd = FrameCommand.authenticated;
              reply = proto.Envelope(
                requestId: env.requestId,
                protocolVersion: proto.imRealtimeProtocolVersion,
                authenticated: proto.Authenticated(
                  userId: UuidBytesCodec.encode(userId.rawValue),
                  deviceId: UuidBytesCodec.encode(deviceId.rawValue),
                  selectedCapabilityProfile: 'base',
                ),
              );
            case proto.Envelope_Body.accountRoomChangesStart:
              replyCmd = FrameCommand.accountRoomChangesReady;
              reply = proto.Envelope(
                requestId: env.requestId,
                protocolVersion: proto.imRealtimeProtocolVersion,
                accountRoomChangesReady: proto.AccountRoomChangesReady(
                  connectionEpoch: UuidBytesCodec.encode(
                    UuidBytesCodec.generateV4(),
                  ),
                ),
              );
            case proto.Envelope_Body.syncPull:
              syncPullCount++;
              replyCmd = FrameCommand.syncBatch;
              reply = proto.Envelope(
                requestId: env.requestId,
                protocolVersion: proto.imRealtimeProtocolVersion,
                syncBatch: proto.SyncBatch(
                  generation: Int64(1),
                  nextSyncToken: 'tok-$syncPullCount',
                  hasMore: false,
                  records: syncPullCount == 1
                      ? [
                          proto.SyncRecord(
                            userSyncSequence: Int64(1),
                            sourceEventId: UuidBytesCodec.encode(
                              UuidBytesCodec.generateV4(),
                            ),
                            payload: proto.PersonalSyncPayload(
                              directRoomProfile:
                                  proto.PersonalDirectRoomProfilePayload(
                                    roomId: roomBytes,
                                    targetUserId: peerBytes,
                                    publicHandle: 'ecs_bob',
                                    displayName: 'ECS Bob',
                                  ),
                            ),
                          ),
                        ]
                      : [
                          proto.SyncRecord(
                            userSyncSequence: Int64(2),
                            sourceEventId: UuidBytesCodec.encode(
                              UuidBytesCodec.generateV4(),
                            ),
                            payload: proto.PersonalSyncPayload(
                              roomHead: proto.PersonalRoomHeadPayload(
                                roomId: roomBytes,
                                roomSequence: Int64(14),
                              ),
                            ),
                          ),
                        ],
                ),
              );
            case proto.Envelope_Body.userRoomDirectoryList:
              replyCmd = FrameCommand.userRoomDirectoryPage;
              reply = proto.Envelope(
                requestId: env.requestId,
                protocolVersion: proto.imRealtimeProtocolVersion,
                userRoomDirectoryPage: proto.UserRoomDirectoryPage(
                  rooms: [
                    proto.UserRoomDirectoryEntry(
                      roomId: roomBytes,
                      roomKind: wire.RoomKind.ROOM_KIND_DIRECT,
                    ),
                  ],
                  topologyGeneration: 'topo-1',
                ),
              );
            case proto.Envelope_Body.roomSyncStateBatch:
              replyCmd = FrameCommand.roomSyncStateBatchResult;
              reply = proto.Envelope(
                requestId: env.requestId,
                protocolVersion: proto.imRealtimeProtocolVersion,
                roomSyncStateBatchResult: proto.RoomSyncStateBatchResult(
                  rooms: [
                    proto.RoomSyncStateResult(
                      roomId: roomBytes,
                      state: proto.RoomSyncState(
                        roomId: roomBytes,
                        head: Int64(10),
                        unreadCount: Int64(0),
                      ),
                    ),
                  ],
                ),
              );
            case proto.Envelope_Body.roomLatestVisibleBatch:
              replyCmd = FrameCommand.roomLatestVisibleBatchResult;
              reply = proto.Envelope(
                requestId: env.requestId,
                protocolVersion: proto.imRealtimeProtocolVersion,
                roomLatestVisibleBatchResult: proto.RoomLatestVisibleBatchResult(
                  rooms: const [],
                ),
              );
            case proto.Envelope_Body.groupEventSubscribe:
              replyCmd = FrameCommand.groupEventSubscribed;
              reply = proto.Envelope(
                requestId: env.requestId,
                protocolVersion: proto.imRealtimeProtocolVersion,
                groupEventSubscribed: proto.GroupEventSubscribed(
                  roomId: roomBytes,
                  highWatermark: Int64(10),
                ),
              );
            case proto.Envelope_Body.groupEventTailPull:
              replyCmd = FrameCommand.error;
              reply = proto.Envelope(
                requestId: env.requestId,
                protocolVersion: proto.imRealtimeProtocolVersion,
                error: proto.Error(
                  code: 'INVALID_ARGUMENT',
                  retryable: false,
                ),
              );
            case proto.Envelope_Body.groupEventPull:
              final afterSeq = env.groupEventPull.afterRoomSequence.toInt();
              roomPullLog.add(afterSeq);
              replyCmd = FrameCommand.groupEventPage;
              reply = proto.Envelope(
                requestId: env.requestId,
                protocolVersion: proto.imRealtimeProtocolVersion,
                groupEventPage: proto.GroupEventPage(
                  roomId: roomBytes,
                  events: afterSeq == 0
                      ? [makeMsgEvent(9, 'hist-9'), makeMsgEvent(10, 'hist-10')]
                      : afterSeq == 12
                      ? [makeMsgEvent(13, 'wake-pull-msg')]
                      : afterSeq == 13
                      ? [makeMsgEvent(14, 'sync-head-pull-msg')]
                      : const [],
                  nextRoomSequence: Int64(afterSeq == 0 ? 10 : afterSeq + 1),
                  hasMore: false,
                ),
              );
            default:
              replyCmd = FrameCommand.acknowledged;
              reply = proto.Envelope(
                requestId: env.requestId,
                protocolVersion: proto.imRealtimeProtocolVersion,
                acknowledged: proto.Acknowledged(),
              );
          }

          socket.add(
            FrameEncoder.encode(
              ImFrame(
                version: replyVersion,
                command: replyCmd,
                requestId: frame.requestId,
                payload: reply.writeToBuffer(),
              ),
            ),
          );
        }
      });
    });

    final credStore = InMemorySecureCredentialStore();
    await credStore.saveCredentials(
      ImStoredCredentials(
        userId: userId,
        deviceId: deviceId,
        accessToken: 'tok-live',
        accessTokenExpiresAtMs:
            DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch,
        refreshCredential: 'ref-live',
        revocationCredential: 'rev-live',
        revocationCredentialExpiresAtMs:
            DateTime.now().add(const Duration(days: 7)).millisecondsSinceEpoch,
      ),
    );
    final env = proto.ImServerEnvironment(
      name: 'Loopback',
      accountBaseUri: Uri.parse('http://127.0.0.1:8080'),
      gatewayHost: InternetAddress.loopbackIPv4.address,
      gatewayPort: server.port,
      useTls: false,
    );
    final db = SqliteImLocalStore.open(
      databasePath: ':memory:',
      searchIndexPath: ':memory:',
      accountScopeId: userId.rawValue,
    );
    addTearDown(db.close);
    final service = ImLiveSyncService(
      environment: env,
      credentialStore: credStore,
      authRepository: HttpImAuthRepository(credentialStore: credStore),
      localStore: db,
    );
    addTearDown(service.dispose);

    final receivedTexts = <String>[];
    final allFourReceived = Completer<void>();
    service.events.listen((e) {
      if (e is LiveMessageReceivedEvent) {
        receivedTexts.add(e.message.textBody);
        if (receivedTexts.length == 4 && !allFourReceived.isCompleted) {
          allFourReceived.complete();
        }
      }
    });

    await service.start();
    expect(invalidFlagsSeen, isEmpty);
    expect(db.listRooms(), hasLength(1));

    // Verify loadRoomTail falls back cleanly to GroupEventPull when server returns INVALID_ARGUMENT for GroupEventTailPull.
    final tail = await service.loadRoomTail(roomId, beforeRoomSequence: 0, pageSize: 100);
    expect(tail.messages.map((m) => m.textBody).toList(), ['hist-9', 'hist-10']);

    void push(FrameCommand cmd, proto.Envelope env) {
      clientSocket!.add(
        FrameEncoder.encode(
          ImFrame(
            version: proto.imRealtimeProtocolVersion,
            command: cmd,
            requestId: 0,
            payload: env.writeToBuffer(),
          ),
        ),
      );
    }

    // 1. GroupEventAvailable with singleEvent (seq 11)
    push(
      FrameCommand.groupEventAvailable,
      proto.Envelope(
        requestId: Int64(0),
        protocolVersion: proto.imRealtimeProtocolVersion,
        groupEventAvailable: proto.GroupEventAvailable(
          roomId: roomBytes,
          highWatermark: Int64(11),
          singleEvent: makeMsgEvent(11, 'single-push-msg'),
        ),
      ),
    );
    // 2. GroupEventAvailable with liveEvents (seq 12)
    push(
      FrameCommand.groupEventAvailable,
      proto.Envelope(
        requestId: Int64(0),
        protocolVersion: proto.imRealtimeProtocolVersion,
        groupEventAvailable: proto.GroupEventAvailable(
          roomId: roomBytes,
          highWatermark: Int64(12),
          liveEvents: [makeMsgEvent(12, 'batch-live-msg')],
        ),
      ),
    );
    // 3. GroupEventAvailable wake-only (seq 13 -> triggers GroupEventPull(after=12))
    push(
      FrameCommand.groupEventAvailable,
      proto.Envelope(
        requestId: Int64(0),
        protocolVersion: proto.imRealtimeProtocolVersion,
        groupEventAvailable: proto.GroupEventAvailable(
          roomId: roomBytes,
          highWatermark: Int64(13),
        ),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 120));
    // 4. SyncAvailable -> SyncBatch(roomHead=14) -> triggers GroupEventPull(after=13)
    push(
      FrameCommand.syncAvailable,
      proto.Envelope(
        requestId: Int64(0),
        protocolVersion: proto.imRealtimeProtocolVersion,
        syncAvailable: proto.SyncAvailable(
          eventId: Int64(2),
          highWatermark: Int64(2),
        ),
      ),
    );

    await allFourReceived.future.timeout(const Duration(seconds: 5));
    expect(receivedTexts, [
      'single-push-msg',
      'batch-live-msg',
      'wake-pull-msg',
      'sync-head-pull-msg',
    ]);
    expect(roomPullLog, containsAll([12, 13]));
    expect(invalidFlagsSeen, isEmpty);
  });

  test('StoredMediaAttachment JSON round-trip and SQLite edit/withdraw mutations', () {
    final mediaId = MediaId(UuidBytesCodec.generateV4());
    final roomId = RoomId(UuidBytesCodec.generateV4());
    final msgId = MessageId(UuidBytesCodec.generateV4());
    final senderId = UserId(UuidBytesCodec.generateV4());

    final encoded = StoredMediaAttachment.encodeList([
      StoredMediaAttachment(
        mediaId: mediaId,
        kind: MessageKind.image,
        contentType: 'image/jpeg',
        byteCount: 24576,
        displayName: 'sample.jpg',
        pixelWidth: 1080,
        pixelHeight: 1440,
        thumbHashBase64: 'IQgSLIAAAAAA',
      ),
    ]);
    final decoded = StoredMediaAttachment.decodeList(encoded);
    expect(decoded, hasLength(1));
    expect(decoded.first.mediaId, mediaId);
    expect(decoded.first.pixelWidth, 1080);
    expect(decoded.first.pixelHeight, 1440);
    expect(decoded.first.thumbHashBytes, isNotNull);

    final store = SqliteImLocalStore.open(
      databasePath: ':memory:',
      searchIndexPath: ':memory:',
      accountScopeId: 'acct-mut',
    );
    addTearDown(store.close);
    store.upsertMessages([
      StoredMessageRecord(
        messageId: msgId,
        roomId: roomId,
        sequence: 1,
        senderUserId: senderId,
        kind: MessageKind.text,
        textBody: '原始文本',
        isMine: true,
        createdAtMs: 1000,
      ),
    ]);
    final edited = store.updateMessageText(
      messageId: msgId,
      newText: '编辑后的文本',
      editedAtMs: 2000,
    );
    expect(edited?.textBody, '编辑后的文本');
    expect(edited?.editedAtMs, 2000);
    expect(store.searchMessages('编辑后的文本', roomId: roomId), hasLength(1));

    final withdrawn = store.markMessageWithdrawn(
      messageId: msgId,
      withdrawnAtMs: 3000,
    );
    expect(withdrawn?.isWithdrawn, isTrue);
    expect(withdrawn?.textBody, '[消息已撤回]');
    expect(store.searchMessages('编辑后的文本', roomId: roomId), isEmpty);
  });
}

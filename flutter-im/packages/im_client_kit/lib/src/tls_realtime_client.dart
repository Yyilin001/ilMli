import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:fixnum/fixnum.dart';
import 'package:im_compression/im_compression.dart';
import 'package:im_core/im_core.dart';
import 'package:im_protocol/im_protocol.dart';

import 'http_auth_repository.dart';
import 'session_models.dart';

final class ImRealtimeAuthRejectedException implements Exception {
  const ImRealtimeAuthRejectedException({
    required this.code,
    required this.retryable,
    this.message = '',
  });

  final String code;
  final bool retryable;
  final String message;

  @override
  String toString() => message.isNotEmpty
      ? 'Realtime authentication rejected ($code): $message'
      : 'Realtime authentication rejected ($code)';
}

final class AuthenticatedRealtimeHandshake {
  const AuthenticatedRealtimeHandshake({
    required this.protocolVersion,
    required this.userId,
    required this.deviceId,
    required this.capabilityProfile,
    required this.compressionEnabled,
    required this.supportsMessageSendOperations,
    required this.maximumMessageSendPayloadBytes,
  });

  final int protocolVersion;
  final UserId userId;
  final DeviceId deviceId;
  final String capabilityProfile;
  final bool compressionEnabled;
  final bool supportsMessageSendOperations;
  final int maximumMessageSendPayloadBytes;
}

/// Real binary TLS/TCP realtime client implementing:
/// - 18-byte `ImFrame` wire framing with TCP fragmentation/coalescing
/// - Optional per-frame Zlib compression with 64× expansion bomb protection
/// - `ClientHello` -> `ServerHello` -> `Authenticate` -> `Authenticated`
/// - Request/response multiplexing by `requestId` + server-push stream (`requestId == 0`)
/// - Periodic `Heartbeat` keepalive
class TlsRealtimeClient {
  TlsRealtimeClient({
    required this.environment,
    this.supportedCapabilityProfiles = const <String>['base'],
    this.heartbeatInterval = const Duration(seconds: 25),
    this.requestTimeout = const Duration(seconds: 15),
    this.maximumFramePayloadBytes = 256 * 1024,
    Set<String>? allowSelfSignedHosts,
  }) : _allowSelfSignedHosts = allowSelfSignedHosts ??
            <String>{
              if (environment.allowSelfSignedTls &&
                  environment.gatewayHost.isNotEmpty)
                environment.gatewayHost,
            };

  final ImServerEnvironment environment;
  final List<String> supportedCapabilityProfiles;
  final Duration heartbeatInterval;
  final Duration requestTimeout;
  final int maximumFramePayloadBytes;
  final Set<String> _allowSelfSignedHosts;

  final StreamController<ImConnectionState> _stateController =
      StreamController<ImConnectionState>.broadcast();
  final StreamController<Envelope> _pushController =
      StreamController<Envelope>.broadcast();

  final Map<int, Completer<Envelope>> _pendingRequests =
      <int, Completer<Envelope>>{};

  // Closed and destroyed in [disconnect].
  // ignore: close_sinks
  Socket? _socket;
  StreamSubscription<Uint8List>? _socketSubscription;
  FrameDecoder? _decoder;
  Timer? _heartbeatTimer;
  Future<void> _writeQueue = Future<void>.value();
  int _nextRequestId = 1;
  int _negotiatedVersion = 0;
  bool _zlibNegotiated = false;
  ImConnectionState _connectionState = ImConnectionState.disconnected;

  Stream<ImConnectionState> get connectionStates => _stateController.stream;
  Stream<Envelope> get incomingPushes => _pushController.stream;
  ImConnectionState get connectionState => _connectionState;

  void _setState(ImConnectionState state) {
    _connectionState = state;
    if (!_stateController.isClosed) {
      _stateController.add(state);
    }
  }

  /// Connects and completes the `ClientHello` + `Authenticate` handshake.
  Future<AuthenticatedRealtimeHandshake> connectAndAuthenticate(
    ImStoredCredentials credentials, {
    bool suppressPresencePublication = false,
  }) async {
    await disconnect();
    _setState(ImConnectionState.connecting);

    try {
      _socket = environment.useTls
          ? await SecureSocket.connect(
              environment.gatewayHost,
              environment.gatewayPort,
              timeout: requestTimeout,
              onBadCertificate: (X509Certificate cert) =>
                  _allowSelfSignedHosts.contains(environment.gatewayHost),
            )
          : await Socket.connect(
              environment.gatewayHost,
              environment.gatewayPort,
              timeout: requestTimeout,
            );
      _socket!.setOption(SocketOption.tcpNoDelay, true);
      _negotiatedVersion = 0;
      _zlibNegotiated = false;

      final limits = FrameLimits(
        maximumPayloadBytes: maximumFramePayloadBytes,
        acceptedVersions: const <int>{0, imRealtimeProtocolVersion},
      );
      _decoder = FrameDecoder(limits: limits);
      _socketSubscription = _socket!.listen(
        _onSocketData,
        onError: _onSocketError,
        onDone: _onSocketDone,
        cancelOnError: true,
      );

      // 1. ClientHello (protocol version 0 bootstrap frame)
      final helloReqId = _allocateRequestId();
      final helloEnvelope = Envelope(
        requestId: Int64(helloReqId),
        protocolVersion: 0,
        clientHello: ClientHello(
          supportedProtocolVersions: const <int>[imRealtimeProtocolVersion],
          supportedCapabilityProfiles: supportedCapabilityProfiles,
          deviceId: UuidBytesCodec.encode(credentials.deviceId.rawValue),
          supportedFrameCompressions: const <FrameCompression>[
            FrameCompression.FRAME_COMPRESSION_ZLIB,
          ],
          supportsAuthorPresentationDelta: false,
          supportsMessageSendOperations: true,
        ),
      );
      final serverHelloEnv = await _sendRawRequest(
        command: FrameCommand.clientHello,
        requestId: helloReqId,
        envelope: helloEnvelope,
        frameVersion: 0,
        allowCompression: false,
      );
      if (serverHelloEnv.whichBody() != Envelope_Body.serverHello) {
        throw StateError('Expected ServerHello, got ${serverHelloEnv.whichBody()}');
      }
      final serverHello = serverHelloEnv.serverHello;
      _negotiatedVersion = serverHello.selectedProtocolVersion;
      _zlibNegotiated =
          serverHello.selectedFrameCompression ==
          FrameCompression.FRAME_COMPRESSION_ZLIB;
      if (serverHello.supportsMessageSendOperations) {
        _decoder?.setAllowsLargeMessageSendFrames(true);
      }

      // 2. Authenticate
      _setState(ImConnectionState.authenticating);
      final authReqId = _allocateRequestId();
      final authEnvelope = Envelope(
        requestId: Int64(authReqId),
        protocolVersion: _negotiatedVersion,
        authenticate: Authenticate(
          accessToken: credentials.accessToken,
          deviceId: UuidBytesCodec.encode(credentials.deviceId.rawValue),
          presencePublicationSuppressed: suppressPresencePublication,
        ),
      );
      final authReply = await _sendRawRequest(
        command: FrameCommand.authenticate,
        requestId: authReqId,
        envelope: authEnvelope,
        frameVersion: _negotiatedVersion,
        allowCompression: false,
      );
      if (authReply.whichBody() != Envelope_Body.authenticated) {
        if (authReply.whichBody() == Envelope_Body.error) {
          throw ImRealtimeAuthRejectedException(
            code: authReply.error.code,
            retryable: authReply.error.retryable,
          );
        }
        throw StateError('Authentication rejected: ${authReply.whichBody()}');
      }

      final authed = authReply.authenticated;
      final confirmedUser = UserId(UuidBytesCodec.decode(authed.userId));
      final confirmedDevice = DeviceId(UuidBytesCodec.decode(authed.deviceId));
      if (confirmedUser != credentials.userId ||
          confirmedDevice != credentials.deviceId) {
        await disconnect();
        throw StateError('Authenticated identity mismatch');
      }

      _setState(ImConnectionState.connected);
      _startHeartbeat();

      return AuthenticatedRealtimeHandshake(
        protocolVersion: _negotiatedVersion,
        userId: confirmedUser,
        deviceId: confirmedDevice,
        capabilityProfile: authed.selectedCapabilityProfile,
        compressionEnabled: _zlibNegotiated,
        supportsMessageSendOperations: authed.supportsMessageSendOperations,
        maximumMessageSendPayloadBytes:
            authed.maximumMessageSendPayloadBytes > 0
                ? authed.maximumMessageSendPayloadBytes
                : FrameLimits.defaultMaximumMessageSendPayloadBytes,
      );
    } catch (_) {
      await disconnect();
      rethrow;
    }
  }

  /// Sends a typed Protobuf request over the authenticated connection and awaits its reply.
  Future<Envelope> sendRequest(
    FrameCommand command,
    Envelope Function(int requestId, int protocolVersion) builder,
  ) {
    if (_connectionState != ImConnectionState.connected || _socket == null) {
      throw StateError('Realtime connection is not authenticated');
    }
    final requestId = _allocateRequestId();
    final envelope = builder(requestId, _negotiatedVersion);
    return _sendRawRequest(
      command: command,
      requestId: requestId,
      envelope: envelope,
      frameVersion: _negotiatedVersion,
      allowCompression: _zlibNegotiated,
    );
  }

  Future<Envelope> _sendRawRequest({
    required FrameCommand command,
    required int requestId,
    required Envelope envelope,
    required int frameVersion,
    required bool allowCompression,
  }) async {
    final socket = _socket;
    if (socket == null) {
      throw StateError('Socket is not connected');
    }

    final rawBytes = envelope.writeToBuffer();
    var payload = rawBytes;
    // Outbound client frames carry envelope.requestId matching frame.requestId.
    // FrameFlags.headerBoundRequestId is reserved exclusively for server-sent GroupEventPage.
    var flags = FrameFlags.none;
    if (allowCompression && rawBytes.length >= 256) {
      final compressed = ZlibFrameCompression.compress(
        rawBytes,
        maximumInputBytes: FrameLimits.defaultMaximumMessageSendPayloadBytes,
      );
      if (compressed.length < rawBytes.length) {
        payload = compressed;
        flags = flags | FrameFlags.compressed;
      }
    }

    final frame = ImFrame(
      version: frameVersion,
      flags: flags,
      command: command,
      requestId: requestId,
      payload: payload,
    );

    final completer = Completer<Envelope>();
    _pendingRequests[requestId] = completer;
    final encoded = FrameEncoder.encode(frame);
    try {
      await _enqueueSocketWrite(socket, encoded);
      return await completer.future.timeout(requestTimeout);
    } catch (error) {
      _pendingRequests.remove(requestId);
      rethrow;
    }
  }

  /// Serializes `socket.add` + `socket.flush` calls so concurrent requests
  /// (e.g. `CallHangup` overlapping `Heartbeat` or `SyncPull`) never collide
  /// with Dart `IOSink`'s `Bad state: StreamSink is bound to a stream`.
  Future<void> _enqueueSocketWrite(Socket socket, Uint8List encoded) {
    final next = _writeQueue.catchError((_) {}).then((_) async {
      if (!identical(_socket, socket)) {
        throw StateError('Socket is not connected');
      }
      socket.add(encoded);
      await socket.flush();
    });
    _writeQueue = next;
    return next;
  }

  void _onSocketData(Uint8List chunk) {
    final decoder = _decoder;
    if (decoder == null) {
      return;
    }
    try {
      final frames = decoder.append(chunk);
      for (final frame in frames) {
        final rawPayload = frame.flags.contains(FrameFlags.compressed)
            ? ZlibFrameCompression.decompress(
                frame.payload,
                maximumOutputBytes:
                    FrameLimits.defaultMaximumMessageSendPayloadBytes,
              )
            : frame.payload;
        final envelope = Envelope.fromBuffer(rawPayload);
        final requestId = frame.requestId != 0
            ? frame.requestId
            : envelope.requestId.toInt();

        if (requestId == 0) {
          if (!_pushController.isClosed) {
            _pushController.add(envelope);
          }
        } else {
          final completer = _pendingRequests.remove(requestId);
          if (completer != null && !completer.isCompleted) {
            completer.complete(envelope);
          }
        }
      }
    } catch (error, stackTrace) {
      _failAllPending(error, stackTrace);
      unawaited(disconnect());
    }
  }

  void _onSocketError(Object error, StackTrace stackTrace) {
    _failAllPending(error, stackTrace);
    unawaited(disconnect());
  }

  void _onSocketDone() {
    _failAllPending(
      const SocketException('Realtime connection closed by peer'),
      StackTrace.current,
    );
    unawaited(disconnect());
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(heartbeatInterval, (_) async {
      if (_connectionState != ImConnectionState.connected) {
        return;
      }
      try {
        await sendRequest(
          FrameCommand.heartbeat,
          (reqId, version) => Envelope(
            requestId: Int64(reqId),
            protocolVersion: version,
            heartbeat: Heartbeat(
              clientTimeMs: Int64(DateTime.now().millisecondsSinceEpoch),
            ),
          ),
        );
      } catch (_) {
        await disconnect();
      }
    });
  }

  int _allocateRequestId() {
    final id = _nextRequestId++;
    if (_nextRequestId <= 0) {
      _nextRequestId = 1;
    }
    return id;
  }

  void _failAllPending(Object error, StackTrace stackTrace) {
    final pending = Map<int, Completer<Envelope>>.of(_pendingRequests);
    _pendingRequests.clear();
    for (final completer in pending.values) {
      if (!completer.isCompleted) {
        completer.completeError(error, stackTrace);
      }
    }
  }

  Future<void> disconnect() async {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    await _socketSubscription?.cancel();
    _socketSubscription = null;
    final socket = _socket;
    _socket = null;
    _decoder = null;
    if (socket != null) {
      try {
        await socket.close();
      } catch (_) {}
      socket.destroy();
    }
    _failAllPending(
      StateError('Realtime connection disconnected'),
      StackTrace.current,
    );
    if (_connectionState != ImConnectionState.disconnected) {
      _setState(ImConnectionState.disconnected);
    }
  }

  Future<void> dispose() async {
    await disconnect();
    await _stateController.close();
    await _pushController.close();
  }
}

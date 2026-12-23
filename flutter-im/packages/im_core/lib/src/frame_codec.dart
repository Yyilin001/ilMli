import 'dart:typed_data';

/// 16-bit binary frame command identifier matching Swift `IMCore.FrameCommand`.
extension type const FrameCommand(int rawValue) {
  static const FrameCommand clientHello = FrameCommand(1);
  static const FrameCommand serverHello = FrameCommand(2);
  static const FrameCommand authenticate = FrameCommand(3);
  static const FrameCommand authenticated = FrameCommand(4);
  static const FrameCommand heartbeat = FrameCommand(5);
  static const FrameCommand heartbeatAck = FrameCommand(6);
  static const FrameCommand messageAccepted = FrameCommand(21);
  static const FrameCommand syncPull = FrameCommand(30);
  static const FrameCommand syncBatch = FrameCommand(31);
  static const FrameCommand syncAck = FrameCommand(32);
  static const FrameCommand resetRequired = FrameCommand(33);
  static const FrameCommand snapshotAck = FrameCommand(34);
  static const FrameCommand acknowledged = FrameCommand(35);
  static const FrameCommand syncSnapshot = FrameCommand(36);
  static const FrameCommand snapshotManifest = FrameCommand(37);
  static const FrameCommand snapshotPagePull = FrameCommand(38);
  static const FrameCommand snapshotPage = FrameCommand(39);
  static const FrameCommand syncAvailable = FrameCommand(40);
  static const FrameCommand recordReadReceipt = FrameCommand(41);
  static const FrameCommand listRoomMembers = FrameCommand(59);
  static const FrameCommand listReadReceiptReaders = FrameCommand(78);
  static const FrameCommand roomMembersPage = FrameCommand(60);
  static const FrameCommand groupEventPull = FrameCommand(61);
  static const FrameCommand groupEventPage = FrameCommand(62);
  static const FrameCommand groupEventSubscribe = FrameCommand(63);
  static const FrameCommand groupEventSubscribed = FrameCommand(64);
  static const FrameCommand groupEventUnsubscribe = FrameCommand(65);
  static const FrameCommand groupEventAvailable = FrameCommand(66);
  static const FrameCommand subscribePresence = FrameCommand(82);
  static const FrameCommand presenceSubscribed = FrameCommand(83);
  static const FrameCommand unsubscribePresence = FrameCommand(84);
  static const FrameCommand subscribeTyping = FrameCommand(85);
  static const FrameCommand unsubscribeTyping = FrameCommand(86);
  static const FrameCommand setTypingState = FrameCommand(87);
  static const FrameCommand typingStateChanged = FrameCommand(88);
  static const FrameCommand presenceChanged = FrameCommand(89);
  static const FrameCommand error = FrameCommand(90);
  static const FrameCommand setConversationState = FrameCommand(93);
  static const FrameCommand conversationStateSet = FrameCommand(94);
  static const FrameCommand userRoomDirectoryList = FrameCommand(111);
  static const FrameCommand userRoomDirectoryPage = FrameCommand(112);
  static const FrameCommand roomSyncStateBatch = FrameCommand(113);
  static const FrameCommand roomSyncStateBatchResult = FrameCommand(114);
  static const FrameCommand accountRoomChangesStart = FrameCommand(115);
  static const FrameCommand accountRoomChangesReady = FrameCommand(116);
  static const FrameCommand accountRoomResyncRequired = FrameCommand(118);
  static const FrameCommand roomLatestVisibleBatch = FrameCommand(119);
  static const FrameCommand roomLatestVisibleBatchResult = FrameCommand(120);
  static const FrameCommand messageSendOperation = FrameCommand(127);
  static const FrameCommand messageSendOperationRecover = FrameCommand(128);
  static const FrameCommand messageSendOperationResult = FrameCommand(129);
  static const FrameCommand realtimeCoverage = FrameCommand(130);
  static const FrameCommand deviceRoomProgressReport = FrameCommand(131);
  static const FrameCommand deviceRoomProgressRecorded = FrameCommand(132);
  static const FrameCommand groupEventPullBatch = FrameCommand(139);
  static const FrameCommand groupEventPageBatch = FrameCommand(140);
  static const FrameCommand groupEventTailPull = FrameCommand(141);
  static const FrameCommand groupEventTailPage = FrameCommand(142);
  static const FrameCommand callCreate = FrameCommand(150);
  static const FrameCommand callCreated = FrameCommand(151);
  static const FrameCommand callIncoming = FrameCommand(152);
  static const FrameCommand callAccept = FrameCommand(153);
  static const FrameCommand callAccepted = FrameCommand(154);
  static const FrameCommand callReject = FrameCommand(155);
  static const FrameCommand callCancel = FrameCommand(156);
  static const FrameCommand callHangup = FrameCommand(157);
  static const FrameCommand callEnded = FrameCommand(158);
  static const FrameCommand callDismissed = FrameCommand(159);
  static const FrameCommand callMediaUpgradeRequest = FrameCommand(160);
  static const FrameCommand callMediaUpgradeRequested = FrameCommand(161);
  static const FrameCommand callMediaUpgradeRespond = FrameCommand(162);
  static const FrameCommand callMediaUpgradeResponded = FrameCommand(163);
  static const FrameCommand callMediaDowngrade = FrameCommand(164);
  static const FrameCommand callMediaDowngraded = FrameCommand(165);
  static const FrameCommand callRenewMediaGrant = FrameCommand(166);
  static const FrameCommand callMediaGrantRenewed = FrameCommand(167);
  static const FrameCommand callSyncActive = FrameCommand(168);
  static const FrameCommand callActiveState = FrameCommand(169);

  bool get isMessageSendOperation =>
      rawValue == 127 || rawValue == 128 || rawValue == 129;
}

/// Bitmask flags carried in byte 3 of the 18-byte fixed header.
extension type const FrameFlags(int rawValue) {
  static const FrameFlags none = FrameFlags(0);
  static const FrameFlags compressed = FrameFlags(1 << 0);
  static const FrameFlags headerBoundRequestId = FrameFlags(1 << 1);

  bool contains(FrameFlags flag) => (rawValue & flag.rawValue) != 0;
  FrameFlags operator |(FrameFlags other) =>
      FrameFlags(rawValue | other.rawValue);
}

/// Wire frame with fixed 18-byte big-endian header:
/// `magic(2) | version(1) | flags(1) | command(2) | requestId(8) | length(4) | payload(length)`
final class ImFrame {
  const ImFrame({
    required this.version,
    this.flags = FrameFlags.none,
    required this.command,
    required this.requestId,
    required this.payload,
  });

  /// `"IM"` in network byte order.
  static const int magic = 0x494D;
  static const int headerLength = 18;

  final int version;
  final FrameFlags flags;
  final FrameCommand command;
  final int requestId;
  final Uint8List payload;
}

enum FrameCodecErrorKind {
  invalidLimits,
  invalidMagic,
  unsupportedVersion,
  declaredPayloadTooLarge,
  payloadTooLarge,
}

final class FrameCodecException implements Exception {
  const FrameCodecException(this.kind, [this.detail]);

  final FrameCodecErrorKind kind;
  final String? detail;

  @override
  String toString() =>
      'FrameCodecException($kind${detail == null ? '' : ': $detail'})';
}

final class FrameLimits {
  factory FrameLimits({
    required int maximumPayloadBytes,
    int maximumMessageSendPayloadBytes = defaultMaximumMessageSendPayloadBytes,
    int maximumFramesPerAppend = 256,
    required Set<int> acceptedVersions,
  }) {
    if (maximumPayloadBytes < 0 ||
        maximumPayloadBytes > 0xFFFFFFFF ||
        maximumMessageSendPayloadBytes < 0 ||
        maximumMessageSendPayloadBytes > 0xFFFFFFFF ||
        maximumFramesPerAppend <= 0 ||
        maximumFramesPerAppend > 4096 ||
        acceptedVersions.isEmpty) {
      throw const FrameCodecException(FrameCodecErrorKind.invalidLimits);
    }
    return FrameLimits._(
      maximumPayloadBytes: maximumPayloadBytes,
      maximumMessageSendPayloadBytes: maximumMessageSendPayloadBytes,
      maximumFramesPerAppend: maximumFramesPerAppend,
      acceptedVersions: Set<int>.unmodifiable(acceptedVersions),
    );
  }

  const FrameLimits._({
    required this.maximumPayloadBytes,
    required this.maximumMessageSendPayloadBytes,
    required this.maximumFramesPerAppend,
    required this.acceptedVersions,
  });

  /// Message send operation payload ceiling (1 MiB + 4 KiB).
  static const int defaultMaximumMessageSendPayloadBytes = 1052672;

  final int maximumPayloadBytes;
  final int maximumMessageSendPayloadBytes;
  final int maximumFramesPerAppend;
  final Set<int> acceptedVersions;

  int maximumPayloadBytesFor(FrameCommand command, int version) {
    if (command.isMessageSendOperation && version >= 1) {
      return maximumMessageSendPayloadBytes;
    }
    return maximumPayloadBytes;
  }
}

/// Stateless encoder matching `IMCore.FrameCodec`.
abstract final class FrameEncoder {
  static Uint8List encode(ImFrame frame, {FrameLimits? limits}) {
    if (frame.version < 0 || frame.version > 0xFF) {
      throw FrameCodecException(
        FrameCodecErrorKind.unsupportedVersion,
        'version=${frame.version}',
      );
    }
    if (limits != null) {
      if (!limits.acceptedVersions.contains(frame.version)) {
        throw FrameCodecException(
          FrameCodecErrorKind.unsupportedVersion,
          'version=${frame.version}',
        );
      }
      final maxBytes = limits.maximumPayloadBytesFor(
        frame.command,
        frame.version,
      );
      if (frame.payload.length > maxBytes) {
        throw FrameCodecException(
          FrameCodecErrorKind.payloadTooLarge,
          'payload=${frame.payload.length} > $maxBytes',
        );
      }
    }

    final totalLength = ImFrame.headerLength + frame.payload.length;
    final output = Uint8List(totalLength);
    final header = ByteData.sublistView(output, 0, ImFrame.headerLength);
    header.setUint16(0, ImFrame.magic, Endian.big);
    header.setUint8(2, frame.version);
    header.setUint8(3, frame.flags.rawValue);
    header.setUint16(4, frame.command.rawValue, Endian.big);
    header.setUint64(6, frame.requestId, Endian.big);
    header.setUint32(14, frame.payload.length, Endian.big);
    output.setRange(ImFrame.headerLength, totalLength, frame.payload);
    return output;
  }
}

/// Stateful incremental TCP stream decoder handling fragmentation & coalescing.
final class FrameDecoder {
  FrameDecoder({
    required this.limits,
    bool allowsLargeMessageSendFrames = false,
  }) : _allowsLargeMessageSendFrames = allowsLargeMessageSendFrames;

  final FrameLimits limits;
  bool _allowsLargeMessageSendFrames;
  Uint8List _buffer = Uint8List(0);

  bool get hasBufferedBytes => _buffer.isNotEmpty;

  void setAllowsLargeMessageSendFrames(bool allowed) {
    _allowsLargeMessageSendFrames = allowed;
  }

  List<ImFrame> append(Uint8List bytes) {
    if (bytes.isNotEmpty) {
      final combined = Uint8List(_buffer.length + bytes.length);
      combined.setRange(0, _buffer.length, _buffer);
      combined.setRange(_buffer.length, combined.length, bytes);
      _buffer = combined;
    }

    final frames = <ImFrame>[];
    var offset = 0;

    while (frames.length < limits.maximumFramesPerAppend &&
        _buffer.length - offset >= ImFrame.headerLength) {
      final header = ByteData.sublistView(
        _buffer,
        offset,
        offset + ImFrame.headerLength,
      );
      final magic = header.getUint16(0, Endian.big);
      if (magic != ImFrame.magic) {
        throw FrameCodecException(
          FrameCodecErrorKind.invalidMagic,
          '0x${magic.toRadixString(16)}',
        );
      }

      final version = header.getUint8(2);
      if (!limits.acceptedVersions.contains(version)) {
        throw FrameCodecException(
          FrameCodecErrorKind.unsupportedVersion,
          'version=$version',
        );
      }

      final flags = FrameFlags(header.getUint8(3));
      final command = FrameCommand(header.getUint16(4, Endian.big));
      final requestId = header.getUint64(6, Endian.big);
      final payloadLength = header.getUint32(14, Endian.big);

      final maxPayload = _allowsLargeMessageSendFrames
          ? limits.maximumPayloadBytesFor(command, version)
          : limits.maximumPayloadBytes;
      if (payloadLength > maxPayload) {
        throw FrameCodecException(
          FrameCodecErrorKind.declaredPayloadTooLarge,
          'declared=$payloadLength > $maxPayload',
        );
      }

      final frameTotalBytes = ImFrame.headerLength + payloadLength;
      if (_buffer.length - offset < frameTotalBytes) {
        break;
      }

      final payload = Uint8List.fromList(
        _buffer.sublist(
          offset + ImFrame.headerLength,
          offset + frameTotalBytes,
        ),
      );
      frames.add(
        ImFrame(
          version: version,
          flags: flags,
          command: command,
          requestId: requestId,
          payload: payload,
        ),
      );
      offset += frameTotalBytes;
    }

    if (offset > 0) {
      _buffer = offset == _buffer.length
          ? Uint8List(0)
          : Uint8List.sublistView(_buffer, offset);
    }

    return frames;
  }
}

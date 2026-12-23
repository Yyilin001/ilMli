import 'dart:convert';
import 'dart:typed_data';

import 'package:im_core/im_core.dart';

final class SnapshotProjectionItem {
  const SnapshotProjectionItem({
    required this.projectionKind,
    required this.entityKey,
    required this.sourceEventId,
    required this.sequence,
    required this.payload,
  });

  final String projectionKind;
  final String entityKey;
  final String sourceEventId;
  final int sequence;
  final Uint8List payload;
}

/// Binary decoder matching Swift `SnapshotProjectionCodec` (`"IMSP"`, schema v1).
abstract final class SnapshotProjectionDecoder {
  static const int schemaVersion = 1;
  static const List<int> _magic = <int>[0x49, 0x4D, 0x53, 0x50]; // "IMSP"

  static List<SnapshotProjectionItem> decode(Uint8List data) {
    if (data.length < 10) {
      throw const FormatException('Snapshot page too short');
    }
    for (var i = 0; i < 4; i++) {
      if (data[i] != _magic[i]) {
        throw const FormatException('Invalid SnapshotProjection magic');
      }
    }
    final bd = ByteData.sublistView(data);
    final version = bd.getUint32(4, Endian.big);
    if (version != schemaVersion) {
      throw FormatException('Unsupported snapshot schema version $version');
    }
    final itemCount = bd.getUint16(8, Endian.big);
    var cursor = 10;
    final items = <SnapshotProjectionItem>[];

    for (var i = 0; i < itemCount; i++) {
      if (cursor >= data.length) {
        throw const FormatException('Unexpected EOF reading kind length');
      }
      final kindLen = data[cursor++];
      if (cursor + kindLen > data.length) {
        throw const FormatException('Unexpected EOF reading kind');
      }
      final kind = utf8.decode(Uint8List.sublistView(data, cursor, cursor + kindLen));
      cursor += kindLen;

      if (cursor + 2 > data.length) {
        throw const FormatException('Unexpected EOF reading entity length');
      }
      final entityLen = bd.getUint16(cursor, Endian.big);
      cursor += 2;
      if (cursor + entityLen > data.length) {
        throw const FormatException('Unexpected EOF reading entity key');
      }
      final entityKey = utf8.decode(
        Uint8List.sublistView(data, cursor, cursor + entityLen),
      );
      cursor += entityLen;

      if (cursor + 16 + 8 + 4 > data.length) {
        throw const FormatException('Unexpected EOF reading item header');
      }
      final eventId = UuidBytesCodec.decode(
        Uint8List.sublistView(data, cursor, cursor + 16),
      );
      cursor += 16;

      final sequence = bd.getUint64(cursor, Endian.big);
      cursor += 8;

      final payloadLen = bd.getUint32(cursor, Endian.big);
      cursor += 4;
      if (cursor + payloadLen > data.length) {
        throw const FormatException('Unexpected EOF reading item payload');
      }
      final payload = Uint8List.fromList(
        Uint8List.sublistView(data, cursor, cursor + payloadLen),
      );
      cursor += payloadLen;

      items.add(
        SnapshotProjectionItem(
          projectionKind: kind,
          entityKey: entityKey,
          sourceEventId: eventId,
          sequence: sequence,
          payload: payload,
        ),
      );
    }

    return items;
  }
}

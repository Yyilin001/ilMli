import 'dart:io';
import 'dart:typed_data';

enum FrameCompressionErrorKind {
  invalidConfiguration,
  inputTooLarge,
  compressionFailed,
  invalidCompressedPayload,
  outputLimitExceeded,
  expansionRatioExceeded,
}

final class FrameCompressionException implements Exception {
  const FrameCompressionException(this.kind, [this.detail]);

  final FrameCompressionErrorKind kind;
  final String? detail;

  @override
  String toString() =>
      'FrameCompressionException($kind${detail == null ? '' : ': $detail'})';
}

enum NegotiatedFrameCompression {
  zlib,
}

/// Stateless per-frame RFC 1950 zlib codec aligned with Swift `IMCompression.ZlibFrameCompression`.
abstract final class ZlibFrameCompression {
  static const int defaultCompressionLevel = 1;
  static const int defaultMaximumExpansionRatio = 64;

  static Uint8List compress(
    Uint8List input, {
    required int maximumInputBytes,
    int level = defaultCompressionLevel,
  }) {
    if (maximumInputBytes <= 0 || level < 0 || level > 9) {
      throw const FrameCompressionException(
        FrameCompressionErrorKind.invalidConfiguration,
      );
    }
    if (input.length > maximumInputBytes) {
      throw FrameCompressionException(
        FrameCompressionErrorKind.inputTooLarge,
        'input=${input.length} > $maximumInputBytes',
      );
    }

    try {
      final codec = ZLibCodec(level: level);
      final encoded = codec.encode(input);
      return encoded is Uint8List ? encoded : Uint8List.fromList(encoded);
    } catch (error) {
      throw FrameCompressionException(
        FrameCompressionErrorKind.compressionFailed,
        error.toString(),
      );
    }
  }

  /// Streaming bounded zlib decompression that enforces both [maximumOutputBytes]
  /// and [maximumExpansionRatio] before allocating unbounded buffers.
  static Uint8List decompress(
    Uint8List input, {
    required int maximumOutputBytes,
    int maximumExpansionRatio = defaultMaximumExpansionRatio,
  }) {
    if (maximumOutputBytes <= 0 || maximumExpansionRatio <= 0) {
      throw const FrameCompressionException(
        FrameCompressionErrorKind.invalidConfiguration,
      );
    }
    if (input.isEmpty) {
      throw const FrameCompressionException(
        FrameCompressionErrorKind.invalidCompressedPayload,
        'empty compressed input',
      );
    }

    final maxAllowedByRatio = input.length > (0x7FFFFFFFFFFFFFFF ~/ maximumExpansionRatio)
        ? -1
        : input.length * maximumExpansionRatio;
    if (maxAllowedByRatio < 0) {
      throw const FrameCompressionException(
        FrameCompressionErrorKind.expansionRatioExceeded,
      );
    }

    final builder = BytesBuilder(copy: false);
    var totalDecoded = 0;

    final sink = _BoundedChunkSink((List<int> chunk) {
      totalDecoded += chunk.length;
      if (totalDecoded > maximumOutputBytes) {
        throw const FrameCompressionException(
          FrameCompressionErrorKind.outputLimitExceeded,
        );
      }
      if (totalDecoded > maxAllowedByRatio) {
        throw const FrameCompressionException(
          FrameCompressionErrorKind.expansionRatioExceeded,
        );
      }
      builder.add(chunk);
    });

    final decoderSink = ZLibDecoder().startChunkedConversion(sink);
    try {
      const sliceSize = 4096;
      for (var offset = 0; offset < input.length; offset += sliceSize) {
        final end = offset + sliceSize < input.length
            ? offset + sliceSize
            : input.length;
        decoderSink.add(Uint8List.sublistView(input, offset, end));
      }
      decoderSink.close();
    } on FrameCompressionException {
      rethrow;
    } catch (error) {
      throw FrameCompressionException(
        FrameCompressionErrorKind.invalidCompressedPayload,
        error.toString(),
      );
    }

    return builder.takeBytes();
  }
}

final class _BoundedChunkSink implements Sink<List<int>> {
  _BoundedChunkSink(this._onData);

  final void Function(List<int> chunk) _onData;

  @override
  void add(List<int> data) => _onData(data);

  @override
  void close() {}
}

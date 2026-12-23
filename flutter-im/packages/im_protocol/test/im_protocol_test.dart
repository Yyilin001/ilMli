import 'package:fixnum/fixnum.dart';
import 'package:im_core/im_core.dart';
import 'package:im_protocol/im_protocol.dart';
import 'package:test/test.dart';

void main() {
  test('protocol version matches Protocol/im_realtime/protocol_version.txt', () {
    expect(imRealtimeProtocolVersion, 1);
  });

  test('round-trips generated Envelope with 16-byte UUIDs', () {
    final deviceUuid = UuidBytesCodec.generateV4();
    final envelope = Envelope(
      requestId: Int64(1),
      protocolVersion: imRealtimeProtocolVersion,
      clientHello: ClientHello(
        supportedProtocolVersions: [imRealtimeProtocolVersion],
        supportedCapabilityProfiles: const ['im-client-v1'],
        deviceId: UuidBytesCodec.encode(deviceUuid),
        supportedFrameCompressions: const [
          FrameCompression.FRAME_COMPRESSION_ZLIB,
        ],
        supportsAuthorPresentationDelta: true,
        supportsMessageSendOperations: true,
      ),
    );

    final encoded = envelope.writeToBuffer();
    final decoded = Envelope.fromBuffer(encoded);
    expect(decoded.requestId, Int64(1));
    expect(decoded.protocolVersion, 1);
    expect(decoded.whichBody(), Envelope_Body.clientHello);
    expect(UuidBytesCodec.decode(decoded.clientHello.deviceId), deviceUuid);
    expect(decoded.clientHello.supportsMessageSendOperations, isTrue);
  });

  test('default environment resolves safe localhost defaults without self-signed TLS', () {
    final env = ImServerEnvironment.fromEnvironment();
    expect(env.gatewayAuthority, 'localhost:7443');
    expect(env.useTls, isTrue);
    expect(env.allowSelfSignedTls, isFalse);
    expect(
      env.resolveHttpPath('/api/profile/me').toString(),
      'https://localhost/api/profile/me',
    );
  });

  test('HTTPRouteRegistry matches wildcard policies and rejects traversal', () {
    final authPolicy = HttpRouteRegistry.policy(
      'post',
      '/api/account-auth/password/assertion',
    );
    expect(authPolicy, isNotNull);
    expect(authPolicy!.kind, HttpRouteKind.authenticationProof);
    expect(authPolicy.requiresAccountScope, isFalse);

    final resourceQuery = HttpRouteRegistry.policy(
      'POST',
      '/api/rooms/room-123/resources/query',
    );
    expect(resourceQuery, isNotNull);
    expect(resourceQuery!.kind, HttpRouteKind.authorityRead);
    expect(resourceQuery.maximumResponseBytes, 524288);
    expect(resourceQuery.requiresAccountScope, isTrue);

    expect(HttpRouteRegistry.policy('GET', '/api/rooms/../profile/me'), isNull);
    expect(HttpRouteRegistry.policy('GET', '/api/unknown'), isNull);
  });
}

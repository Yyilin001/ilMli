import 'dart:typed_data';

import 'package:im_core/im_core.dart';
import 'package:test/test.dart';

void main() {
  group('PublicHandle', () {
    test('normalizes optional single leading @ and lowercases ASCII handle', () {
      final h1 = PublicHandle('@Alice_01');
      expect(h1.rawValue, 'alice_01');
      expect(h1.displayHandle, '@alice_01');

      final h2 = PublicHandle('bob_42');
      expect(h2.rawValue, 'bob_42');
      expect(h2, PublicHandle('@BOB_42'));
    });

    test('rejects invalid handles', () {
      for (final invalid in [
        '',
        'ab',
        '@@alice',
        ' alice',
        'alice-01',
        'alice.01',
        'a' * 33,
      ]) {
        expect(
          () => PublicHandle(invalid),
          throwsA(isA<PublicIdentityValidationException>()),
          reason: 'Expected "$invalid" to be rejected',
        );
      }
    });
  });

  group('GroupInviteSecret', () {
    const validSecret = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijk0123_-';

    test('accepts exact 43 ASCII [A-Za-z0-9_-] bytes and redacts toString', () {
      final secret = GroupInviteSecret(validSecret);
      expect(secret.rawValue, validSecret);
      expect(secret.toString(), '<redacted-group-invite-secret>');
    });

    test('rejects wrong length or invalid characters', () {
      expect(
        () => GroupInviteSecret('${validSecret}x'),
        throwsA(isA<GroupInvitationValidationException>()),
      );
      expect(
        () => GroupInviteSecret('${validSecret.substring(0, 42)}/'),
        throwsA(isA<GroupInvitationValidationException>()),
      );
    });
  });

  group('ImQrCodePayload', () {
    const validSecret = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijk0123_-';

    test('round-trips add-friend URL and supports user host & path variants', () {
      final uri = ImQrCodePayload.addFriendUri('@Alice_01');
      expect(uri.toString(), 'iim://add-friend?handle=alice_01');
      expect(
        ImQrCodePayload.parse(uri.toString()),
        const AddFriendQrPayload('alice_01'),
      );
      expect(
        ImQrCodePayload.parse('iim://user?handle=@Bob_99'),
        const AddFriendQrPayload('bob_99'),
      );
      expect(
        ImQrCodePayload.parse('iim://user/Carol_77'),
        const AddFriendQrPayload('carol_77'),
      );
    });

    test('parses group invite URI and bare 43-byte secret', () {
      final inviteUri = ImQrCodePayload.groupInviteUri(
        GroupInviteSecret(validSecret),
      );
      expect(
        ImQrCodePayload.parse(inviteUri.toString()),
        GroupInviteQrPayload(inviteUri.toString()),
      );
      expect(
        ImQrCodePayload.parse(validSecret),
        const GroupInviteQrPayload(validSecret),
      );
      expect(ImQrCodePayload.parse('https://example.com/foo'), isNull);
    });
  });

  group('FrameEncoder & FrameDecoder', () {
    test('round-trips fragmented and coalesced TCP frames', () {
      final limits = FrameLimits(
        maximumPayloadBytes: 64 * 1024,
        acceptedVersions: {0, 1},
      );
      final frame1 = ImFrame(
        version: 1,
        flags: FrameFlags.headerBoundRequestId,
        command: FrameCommand.heartbeat,
        requestId: 42,
        payload: Uint8List.fromList([1, 2, 3, 4]),
      );
      final frame2 = ImFrame(
        version: 1,
        flags: FrameFlags.compressed | FrameFlags.headerBoundRequestId,
        command: FrameCommand.callSyncActive,
        requestId: 99,
        payload: Uint8List.fromList([9, 8, 7]),
      );

      final wire1 = FrameEncoder.encode(frame1, limits: limits);
      final wire2 = FrameEncoder.encode(frame2, limits: limits);
      final combined = Uint8List.fromList([...wire1, ...wire2]);

      final decoder = FrameDecoder(limits: limits);
      // Split right in the middle of frame1 header, then feed remainder.
      expect(decoder.append(combined.sublist(0, 7)), isEmpty);
      expect(decoder.hasBufferedBytes, isTrue);

      final decoded = decoder.append(combined.sublist(7));
      expect(decoded, hasLength(2));
      expect(decoder.hasBufferedBytes, isFalse);
      expect(decoded[0].command, FrameCommand.heartbeat);
      expect(decoded[0].requestId, 42);
      expect(decoded[0].payload, [1, 2, 3, 4]);
      expect(decoded[1].command, FrameCommand.callSyncActive);
      expect(decoded[1].flags.contains(FrameFlags.compressed), isTrue);
      expect(decoded[1].requestId, 99);
      expect(decoded[1].payload, [9, 8, 7]);
    });

    test('rejects invalid magic header', () {
      final decoder = FrameDecoder(
        limits: FrameLimits(maximumPayloadBytes: 1024, acceptedVersions: {1}),
      );
      final badHeader = Uint8List(18);
      expect(
        () => decoder.append(badHeader),
        throwsA(
          isA<FrameCodecException>().having(
            (e) => e.kind,
            'kind',
            FrameCodecErrorKind.invalidMagic,
          ),
        ),
      );
    });
  });

  group('CallRecord & ResourceBlockManifestConstants', () {
    test('formats call record status text accurately', () {
      final record = CallRecord(
        callId: CallId('11111111-1111-4111-8111-111111111111'),
        initialKind: CallKind.audio,
        finalKind: CallKind.video,
        endReason: CallEndReason.completed,
        durationMilliseconds: 125000,
        callerUserId: UserId('22222222-2222-4222-8222-222222222222'),
      );
      expect(record.summaryPreviewText, '[视频通话]');
      expect(record.statusText(isOutgoing: true), '通话时长 02:05');
    });

    test('computes expected 1 MiB block count', () {
      expect(ResourceBlockManifestConstants.expectedBlockCount(1), 1);
      expect(
        ResourceBlockManifestConstants.expectedBlockCount(
          ResourceBlockManifestConstants.blockByteCount,
        ),
        1,
      );
      expect(
        ResourceBlockManifestConstants.expectedBlockCount(
          ResourceBlockManifestConstants.blockByteCount + 1,
        ),
        2,
      );
    });
  });
}

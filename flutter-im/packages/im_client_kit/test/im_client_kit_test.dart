import 'package:im_client_kit/im_client_kit.dart';
import 'package:im_protocol/im_protocol.dart';
import 'package:test/test.dart';

void main() {
  test('validates sign-in and register inputs before calling repository', () async {
    final controller = ImClientSessionController(
      authRepository: PreviewAuthRepository(),
    );
    addTearDown(controller.dispose);

    expect(
      await controller.signIn(accountHandle: '', password: 'password123'),
      isFalse,
    );
    expect(controller.state.authErrorMessage, '请输入登录账号');

    expect(
      await controller.signIn(accountHandle: 'alice', password: 'short'),
      isFalse,
    );
    expect(controller.state.authErrorMessage, '密码至少需要 8 位字符');

    expect(
      await controller.register(
        accountHandle: 'alice',
        password: 'password123',
        publicHandle: 'bad-handle',
        displayName: 'Alice',
      ),
      isFalse,
    );
    expect(controller.state.authErrorMessage, contains('公开 ID'));
  });

  test('transitions cleanly through sign-in, register, and sign-out', () async {
    final controller = ImClientSessionController(
      authRepository: PreviewAuthRepository(),
    );
    addTearDown(controller.dispose);

    expect(controller.state.isSignedIn, isFalse);
    expect(
      controller.state.environment.gatewayAuthority,
      ImServerEnvironment.defaultTestServer.gatewayAuthority,
    );

    final ok = await controller.register(
      accountHandle: 'alice',
      password: 'password123',
      publicHandle: '@Alice_01',
      displayName: 'Alice',
    );
    expect(ok, isTrue);
    expect(controller.state.isSignedIn, isTrue);
    expect(controller.state.session!.identity.handle.rawValue, 'alice_01');
    expect(controller.state.connectionState, ImConnectionState.connected);

    await controller.signOut();
    expect(controller.state.isSignedIn, isFalse);
    expect(controller.state.connectionState, ImConnectionState.disconnected);
  });
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/auth/application/sign_in_controller.dart';

import '../../helpers/fake_backend.dart';

void main() {
  late FakeBackend backend;
  late ProviderContainer container;

  setUp(() {
    backend = FakeBackend();
    container = ProviderContainer(overrides: backend.overrides(MemorySecureStore()));
    addTearDown(container.dispose);
  });

  SignInController controller() => container.read(signInControllerProvider.notifier);
  SignInState state() => container.read(signInControllerProvider);

  test('starts in sign-in mode and can switch to sign-up and back', () {
    expect(state().mode, AuthMode.signIn);

    controller().setMode(AuthMode.signUp);
    expect(state().mode, AuthMode.signUp);

    controller().setMode(AuthMode.signIn);
    expect(state().mode, AuthMode.signIn);
  });

  test('a successful sign-in changes the session and clears the submitting flag', () async {
    backend.seed(email: 'a@lamma.example', password: 'right-password', username: 'a_player');
    final subscription = container.listen(signInControllerProvider, (_, _) {});
    addTearDown(subscription.close);

    await controller().submit(email: 'a@lamma.example', password: 'right-password');

    expect(container.read(sessionControllerProvider).isSignedIn, isTrue);
    expect(state().submitting, isFalse);
    expect(state().error, isNull);
  });

  test('a wrong password shows INVALID_CREDENTIALS and stays signed out', () async {
    backend.seed(email: 'a@lamma.example', password: 'right-password');
    final subscription = container.listen(signInControllerProvider, (_, _) {});
    addTearDown(subscription.close);

    await controller().submit(email: 'a@lamma.example', password: 'wrong-password');

    expect(state().error, AppErrorCode.invalidCredentials);
    expect(state().submitting, isFalse);
    expect(container.read(sessionControllerProvider).isSignedIn, isFalse);
  });

  test('sign-up with a used email shows EMAIL_TAKEN; editing clears the error', () async {
    backend.seed(email: 'used@lamma.example', password: 'pw-12345678');
    final subscription = container.listen(signInControllerProvider, (_, _) {});
    addTearDown(subscription.close);
    controller().setMode(AuthMode.signUp);

    await controller().submit(email: 'used@lamma.example', password: 'pw-12345678');
    expect(state().error, AppErrorCode.emailTaken);

    controller().clearError();
    expect(state().error, isNull);
    expect(state().mode, AuthMode.signUp);
  });

  test('switching the mode drops the previous error', () async {
    backend.failNext = const AppFailure(code: AppErrorCode.network);
    final subscription = container.listen(signInControllerProvider, (_, _) {});
    addTearDown(subscription.close);

    await controller().submit(email: 'a@lamma.example', password: 'pw-12345678');
    expect(state().error, AppErrorCode.network);

    controller().setMode(AuthMode.signUp);
    expect(state().error, isNull);
  });

  test('a second submit while one is running is ignored', () async {
    backend.seed(email: 'a@lamma.example', password: 'right-password', username: 'a_player');
    final subscription = container.listen(signInControllerProvider, (_, _) {});
    addTearDown(subscription.close);

    final first = controller().submit(email: 'a@lamma.example', password: 'right-password');
    final second = controller().submit(email: 'a@lamma.example', password: 'right-password');
    await Future.wait([first, second]);

    expect(backend.validRefreshTokens, hasLength(1), reason: 'only one login happened');
  });
}

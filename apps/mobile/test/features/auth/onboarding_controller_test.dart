import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/auth/application/onboarding_controller.dart';
import 'package:lamma/features/auth/application/session_controller.dart';

import '../../helpers/fake_backend.dart';

void main() {
  late FakeBackend backend;
  late ProviderContainer container;

  Future<void> signUp([String email = 'nour.s@lamma.example']) async {
    backend = FakeBackend();
    container = ProviderContainer(overrides: backend.overrides(MemorySecureStore()));
    addTearDown(container.dispose);
    await container
        .read(sessionControllerProvider.notifier)
        .signUp(email: email, password: 'pw-12345678');
  }

  OnboardingController controller() => container.read(onboardingControllerProvider.notifier);
  OnboardingState state() => container.read(onboardingControllerProvider);

  /// Keeps the auto-dispose provider alive for the test.
  void keepAlive() {
    final subscription = container.listen(onboardingControllerProvider, (_, _) {});
    addTearDown(subscription.close);
  }

  test('pre-fills the username from the email and checks it right away', () async {
    await signUp();
    keepAlive();

    expect(state().username, 'nour.s');
    expect(state().displayName, 'nour.s');
    expect(state().status, UsernameStatus.checking);

    await Future<void>.delayed(Duration.zero);

    expect(state().status, UsernameStatus.available);
    expect(backend.availabilityQueries, ['nour.s']);
    expect(state().canSubmit, isTrue);
  });

  test('does not pre-fill a name that cannot be valid', () async {
    await signUp('ab@lamma.example');
    keepAlive();

    expect(state().username, isEmpty);
    expect(state().status, UsernameStatus.idle);
    expect(state().canSubmit, isFalse);
    expect(controller().suggestions, ['ab.estim', 'ab_10']);
  });

  test('debounces typing: one request, 400 ms after the last keystroke', () async {
    await signUp('ab@lamma.example');
    keepAlive();

    fakeAsync((async) {
      controller()
        ..setUsername('nou')
        ..setUsername('nour')
        ..setUsername('nour_1');
      async.elapse(const Duration(milliseconds: 399));
      expect(backend.availabilityQueries, isEmpty);
      expect(state().status, UsernameStatus.checking);

      async
        ..elapse(const Duration(milliseconds: 1))
        ..flushMicrotasks();

      expect(backend.availabilityQueries, ['nour_1']);
      expect(state().status, UsernameStatus.available);
    });
  });

  test('rejects an ill-formed name locally, without a request', () async {
    await signUp('ab@lamma.example');
    keepAlive();

    controller().setUsername('no spaces');

    expect(state().status, UsernameStatus.invalid);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(backend.availabilityQueries, isEmpty);
  });

  test('an empty field is idle', () async {
    await signUp();
    keepAlive();
    controller().setUsername('   ');

    expect(state().status, UsernameStatus.idle);
  });

  test('maps taken and reserved answers', () async {
    await signUp('ab@lamma.example');
    keepAlive();

    fakeAsync((async) {
      controller().setUsername('taken_one');
      async
        ..elapse(usernameDebounce)
        ..flushMicrotasks();
      expect(state().status, UsernameStatus.taken);

      controller().setUsername('admin');
      async
        ..elapse(usernameDebounce)
        ..flushMicrotasks();
      expect(state().status, UsernameStatus.reserved);
    });
  });

  test('a network failure shows "failed" instead of a verdict', () async {
    await signUp('ab@lamma.example');
    keepAlive();
    backend.failNext = const AppFailure(code: AppErrorCode.network);

    fakeAsync((async) {
      controller().setUsername('nour_x');
      async
        ..elapse(usernameDebounce)
        ..flushMicrotasks();
      expect(state().status, UsernameStatus.failed);
      expect(state().canSubmit, isFalse);
    });
  });

  test('a slow answer for an old name cannot overwrite the verdict for the new one', () async {
    await signUp('ab@lamma.example');
    keepAlive();
    final gate = backend.availabilityGates['taken_one'] = Completer<void>();

    fakeAsync((async) {
      // "taken_one" is asked first and held back; "free_name" is asked after and answers first.
      controller().setUsername('taken_one');
      async.elapse(usernameDebounce);
      controller().setUsername('free_name');
      async
        ..elapse(usernameDebounce)
        ..flushMicrotasks();
      expect(state().status, UsernameStatus.available);

      gate.complete();
      async.flushMicrotasks();

      expect(state().status, UsernameStatus.available, reason: 'the late "taken" is stale');
      expect(backend.availabilityQueries, ['taken_one', 'free_name']);
    });
  });

  test('canSubmit needs an available name and a display name', () async {
    await signUp();
    keepAlive();
    await Future<void>.delayed(Duration.zero);

    expect(state().canSubmit, isTrue);
    controller().setDisplayName('   ');
    expect(state().canSubmit, isFalse);
  });

  test('submit saves the profile and completes onboarding', () async {
    await signUp();
    keepAlive();
    await Future<void>.delayed(Duration.zero);
    controller().setDisplayName('  نور ');

    await controller().submit();

    final user = container.read(sessionControllerProvider).user;
    expect(user?.username, 'nour.s');
    expect(user?.displayName, 'نور');
    expect(user?.needsOnboarding, isFalse);
  });

  test('submit ignores a click while the name is not available', () async {
    await signUp('ab@lamma.example');
    keepAlive();

    await controller().submit();

    expect(container.read(sessionControllerProvider).needsOnboarding, isTrue);
  });

  test('a name claimed between the check and the save turns into "taken"', () async {
    await signUp();
    keepAlive();
    await Future<void>.delayed(Duration.zero);
    backend.takenUsernames.add('nour.s');

    await controller().submit();

    expect(state().status, UsernameStatus.taken);
    expect(state().error, AppErrorCode.usernameTaken);
    expect(state().submitting, isFalse);
    expect(container.read(sessionControllerProvider).needsOnboarding, isTrue);
  });

  test('another failure keeps the form editable and shows the error', () async {
    await signUp();
    keepAlive();
    await Future<void>.delayed(Duration.zero);
    backend.failNext = const AppFailure(code: AppErrorCode.network);

    await controller().submit();

    expect(state().error, AppErrorCode.network);
    expect(state().status, UsernameStatus.available);
    controller().setDisplayName('x');
    expect(state().error, isNull);
  });
}

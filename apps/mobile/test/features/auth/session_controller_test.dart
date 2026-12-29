import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/core/realtime/realtime_client.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/auth/data/auth_interceptor.dart';
import 'package:lamma/features/auth/data/refresh_token_storage.dart';

import '../../helpers/fake_backend.dart';

void main() {
  late FakeBackend backend;
  late MemorySecureStore store;
  late ProviderContainer container;

  setUp(() {
    backend = FakeBackend();
    store = MemorySecureStore();
    container = ProviderContainer(overrides: backend.overrides(store));
    addTearDown(container.dispose);
  });

  SessionController session() => container.read(sessionControllerProvider.notifier);
  SessionState state() => container.read(sessionControllerProvider);

  group('restore', () {
    test('without a stored token stays signed out and calls nothing', () async {
      await session().restore();

      expect(state().isSignedIn, isFalse);
      expect(backend.accounts, isEmpty);
    });

    test('with a valid refresh token signs the player in and stores the rotated token', () async {
      backend.seed(email: 'nour@lamma.example', password: 'pw-12345678', username: 'nour');
      final old = backend.issueRefreshToken();
      store.values[RefreshTokenStorage.key] = old;

      await session().restore();

      expect(state().user?.username, 'nour');
      expect(session().accessToken, isNotNull);
      final rotated = store.values[RefreshTokenStorage.key];
      expect(rotated, isNot(old));
      expect(backend.validRefreshTokens, contains(rotated));
    });

    test('with a rejected refresh token signs out and forgets the token', () async {
      store.values[RefreshTokenStorage.key] = 'stale-token';

      await session().restore();

      expect(state().isSignedIn, isFalse);
      expect(store.values, isEmpty);
    });

    test('when the network is down stays signed out but keeps the token for next time', () async {
      store.values[RefreshTokenStorage.key] = 'kept';
      backend.failNext = const AppFailure(code: AppErrorCode.network);

      await session().restore();

      expect(state().isSignedIn, isFalse);
      expect(store.values[RefreshTokenStorage.key], 'kept');
    });

    test('when /me says 401 the session is dropped', () async {
      backend.seed(email: 'a@lamma.example', password: 'pw-12345678', username: 'a_b');
      store.values[RefreshTokenStorage.key] = backend.issueRefreshToken();
      // The refresh call succeeds, then /me fails with 401.
      backend.failMe = const AppFailure(code: AppErrorCode.unauthorized, statusCode: 401);

      await session().restore();

      expect(state().isSignedIn, isFalse);
      expect(store.values, isEmpty);
    });

    test('when /me fails for another reason the refreshed session is kept', () async {
      backend.seed(email: 'a@lamma.example', password: 'pw-12345678', username: 'a_b');
      store.values[RefreshTokenStorage.key] = backend.issueRefreshToken();
      backend.failMe = const AppFailure(code: AppErrorCode.internalError, statusCode: 500);

      await session().restore();

      expect(state().isSignedIn, isTrue);
      expect(store.values[RefreshTokenStorage.key], isNotNull);
    });
  });

  group('signIn / signUp / signOut', () {
    test('signUp creates the account, signs in and stores the refresh token', () async {
      await session().signUp(email: 'new@lamma.example', password: 'pw-12345678');

      expect(state().isSignedIn, isTrue);
      expect(state().needsOnboarding, isTrue);
      expect(store.values[RefreshTokenStorage.key], isNotNull);
    });

    test('signUp with a used email throws EMAIL_TAKEN and stays signed out', () async {
      backend.seed(email: 'used@lamma.example', password: 'pw-12345678');

      await expectLater(
        session().signUp(email: 'used@lamma.example', password: 'pw-12345678'),
        throwsA(isA<AppFailure>().having((f) => f.code, 'code', AppErrorCode.emailTaken)),
      );
      expect(state().isSignedIn, isFalse);
    });

    test('signIn with the wrong password throws INVALID_CREDENTIALS', () async {
      backend.seed(email: 'a@lamma.example', password: 'right-password');

      await expectLater(
        session().signIn(email: 'a@lamma.example', password: 'wrong-password'),
        throwsA(isA<AppFailure>().having((f) => f.code, 'code', AppErrorCode.invalidCredentials)),
      );
    });

    test('signIn of an onboarded player skips onboarding', () async {
      backend.seed(email: 'a@lamma.example', password: 'right-password', username: 'a_player');

      await session().signIn(email: 'a@lamma.example', password: 'right-password');

      expect(state().needsOnboarding, isFalse);
    });

    test('saveProfile replaces the player with the saved profile', () async {
      await session().signUp(email: 'new@lamma.example', password: 'pw-12345678');

      await session().saveProfile(username: 'new_player', displayName: 'New');

      expect(state().user?.username, 'new_player');
      expect(state().needsOnboarding, isFalse);
    });

    test('signOut clears the session and revokes the refresh token on the server', () async {
      await session().signUp(email: 'new@lamma.example', password: 'pw-12345678');
      final token = store.values[RefreshTokenStorage.key]!;

      await session().signOut();

      expect(state().isSignedIn, isFalse);
      expect(session().accessToken, isNull);
      expect(store.values, isEmpty);
      expect(backend.loggedOut, [token]);
    });

    test('signInWithGoogle adopts the session; a new player needs onboarding', () async {
      await session().signInWithGoogle('google:new@gmail.example');

      expect(state().isSignedIn, isTrue);
      expect(state().needsOnboarding, isTrue);
      expect(session().accessToken, isNotNull);
      expect(store.values[RefreshTokenStorage.key], isNotNull);
    });

    test('signInWithGoogle of an already linked player skips onboarding', () async {
      backend.seed(email: 'back@gmail.example', password: '', username: 'back_again');

      await session().signInWithGoogle('google:back@gmail.example');

      expect(state().needsOnboarding, isFalse);
    });

    test('signInWithGoogle with a rejected token throws and stays signed out', () async {
      await expectLater(
        session().signInWithGoogle('forged'),
        throwsA(isA<AppFailure>().having((f) => f.code, 'code', AppErrorCode.googleTokenInvalid)),
      );
      expect(state().isSignedIn, isFalse);
    });

    test('signOut also forgets the Google account choice', () async {
      await session().signInWithGoogle('google:new@gmail.example');

      await session().signOut();

      expect(backend.google.signOutCalls, 1);
    });

    test('signOut still ends the local session when the server is unreachable', () async {
      await session().signUp(email: 'new@lamma.example', password: 'pw-12345678');
      backend.failNext = const AppFailure(code: AppErrorCode.network);

      await session().signOut();

      expect(state().isSignedIn, isFalse);
      expect(store.values, isEmpty);
    });

    test('signOut without a stored token is a no-op on the server', () async {
      await session().signOut();

      expect(backend.loggedOut, isEmpty);
    });
  });

  group('refreshAccessToken', () {
    Future<void> signedIn() async {
      await session().signUp(email: 'new@lamma.example', password: 'pw-12345678');
    }

    test('rotates once for concurrent callers (single flight)', () async {
      await signedIn();
      final stale = session().accessToken;
      final before = backend.validRefreshTokens.length;

      final results = await Future.wait([
        session().refreshAccessToken(stale),
        session().refreshAccessToken(stale),
        session().refreshAccessToken(stale),
      ]);

      expect(results.toSet(), hasLength(1));
      expect(results.first, isNot(stale));
      // One rotation: the old token was consumed and exactly one new one issued.
      expect(backend.validRefreshTokens.length, before);
    });

    test('returns the current token when the caller used an older one', () async {
      await signedIn();
      final current = session().accessToken;

      expect(await session().refreshAccessToken('an-older-token'), current);
    });

    test('without a stored refresh token the session ends', () async {
      await signedIn();
      store.values.clear();

      expect(await session().refreshAccessToken(session().accessToken), isNull);
      expect(state().isSignedIn, isFalse);
    });

    test('a rejected refresh token signs the player out', () async {
      await signedIn();
      backend.validRefreshTokens.clear();

      expect(await session().refreshAccessToken(session().accessToken), isNull);
      expect(state().isSignedIn, isFalse);
      expect(store.values, isEmpty);
    });

    test('a network failure does not sign the player out', () async {
      await signedIn();
      backend.failNext = const AppFailure(code: AppErrorCode.network);

      expect(await session().refreshAccessToken(session().accessToken), isNull);
      expect(state().isSignedIn, isTrue);
      expect(store.values[RefreshTokenStorage.key], isNotNull);
    });
  });

  test(
    'the socket reads the current token, and a new one once the server says it expired',
    () async {
      final scoped = ProviderContainer(parent: container, overrides: [accessTokenReaderOverride]);
      addTearDown(scoped.dispose);
      await session().signUp(email: 'new@lamma.example', password: 'pw-12345678');
      final first = session().accessToken;
      final read = scoped.read(accessTokenReaderProvider);

      expect(await read(), first);
      final renewed = await read(expired: first);
      expect(renewed, isNot(first));
      expect(renewed, session().accessToken);
      // The other sockets were refused with the same old token: no second rotation.
      expect(await read(expired: first), renewed);
    },
  );

  test('the interceptor override installs the auth interceptor on the API client', () {
    final scoped = ProviderContainer(overrides: [authInterceptorsOverride]);
    addTearDown(scoped.dispose);

    expect(scoped.read(authInterceptorsProvider), [isA<AuthInterceptor>()]);
  });
}

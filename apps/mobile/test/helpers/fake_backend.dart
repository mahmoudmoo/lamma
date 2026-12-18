import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/core/storage/secure_store.dart';
import 'package:lamma/features/auth/data/account_api.dart';
import 'package:lamma/features/auth/data/auth_api.dart';
import 'package:lamma/features/auth/data/google_auth_client.dart';
import 'package:lamma/features/auth/domain/me.dart';
import 'package:lamma/features/auth/domain/username_rules.dart';

import 'fake_google.dart';

/// [SecureStore] in memory.
class MemorySecureStore implements SecureStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// The API's behaviour for auth and the profile, in memory, with the same error codes. Widget
/// tests drive the real screens, controllers and router against it, so only HTTP is faked.
class FakeBackend {
  final accounts = <String, _Account>{};
  final takenUsernames = <String>{'taken_one'};
  final validRefreshTokens = <String>{};
  var _counter = 0;

  /// The next call to any endpoint fails with this, then it is cleared.
  AppFailure? failNext;

  /// When set, `GET /me` fails with this (the other endpoints keep working).
  AppFailure? failMe;

  /// Availability answers for a username wait for its gate (to test out-of-order answers).
  final availabilityGates = <String, Completer<void>>{};

  final availabilityQueries = <String>[];
  final loggedOut = <String>[];

  /// Google on the device. Disabled by default, like a build without `GOOGLE_WEB_CLIENT_ID`.
  final google = FakeGoogleAuthClient();

  /// ID tokens `POST /auth/google` received.
  final googleTokens = <String>[];

  late final authApi = _FakeAuthApi(this);
  late final accountApi = _FakeAccountApi(this);

  /// Overrides that put this backend and an in-memory keystore behind the app.
  List<Override> overrides(MemorySecureStore store) => [
    secureStoreProvider.overrideWithValue(store),
    authApiProvider.overrideWithValue(authApi),
    accountApiProvider.overrideWithValue(accountApi),
    googleAuthClientProvider.overrideWithValue(google),
  ];

  /// Registers an account directly, as if the player had signed up earlier.
  Me seed({
    required String email,
    required String password,
    String? username,
    String displayName = 'Seeded',
  }) {
    final me = Me(
      id: 'user-${++_counter}',
      email: email,
      username: username,
      displayName: displayName,
      needsOnboarding: username == null,
    );
    accounts[email] = _Account(password, me);
    if (username != null) takenUsernames.add(username);
    return me;
  }

  /// A refresh token the backend accepts, for restoring a session.
  String issueRefreshToken() {
    final token = 'refresh-${++_counter}';
    validRefreshTokens.add(token);
    return token;
  }

  AuthSession _session(Me me) {
    final refresh = issueRefreshToken();
    return AuthSession(accessToken: 'access-${++_counter}', refreshToken: refresh, user: me);
  }

  void _maybeFail() {
    final failure = failNext;
    if (failure != null) {
      failNext = null;
      throw failure;
    }
  }

  Me _byToken() => accounts.values.last.me;
}

class _Account {
  _Account(this.password, this.me);

  final String password;
  Me me;
}

class _FakeAuthApi extends AuthApi {
  _FakeAuthApi(this._backend) : super(ApiClient(Dio()));

  final FakeBackend _backend;

  @override
  Future<AuthSession> register({required String email, required String password}) async {
    _backend._maybeFail();
    if (_backend.accounts.containsKey(email)) {
      throw const AppFailure(code: AppErrorCode.emailTaken, statusCode: 409);
    }
    final me = _backend.seed(email: email, password: password, displayName: email.split('@').first);
    return _backend._session(me);
  }

  @override
  Future<AuthSession> login({required String email, required String password}) async {
    _backend._maybeFail();
    final account = _backend.accounts[email];
    if (account == null || account.password != password) {
      throw const AppFailure(code: AppErrorCode.invalidCredentials, statusCode: 401);
    }
    return _backend._session(account.me);
  }

  /// A fake ID token is `google:<email>` (the real API reads the email from a verified token).
  /// A known email signs into that account (linking); a new one creates a player who still needs
  /// onboarding.
  @override
  Future<AuthSession> google({required String idToken}) async {
    _backend.googleTokens.add(idToken);
    _backend._maybeFail();
    if (!idToken.startsWith('google:')) {
      throw const AppFailure(code: AppErrorCode.googleTokenInvalid, statusCode: 401);
    }
    final email = idToken.substring('google:'.length);
    final account = _backend.accounts[email];
    final me =
        account?.me ??
        _backend.seed(email: email, password: '', displayName: email.split('@').first);
    return _backend._session(me);
  }

  @override
  Future<AuthSession> refresh(String refreshToken) async {
    _backend._maybeFail();
    if (!_backend.validRefreshTokens.remove(refreshToken)) {
      throw const AppFailure(code: AppErrorCode.sessionExpired, statusCode: 401);
    }
    return _backend._session(_backend._byToken());
  }

  @override
  Future<void> logout(String refreshToken) async {
    _backend._maybeFail();
    _backend.loggedOut.add(refreshToken);
    _backend.validRefreshTokens.remove(refreshToken);
  }
}

class _FakeAccountApi extends AccountApi {
  _FakeAccountApi(this._backend) : super(ApiClient(Dio()));

  final FakeBackend _backend;

  @override
  Future<Me> me() async {
    _backend._maybeFail();
    final failure = _backend.failMe;
    if (failure != null) throw failure;
    return _backend._byToken();
  }

  @override
  Future<UsernameAvailability> usernameAvailable(String username) async {
    _backend.availabilityQueries.add(username);
    await _backend.availabilityGates[username]?.future;
    _backend._maybeFail();
    if (!UsernameRules.isWellFormed(username)) {
      return const UsernameAvailability(
        available: false,
        reason: UsernameUnavailableReason.invalid,
      );
    }
    if (username == 'admin') {
      return const UsernameAvailability(
        available: false,
        reason: UsernameUnavailableReason.reserved,
      );
    }
    if (_backend.takenUsernames.contains(username)) {
      return const UsernameAvailability(available: false, reason: UsernameUnavailableReason.taken);
    }
    return const UsernameAvailability(available: true);
  }

  @override
  Future<Me> updateProfile({required String username, required String displayName}) async {
    _backend._maybeFail();
    if (_backend.takenUsernames.contains(username)) {
      throw const AppFailure(code: AppErrorCode.usernameTaken, statusCode: 409);
    }
    final account = _backend.accounts.values.last;
    final me = Me(
      id: account.me.id,
      email: account.me.email,
      username: username,
      displayName: displayName,
      needsOnboarding: false,
    );
    account.me = me;
    _backend.takenUsernames.add(username);
    return me;
  }
}

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/core/realtime/realtime_client.dart';
import 'package:lamma/features/auth/data/account_api.dart';
import 'package:lamma/features/auth/data/auth_api.dart';
import 'package:lamma/features/auth/data/auth_interceptor.dart';
import 'package:lamma/features/auth/data/google_auth_client.dart';
import 'package:lamma/features/auth/data/refresh_token_storage.dart';
import 'package:lamma/features/auth/domain/me.dart';

/// Who is signed in. `user == null` means signed out.
@immutable
class SessionState {
  const SessionState({this.user});

  final Me? user;

  bool get isSignedIn => user != null;

  /// Signed in but without a username yet: the router keeps such players on onboarding.
  bool get needsOnboarding => user?.needsOnboarding ?? false;
}

/// Owns the session: restores it on launch, signs in and out, and refreshes the access token.
///
/// The access token is kept in memory only; the refresh token is in the keystore
/// ([RefreshTokenStorage]) and is rotated on every refresh, so it is written back each time.
/// Refreshes are single-flight: concurrent 401s share one `/auth/refresh` call, because rotating
/// the same token twice would look like theft to the API and revoke the whole session.
class SessionController extends Notifier<SessionState> {
  String? _accessToken;
  Future<String?>? _refreshing;

  /// The current bearer token, or `null` when signed out.
  String? get accessToken => _accessToken;

  @override
  SessionState build() => const SessionState();

  /// Startup: restores the session from the stored refresh token, if any. Never throws: a failed
  /// restore simply leaves the player signed out (and the token stored when only the network was
  /// down, so the next launch can try again).
  Future<void> restore() async {
    final stored = await ref.read(refreshTokenStorageProvider).read();
    if (stored == null) return;
    final token = await _refresh(stored);
    if (token == null) return;
    try {
      state = SessionState(user: await ref.read(accountApiProvider).me());
    } on AppFailure catch (failure) {
      // `/me` is the freshness check; the refresh response already carried the player.
      if (failure.code == AppErrorCode.unauthorized) await _clear();
    }
  }

  /// Signs in with email and password. Throws [AppFailure] (wrong credentials, network, ...).
  Future<void> signIn({required String email, required String password}) async =>
      _adopt(await ref.read(authApiProvider).login(email: email, password: password));

  /// Creates an account and signs in. Throws [AppFailure] (email taken, network, ...).
  Future<void> signUp({required String email, required String password}) async =>
      _adopt(await ref.read(authApiProvider).register(email: email, password: password));

  /// Signs in (or up) with a Google ID token. A new player comes back with `needsOnboarding`, so
  /// the router sends them to onboarding. Throws [AppFailure] (token rejected, network, ...).
  Future<void> signInWithGoogle(String idToken) async =>
      _adopt(await ref.read(authApiProvider).google(idToken: idToken));

  /// Saves the username and display name (onboarding) and updates the signed-in player.
  Future<void> saveProfile({required String username, required String displayName}) async {
    final me = await ref
        .read(accountApiProvider)
        .updateProfile(username: username, displayName: displayName);
    state = SessionState(user: me);
  }

  /// Uploads a new picture for the signed-in player. Throws [AppFailure] (too big, not an image,
  /// network, ...).
  Future<void> uploadAvatar(Uint8List bytes, {void Function(double sent)? onProgress}) async {
    final url = await ref.read(accountApiProvider).uploadAvatar(bytes, onProgress: onProgress);
    final user = state.user;
    if (user != null) state = SessionState(user: user.withAvatar(url));
  }

  /// Removes the signed-in player's picture. Throws [AppFailure].
  Future<void> removeAvatar() async {
    await ref.read(accountApiProvider).removeAvatar();
    final user = state.user;
    if (user != null) state = SessionState(user: user.withAvatar(null));
  }

  /// Signs out on this device. The server call is best effort: the local session ends either way.
  Future<void> signOut() async {
    final refreshToken = await ref.read(refreshTokenStorageProvider).read();
    await _clear();
    // Forget the Google account choice too, so the next "Continue with Google" lets the player
    // pick an account (on a shared phone or browser). Best effort, never throws.
    await ref.read(googleAuthClientProvider).signOut();
    if (refreshToken == null) return;
    try {
      await ref.read(authApiProvider).logout(refreshToken);
    } on AppFailure {
      // Offline: the token expires on its own; nothing more to do on this device.
    }
  }

  /// Gets a fresh access token for the interceptor after a 401 (see [AuthInterceptor]).
  /// [staleToken] is the token the failed request used. Returns `null` when the session cannot be
  /// renewed.
  Future<String?> refreshAccessToken(String? staleToken) async {
    final current = _accessToken;
    if (current != null && current != staleToken) return current;
    final stored = await ref.read(refreshTokenStorageProvider).read();
    if (stored == null) {
      await _clear();
      return null;
    }
    return _refresh(stored);
  }

  Future<String?> _refresh(String refreshToken) {
    return _refreshing ??= _doRefresh(refreshToken).whenComplete(() => _refreshing = null);
  }

  Future<String?> _doRefresh(String refreshToken) async {
    try {
      final session = await ref.read(authApiProvider).refresh(refreshToken);
      await _adopt(session);
      return session.accessToken;
    } on AppFailure catch (failure) {
      // Only a definitive rejection ends the session; a network blip must not sign anyone out.
      final rejected =
          failure.code == AppErrorCode.sessionExpired || failure.code == AppErrorCode.unauthorized;
      if (rejected) await _clear();
      return null;
    }
  }

  Future<void> _adopt(AuthSession session) async {
    await ref.read(refreshTokenStorageProvider).write(session.refreshToken);
    _accessToken = session.accessToken;
    state = SessionState(user: session.user);
  }

  Future<void> _clear() async {
    _accessToken = null;
    await ref.read(refreshTokenStorageProvider).clear();
    state = const SessionState();
  }
}

final sessionControllerProvider = NotifierProvider<SessionController, SessionState>(
  SessionController.new,
);

/// Wires the bearer token and refresh-on-401 into [apiClientProvider]; the app's root scope
/// includes it (the network layer itself never imports auth state). Everything is read lazily
/// inside callbacks, so the session controller and the API client never depend on each other at
/// build time.
final Override authInterceptorsOverride = authInterceptorsProvider.overrideWith((ref) {
  final session = ref.read(sessionControllerProvider.notifier);
  return [
    AuthInterceptor(
      readAccessToken: () => session.accessToken,
      refresh: session.refreshAccessToken,
    ),
  ];
});

/// Gives the realtime handshake the session's access token (read again for every attempt, so a
/// reconnect after a refresh uses the new one), refreshed first when the server said it expired.
/// The app's root scope includes it.
final Override accessTokenReaderOverride = accessTokenReaderProvider.overrideWith((ref) {
  final session = ref.read(sessionControllerProvider.notifier);
  return ({expired}) async =>
      expired == null ? session.accessToken : session.refreshAccessToken(expired);
});

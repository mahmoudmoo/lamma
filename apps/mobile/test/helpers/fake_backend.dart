import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/core/realtime/realtime_client.dart';
import 'package:lamma/core/storage/secure_store.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/auth/data/account_api.dart';
import 'package:lamma/features/auth/data/auth_api.dart';
import 'package:lamma/features/auth/data/google_auth_client.dart';
import 'package:lamma/features/auth/domain/me.dart';
import 'package:lamma/features/auth/domain/username_rules.dart';
import 'package:lamma/features/friends/data/friends_api.dart';
import 'package:lamma/features/friends/domain/friends_models.dart';
import 'package:lamma/features/history/data/history_api.dart';
import 'package:lamma/features/match/data/match_events.dart';
import 'package:lamma/features/profile/data/avatar_picker.dart';
import 'package:lamma/features/rooms/data/rooms_api.dart';
import 'package:lamma/features/rooms/data/rooms_events.dart';
import 'package:lamma/features/rules/data/rules_api.dart';
import 'package:lamma/features/stickers/data/sticker_cropper.dart';
import 'package:lamma/features/stickers/data/sticker_picker.dart';
import 'package:lamma/features/stickers/data/stickers_api.dart';
import 'package:lamma/features/voice/data/call_keep_alive.dart';
import 'package:lamma/features/voice/data/voice_api.dart';
import 'package:lamma/features/voice/data/voice_transport.dart';
import 'package:lamma/features/wallet/data/wallet_api.dart';

import '../core/realtime/fake_realtime_socket.dart';
import 'fake_google.dart';
import 'fake_match.dart';
import 'fake_rooms.dart';
import 'fake_rules.dart';
import 'fake_stickers.dart';
import 'fake_voice.dart';
import 'fake_wallet.dart';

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

  /// Pictures uploaded, in order.
  final uploads = <Uint8List>[];

  /// How many times the picture was removed.
  int avatarRemovals = 0;

  /// When set, an upload waits for it after reporting half its progress.
  Completer<void>? uploadGate;

  late final authApi = _FakeAuthApi(this);
  late final accountApi = _FakeAccountApi(this);
  late final friendsApi = FakeFriendsApi(this);

  /// Rooms, lobbies and invitations (LAM-57), over REST and the `/rooms` socket.
  late final rooms = FakeRoomsServer(this);

  /// Live matches (LAM-59): who plays them over REST, views and moves over the `/match` socket.
  late final match = FakeMatchServer();

  /// The table's voice call (LAM-64): passes and calls in memory.
  late final voice = FakeVoiceServer();

  /// Players' default house rules (LAM-68).
  late final rules = FakeRulesServer(me: () => currentUser.id);

  /// Stickers (LAM-65): the built-in pack, players' own and their friends'.
  late final stickers = FakeStickerServer(
    me: () => currentUser.id,
    friendsOf:
        (userId) => {
          for (final account in accounts.values)
            if (friendsApi.areFriendIds(userId, account.me.id)) account.me.id,
        },
  );

  /// Rating, coins and table looks (Dec 31).
  late final wallet = FakeWalletServer(me: () => currentUser.id);

  /// Every socket the app opens; tests play the server's events through them. `/rooms` sockets
  /// are answered by [rooms].
  late final sockets = FakeSocketFactory(
    onCreate: (socket) {
      if (socket.url.path == roomsNamespace) rooms.attach(socket);
      if (socket.url.path == matchNamespace) match.attach(socket);
    },
  );

  /// Overrides that put this backend, a scriptable socket and an in-memory keystore behind the
  /// app.
  List<Override> overrides(MemorySecureStore store) => [
    secureStoreProvider.overrideWithValue(store),
    authApiProvider.overrideWithValue(authApi),
    accountApiProvider.overrideWithValue(accountApi),
    googleAuthClientProvider.overrideWithValue(google),
    friendsApiProvider.overrideWithValue(friendsApi),
    roomsApiProvider.overrideWithValue(rooms.api),
    historyApiProvider.overrideWithValue(match.api),
    realtimeSocketFactoryProvider.overrideWithValue(sockets.call),
    voiceApiProvider.overrideWithValue(voice.api),
    voiceTransportFactoryProvider.overrideWithValue(voice.create),
    callKeepAliveProvider.overrideWithValue(voice.keepAlive),
    stickersApiProvider.overrideWithValue(stickers.api),
    walletApiProvider.overrideWithValue(wallet.api),
    rulesApiProvider.overrideWithValue(rules.api),
    stickerPickerProvider.overrideWithValue(stickers.picker),
    stickerCropperProvider.overrideWithValue(stickers.cropper),
    accessTokenReaderOverride,
  ];

  /// The account the requests act as: the last one to sign in or refresh, else the last seeded.
  String? _currentEmail;
  final _tokenOwners = <String, String>{};

  _Account get _current => accounts[_currentEmail] ?? accounts.values.last;

  /// The signed-in player.
  Me get currentUser => _current.me;

  /// The account with [id], if seeded.
  Me? accountById(String id) =>
      accounts.values.map((account) => account.me).where((me) => me.id == id).firstOrNull;

  /// Registers an account directly, as if the player had signed up earlier.
  Me seed({
    required String email,
    required String password,
    String? username,
    String displayName = 'Seeded',
    String? avatarUrl,
  }) {
    final me = Me(
      id: 'user-${++_counter}',
      email: email,
      username: username,
      displayName: displayName,
      avatarUrl: avatarUrl,
      needsOnboarding: username == null,
    );
    accounts[email] = _Account(password, me);
    if (username != null) takenUsernames.add(username);
    return me;
  }

  /// A refresh token the backend accepts, for restoring a session (as [email] when given, else
  /// as the last account).
  String issueRefreshToken({String? email}) {
    final token = 'refresh-${++_counter}';
    validRefreshTokens.add(token);
    if (email != null) _tokenOwners[token] = email;
    return token;
  }

  AuthSession _session(Me me) {
    _currentEmail = me.email;
    final refresh = issueRefreshToken(email: me.email);
    return AuthSession(accessToken: 'access-${++_counter}', refreshToken: refresh, user: me);
  }

  void _maybeFail() {
    final failure = failNext;
    if (failure != null) {
      failNext = null;
      throw failure;
    }
  }

  Me _refreshed(String token) {
    final owner = _tokenOwners.remove(token);
    if (owner != null) _currentEmail = owner;
    return _current.me;
  }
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
    return _backend._session(_backend._refreshed(refreshToken));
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
    return _backend._current.me;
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
    final account = _backend._current;
    final previous = account.me.username;
    if (username != previous && _backend.takenUsernames.contains(username)) {
      throw const AppFailure(code: AppErrorCode.usernameTaken, statusCode: 409);
    }
    final me = Me(
      id: account.me.id,
      email: account.me.email,
      username: username,
      displayName: displayName,
      avatarUrl: account.me.avatarUrl,
      needsOnboarding: false,
    );
    account.me = me;
    if (previous != null && previous != username) _backend.takenUsernames.remove(previous);
    _backend.takenUsernames.add(username);
    return me;
  }

  @override
  Future<String> uploadAvatar(Uint8List bytes, {void Function(double)? onProgress}) async {
    onProgress?.call(0.5);
    await _backend.uploadGate?.future;
    _backend._maybeFail();
    onProgress?.call(1);
    _backend.uploads.add(bytes);
    final account = _backend._current;
    final url =
        'https://storage.lamma.invalid/avatars/${account.me.id}/${_backend.uploads.length}.webp';
    account.me = account.me.withAvatar(url);
    return url;
  }

  @override
  Future<void> removeAvatar() async {
    _backend._maybeFail();
    _backend.avatarRemovals++;
    final account = _backend._current;
    account.me = account.me.withAvatar(null);
  }
}

/// Stands in for the platform pickers: returns [bytes] (null = the player backed out) and records
/// where it was asked to pick from.
class FakeAvatarPicker extends AvatarPicker {
  FakeAvatarPicker([this.bytes]);

  Uint8List? bytes;
  final sources = <AvatarSource>[];

  @override
  Future<Uint8List?> pick(AvatarSource source) async {
    sources.add(source);
    return bytes;
  }
}

/// The friends API (LAM-51) in memory, over [FakeBackend]'s accounts, acting as the signed-in
/// player. Same rules and error codes as the server's `FriendsService`.
class FakeFriendsApi extends FriendsApi {
  FakeFriendsApi(this._backend) : super(ApiClient(Dio()));

  final FakeBackend _backend;
  var _counter = 0;

  /// Friendships as ordered id pairs (`a < b`), with when they started.
  final _friendships = <(String, String), DateTime>{};
  final _requests = <_Request>[];

  /// What `GET /friends` reports for each player (offline when absent).
  final presence = <String, PresenceStatus>{};

  /// Prefixes searched, in order.
  final searches = <String>[];

  /// A search for a prefix waits for its gate (to test out-of-order answers).
  final searchGates = <String, Completer<void>>{};

  /// When set, `GET /friends` waits for it (to test events that arrive while it loads).
  Completer<void>? friendsGate;

  static final _epoch = DateTime.utc(2026, 12);

  String get _me => _backend.currentUser.id;

  /// Makes [a] and [b] friends directly.
  void befriend(Me a, Me b) => _friendships[_pair(a.id, b.id)] = _epoch;

  /// Records a pending request from [from] to [to]; returns its id.
  String request(Me from, Me to) {
    final request = _Request('request-${++_counter}', from.id, to.id, _epoch);
    _requests.add(request);
    return request.id;
  }

  bool areFriends(Me a, Me b) => areFriendIds(a.id, b.id);

  bool areFriendIds(String a, String b) => _friendships.containsKey(_pair(a, b));

  bool hasRequest(Me from, Me to) => _requests.any((r) => r.from == from.id && r.to == to.id);

  @override
  Future<List<UserSearchResult>> search(String prefix) async {
    searches.add(prefix);
    await searchGates[prefix]?.future;
    _backend._maybeFail();
    final me = _me;
    return [
      for (final account in _backend.accounts.values)
        if (account.me.id != me && (account.me.username ?? '').startsWith(prefix))
          UserSearchResult(user: _public(account.me.id), relation: _relation(me, account.me.id)),
    ];
  }

  @override
  Future<List<Friend>> friends() async {
    await friendsGate?.future;
    _backend._maybeFail();
    final me = _me;
    return [
      for (final MapEntry(key: (a, b), value: since) in _friendships.entries)
        if (a == me || b == me) _friend(a == me ? b : a, since),
    ];
  }

  @override
  Future<List<FriendRequest>> requests(FriendRequestDirection box) async {
    _backend._maybeFail();
    final me = _me;
    return [
      for (final request in _requests.reversed)
        if (box == FriendRequestDirection.incoming ? request.to == me : request.from == me)
          _view(request, me),
    ];
  }

  @override
  Future<SendFriendRequestResult> sendRequest(String toUserId) async {
    _backend._maybeFail();
    final me = _me;
    if (toUserId == me || _account(toUserId) == null) {
      throw const AppFailure(code: AppErrorCode.notFound, statusCode: 404);
    }
    if (_friendships.containsKey(_pair(me, toUserId))) {
      throw const AppFailure(code: AppErrorCode.conflict, statusCode: 409);
    }
    final reverse = _requests.where((r) => r.from == toUserId && r.to == me).firstOrNull;
    if (reverse != null) return FriendRequestAccepted(_accept(reverse));
    final existing = _requests.where((r) => r.from == me && r.to == toUserId).firstOrNull;
    final request = existing ?? _Request('request-${++_counter}', me, toUserId, _epoch);
    if (existing == null) _requests.add(request);
    return FriendRequestPending(_view(request, me));
  }

  @override
  Future<Friend> accept(String requestId) async {
    _backend._maybeFail();
    return _accept(_find(requestId, (r) => r.to == _me));
  }

  @override
  Future<void> decline(String requestId) async {
    _backend._maybeFail();
    _requests.remove(_find(requestId, (r) => r.to == _me));
  }

  @override
  Future<void> cancel(String requestId) async {
    _backend._maybeFail();
    _requests.remove(_find(requestId, (r) => r.from == _me));
  }

  @override
  Future<void> removeFriend(String userId) async {
    _backend._maybeFail();
    if (_friendships.remove(_pair(_me, userId)) == null) {
      throw const AppFailure(code: AppErrorCode.notFound, statusCode: 404);
    }
  }

  Friend _accept(_Request request) {
    _requests.remove(request);
    _friendships[_pair(request.from, request.to)] = _epoch;
    final me = _me;
    return _friend(request.from == me ? request.to : request.from, _epoch);
  }

  _Request _find(String id, bool Function(_Request) mine) {
    final request = _requests.where((r) => r.id == id && mine(r)).firstOrNull;
    if (request == null) throw const AppFailure(code: AppErrorCode.notFound, statusCode: 404);
    return request;
  }

  UserRelation _relation(String me, String other) {
    if (_friendships.containsKey(_pair(me, other))) return UserRelation.friend;
    if (_requests.any((r) => r.from == me && r.to == other)) return UserRelation.requestSent;
    if (_requests.any((r) => r.from == other && r.to == me)) return UserRelation.requestReceived;
    return UserRelation.none;
  }

  FriendRequest _view(_Request request, String me) => FriendRequest(
    id: request.id,
    direction: request.to == me ? FriendRequestDirection.incoming : FriendRequestDirection.outgoing,
    user: _public(request.to == me ? request.from : request.to),
    createdAt: request.createdAt,
  );

  Friend _friend(String id, DateTime since) =>
      Friend(user: _public(id), since: since, presence: presence[id] ?? PresenceStatus.offline);

  Me? _account(String id) =>
      _backend.accounts.values.map((a) => a.me).where((me) => me.id == id).firstOrNull;

  PublicUser _public(String id) {
    final me = _account(id)!;
    return PublicUser(id: me.id, username: me.username ?? '', displayName: me.displayName);
  }

  static (String, String) _pair(String a, String b) => a.compareTo(b) < 0 ? (a, b) : (b, a);
}

class _Request {
  _Request(this.id, this.from, this.to, this.createdAt);

  final String id;
  final String from;
  final String to;
  final DateTime createdAt;
}

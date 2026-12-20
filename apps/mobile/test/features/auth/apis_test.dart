import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/features/auth/data/account_api.dart';
import 'package:lamma/features/auth/data/auth_api.dart';
import 'package:lamma/features/auth/data/refresh_token_storage.dart';
import 'package:lamma/features/auth/domain/username_rules.dart';

import '../../helpers/fake_backend.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.body);

  final Object body;
  final requests = <RequestOptions>[];
  int sentBytes = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    // Read the body as a server would, so dio reports upload progress.
    final chunks = await requestStream?.toList() ?? const [];
    sentBytes += chunks.fold(0, (sum, chunk) => sum + chunk.length);
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const Map<String, Object?> _me = {
  'id': 'u1',
  'email': 'a@lamma.example',
  'username': 'a_player',
  'displayName': 'A',
  'avatarUrl': null,
  'needsOnboarding': false,
};
const Map<String, Object?> _session = {'accessToken': 'acc', 'refreshToken': 'ref', 'user': _me};

ApiClient _client(_Adapter adapter) =>
    ApiClient.create(baseUrl: 'http://api.test', adapter: adapter);

void main() {
  group('AuthApi', () {
    test('register and login post the credentials and decode the session', () async {
      final adapter = _Adapter(_session);
      final api = AuthApi(_client(adapter));

      final registered = await api.register(email: 'a@lamma.example', password: 'pw-12345678');
      final loggedIn = await api.login(email: 'a@lamma.example', password: 'pw-12345678');

      expect(registered.accessToken, 'acc');
      expect(loggedIn.user.username, 'a_player');
      expect(adapter.requests.map((r) => '${r.method} ${r.path}'), [
        'POST /auth/register',
        'POST /auth/login',
      ]);
      expect(adapter.requests.first.data, {'email': 'a@lamma.example', 'password': 'pw-12345678'});
    });

    test('google posts only the ID token and decodes the session', () async {
      final adapter = _Adapter(_session);
      final api = AuthApi(_client(adapter));

      final session = await api.google(idToken: 'google.id.token');

      expect(session.refreshToken, 'ref');
      expect(adapter.requests.single.method, 'POST');
      expect(adapter.requests.single.path, '/auth/google');
      expect(adapter.requests.single.data, {'idToken': 'google.id.token'});
    });

    test('refresh and logout send the refresh token in the body', () async {
      final adapter = _Adapter(_session);
      final api = AuthApi(_client(adapter));

      await api.refresh('ref-1');
      await api.logout('ref-2');

      expect(adapter.requests[0].path, '/auth/refresh');
      expect(adapter.requests[0].data, {'refreshToken': 'ref-1'});
      expect(adapter.requests[1].path, '/auth/logout');
      expect(adapter.requests[1].data, {'refreshToken': 'ref-2'});
    });
  });

  group('AccountApi', () {
    test('me reads GET /me', () async {
      final adapter = _Adapter(_me);

      final me = await AccountApi(_client(adapter)).me();

      expect(me.username, 'a_player');
      expect(adapter.requests.single.path, '/me');
    });

    test('usernameAvailable sends the name as the u query parameter', () async {
      final adapter = _Adapter({'available': false, 'reason': 'TAKEN'});

      final answer = await AccountApi(_client(adapter)).usernameAvailable('nour');

      expect(answer.reason, UsernameUnavailableReason.taken);
      expect(adapter.requests.single.path, '/users/username-available');
      expect(adapter.requests.single.queryParameters, {'u': 'nour'});
    });

    test('updateProfile PUTs the username and display name', () async {
      final adapter = _Adapter(_me);

      final me = await AccountApi(
        _client(adapter),
      ).updateProfile(username: 'a_player', displayName: 'A');

      expect(me.displayName, 'A');
      expect(adapter.requests.single.method, 'PUT');
      expect(adapter.requests.single.path, '/me/profile');
      expect(adapter.requests.single.data, {'username': 'a_player', 'displayName': 'A'});
    });

    test('uploadAvatar POSTs the picture as the multipart file field', () async {
      final adapter = _Adapter({'avatarUrl': 'https://storage.lamma.invalid/a.webp'});
      final progress = <double>[];

      final url = await AccountApi(
        _client(adapter),
      ).uploadAvatar(Uint8List.fromList([1, 2, 3]), onProgress: progress.add);

      expect(url, 'https://storage.lamma.invalid/a.webp');
      final request = adapter.requests.single;
      expect(request.method, 'POST');
      expect(request.path, '/me/avatar');
      final form = request.data as FormData;
      expect(form.files.single.key, 'file');
      expect(form.files.single.value.filename, 'avatar');
      expect(form.fields, isEmpty);
      expect(adapter.sentBytes, greaterThan(3));
      expect(progress, isNotEmpty);
      expect(progress.last, 1);
      expect(progress.every((p) => p >= 0 && p <= 1), isTrue);
    });

    test('uploadAvatar works without a progress callback', () async {
      final adapter = _Adapter({'avatarUrl': 'https://storage.lamma.invalid/b.webp'});
      final url = await AccountApi(_client(adapter)).uploadAvatar(Uint8List.fromList([9]));
      expect(url, 'https://storage.lamma.invalid/b.webp');
    });

    test('removeAvatar DELETEs /me/avatar', () async {
      final adapter = _Adapter(const <String, Object?>{});
      await AccountApi(_client(adapter)).removeAvatar();
      expect(adapter.requests.single.method, 'DELETE');
      expect(adapter.requests.single.path, '/me/avatar');
    });
  });

  test('RefreshTokenStorage reads, writes and clears one key in the keystore', () async {
    final store = MemorySecureStore();
    final storage = RefreshTokenStorage(store);

    expect(await storage.read(), isNull);
    await storage.write('tok');
    expect(await storage.read(), 'tok');
    expect(store.values, {RefreshTokenStorage.key: 'tok'});
    await storage.clear();
    expect(await storage.read(), isNull);
  });
}

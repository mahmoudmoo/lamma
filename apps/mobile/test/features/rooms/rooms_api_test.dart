import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/rooms/data/rooms_api.dart';

import 'rooms_models_test.dart' show lobbyJson, user;

/// Answers each request with the body registered for `METHOD path`, recording the requests.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.bodies);

  final Map<String, (int, Object?)> bodies;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final (status, body) = bodies['${options.method} ${options.path}'] ?? (204, null);
    return ResponseBody.fromString(
      body == null ? '' : jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _Adapter adapter;
  late RoomsApi api;

  setUp(() {
    adapter = _Adapter({
      'POST /rooms': (201, {'id': 'room-1', 'code': 'K7P2Q9'}),
      'POST /rooms/join': (200, lobbyJson()),
      'GET /rooms/room%201': (200, lobbyJson()),
      'GET /invites': (
        200,
        [
          {
            'roomId': 'room-1',
            'from': user('u-host', 'Mahmoud'),
            'createdAt': '2026-12-18T12:00:00Z',
          },
        ],
      ),
    });
    api = RoomsApi(ApiClient(Dio()..httpClientAdapter = adapter));
  });

  test('create, join by code, read a lobby and list invitations', () async {
    expect((await api.create()).code, 'K7P2Q9');
    expect((await api.joinByCode('K7P2Q9')).id, 'room-1');
    expect(adapter.requests.last.data, {'code': 'K7P2Q9'});
    expect((await api.get('room 1')).hostId, 'u-host');
    expect((await api.invites()).single.from.displayName, 'Mahmoud');
  });

  test('errors carry the server code', () async {
    adapter.bodies['POST /rooms'] = (
      409,
      {
        'error': {'code': 'ALREADY_IN_ROOM', 'message': 'Already seated'},
      },
    );
    await expectLater(
      api.create(),
      throwsA(isA<AppFailure>().having((f) => f.code, 'code', AppErrorCode.alreadyInRoom)),
    );
  });
}

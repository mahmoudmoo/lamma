import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/match/data/match_api.dart';

/// Answers `GET /matches/<id>` with [status] and [body], recording the paths asked for.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.status, this.body);

  final int status;
  final Object? body;
  final paths = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    paths.add('${options.method} ${options.path}');
    return ResponseBody.fromString(
      jsonEncode(body),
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
  Map<String, Object?> seat(int seat, {String? name, String? bot}) => {
    'seat': seat,
    'user':
        name == null
            ? null
            : {
              'id': 'u-$seat',
              'username': name.toLowerCase(),
              'displayName': name,
              'avatarUrl': null,
            },
    'botLevel': bot,
  };

  test('reads who sits where, in seat order', () async {
    final adapter = _Adapter(200, {
      'id': 'm 1',
      'startedAt': '2026-12-18T12:00:00Z',
      'endedAt': null,
      'players': [
        seat(2, bot: 'NORMAL'),
        seat(0, name: 'Nour'),
        seat(3, bot: 'EASY'),
        seat(1, name: 'Sara'),
      ],
      'standings': null,
      'mySeat': 0,
      'rounds': <Object?>[],
    });
    final api = MatchApi(ApiClient(Dio()..httpClientAdapter = adapter));
    final players = await api.players('m 1');
    expect(adapter.paths, ['GET /matches/m%201']);
    expect(players.map((p) => p.seat), [0, 1, 2, 3]);
    expect(players[1].displayName, 'Sara');
    expect(players[3].botLevel, 'EASY');
  });

  test('a match the player is not in is not found', () async {
    final adapter = _Adapter(404, {
      'error': {'code': 'NOT_FOUND', 'message': 'Match not found', 'requestId': 'r'},
    });
    final api = MatchApi(ApiClient(Dio()..httpClientAdapter = adapter));
    await expectLater(
      api.players('m'),
      throwsA(isA<AppFailure>().having((f) => f.code, 'code', AppErrorCode.notFound)),
    );
  });
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/history/data/history_api.dart';
import 'package:lamma/features/history/domain/history_models.dart';
import 'package:lamma/features/match/domain/deal_check.dart';
import 'package:lamma/features/match/domain/playing_card.dart';

/// Answers every request with [status] and [body], recording what was asked for.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.status, this.body);

  final int status;
  final Object? body;
  final asked = <Uri>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    asked.add(options.uri);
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

final List<Map<String, Object?>> players = [
  seat(2, bot: 'NORMAL'),
  seat(0, name: 'Nour'),
  seat(3),
  seat(1, name: 'Sara'),
];

final List<Map<String, Object?>> standings = [
  {'seat': 1, 'total': 90, 'place': 1},
  {'seat': 0, 'total': 40, 'place': 2},
  {'seat': 2, 'total': 40, 'place': 2},
  {'seat': 3, 'total': -5, 'place': 4},
];

const salt = '000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f';
const commitment = 'ae0500e5b5ab9dca0c49a0d5c15ab8102475090856a95317fed57a87f5ff94c7';

void main() {
  HistoryApi apiWith(_Adapter adapter) => HistoryApi(ApiClient(Dio()..httpClientAdapter = adapter));

  test('a history page: rows in seat order, places, and where the next page starts', () async {
    final adapter = _Adapter(200, {
      'items': [
        {
          'id': 'm-1',
          'startedAt': '2026-12-18T19:00:00Z',
          'endedAt': '2026-12-18T20:00:00Z',
          'players': players,
          'standings': standings,
          'mySeat': 0,
          'myPlace': 2,
        },
      ],
      'nextCursor': 'next-1',
    });
    final api = apiWith(adapter);
    final page = await api.page(cursor: 'c 1');
    expect(adapter.asked.single.path, '/matches');
    expect(adapter.asked.single.queryParameters, {'mine': '1', 'limit': '20', 'cursor': 'c 1'});
    expect(page.nextCursor, 'next-1');
    final match = page.items.single;
    expect(match.players.map((p) => p.seat), [0, 1, 2, 3]);
    expect(match.players[2].isBot, isTrue);
    expect(match.players[3].userId, isNull);
    expect(match.endedAt, DateTime.utc(2026, 12, 18, 20));
    expect(match.myPlace, 2);
    expect(match.totalOf(0), 40);

    await api.page();
    expect(adapter.asked.last.queryParameters, {'mine': '1', 'limit': '20'});
  });

  test('a match round by round, with its room and each deal to check', () async {
    final adapter = _Adapter(200, {
      'id': 'm 1',
      'roomId': 'room-9',
      'startedAt': '2026-12-18T19:00:00Z',
      'endedAt': '2026-12-18T20:00:00Z',
      'players': players,
      'standings': standings,
      'mySeat': 0,
      'rounds': [
        {
          'number': 2,
          'dealer': 1,
          'commitment': 'abc',
          'deckOrder': null,
          'salt': null,
          'call': null,
          'estimates': null,
          'tricks': null,
          'scores': null,
        },
        {
          'number': 1,
          'dealer': 0,
          'commitment': commitment,
          'deckOrder': [for (var i = 0; i < 52; i++) i],
          'salt': salt,
          'call': {
            'caller': 1,
            'contract': {'tricks': 5, 'trump': 'hearts'},
          },
          'estimates': [3, 5, null, 4],
          'tricks': [3, 5, 1, 4],
          'scores': [13, 25, -1, 14],
        },
      ],
    });
    final detail = await apiWith(adapter).match('m 1');
    expect(adapter.asked.single.path, '/matches/m%201');
    expect(detail.roomId, 'room-9');
    expect(detail.standings!.first.seat, 1);
    expect(detail.rounds.map((r) => r.number), [1, 2]);
    final first = detail.rounds.first as HistoryRound;
    expect(first.caller, 1);
    expect(first.contract!.trump, Trump.hearts);
    expect(first.estimates, [3, 5, null, 4]);
    expect(first.scores, [13, 25, -1, 14]);
    expect(verifyDeal(first.reveal!), isTrue);
    expect(detail.rounds.last.reveal, isNull);
    expect((detail.rounds.last as HistoryRound).contract, isNull);
  });

  test('a match that is still played has no end and no standings', () async {
    final adapter = _Adapter(200, {
      'id': 'm',
      'roomId': 'r',
      'startedAt': '2026-12-18T19:00:00Z',
      'endedAt': null,
      'players': players,
      'standings': null,
      'mySeat': 3,
      'rounds': <Object?>[],
    });
    final detail = await apiWith(adapter).match('m');
    expect(detail.endedAt, isNull);
    expect(detail.standings, isNull);
    expect(detail.mySeat, 3);
  });

  test('a match the player is not in is not found', () async {
    final adapter = _Adapter(404, {
      'error': {'code': 'NOT_FOUND', 'message': 'Match not found', 'requestId': 'r'},
    });
    await expectLater(
      apiWith(adapter).match('m'),
      throwsA(isA<AppFailure>().having((f) => f.code, 'code', AppErrorCode.notFound)),
    );
  });
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/features/rooms/data/rooms_api.dart';
import 'package:lamma/features/rooms/data/rooms_events.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';
import 'package:lamma/features/rules/data/rules_api.dart';
import 'package:lamma/features/rules/domain/room_rules.dart';

/// Records every request; answers a room or a rule set.
class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final body =
        options.path == '/rooms'
            ? {'id': 'room-1', 'code': 'K7P2Q9'}
            : {
              'ruleConfig': {'targetScore': 41},
              'custom': true,
            };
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

void main() {
  test('every build tells the API it has both games', () async {
    expect(declaredGames, [GameType.estimation, GameType.tarneeb]);
    Object? sent;
    final container = ProviderContainer(
      overrides: [
        authInterceptorsProvider.overrideWithValue([
          InterceptorsWrapper(
            onRequest: (options, handler) {
              sent = options.headers[supportedGamesHeader];
              handler.resolve(
                Response(requestOptions: options, data: {'id': 'room-1', 'code': 'K7P2Q9'}),
              );
            },
          ),
        ]),
      ],
    );
    addTearDown(container.dispose);
    await RoomsApi(container.read(apiClientProvider)).create();
    expect(sent, 'ESTIMATION,TARNEEB');
  });

  test('a game is read from the wire; none means Estimation, an unknown one is refused', () {
    expect(GameType.parse(null), GameType.estimation);
    expect(GameType.parse('TARNEEB'), GameType.tarneeb);
    expect(() => GameType.parse('TRIX'), throwsFormatException);
  });

  test('the client names its games only when it has more than Estimation', () async {
    final silent = _Adapter();
    await RoomsApi(ApiClient.create(baseUrl: 'http://api.test', adapter: silent)).create();
    expect(silent.requests.single.headers, isNot(contains(supportedGamesHeader)));
    expect(silent.requests.single.data, isNull);

    final declaring = _Adapter();
    final client = ApiClient.create(
      baseUrl: 'http://api.test',
      adapter: declaring,
      games: GameType.values,
    );
    await RoomsApi(client).create(GameType.tarneeb);
    expect(declaring.requests.single.headers[supportedGamesHeader], 'ESTIMATION,TARNEEB');
    expect(declaring.requests.single.data, {'gameType': 'TARNEEB'});
  });

  test('default rules are read, saved and reset per game', () async {
    final adapter = _Adapter();
    final api = RulesApi(ApiClient.create(baseUrl: 'http://api.test', adapter: adapter));

    final mine = await api.myDefault(GameType.tarneeb);
    expect(mine.rules, const TarneebRules(targetScore: 41));
    expect(adapter.requests.last.queryParameters, {'gameType': 'TARNEEB'});
    await api.saveDefault(const TarneebRules(targetScore: 41));
    expect((adapter.requests.last.data as Map)['gameType'], 'TARNEEB');
    await api.resetDefault(GameType.tarneeb);
    expect(adapter.requests.last.path, '/me/default-rules?gameType=TARNEEB');

    // Estimation is asked for as before: no game anywhere.
    await api.myDefault();
    expect(adapter.requests.last.queryParameters, isEmpty);
    await api.saveDefault(RoomRules.standard);
    expect(adapter.requests.last.data, isNot(contains('gameType')));
    await api.resetDefault();
    expect(adapter.requests.last.path, '/me/default-rules');
  });

  test('Tarneeb rules go out whole, fixed rules included, and come back the same', () {
    const rules = TarneebRules(
      targetScore: 61,
      minBid: 5,
      turnSeconds: 60,
      kabootMade: 30,
      kabootMissed: 0,
    );
    expect(rules.toJson(), {
      'targetScore': 61,
      'minBid': 5,
      'turnSeconds': 60,
      'allPass': 'redeal',
      'sansAllowed': false,
      'firstLead': 'anyCard',
      'scoring': {'kabootMade': 30, 'kabootMissed': 0},
    });
    expect(TarneebRules.fromJson(rules.toJson()), rules);
    expect(TarneebRules.fromJson(rules.toJson()).hashCode, rules.hashCode);
    expect(TarneebRules.fromJson(null), TarneebRules.standard);
    expect(rules.isStandard, isFalse);
    expect(rules.copyWith(), rules);
  });

  test('a lobby and an invitation carry their game', () {
    final lobby = LobbyState.fromJson({
      'id': 'room-1',
      'code': 'K7P2Q9',
      'status': 'LOBBY',
      'hostId': 'u-1',
      'gameType': 'TARNEEB',
      'rules': const <String, Object?>{},
      'seats': [
        for (var i = 0; i < seatCount; i++) {'seat': i, 'kind': 'EMPTY'},
      ],
    });
    expect(lobby.gameType, GameType.tarneeb);
    expect(lobby.rules, TarneebRules.standard);
    final invite = RoomInvite.fromJson(const {
      'roomId': 'room-1',
      'gameType': 'TARNEEB',
      'from': {'id': 'u-2', 'username': 'sara', 'displayName': 'Sara', 'avatarUrl': null},
      'createdAt': '2026-12-29T10:00:00Z',
    });
    expect(invite.gameType, GameType.tarneeb);
    expect(RoomsEvents.setRules.encode(TarneebRules.standard), {
      'ruleConfig': TarneebRules.standard.toJson(),
    });
  });
}

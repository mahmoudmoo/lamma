import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/core/realtime/realtime_client.dart';
import 'package:lamma/features/auth/application/realtime_link.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/match/application/match_connection.dart';
import 'package:lamma/features/match/application/match_start.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/playing_card.dart';

import '../../helpers/fake_backend.dart';
import 'match_fixtures.dart';

void main() {
  // The controller asks the binding whether the app is on the screen.
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  late FakeBackend backend;
  late ProviderContainer container;

  setUp(() {
    backend =
        FakeBackend()..seed(
          email: 'nour@lamma.example',
          password: 'pw',
          username: 'nour',
          displayName: 'Nour',
        );
    container = ProviderContainer(overrides: backend.overrides(MemorySecureStore()));
    addTearDown(container.dispose);
  });

  /// Signs in (which opens the `/match` socket) and opens the match's table.
  Future<TableController> open([Map<String, Object?>? first]) async {
    backend.match.open(matchId, samplePlayers(), first ?? viewJson());
    await container
        .read(sessionControllerProvider.notifier)
        .signIn(email: 'nour@lamma.example', password: 'pw');
    container.read(realtimeLinkProvider);
    await pumpEventQueue();
    expect(container.read(matchRealtimeClientProvider).status, RealtimeStatus.connected);
    container.listen(tableControllerProvider(matchId), (_, _) {});
    await container.read(tableControllerProvider(matchId).future);
    return container.read(tableControllerProvider(matchId).notifier);
  }

  TableState table() => container.read(tableControllerProvider(matchId)).requireValue;

  final callView = viewJson(legal: [pass(), dashCall(), ...callsAbove(4, 'hearts')]);

  test('joins the match and shows its first view and players', () async {
    await open(callView);
    expect(backend.match.joins, [matchId]);
    expect(table().view.version, 1);
    expect(table().view.myTurn, isTrue);
    expect(table().players.map((p) => p.seat), [0, 1, 2, 3]);
    expect(table().playerAt(1).isBot, isTrue);
    expect(table().pending, isNull);
    expect(table().refusals, 0);
  });

  test('a match the player has no seat at fails to load', () async {
    backend.match.refuseJoin = 'NOT_IN_MATCH';
    await expectLater(
      open(),
      throwsA(isA<AppFailure>().having((f) => f.code, 'code', AppErrorCode.notInMatch)),
    );
  });

  test('takes newer views and drops older ones', () async {
    await open(viewJson(version: 5));
    backend.match.sendView(viewJson(version: 4, roundNumber: 9));
    await pumpEventQueue();
    expect(table().view.version, 5);
    backend.match.sendView(viewJson(version: 7, roundNumber: 4));
    await pumpEventQueue();
    expect((table().view.version, table().view.roundNumber), (7, 4));
    // Another match's view is not this table's.
    backend.match.sendView({...viewJson(version: 9), 'matchId': 'other'});
    await pumpEventQueue();
    expect(table().view.version, 7);
  });

  test('a view is live only when the player was there to see it happen', () async {
    await open(viewJson(version: 5));
    expect(table().live, isFalse, reason: 'opening a running match');
    Future<bool> next(int version) async {
      backend.match.sendView(viewJson(version: version));
      await pumpEventQueue();
      expect(table().view.version, version);
      return table().live;
    }

    expect(await next(6), isTrue);
    binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    expect(await next(7), isFalse, reason: 'a hidden app');
    binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(table().live, isFalse, reason: 'back, and nothing new happened');
    expect(await next(8), isTrue);
  });

  test('what happened while the connection was down is not live', () async {
    await open(viewJson(version: 5));
    backend.match.socket!.serverDisconnect();
    backend.match.views[matchId] = viewJson(version: 6);
    await container.read(matchRealtimeClientProvider).whenConnected();
    await pumpEventQueue();
    expect((table().view.version, table().live), (6, false));
    backend.match.sendView(viewJson(version: 7));
    await pumpEventQueue();
    expect((table().view.version, table().live), (7, true));
  });

  test('a match that has just started opens live, once', () async {
    container.read(matchStartProvider).starting = matchId;
    await open();
    expect(table().live, isTrue);
    container.invalidate(tableControllerProvider(matchId));
    await container.read(tableControllerProvider(matchId).future);
    expect(table().live, isFalse);
  });

  test('sends a legal move once and shows it as chosen until the next view', () async {
    final controller = await open(callView);
    controller.act(const CallAction(5, Trump.spades));
    expect(backend.match.moves, [
      {'matchId': matchId, 'action': call(5, 'spades'), 'clientSeq': 1},
    ]);
    expect(table().pending, const CallAction(5, Trump.spades));

    // A second move waits for the first one's answer.
    controller.act(const PassAction());
    expect(backend.match.moves, hasLength(1));

    backend.match.sendView(viewJson(version: 2, turn: 1));
    await pumpEventQueue();
    expect(table().pending, isNull);
    expect(table().view.myTurn, isFalse);

    // Not this seat's turn any more: nothing goes out.
    controller.act(const PassAction());
    expect(backend.match.moves, hasLength(1));
  });

  test('a move that is not legal is never sent', () async {
    (await open(callView))
      ..act(const CallAction(4, Trump.hearts))
      ..act(const EstimateAction(2))
      ..act(const PlayCardAction(PlayingCard(0)));
    expect(backend.match.moves, isEmpty);
    expect(table().pending, isNull);
  });

  test('a refused move frees the table and counts the refusal', () async {
    final controller = await open(callView);
    controller.act(const PassAction());
    backend.match.refuse(99);
    await pumpEventQueue();
    expect(table().pending, const PassAction());
    backend.match.refuse(1);
    await pumpEventQueue();
    expect(table().pending, isNull);
    expect(table().refusals, 1);

    controller.act(const DashCallAction());
    expect(backend.match.moves.last['clientSeq'], 2);
  });

  test('a move with no answer frees the table after a while', () {
    fakeAsync((async) {
      TableController? controller;
      open(callView).then((c) => controller = c);
      async.elapse(const Duration(milliseconds: 500));
      controller!.act(const PassAction());
      async.elapse(TableController.answerTimeout - const Duration(seconds: 1));
      expect(table().pending, const PassAction());
      async.elapse(const Duration(seconds: 2));
      expect(table().pending, isNull);
      expect(table().refusals, 1);
    });
  });

  test('marks a seat "auto" while its bot plays for an away player', () async {
    await open();
    Future<void> event(Map<String, Object?> e) async {
      backend.match.sendEvent(matchId, 3, e);
      await pumpEventQueue();
    }

    await event({'type': 'AUTO_PLAYED', 'seat': 2, 'reason': 'AWAY'});
    await event({'type': 'CARD_PLAYED', 'seat': 2, 'card': 4});
    expect(table().autoSeats, {2});

    // A timeout is not "away": the badge does not show for it.
    await event({'type': 'AUTO_PLAYED', 'seat': 3, 'reason': 'TIMEOUT'});
    await event({'type': 'CARD_PLAYED', 'seat': 3, 'card': 5});
    expect(table().autoSeats, {2});

    // Events without a seat, or that are not moves, change nothing.
    await event({'type': 'TRICK_WON', 'seat': 3, 'trick': 1, 'plays': <Object?>[]});
    await event({
      'type': 'ROUND_ENDED',
      'tricksWon': <Object?>[0, 0, 0, 0],
    });
    expect(table().autoSeats, {2});

    // The player is back and moves by themself.
    await event({'type': 'PASSED', 'seat': 2});
    expect(table().autoSeats, isEmpty);
  });

  test('joins again after a reconnect', () async {
    await open();
    container.listen(matchConnectionProvider, (_, _) {});
    await pumpEventQueue();
    backend.sockets.lastMatch.serverDisconnect();
    await pumpEventQueue();
    expect(container.read(matchConnectionProvider).valueOrNull, RealtimeStatus.reconnecting);
    backend.match.views[matchId] = viewJson(version: 8);
    await Future<void>.delayed(const Duration(seconds: 2));
    await pumpEventQueue();
    expect(backend.match.joins, [matchId, matchId]);
    expect(table().view.version, 8);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/features/home/presentation/home_screen.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/presentation/live/motion/live_trick.dart';
import 'package:lamma/features/match/presentation/live/motion/match_end.dart';
import 'package:lamma/features/match/presentation/live/motion/paper_fall.dart';
import 'package:lamma/features/match/presentation/live/motion/table_motion.dart';
import 'package:lamma/features/match/presentation/results_view.dart';
import 'package:lamma/features/match/presentation/table_screen.dart';

import '../../helpers/fonts.dart';
import 'live_table.dart';
import 'match_fixtures.dart';
import 'motion_round.dart';

/// LAM-85: whoever is at the table sees the last trick of a match before its results.
void main() {
  setUpAll(loadAppFonts);

  const frame = Duration(milliseconds: 16);
  final trick = find.byKey(const Key('trick-area'));
  final results = find.byType(ResultsView);
  final paper = find.byType(PaperFall);
  Finder onTable(int card) => find.byKey(ValueKey('trick-card-$card'));

  /// By seat; hearts are trumps. Seat 3's heart cuts the clubs led by seat 1.
  final cutByOther = [card(4, 'c'), card(9, 'c'), card(13, 'c'), card(2, 'h')];

  /// The same, but the player's own heart is the last card and takes it.
  final cutByMe = [card(3, 'h'), card(9, 'c'), card(13, 'c'), card(5, 'c')];

  /// A table at the last trick of the round, with one card still to come.
  Future<(LiveTable, MotionRound)> open(
    WidgetTester tester,
    GameType game, {
    List<int>? cards,
    int lead = 0,
    Locale locale = const Locale('en'),
    Size size = const Size(360, 800),
  }) async {
    final round =
        MotionRound(game, trump: Trump.hearts)
          ..lastCards(cards ?? cutByOther)
          ..turn = lead;
    for (var i = 0; i < 3; i++) {
      round.play();
    }
    return (await LiveTable.open(tester, round.view, locale: locale, size: size), round);
  }

  /// The server's answer to the last card: the match is over, and the player won it.
  Map<String, Object?> end(MotionRound round) {
    round.play();
    // `endMatch` counts the move.
    round.version--;
    return round.game == GameType.tarneeb
        ? round.endMatch(totals: const [9, 0], lastRound: const [9, 0])
        : round.endMatch(totals: const [25, 3, -4, 11], lastRound: const [25, 3, -4, 11]);
  }

  double titleScale(WidgetTester tester) {
    final box = tester.renderObject<RenderBox>(find.byKey(const Key('results-title')));
    final left = box.localToGlobal(Offset.zero);
    return (box.localToGlobal(Offset(box.size.width, 0)) - left).distance / box.size.width;
  }

  void expectResultsAtRest(WidgetTester tester, String when) {
    expect(tester.takeException(), isNull, reason: when);
    expect(results, findsOneWidget, reason: when);
    expect(trick, findsNothing, reason: when);
    expect(titleScale(tester), 1, reason: when);
  }

  void hideAndShow(WidgetTester tester) =>
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);

  for (final game in [GameType.estimation, GameType.tarneeb]) {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      for (final size in const [Size(360, 800), Size(2000, 1000)]) {
        for (final mine in [true, false]) {
          final who = mine ? 'the player' : 'another seat';
          testWidgets('${game.name} ${locale.languageCode} ${size.width.toInt()} px: $who cuts the '
              'last trick, then the results open and are celebrated', (tester) async {
            final cards = mine ? cutByMe : cutByOther;
            final (table, round) = await open(
              tester,
              game,
              cards: cards,
              lead: mine ? 1 : 0,
              locale: locale,
              size: size,
            );
            final before = table.score(0);
            final winner = mine ? 0 : 3;
            await table.send(end(round));

            // The card is on its way, and it flashes.
            expect(results, findsNothing);
            expect(tester.trickCards..sort(), [...cards]..sort());
            expect(tester.moving(onTable(cards[winner])).pose.isRest, isFalse);
            final motion = tester.widget<TableMotionScope>(find.byType(TableMotionScope)).motion;
            expect(motion.flash.value, lessThan(1));

            var gathered = false;
            var marked = false;
            var t = Duration.zero;
            for (; t + frame < LiveTrick.last; t += frame) {
              await tester.pump(frame);
              expect(results, findsNothing, reason: 'at $t');
              tester.expectTrue(round, 'at $t');
              table.expectSeatsClear('at $t');
              // The results count the last round in; the table does not run ahead of them.
              expect(table.score(0), before, reason: 'at $t');
              gathered |= tester.trickCards.isEmpty;
              marked |= find.byKey(ValueKey('trick-won-$winner')).evaluate().isNotEmpty;
            }
            expect(gathered, isTrue);
            expect(marked, isTrue);
            expect(before, '0', reason: 'without the last round');

            await tester.pump(frame);
            expect(results, findsOneWidget);
            expect(trick, findsNothing);
            expect(titleScale(tester), lessThan(0.5), reason: 'the celebration starts now');
            expect(paper, findsOneWidget);
            await tester.pump(MatchEndTimes.total(won: true) + frame * 2);
            expectResultsAtRest(tester, 'after the celebration');
            expect(tester.binding.transientCallbackCount, 0, reason: 'nothing ticks any more');
          });
        }
      }

      testWidgets('${game.name} ${locale.languageCode}: reduced motion shows the trick still, then '
          'the results', (tester) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
          disableAnimations: true,
        );
        addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
        final (table, round) = await open(tester, game, locale: locale);
        await table.send(end(round));
        for (var t = Duration.zero; t + frame < LiveTrick.last; t += frame) {
          expect(results, findsNothing, reason: 'at $t');
          expect(tester.trickCards..sort(), [...cutByOther]..sort(), reason: 'at $t');
          expect([for (final card in tester.allMoving) card.pose.isRest], everyElement(isTrue));
          await tester.pump(frame);
        }
        await tester.pump(frame);
        expectResultsAtRest(tester, 'after the wait');
        await tester.pumpAndSettle();
      });

      testWidgets('${game.name} ${locale.languageCode}: straight to the results when the end was '
          'not seen live', (tester) async {
        final (table, round) = await open(tester, game, locale: locale);
        final server = table.backend.match;
        // It ended while the connection was down.
        server.socket!.serverDisconnect();
        await tester.pump(frame);
        server.views[matchId] = end(round);
        await tester.pump(const Duration(seconds: 2));
        await tester.pump();
        await tester.pump();
        await tester.pump(frame);
        expectResultsAtRest(tester, 'reconnected');
        expect(paper, findsNothing);

        await tester.pumpAndSettle();
        table.container.read(routerProvider).go(AppRoutes.home);
        await tester.pumpAndSettle();
        table.container.read(routerProvider).go(AppRoutes.match(matchId));
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expectResultsAtRest(tester, 'opened later');
        expect(paper, findsNothing);
        await tester.pumpAndSettle();
      });

      testWidgets('${game.name} ${locale.languageCode}: straight to the results after several '
          'moves at once', (tester) async {
        final (table, round) = await open(tester, game, locale: locale);
        round.version++;
        await table.send(end(round));
        expectResultsAtRest(tester, 'moves were missed');
        expect(paper, findsNothing);
        await tester.pumpAndSettle();
      });

      testWidgets('${game.name} ${locale.languageCode}: straight to the results of a match that '
          'ended in a hidden app', (tester) async {
        final (table, round) = await open(tester, game, locale: locale);
        tester.binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        await table.send(end(round));
        tester.binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        await tester.pump(frame);
        expectResultsAtRest(tester, 'back in the app');
        expect(paper, findsNothing);
      });

      testWidgets('${game.name} ${locale.languageCode}: straight to the results of a match that '
          'ended without a last trick', (tester) async {
        final (table, round) = await open(tester, game, locale: locale);
        await table.send(
          round.endMatch(
            totals: game == GameType.tarneeb ? const [33, 18] : const [49, 24, 10, -9],
            lastRound: game == GameType.tarneeb ? const [9, 0] : const [25, 3, -4, 11],
          ),
        );
        expect(results, findsOneWidget);
        expect(trick, findsNothing);
        await tester.pumpAndSettle();
      });
    }

    group('${game.name}, during the wait:', () {
      const moments = [
        Duration(milliseconds: 100),
        Duration(seconds: 1),
        Duration(seconds: 1, milliseconds: 500),
      ];

      for (final after in moments) {
        testWidgets('hiding the app after ${after.inMilliseconds} ms opens the results, at rest', (
          tester,
        ) async {
          final (table, round) = await open(tester, game);
          await table.send(end(round));
          await tester.pump(after);
          expect(results, findsNothing);
          hideAndShow(tester);
          await tester.pump();
          expectResultsAtRest(tester, 'back in the app');
          expect(paper, findsNothing);
          await tester.pump(LiveTrick.last);
          expectResultsAtRest(tester, 'later');
        });

        testWidgets('the screen can go away after ${after.inMilliseconds} ms', (tester) async {
          final (table, round) = await open(tester, game);
          await table.send(end(round));
          await tester.pump(after);
          table.container.read(routerProvider).go(AppRoutes.home);
          await tester.pumpAndSettle();
          await tester.pump(LiveTrick.last);
          expect(tester.takeException(), isNull);
          expect(find.byType(HomeScreen), findsOneWidget);
          expect(tester.binding.transientCallbackCount, 0);
        });
      }

      testWidgets('a view that is only caught up with opens the results', (tester) async {
        final (table, round) = await open(tester, game);
        final last = end(round);
        await table.send(last);
        await tester.pump(const Duration(milliseconds: 200));
        table.backend.match.socket!.serverDisconnect();
        await table.send(last);
        expectResultsAtRest(tester, 'caught up');
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
      });

      testWidgets('the same view again changes nothing', (tester) async {
        final (table, round) = await open(tester, game);
        final last = end(round);
        await table.send(last);
        await tester.pump(const Duration(seconds: 1));
        await table.send(last);
        await tester.pump(const Duration(milliseconds: 700));
        expect(results, findsNothing);
        await tester.pump(const Duration(milliseconds: 100));
        expect(results, findsOneWidget);
        expect(paper, findsOneWidget);
        await tester.pumpAndSettle();
      });

      testWidgets('no move can be played', (tester) async {
        final (table, round) = await open(tester, game, cards: cutByMe, lead: 1);
        // The first tap picks the card, the second plays it.
        for (var i = 0; i < 2; i++) {
          await tester.tap(find.byKey(ValueKey('hand-card-${cutByMe.first}')));
          await tester.pump();
        }
        expect(table.backend.match.moves, hasLength(1));
        await table.send(end(round));
        expect(tester.handCards, isEmpty);
        await tester.tap(onTable(cutByMe.first), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 400));
        expect(table.backend.match.moves, hasLength(1));
        await tester.pumpAndSettle();
      });

      for (final back in [true, false]) {
        testWidgets('${back ? 'Back' : 'the button'} leaves at once, with nothing to give up', (
          tester,
        ) async {
          final (table, round) = await open(tester, game);
          await table.send(end(round));
          await tester.pump(const Duration(milliseconds: 500));
          if (back) {
            await tester.binding.handlePopRoute();
          } else {
            await tester.tap(find.byKey(const Key('table-leave')));
          }
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('table-leave-confirm')), findsNothing);
          expect(find.byType(HomeScreen), findsOneWidget);
          await tester.pump(LiveTrick.last);
          expect(tester.takeException(), isNull);
          expect(find.byType(HomeScreen), findsOneWidget);
        });
      }

      testWidgets('a rematch asked for meanwhile waits on the results', (tester) async {
        final (table, round) = await open(tester, game);
        final host = table.people[1];
        table.backend.rooms.rooms[table.roomId]!.hostId = host.id;
        table.backend.rooms.finishMatch(table.roomId);
        await table.send(end(round));
        await tester.pump(const Duration(milliseconds: 300));
        table.backend.rooms.rematchAs(host);
        await tester.pump(LiveTrick.last);
        await tester.pump();
        expect(results, findsOneWidget);
        expect(find.byKey(const Key('results-rematch-wait')), findsOneWidget);
        await tester.pump(MatchEndTimes.total(won: true));
      });

      testWidgets('the next match opens when it starts meanwhile', (tester) async {
        final (table, round) = await open(tester, game);
        table.backend.rooms.finishMatch(table.roomId);
        await table.send(end(round));
        await tester.pump(const Duration(milliseconds: 300));
        table.backend.rooms.socket!.serverSends('match:starting', {
          'roomId': table.roomId,
          'matchId': 'match-next',
        });
        await tester.pumpAndSettle();
        expect(tester.widget<TableScreen>(find.byType(TableScreen)).matchId, 'match-next');
        await tester.pump(LiveTrick.last);
        expect(tester.takeException(), isNull);
        expect(results, findsNothing);
      });
    });
  }

  test('the last trick is seen going to its winner, in under two seconds', () {
    expect(LiveTrick.last, greaterThan(LiveTrick.hold + LiveTrick.gather));
    expect(
      LiveTrick.last,
      allOf(
        greaterThanOrEqualTo(const Duration(milliseconds: 1500)),
        lessThanOrEqualTo(const Duration(seconds: 2)),
      ),
    );
  });
}

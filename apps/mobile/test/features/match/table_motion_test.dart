import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/features/looks/presentation/look_paint.dart';
import 'package:lamma/features/match/application/match_start.dart';
import 'package:lamma/features/match/presentation/live/motion/dealt_backs.dart';
import 'package:lamma/features/match/presentation/live/motion/fan_hand.dart';
import 'package:lamma/features/match/presentation/live/motion/live_trick.dart';
import 'package:lamma/features/match/presentation/live/motion/moving_card.dart';
import 'package:lamma/features/match/presentation/live/motion/table_motion.dart';
import 'package:lamma/features/match/presentation/live/motion/trick_won_mark.dart';
import 'package:lamma/features/match/presentation/table_parts.dart';

import '../../helpers/fonts.dart';
import 'live_table.dart';
import 'match_fixtures.dart';
import 'motion_round.dart';

/// LAM-82: the movements of the new look's table. Whatever happens to a movement, the screen must
/// show the server's cards: `expectTrue` holds in every frame, `expectAtRest` once it is over.
void main() {
  setUpAll(loadAppFonts);

  const frame = Duration(milliseconds: 16);
  Finder inHand(int card) => find.byKey(ValueKey('hand-card-$card'));
  Finder onTable(int card) => find.byKey(ValueKey('trick-card-$card'));
  Finder picture(int seat) =>
      find.ancestor(of: find.byKey(ValueKey('seat-score-$seat')), matching: find.byType(Stack));

  /// The strip of a hand card its right neighbour leaves free, where it is on the screen now.
  Offset freeEdge(WidgetTester tester, int card) =>
      tester.getTopLeft(inHand(card)) + const Offset(12, 38);
  Offset seatCentre(WidgetTester tester, int seat) => tester.getCenter(picture(seat).first);

  void reduceMotion(WidgetTester tester) {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }

  void lifecycle(WidgetTester tester, List<AppLifecycleState> states) =>
      states.forEach(tester.binding.handleAppLifecycleStateChanged);
  const hide = [AppLifecycleState.inactive, AppLifecycleState.hidden];
  const show = [AppLifecycleState.inactive, AppLifecycleState.resumed];

  for (final game in [GameType.estimation, GameType.tarneeb]) {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      for (final size in const [Size(360, 800), Size(2000, 1000)]) {
        group('${game.name} ${locale.languageCode} ${size.width.toInt()} px:', () {
          testWidgets('a deal flies in from the middle, then turns over', (tester) async {
            final round = MotionRound(game);
            final table = await openRound(tester, round, locale: locale, size: size);
            round.dealAgain();
            await table.send(round.view);

            // Every card is already in its place; only its picture is a back in the middle.
            tester.expectTrue(round, 'first frame');
            expect(find.byKey(const Key('hand-card-back')), findsNWidgets(13));
            final first = inHand(tester.handCards.first);
            final last = inHand(tester.handCards.last);
            expect(tester.drawnAt(first).dy, lessThan(tester.getCenter(first).dy - 100));
            expect((tester.drawnAt(first) - tester.drawnAt(last)).distance, lessThan(1));

            await tester.pump(DealTimes.flight);
            expect((tester.drawnAt(first) - tester.getCenter(first)).distance, lessThan(1));
            expect(tester.drawnAt(last).dy, lessThan(tester.getCenter(last).dy - 100));
            table.expectSeatsClear('mid deal');

            var turned = 0;
            for (var t = DealTimes.flight; t < DealTimes.total; t += frame) {
              await tester.pump(frame);
              tester.expectTrue(round, 'dealing at $t');
              final backs = find.byKey(const Key('hand-card-back')).evaluate().length;
              expect(13 - backs, greaterThanOrEqualTo(turned));
              turned = 13 - backs;
            }
            await tester.pump(frame);
            tester.expectAtRest(round, 'dealt');
          });

          testWidgets('a card flies from its seat, and the player’s from the hand', (tester) async {
            final round = MotionRound(game);
            final table = await openRound(tester, round, locale: locale, size: size);
            for (final seat in [1, 2, 3]) {
              final card = round.play();
              await table.send(round.view);
              tester.expectTrue(round, 'seat $seat plays');
              expect(
                (tester.drawnAt(onTable(card)) - seatCentre(tester, seat)).distance,
                lessThan(1),
                reason: 'seat $seat',
              );
              await tester.pump(LiveTrick.flight ~/ 2);
              expect(tester.moving(onTable(card)).pose.isRest, isFalse);
              await tester.pump(LiveTrick.flight ~/ 2);
              tester.expectAtRest(round, 'seat $seat played');
              expect(
                (tester.drawnAt(onTable(card)) - tester.getCenter(onTable(card))).distance,
                lessThan(0.01),
              );
            }

            final mine = round.hand[5];
            await tester.pumpAndSettle();
            final from = tester.getCenter(inHand(mine));
            final gap = [
              for (final card in tester.handCards)
                if (card != mine) (card, tester.getCenter(inHand(card))),
            ];
            round.play(5);
            await table.send(round.view);
            tester.expectTrue(round, 'I play');
            expect((tester.drawnAt(onTable(mine)) - from).distance, lessThan(1));
            // The hand has not jumped: it closes from where it was.
            for (final (card, was) in gap) {
              expect((tester.getCenter(inHand(card)) - was).distance, lessThan(1));
            }
            await tester.pump(FanHand.close);
            await tester.pump(LiveTrick.flight - FanHand.close);
            expect(tester.moving(onTable(mine)).pose.isRest, isTrue);
            expect([
              for (final (card, was) in gap) (tester.getCenter(inHand(card)) - was).distance,
            ], contains(greaterThan(10)));
            await tester.pumpAndSettle();
            tester.expectAtRest(round, 'I played');
          });

          testWidgets('a trick stays, gathers to its winner and shows +1 there', (tester) async {
            final round = MotionRound(game);
            final table = await openRound(tester, round, locale: locale, size: size);
            for (var i = 0; i < 3; i++) {
              round.play();
              await table.send(round.view);
              await tester.pump(LiveTrick.flight);
            }
            round.play();
            await table.send(round.view);
            final trick = round.done.last;
            await tester.pump(LiveTrick.hold - frame);
            for (final (_, card) in trick.plays) {
              expect(tester.moving(onTable(card)).pose.isRest, isTrue);
            }
            await tester.pump(LiveTrick.gather);
            tester.expectTrue(round, 'gathering');
            for (final (_, card) in trick.plays) {
              expect(
                (tester.drawnAt(onTable(card)) - seatCentre(tester, trick.winner)).distance,
                lessThan(60),
              );
              expect(tester.moving(onTable(card)).pose.opacity, lessThan(1));
            }
            await tester.pump(frame);
            await tester.pump(TrickWonMark.pop);
            expect(tester.trickCards, isEmpty);
            final mark = find.byKey(ValueKey('trick-won-${trick.winner}'));
            expect(mark, findsOneWidget);
            // Over the picture, not over the score.
            final score = find.byKey(ValueKey('seat-score-${trick.winner}'));
            final circle = tester.getRect(mark);
            expect(
              (circle.center - tester.getRect(score).bottomLeft).distance,
              greaterThan(circle.width / 2 - 6),
            );
            table.expectSeatsClear('+1');
            await tester.pump(TrickWonMark.stay);
            await tester.pump(TrickWonMark.fade);
            await tester.pump(frame);
            tester.expectAtRest(round, 'taken');
          });
        });
      }
    }

    group('${game.name}:', () {
      testWidgets('the next lead sends a finished trick off at once', (tester) async {
        final round = MotionRound(game);
        final table = await openRound(tester, round);
        for (var i = 0; i < 4; i++) {
          round.play();
          await table.send(round.view);
          await tester.pump(LiveTrick.flight);
        }
        final lead = round.play();
        await table.send(round.view);
        expect(tester.trickCards.length, 5);
        await tester.pump(LiveTrick.gather);
        await tester.pump(frame);
        expect(tester.trickCards, [lead]);
        await tester.pumpAndSettle();
        tester.expectAtRest(round, 'next trick');
      });

      testWidgets('a move, a skipped view, a lost connection or a hidden app at any moment of '
          'a movement ends on the right cards', (tester) async {
        final round = MotionRound(game);
        final table = await openRound(tester, round);
        final server = table.backend.match;
        // From the deal over a whole trick, cut into at every step in four ways.
        Future<void> cut(int how, String when) async {
          switch (how) {
            case 0:
              round.play();
              await table.send(round.view);
            case 1:
              round
                ..play()
                ..play();
              await table.send(round.view);
              if (round.phase.wire == 'PLAYING') tester.expectAtRest(round, '$when, skipped');
            case 2:
              server.socket!.serverDisconnect();
              await tester.pump(frame);
              round.play();
              server.views[matchId] = round.view;
              await tester.pump(const Duration(seconds: 2));
              await tester.pump();
              tester.expectAtRest(round, '$when, reconnected');
            case _:
              lifecycle(tester, hide);
              round.play();
              server.sendView(round.view);
              await tester.pump(frame);
              lifecycle(tester, show);
              await tester.pump();
              await tester.pump();
              tester.expectAtRest(round, '$when, shown again');
          }
          tester.expectTrue(round, when);
        }

        for (var how = 0; how < 4; how++) {
          for (var ms = 0; ms <= 1400; ms += 70) {
            for (final part in ['deal', 'flight', 'trick']) {
              round.dealAgain();
              await table.send(round.view);
              if (part != 'deal') {
                await tester.pump(DealTimes.total);
                round.startPlay();
                await table.send(round.view);
                for (var i = 0; i < (part == 'trick' ? 4 : 1); i++) {
                  round.play();
                  await table.send(round.view);
                }
              }
              await tester.pump(Duration(milliseconds: ms));
              final when = '$part at $ms ms, cut $how';
              tester.expectTrue(round, when);
              if (part == 'deal') {
                round.phase = MotionRound(game).phase;
              }
              await cut(how, when);
              for (var i = 0; i < 4; i++) {
                await tester.pump(const Duration(milliseconds: 90));
                tester.expectTrue(round, '$when, after');
              }
              await tester.pump(const Duration(seconds: 1));
              await tester.pump(const Duration(seconds: 1));
              await tester.pump(const Duration(seconds: 1));
              tester.expectAtRest(round, '$when, over');
            }
          }
        }
      });

      testWidgets('bots as fast as the screen never pile movements up', (tester) async {
        final round = MotionRound(game);
        final table = await openRound(tester, round);
        final random = math.Random(82);
        for (var deal = 0; deal < 6; deal++) {
          round.dealAgain();
          await table.send(round.view);
          round.startPlay();
          await table.send(round.view);
          while (round.hand.isNotEmpty || round.trick.isNotEmpty) {
            round.play(random.nextInt(round.hands[round.turn].length));
            table.backend.match.sendView(round.view);
            // Often several moves in one frame; sometimes long enough for a movement to end.
            if (random.nextInt(4) == 0) continue;
            await tester.pump(Duration(milliseconds: 1 << random.nextInt(11)));
            await tester.pump();
            if (round.hand.isNotEmpty) tester.expectTrue(round, 'deal $deal');
            // At most the trick being played and the one before it.
            expect(tester.trickCards.length, lessThanOrEqualTo(8));
          }
          await tester.pump(const Duration(seconds: 2));
          await tester.pump(const Duration(seconds: 2));
          expect(tester.trickCards, isEmpty);
          expect(tester.handCards, isEmpty);
          expect(find.byKey(const Key('round-over')), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('a tap during a deal works at once and shows the cards', (tester) async {
        final round = MotionRound(game);
        final table = await openRound(tester, round);
        round.dealAgain(turn: 0);
        await table.send(round.view);
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byKey(const Key('hand-card-back')), findsNWidgets(13));
        final passKey = Key(game == GameType.tarneeb ? 'bid-pass' : 'call-pass');
        await tester.tap(find.byKey(passKey));
        await tester.pump();
        expect(table.backend.match.moves.single['action'], pass());
        tester.expectAtRest(round, 'after the tap');
        await tester.pump(const Duration(seconds: 11));
      });

      testWidgets('a tap while cards move plays the card under the finger', (tester) async {
        final round = MotionRound(game);
        final table = await openRound(tester, round);
        for (var i = 0; i < 3; i++) {
          round.play();
          await table.send(round.view);
        }
        // The last card is still in the air when the player picks and plays.
        await tester.pump(const Duration(milliseconds: 40));
        final card = round.hand[4];
        await tester.tapAt(freeEdge(tester, card));
        await tester.pump(const Duration(milliseconds: 40));
        await tester.tapAt(freeEdge(tester, card));
        await tester.pump();
        expect(table.backend.match.moves.last['action'], play(card));

        // My card is on its way and the fan is closing, and it is my turn again.
        round.play(4);
        for (var i = 0; i < 3 && round.turn != 0; i++) {
          round.play();
        }
        round.turn = 0;
        round.trick.clear();
        await table.send(round.view);
        await tester.pump(const Duration(milliseconds: 60));
        final next = round.hand[8];
        await tester.flingFrom(freeEdge(tester, next), const Offset(0, -120), 1000);
        await tester.pump();
        expect(table.backend.match.moves.last['action'], play(next));
        await tester.pump(const Duration(seconds: 11));
      });

      testWidgets('reduced motion: the end state at once, with time to read a trick', (
        tester,
      ) async {
        reduceMotion(tester);
        final round = MotionRound(game);
        final table = await openRound(tester, round);
        round.dealAgain();
        await table.send(round.view);
        tester.expectAtRest(round, 'dealt');
        round.startPlay();
        await table.send(round.view);
        for (var i = 0; i < 4; i++) {
          round.play();
          await table.send(round.view);
          expect([for (final card in tester.allMoving) card.pose.isRest], everyElement(isTrue));
        }
        final winner = round.done.last.winner;
        await tester.pump(LiveTrick.hold - frame);
        expect(tester.trickCards.length, 4);
        expect([for (final card in tester.allMoving) card.pose.isRest], everyElement(isTrue));
        await tester.pump(frame * 2);
        await tester.pump();
        expect(tester.trickCards, isEmpty);
        final mark = find.byKey(ValueKey('trick-won-$winner'));
        expect(mark, findsOneWidget);
        expect(find.ancestor(of: mark, matching: find.byType(ScaleTransition)), findsNothing);
        await tester.pump(const Duration(seconds: 2));
        await tester.pump();
        tester.expectAtRest(round, 'taken');
      });
    });
  }

  testWidgets('the first deal is dealt once: opening the table again shows it as it is', (
    tester,
  ) async {
    final round = MotionRound(GameType.tarneeb)..dealAgain();
    final view = round.view;
    (view['view']! as Map<String, Object?>)['roundNumber'] = 1;
    final table = await LiveTable.open(tester, view);
    final router = table.container.read(routerProvider);

    Future<int> mostBacksOnOpening() async {
      router.go(AppRoutes.home);
      await tester.pumpAndSettle();
      router.go(AppRoutes.match(matchId));
      var most = 0;
      for (var i = 0; i < 40; i++) {
        await tester.pump(frame);
        most = math.max(most, find.byKey(const Key('hand-card-back')).evaluate().length);
      }
      await tester.pumpAndSettle();
      tester.expectAtRest(round, 'opened');
      return most;
    }

    expect(await mostBacksOnOpening(), 0);
    table.container.read(matchStartProvider).starting = matchId;
    expect(await mostBacksOnOpening(), 13);
    expect(await mostBacksOnOpening(), 0);
    // Another match's start says nothing about this one.
    table.container.read(matchStartProvider).starting = 'another';
    expect(await mostBacksOnOpening(), 0);
  });

  testWidgets('hiding the app in the middle of a trick leaves nothing to replay', (tester) async {
    final round = MotionRound(GameType.estimation);
    final table = await openRound(tester, round);
    for (var i = 0; i < 4; i++) {
      round.play();
      await table.send(round.view);
    }
    await tester.pump(const Duration(milliseconds: 500));
    lifecycle(tester, hide);
    await tester.pump(const Duration(milliseconds: 100));
    lifecycle(tester, show);
    await tester.pump();
    tester.expectAtRest(round, 'back');
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      tester.expectAtRest(round, 'later');
    }
    // What happens from now on moves again.
    final card = round.play();
    await table.send(round.view);
    expect(tester.moving(onTable(card)).pose.isRest, isFalse);
    await tester.pumpAndSettle();
  });

  testWidgets('a deal cut short by the first card of play shows the hand', (tester) async {
    final round = MotionRound(GameType.tarneeb);
    final table = await openRound(tester, round);
    round.dealAgain();
    await table.send(round.view);
    await tester.pump(const Duration(milliseconds: 300));
    round.startPlay();
    await table.send(round.view);
    tester.expectAtRest(round, 'play has started');
  });

  testWidgets('moving cards repaint neither the table nor each other', (tester) async {
    final round = MotionRound(GameType.tarneeb);
    final table = await openRound(tester, round);
    RenderRepaintBoundary picture(Finder of) => tester.renderObject<RenderRepaintBoundary>(
      find.descendant(of: of, matching: find.byType(RepaintBoundary)).first,
    );
    // Counts the frames in which the background, or anything drawn together with it, painted.
    int paints() {
      final background = picture(find.byType(LookBackground));
      return background.debugSymmetricPaintCount + background.debugAsymmetricPaintCount;
    }

    round.dealAgain();
    await table.send(round.view);
    await tester.pump(frame);
    var before = paints();
    for (var t = frame * 2; t < DealTimes.total; t += frame) {
      await tester.pump(frame);
    }
    expect(paints(), before, reason: 'a deal');
    await tester.pumpAndSettle();
    round.startPlay();
    await table.send(round.view);
    final card = round.play();
    await table.send(round.view);
    await tester.pump(frame);
    before = paints();
    // Its parent paints in every frame; "symmetric" counts the times the card was drawn along.
    final drawn = picture(onTable(card)).debugSymmetricPaintCount;
    for (var i = 0; i < 10; i++) {
      await tester.pump(frame);
    }
    expect(tester.moving(onTable(card)).pose.isRest, isFalse);
    expect(paints(), before, reason: 'a card played');
    expect(
      picture(onTable(card)).debugSymmetricPaintCount,
      drawn,
      reason: 'the card is moved, not drawn again',
    );
    await tester.pumpAndSettle();
  });

  testWidgets('during a deal a screen reader hears the hand, and no other card', (tester) async {
    final handle = tester.ensureSemantics();
    final round = MotionRound(GameType.estimation);
    final table = await openRound(tester, round);
    round.dealAgain();
    await table.send(round.view);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.bySemanticsLabel(RegExp(r'^(\d+|[AKQJ]) [♣♦♥♠]$')), findsNWidgets(13));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp(r'^(\d+|[AKQJ]) [♣♦♥♠]$')), findsNWidgets(13));
    handle.dispose();
  });

  for (final game in [GameType.estimation, GameType.tarneeb]) {
    testWidgets('with the flag off, ${game.name} keeps today’s table', (tester) async {
      final round = MotionRound(game);
      final table = await LiveTable.open(tester, round.view, newLook: false);
      round.dealAgain();
      await table.send(round.view);
      expect(find.byType(HandView), findsOneWidget);
      round.startPlay();
      await table.send(round.view);
      round.play();
      await table.send(round.view);
      expect(find.byType(TrickArea), findsOneWidget);
      for (final type in [MovingCard, FanHand, LiveTrick, DealtBacks, TrickWonMark]) {
        expect(find.byType(type), findsNothing, reason: '$type');
      }
      await tester.pumpAndSettle();
    });
  }

  test('every movement takes at most 300 ms (Standards §11), and a whole deal little over 1 s', () {
    for (final time in [
      LiveTrick.flight,
      LiveTrick.gather,
      FanHand.close,
      DealTimes.flight,
      DealTimes.turn,
      TrickWonMark.pop,
      TrickWonMark.fade,
    ]) {
      expect(time, lessThanOrEqualTo(const Duration(milliseconds: 300)));
    }
    expect(DealTimes.total, lessThan(const Duration(milliseconds: 1200)));
  });
}

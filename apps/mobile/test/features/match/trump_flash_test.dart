import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/features/looks/presentation/look_paint.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/presentation/live/motion/live_trick.dart';
import 'package:lamma/features/match/presentation/live/motion/table_motion.dart';
import 'package:lamma/features/match/presentation/live/motion/trump_flash.dart';

import '../../helpers/fonts.dart';
import 'live_table.dart';
import 'match_fixtures.dart' as fixtures show play;
import 'match_fixtures.dart' show matchId;
import 'motion_round.dart';

/// Seat s holds the cards s, s + 4, s + 8 …, so any suit can be played by any seat.
int cardOf(int seat, Suit suit, [int nth = 0]) =>
    [
      for (var id = suit.index * 13; id < suit.index * 13 + 13; id++)
        if (id % 4 == seat) id,
    ][nth];

/// LAM-83: the flash of a trump that cuts a trick.
void main() {
  setUpAll(loadAppFonts);

  const frame = Duration(milliseconds: 16);
  Finder onTable(int card) => find.byKey(ValueKey('trick-card-$card'));
  final ring = find.descendant(of: find.byType(TrumpRing), matching: find.byType(CustomPaint));

  TableMotion motion(WidgetTester tester) =>
      tester.widget<TableMotionScope>(find.byType(TableMotionScope)).motion;
  bool flashing(WidgetTester tester) => motion(tester).flash.value < 1;

  /// Plays [cards] one after the other, the last of them just sent.
  Future<void> play(
    WidgetTester tester,
    LiveTable table,
    MotionRound round,
    List<int> cards,
  ) async {
    for (final (i, card) in cards.indexed) {
      if (i > 0) await tester.pump(const Duration(milliseconds: 700));
      round.playCard(card);
      await table.send(round.view);
    }
  }

  void reduceMotion(WidgetTester tester) {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }

  test('a cut is a trump on another suit’s lead that beats every trump before it', () {
    bool cuts(List<int> cards, Suit? trump) => isTrumpCut([
      for (final (seat, card) in cards.indexed) TrickPlay(seat, PlayingCard(card)),
    ], trump);
    const club2 = 0;
    const club3 = 1;
    const heart2 = 26;
    const spade2 = 39;
    const spade3 = 40;
    const spade4 = 41;
    expect(cuts([club2, spade2], Suit.spades), isTrue);
    expect(cuts([club2, club3, heart2, spade2], Suit.spades), isTrue, reason: 'the last card');
    expect(cuts([club2, spade2, spade4], Suit.spades), isTrue, reason: 'a higher trump');
    expect(cuts([club2, spade4, spade3], Suit.spades), isFalse, reason: 'a lower trump');
    expect(cuts([club2, spade2, club3], Suit.spades), isFalse, reason: 'after the cut');
    expect(cuts([club2, heart2], Suit.spades), isFalse, reason: 'thrown away');
    expect(cuts([spade2, spade3], Suit.spades), isFalse, reason: 'trump was led');
    expect(cuts([spade2], Suit.spades), isFalse, reason: 'a lead');
    expect(cuts([club2, spade2], null), isFalse, reason: 'no trump');
    expect(cuts(const [], Suit.spades), isFalse);
  });

  for (final game in [GameType.estimation, GameType.tarneeb]) {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      for (final size in const [Size(360, 800), Size(2000, 1000)]) {
        testWidgets('${game.name} ${locale.languageCode} ${size.width.toInt()} px: a cut opens a '
            'ring around the trump and shakes the other cards', (tester) async {
          final round = MotionRound(game, trump: Trump.hearts);
          final table = await openRound(tester, round, locale: locale, size: size);
          final led = cardOf(1, Suit.clubs);
          final second = cardOf(2, Suit.clubs);
          final trump = cardOf(3, Suit.hearts);
          await play(tester, table, round, [led, second]);
          expect(flashing(tester), isFalse);
          await tester.pumpAndSettle();
          round.playCard(trump);
          await table.send(round.view);
          expect(flashing(tester), isTrue);
          expect(tester.renderObject(ring), paintsNothing, reason: 'the card is still in the air');

          var shaken = 0.0;
          for (var t = frame; t < TrumpCut.total; t += frame) {
            await tester.pump(frame);
            tester.expectTrue(round, 'at $t');
            table.expectSeatsClear('at $t');
            if (t > TrumpCut.impact + frame && t < TrumpCut.total - frame) {
              expect(tester.renderObject(ring), paints..drrect(), reason: 'at $t');
            }
            for (final card in [led, second]) {
              final pose = tester.moving(onTable(card)).pose;
              expect(pose.shift.distance, lessThanOrEqualTo(6), reason: 'a light shake');
              if (pose.shift.distance > shaken) shaken = pose.shift.distance;
            }
          }
          expect(shaken, greaterThan(2));
          await tester.pump(frame * 2);
          expect(flashing(tester), isFalse);
          expect(tester.renderObject(ring), paintsNothing);
          tester.expectAtRest(round, 'after the flash');
        });
      }
    }

    group('${game.name}:', () {
      testWidgets('nothing flashes when trump is led, thrown under, or not played', (tester) async {
        final round = MotionRound(game, trump: Trump.hearts);
        final table = await openRound(tester, round);
        Future<void> quiet(List<int> cards) async {
          for (final card in cards) {
            round.playCard(card);
            await table.send(round.view);
            expect(flashing(tester), isFalse, reason: '${PlayingCard(card)}');
            await tester.pumpAndSettle();
          }
        }

        // Trump led.
        await quiet([
          for (final seat in [1, 2, 3, 0]) cardOf(seat, Suit.hearts),
        ]);
        final leader = round.turn;
        // Followed, and a card of a third suit thrown away.
        await quiet([
          cardOf(leader, Suit.clubs),
          cardOf((leader + 1) % 4, Suit.clubs),
          cardOf((leader + 2) % 4, Suit.diamonds),
        ]);
        // A cut, then a lower trump under it.
        final cutter = round.turn;
        round.playCard(cardOf(cutter, Suit.hearts, 1));
        await table.send(round.view);
        expect(flashing(tester), isTrue);
        await tester.pumpAndSettle();
      });

      testWidgets('a cut that ends the trick flashes too, before the trick gathers', (
        tester,
      ) async {
        final round = MotionRound(game);
        final table = await openRound(tester, round);
        await play(tester, table, round, [
          for (final seat in [1, 2, 3]) cardOf(seat, Suit.clubs),
        ]);
        await tester.pumpAndSettle();
        round.playCard(cardOf(0, Suit.spades));
        await table.send(round.view);
        expect(flashing(tester), isTrue);
        await tester.pump(TrumpCut.impact + TrumpCut.ring ~/ 2);
        expect(tester.renderObject(ring), paints..drrect());
        expect(TrumpCut.total, lessThan(LiveTrick.hold));
        await tester.pumpAndSettle();
        tester.expectAtRest(round, 'gathered');
      });

      testWidgets('trumps one after the other never flash more than twice a second', (
        tester,
      ) async {
        final round = MotionRound(game);
        final table = await openRound(tester, round);
        var flashes = 0;
        var last = 1.0;
        void count() {
          final now = motion(tester).flash.value;
          if (now < last) flashes++;
          last = now;
        }

        motion(tester).flash.addListener(count);
        for (final card in [
          cardOf(1, Suit.clubs),
          cardOf(2, Suit.spades),
          cardOf(3, Suit.spades, 1),
          cardOf(0, Suit.spades, 2),
        ]) {
          round.playCard(card);
          await table.send(round.view);
          await tester.pump(const Duration(milliseconds: 80));
          tester.expectTrue(round, 'fast');
        }
        expect(flashes, 1);
        await tester.pumpAndSettle();
        expect(TrumpCut.total * 2, greaterThan(const Duration(seconds: 1)));
        tester.expectAtRest(round, 'fast bots');
      });

      testWidgets('a rejoin, a lost connection, a hidden app or a new deal ends the flash', (
        tester,
      ) async {
        final round = MotionRound(game);
        final table = await openRound(tester, round);
        Future<void> cut() async {
          round
            ..dealAgain()
            ..startPlay();
          round.version++;
          await table.send(round.view);
          await tester.pumpAndSettle();
          round.playCard(cardOf(1, Suit.clubs));
          await table.send(round.view);
          await tester.pumpAndSettle();
          round.playCard(cardOf(2, Suit.spades));
        }

        // Missed while offline: the trump lies there, nothing flashes.
        await cut();
        final server = table.backend.match;
        server.socket!.serverDisconnect();
        await tester.pump(frame);
        server.views[matchId] = round.view;
        await tester.pump(const Duration(seconds: 2));
        await tester.pump();
        await tester.pump(TrumpCut.impact);
        expect(flashing(tester), isFalse);
        await tester.pumpAndSettle();
        tester.expectAtRest(round, 'reconnected');

        // Two moves at once: only caught up with.
        await cut();
        round.playCard(cardOf(3, Suit.spades, 1));
        await table.send(round.view);
        expect(flashing(tester), isFalse);
        await tester.pumpAndSettle();

        // Cut short half way, by the app going away and by a new deal.
        for (final end in ['hide', 'deal']) {
          await cut();
          await table.send(round.view);
          await tester.pump(TrumpCut.impact + TrumpCut.ring ~/ 2);
          expect(flashing(tester), isTrue);
          if (end == 'hide') {
            tester.binding
              ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
              ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
              ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
              ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
          } else {
            round.dealAgain();
            await table.send(round.view);
          }
          await tester.pump();
          expect(flashing(tester), isFalse, reason: end);
          expect(tester.renderObject(ring), paintsNothing, reason: end);
          await tester.pumpAndSettle();
        }

        // Opening the table on a cut trick shows it as it is.
        await cut();
        await table.send(round.view);
        await tester.pump(frame);
        table.container.read(routerProvider).go(AppRoutes.home);
        await tester.pumpAndSettle();
        expect(tester.binding.transientCallbackCount, 0, reason: 'a ticker outlived the table');
        table.container.read(routerProvider).go(AppRoutes.match(matchId));
        await tester.pump();
        await tester.pump();
        await tester.pump(frame);
        expect(flashing(tester), isFalse);
        await tester.pumpAndSettle();
        tester.expectAtRest(round, 'opened again');
      });

      testWidgets('reduced motion: the trump is simply there', (tester) async {
        reduceMotion(tester);
        final round = MotionRound(game);
        final table = await openRound(tester, round);
        await play(tester, table, round, [cardOf(1, Suit.clubs), cardOf(2, Suit.spades)]);
        expect(flashing(tester), isFalse);
        expect(tester.renderObject(ring), paintsNothing);
        tester.expectAtRest(round, 'still');
      });

      testWidgets('a card can be played during the flash', (tester) async {
        final round = MotionRound(game)..turn = 2;
        final table = await openRound(tester, round);
        await play(tester, table, round, [cardOf(2, Suit.clubs), cardOf(3, Suit.spades)]);
        await tester.pump(TrumpCut.impact + TrumpCut.ring ~/ 3);
        expect(flashing(tester), isTrue);
        final card = tester.handCards.first;
        final at =
            tester.getTopLeft(find.byKey(ValueKey('hand-card-$card'))) + const Offset(12, 38);
        await tester.tapAt(at);
        await tester.pump(const Duration(milliseconds: 20));
        await tester.tapAt(at - const Offset(0, 8));
        await tester.pump();
        expect(flashing(tester), isTrue);
        expect(table.backend.match.moves.single['action'], fixtures.play(card));
        // Until the unanswered move is given up.
        await tester.pump(const Duration(seconds: 11));
      });
    });
  }

  testWidgets('Estimation without a trump never flashes', (tester) async {
    final round = MotionRound(GameType.estimation, trump: Trump.sans);
    final table = await openRound(tester, round);
    for (final (seat, suit) in [
      (1, Suit.clubs),
      (2, Suit.spades),
      (3, Suit.hearts),
      (0, Suit.diamonds),
    ]) {
      round.playCard(cardOf(seat, suit));
      await table.send(round.view);
      expect(flashing(tester), isFalse, reason: '$suit');
      await tester.pumpAndSettle();
    }
  });

  testWidgets('the flash repaints neither the table nor a card', (tester) async {
    final round = MotionRound(GameType.tarneeb);
    final table = await openRound(tester, round);
    RenderRepaintBoundary picture(Finder of) => tester.renderObject<RenderRepaintBoundary>(
      find.descendant(of: of, matching: find.byType(RepaintBoundary)).first,
    );
    int paints() {
      final background = picture(find.byType(LookBackground));
      return background.debugSymmetricPaintCount + background.debugAsymmetricPaintCount;
    }

    final led = cardOf(1, Suit.clubs);
    await play(tester, table, round, [led, cardOf(2, Suit.spades)]);
    await tester.pump(LiveTrick.flight);
    final table0 = paints();
    final card0 = picture(onTable(led)).debugSymmetricPaintCount;
    for (var i = 0; i < 10; i++) {
      await tester.pump(frame);
    }
    expect(flashing(tester), isTrue);
    expect(paints(), table0);
    expect(picture(onTable(led)).debugSymmetricPaintCount, card0);
    await tester.pumpAndSettle();
  });

  testWidgets('with the flag off nothing flashes', (tester) async {
    final round = MotionRound(GameType.tarneeb);
    final table = await LiveTable.open(tester, round.view, newLook: false);
    await play(tester, table, round, [cardOf(1, Suit.clubs), cardOf(2, Suit.spades)]);
    expect(find.byType(TrumpRing), findsNothing);
    await tester.pumpAndSettle();
  });

  test('each movement of the flash takes at most 300 ms (Standards §11)', () {
    for (final time in [TrumpCut.ring, TrumpCut.shake]) {
      expect(time, lessThanOrEqualTo(const Duration(milliseconds: 300)));
    }
  });
}

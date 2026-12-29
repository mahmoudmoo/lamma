import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/match/presentation/live/motion/live_trick.dart';
import 'package:lamma/features/match/presentation/live/score_count.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import '../../helpers/fonts.dart';
import 'live_table.dart';
import 'match_fixtures.dart';
import 'tarneeb_fixtures.dart';

void main() {
  setUpAll(loadAppFonts);

  final playing = {'Estimation': estimationPlaying, 'Tarneeb': tarneebPlaying};

  for (final locale in const [Locale('en'), Locale('ar')]) {
    group('Scores beside the players (${locale.languageCode})', () {
      final l10n = lookupAppLocalizations(locale);

      for (final size in const [Size(360, 800), Size(412, 915), Size(2000, 1000)]) {
        for (final (name, view) in [
          ('Estimation, playing', estimationPlaying()),
          ('Estimation, my call', estimationCalling()),
          ('Estimation, my estimate', estimationEstimating()),
          ('Estimation, scored', estimationScored(before: const [-120, 322, -98, 128])),
          ('Tarneeb, playing', tarneebPlaying()),
          ('Tarneeb, my bid', tarneebBidding()),
          ('Tarneeb, scored', tarneebScored()),
        ]) {
          testWidgets('$name at ${size.width.toInt()} px: nothing covers a score or a badge', (
            tester,
          ) async {
            final table = await LiveTable.open(
              tester,
              view,
              locale: locale,
              size: size,
              names: LiveTable.longNames,
            );
            expect(tester.takeException(), isNull);
            table.expectSeatsClear('at rest');

            for (final (seat, person) in table.people.indexed) {
              table.backend.rooms.sayAs(person, table.roomId, 'A long message for the whole table');
              await tester.pump();
              await tester.pump();
              expect(find.byKey(ValueKey('seat-bubble-$seat')), findsOneWidget);
              table.expectSeatsClear('message from seat $seat');
              await tester.pump(const Duration(seconds: 4));
              table.backend.rooms.stickerAs(
                person,
                table.roomId,
                table.backend.stickers.builtIn.first.id,
              );
              await tester.pump();
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 400));
              expect(find.byKey(ValueKey('seat-sticker-$seat')), findsOneWidget);
              table.expectSeatsClear('sticker from seat $seat');
              await tester.pump(const Duration(seconds: 4));
            }
            expect(tester.takeException(), isNull);
          });
        }
      }

      testWidgets('larger text and a phone’s status bar still leave every score clear', (
        tester,
      ) async {
        tester.view.padding = const FakeViewPadding(top: 40, bottom: 24);
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        for (final view in [estimationPlaying(), estimationCalling(), tarneebPlaying()]) {
          final table = await LiveTable.open(tester, view, locale: locale);
          expect(tester.takeException(), isNull);
          table.expectSeatsClear('large text');
          await tester.pumpWidget(const SizedBox());
        }
      });

      testWidgets('Estimation: each player’s own total, what they said and took', (tester) async {
        final table = await LiveTable.open(tester, estimationPlaying(), locale: locale);
        expect([for (var i = 0; i < 4; i++) table.score(i)], ['−120', '345', '−98', '128']);
        Finder at(int seat, String text) => find.descendant(
          of: find.byKey(ValueKey('seat-badge-$seat')),
          matching: find.textContaining(text, findRichText: true),
        );
        expect(at(1, l10n.tableDash), findsOneWidget);
        expect(at(2, l10n.seatSaid(3)), findsOneWidget);
        expect(at(2, l10n.tarneebTook(3)), findsOneWidget);
        expect(at(3, '12'), findsOneWidget);
        expect(find.byKey(const Key('table-scores')), findsNothing);
      });

      testWidgets('Tarneeb: partners show their team’s total, the bid and tricks stay', (
        tester,
      ) async {
        final table = await LiveTable.open(tester, tarneebPlaying(), locale: locale);
        expect([for (var i = 0; i < 4; i++) table.score(i)], ['−26', '128', '−26', '128']);
        expect(find.byKey(const ValueKey('seat-tag-2')), findsOneWidget);
        expect(find.text(l10n.tarneebTook(4)), findsOneWidget);
        expect(find.text(l10n.tarneebTookOf(6, 12)), findsOneWidget);
        expect(find.byKey(const ValueKey('seat-badge-1')), findsOneWidget);
        expect(find.textContaining(l10n.rulesSummaryTarget(31)), findsOneWidget);
      });

      testWidgets('Estimation: after a round the points show, then the totals count up', (
        tester,
      ) async {
        final table = await LiveTable.open(
          tester,
          estimationPlaying(totals: const [100, 5, -1, -9]),
          locale: locale,
        );
        await table.send(estimationScored());
        expect(find.byKey(const Key('round-score')), findsNothing);
        for (final (seat, points) in ['+25', '+23', '−1', '−11'].indexed) {
          expect(
            find.descendant(
              of: find.byKey(ValueKey('seat-points-$seat')),
              matching: find.text(points),
            ),
            findsOneWidget,
          );
        }
        // The old totals while the points are read, a number between, then the new ones.
        expect(table.score(0), '100');
        await tester.pump(ScoreCount.wait);
        expect(table.score(0), '100');
        await tester.pump(ScoreCount.count ~/ 3);
        expect(int.parse(table.score(0)), inExclusiveRange(100, 125));
        await tester.pump(ScoreCount.count);
        expect([for (var i = 0; i < 4; i++) table.score(i)], ['125', '28', '−2', '−20']);

        expect(find.text(l10n.roundOver(3)), findsOneWidget);
        expect(
          tester.widget<Text>(find.byKey(const Key('round-outcome'))).textSpan!.toPlainText(),
          l10n.estimationYouMade('5 \uFFFC'),
        );
        expect(find.byKey(const Key('seat-made')), findsNWidgets(2));
        expect(find.byKey(const Key('seat-missed')), findsNWidgets(2));
        expect(find.text(l10n.tableNextRound(3)), findsOneWidget);
        await tester.pump(const Duration(seconds: 1));
        expect(find.text(l10n.tableNextRound(2)), findsOneWidget);

        // The next round starts: the points go, the totals stay.
        await table.send(viewJson(version: 3, roundNumber: 4, totals: const [125, 28, -2, -20]));
        expect(find.byKey(const ValueKey('seat-points-0')), findsNothing);
        expect(find.byKey(const Key('round-over')), findsNothing);
        expect(table.score(0), '125');
      });

      testWidgets('the caller’s round in words: made or missed, by the player or another', (
        tester,
      ) async {
        for (final (caller, tricks, text) in [
          (0, 5, l10n.estimationYouMade('5 \uFFFC')),
          (0, 4, l10n.estimationYouMissed('5 \uFFFC')),
          (3, 5, l10n.estimationMade('Sara', '5 \uFFFC')),
          (3, 4, l10n.estimationMissed('Sara', '5 \uFFFC')),
        ]) {
          final view = estimationScored();
          (view['view']! as Map<String, Object?>)['history'] = [
            roundRecord(
              caller: caller,
              scores: [
                for (var i = 0; i < 4; i++)
                  if (i == caller)
                    seatScore(i, 'caller', 5, tricks, [row('exact', 1)])
                  else
                    seatScore(i, 'estimator', 3, 3, [row('exact', 1)]),
              ],
            ),
          ];
          await LiveTable.open(tester, view, locale: locale);
          expect(
            tester.widget<Text>(find.byKey(const Key('round-outcome'))).textSpan!.toPlainText(),
            text,
          );
          await tester.pumpWidget(const SizedBox());
        }
      });

      testWidgets('Tarneeb: the team’s points on both partners, and how the bid went', (
        tester,
      ) async {
        final table = await LiveTable.open(
          tester,
          tarneebPlaying(totals: const [12, 9]),
          locale: locale,
        );
        await table.send(tarneebScored(made: false));
        Finder points(int seat, String text) => find.descendant(
          of: find.byKey(ValueKey('seat-points-$seat')),
          matching: find.text(text),
        );
        for (final seat in [0, 2]) {
          expect(points(seat, '−8'), findsOneWidget);
        }
        for (final seat in [1, 3]) {
          expect(points(seat, '+7'), findsOneWidget);
        }
        await tester.pump(ScoreCount.wait + ScoreCount.count);
        expect([for (var i = 0; i < 4; i++) table.score(i)], ['4', '16', '4', '16']);
        expect(
          tester.widget<Text>(find.byKey(const Key('round-outcome'))).textSpan!.toPlainText(),
          l10n.tarneebMissed('Ahmed', '8 \uFFFC'),
        );
        expect(find.byKey(const Key('seat-missed')), findsOneWidget);
        expect(find.byKey(const Key('round-score')), findsNothing);
      });

      for (final (game, before, redeal) in [
        (
          'Estimation',
          estimationPlaying(),
          viewJson(
            version: 2,
            status: 'BETWEEN_ROUNDS',
            phase: 'REDEAL',
            turn: null,
            totals: wideTotals,
            history: [roundRecord(roundNumber: 2)],
            seats: [for (var i = 0; i < 4; i++) seatStatus(passed: true)],
          ),
        ),
        (
          'Tarneeb',
          tarneebPlaying(),
          tarneebView(
            version: 2,
            status: 'BETWEEN_ROUNDS',
            phase: 'REDEAL',
            turn: null,
            totals: const [-26, 128],
            history: [tarneebRecord(roundNumber: 2)],
            seats: [for (var i = 0; i < 4; i++) tarneebSeat(passed: true)],
          ),
        ),
      ]) {
        testWidgets('$game: a redealt round gives no points and says why', (tester) async {
          final table = await LiveTable.open(tester, before, locale: locale);
          final scores = [for (var i = 0; i < 4; i++) table.score(i)];
          await table.send(redeal);
          await tester.pump(const Duration(seconds: 1));
          expect(find.text(l10n.tableRedeal), findsOneWidget);
          expect(find.byKey(const ValueKey('seat-points-0')), findsNothing);
          expect(find.byKey(const Key('round-over')), findsNothing);
          expect([for (var i = 0; i < 4; i++) table.score(i)], scores);
          table.expectSeatsClear('redeal');
        });
      }

      testWidgets('coming back between rounds shows the new totals at once', (tester) async {
        final table = await LiveTable.open(tester, estimationScored(), locale: locale);
        expect([for (var i = 0; i < 4; i++) table.score(i)], ['125', '28', '−2', '−20']);
        expect(find.byKey(const Key('round-over')), findsOneWidget);
      });

      testWidgets('the connection drops in play and is back between rounds', (tester) async {
        final table = await LiveTable.open(
          tester,
          tarneebPlaying(totals: const [12, 9]),
          locale: locale,
        );
        final server = table.backend.match;
        server.socket!.serverDisconnect();
        await tester.pump();
        await tester.pump();
        expect(find.byKey(const Key('table-reconnecting')), findsOneWidget);
        // The strip's tab stays in reach under the banner.
        expect(
          tester
              .getRect(find.byKey(const Key('table-reconnecting')))
              .overlaps(tester.getRect(find.byKey(const Key('score-strip-tab-face')))),
          isFalse,
        );
        server.views[matchId] = tarneebScored();
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('table-reconnecting')), findsNothing);
        expect([for (var i = 0; i < 4; i++) table.score(i)], ['21', '9', '21', '9']);
      });

      testWidgets('a screen reader hears each player’s score and points', (tester) async {
        final handle = tester.ensureSemantics();
        await LiveTable.open(tester, estimationScored(), locale: locale);
        expect(find.bySemanticsLabel(l10n.seatScore('\u2066125\u2069')), findsOneWidget);
        expect(find.bySemanticsLabel(l10n.seatPoints('\u2066+25\u2069')), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp(l10n.seatMissed)), findsNWidgets(2));
        handle.dispose();
      });
    });
  }

  for (final MapEntry(key: game, value: view) in playing.entries) {
    testWidgets('$game: with reduced motion the total changes at once', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        disableAnimations: true,
      );
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final table = await LiveTable.open(tester, view(totals: const [1, 2, 3, 4]));
      await table.send(game == 'Estimation' ? estimationScored() : tarneebScored());
      await tester.pump();
      expect(table.score(0), game == 'Estimation' ? '125' : '21');
    });
  }

  testWidgets('the last trick is seen before the round’s result', (tester) async {
    Map<String, Object?> tricks(int count) => {
      'completedTricks': [
        for (var i = 0; i < count; i++)
          {
            'winner': 2,
            'plays': [
              for (var seat = 0; seat < 4; seat++) {'seat': seat, 'card': i * 4 + seat},
            ],
          },
      ],
    };
    Map<String, Object?> withTricks(Map<String, Object?> json, int count) {
      final view = json['view']! as Map<String, Object?>;
      (view['round']! as Map<String, Object?>).addAll(tricks(count));
      return json;
    }

    final table = await LiveTable.open(tester, withTricks(estimationPlaying(), 12));
    await table.send(withTricks(estimationScored(), 13));
    expect(find.byKey(const Key('trick-area')), findsOneWidget);
    expect(find.byKey(const Key('round-over')), findsNothing);
    expect(find.byKey(const ValueKey('seat-points-0')), findsOneWidget);
    await tester.pump(LiveTrick.hold);
    await tester.pump(LiveTrick.gather);
    expect(find.byKey(const Key('round-over')), findsOneWidget);
  });

  testWidgets('auto, muted chat and a hidden panel keep the seats clear', (tester) async {
    final table = await LiveTable.open(tester, estimationCalling());
    table.backend.match
      ..sendEvent(matchId, 2, {'type': 'AUTO_PLAYED', 'seat': 1, 'reason': 'AWAY'})
      ..sendEvent(matchId, 2, {'type': 'PASSED', 'seat': 1});
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('seat-auto-1')), findsOneWidget);
    await tester.longPress(find.byKey(const ValueKey('seat-1')));
    await tester.pump();
    expect(find.byKey(const Key('seat-muted')), findsOneWidget);
    table.expectSeatsClear('auto and muted');
    await tester.pump(const Duration(seconds: 4));
  });
}

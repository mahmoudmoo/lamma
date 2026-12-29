import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/looks/application/table_look_controller.dart';
import 'package:lamma/features/looks/domain/table_look.dart';
import 'package:lamma/features/match/presentation/live/score_strip.dart';
import 'package:lamma/features/match/presentation/table_screen.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import '../../helpers/fonts.dart';
import 'live_table.dart';
import 'match_fixtures.dart';
import 'tarneeb_fixtures.dart';

void main() {
  setUpAll(loadAppFonts);

  final tab = find.byKey(const Key('score-strip-tab'));
  final face = find.byKey(const Key('score-strip-tab-face'));
  final sheet = find.byKey(const Key('score-strip'));

  Map<String, Object?> estimation({int rounds = 2}) => {
    ...estimationPlaying(totals: const [50, 46, -2, -22]),
    'view': {
      ...(estimationPlaying(totals: const [50, 46, -2, -22])['view']! as Map<String, Object?>),
      'history': [for (var i = 1; i <= rounds; i++) roundRecord(roundNumber: i)],
    },
  };
  Map<String, Object?> tarneeb() => {
    ...tarneebPlaying(totals: const [1, 7]),
    'view': {
      ...(tarneebPlaying(totals: const [1, 7])['view']! as Map<String, Object?>),
      'history': [
        tarneebRecord(),
        tarneebRecord(
          roundNumber: 2,
          buyer: 2,
          contract: bid(8, 'hearts'),
          teamTricks: const [6, 7],
          scores: const [-8, 7],
        ),
      ],
    },
  };

  for (final locale in const [Locale('en'), Locale('ar')]) {
    group('Score strip (${locale.languageCode})', () {
      final l10n = lookupAppLocalizations(locale);

      testWidgets('follows the finger, and falls back from a short pull', (tester) async {
        await LiveTable.open(tester, estimation(), locale: locale);
        expect(sheet, findsNothing);
        final rest = tester.getTopLeft(face).dy;
        expect(rest, 0);
        final finger = await tester.startGesture(tester.getCenter(face));
        await finger.moveBy(const Offset(0, 20));
        await tester.pump();
        await finger.moveBy(const Offset(0, 100));
        await tester.pump();
        final pulled = tester.getTopLeft(face).dy;
        await finger.moveBy(const Offset(0, 60));
        await tester.pump();
        expect(tester.getTopLeft(face).dy - pulled, closeTo(60, 1));
        await finger.moveBy(const Offset(0, -150));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await finger.up();
        await tester.pumpAndSettle();
        expect(sheet, findsNothing);
        expect(tester.getTopLeft(face).dy, rest);
      });

      testWidgets('opens and closes by drag', (tester) async {
        await LiveTable.open(tester, estimation(), locale: locale);
        await tester.timedDrag(tab, const Offset(0, 160), const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(sheet, findsOneWidget);
        expect(tester.getTopLeft(face).dy, closeTo(tester.getRect(sheet).bottom, 1));
        await tester.timedDrag(tab, const Offset(0, -120), const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(sheet, findsNothing);
      });

      testWidgets('a tap opens it; a tap, a tap outside, Back or Escape closes it', (tester) async {
        await LiveTable.open(tester, estimation(), locale: locale);
        Future<void> open() async {
          await tester.tap(tab);
          await tester.pumpAndSettle();
          expect(sheet, findsOneWidget);
        }

        await open();
        await tester.tap(tab);
        await tester.pumpAndSettle();
        expect(sheet, findsNothing);

        await open();
        await tester.tapAt(const Offset(180, 780));
        await tester.pumpAndSettle();
        expect(sheet, findsNothing);

        await open();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(sheet, findsNothing);
        expect(find.text(l10n.tableLeaveTitle), findsNothing);
        expect(find.byType(TableScreen), findsOneWidget);

        await open();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(sheet, findsNothing);

        // With the strip closed, Back asks about leaving, as before.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text(l10n.tableLeaveTitle), findsOneWidget);
      });

      testWidgets('works with the keyboard alone', (tester) async {
        await LiveTable.open(tester, estimation(), locale: locale);
        final node = Focus.of(tester.element(face));
        Color ring() =>
            ((tester.widget<Container>(face).decoration! as BoxDecoration).border! as Border)
                .top
                .color;
        // A click with the mouse leaves no ring behind.
        await tester.tap(tab, kind: PointerDeviceKind.mouse);
        await tester.pumpAndSettle();
        await tester.tap(tab, kind: PointerDeviceKind.mouse);
        await tester.pumpAndSettle();
        expect(ring(), Colors.transparent);
        node.unfocus();
        await tester.pump();
        for (var i = 0; i < 20 && !node.hasPrimaryFocus; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
        }
        expect(node.hasPrimaryFocus, isTrue);
        expect(ring(), Colors.white);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(sheet, findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(sheet, findsNothing);
      });

      testWidgets('Estimation: every round, the totals, the deal check and the rules', (
        tester,
      ) async {
        await LiveTable.open(tester, estimation(), locale: locale);
        await tester.tap(tab);
        await tester.pumpAndSettle();
        for (final round in [1, 2]) {
          final row = find.byKey(ValueKey('strip-round-$round'));
          for (final points in ['+25', '+23', '−1', '−11']) {
            expect(find.descendant(of: row, matching: find.text(points)), findsOneWidget);
          }
        }
        expect(
          [
            for (var i = 0; i < 4; i++)
              tester.widget<Text>(find.byKey(ValueKey('strip-total-$i'))).data,
          ],
          ['50', '46', '−2', '−22'],
        );
        expect(find.byKey(const Key('deal-verified')), findsOneWidget);
        // It lies over the turn line, so it says whose turn it is itself.
        expect(find.byKey(const Key('score-strip-turn')), findsOneWidget);

        await tester.tap(find.byKey(const Key('deal-details')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('deal-details-text')), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(sheet, findsOneWidget);
        await tester.tap(find.byKey(const Key('rules-link')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.rulesTitle), findsOneWidget);
      });

      testWidgets('Tarneeb: the bid of every round and a column per team', (tester) async {
        await LiveTable.open(tester, tarneeb(), locale: locale);
        await tester.tap(tab);
        await tester.pumpAndSettle();
        final second = find.byKey(const ValueKey('strip-round-2'));
        expect(
          find.descendant(of: second, matching: find.textContaining('Ahmed', findRichText: true)),
          findsOneWidget,
        );
        expect(find.descendant(of: second, matching: find.text('−8')), findsOneWidget);
        expect(find.descendant(of: second, matching: find.text('+7')), findsOneWidget);
        expect(find.text(l10n.rulesSummaryTarget(31)), findsOneWidget);
        expect(tester.widget<Text>(find.byKey(const ValueKey('strip-total-1'))).data, '1');
        expect(tester.widget<Text>(find.byKey(const ValueKey('strip-total-2'))).data, '7');
      });

      testWidgets('before the first round it says so and still has the rules', (tester) async {
        await LiveTable.open(tester, estimationCalling(), locale: locale);
        await tester.tap(tab);
        await tester.pumpAndSettle();
        expect(find.text(l10n.tableScoreboardEmpty), findsOneWidget);
        expect(find.byKey(const Key('rules-link')), findsOneWidget);
        expect(find.byKey(const Key('deal-verified')), findsNothing);
      });

      testWidgets('a screen reader hears the tab, its state and whole rounds', (tester) async {
        final handle = tester.ensureSemantics();
        await LiveTable.open(tester, estimation(), locale: locale);
        final button = find.bySemanticsLabel(l10n.scoreStrip);
        expect(
          tester.getSemantics(button),
          containsSemantics(
            isButton: true,
            hasTapAction: true,
            isFocusable: true,
            hasExpandedState: true,
            isExpanded: false,
          ),
        );
        await tester.tap(tab);
        await tester.pumpAndSettle();
        expect(
          tester.getSemantics(button),
          containsSemantics(hasExpandedState: true, isExpanded: true),
        );
        expect(
          find.bySemanticsLabel(
            RegExp(
              '^${l10n.historyRoundTitle(2)}, ${l10n.tableYou} \u2066\\+25\u2069, Omar .*\u2212'
              '11\u2069\$',
            ),
          ),
          findsOneWidget,
        );
        handle.dispose();
      });

      testWidgets('a whole match of rounds scrolls, and the latest are in sight', (tester) async {
        await LiveTable.open(
          tester,
          estimation(rounds: 17),
          locale: locale,
          names: LiveTable.longNames,
        );
        await tester.tap(tab);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.getRect(sheet).bottom, lessThanOrEqualTo(800 * 0.62 + 1));
        final rounds = tester.getRect(find.byKey(const Key('score-strip-rounds')));
        bool seen(int round) =>
            rounds.overlaps(tester.getRect(find.byKey(ValueKey('strip-round-$round'))));
        expect(seen(17), isTrue);
        expect(seen(1), isFalse);
        await tester.drag(find.byKey(const Key('score-strip-rounds')), const Offset(0, 900));
        await tester.pumpAndSettle();
        expect(seen(1), isTrue);
        expect(sheet, findsOneWidget);
      });
    });
  }

  // `table_look_contrast_test.dart` measures these colours on every look.
  testWidgets('the strip and the scores take their colours from the look', (tester) async {
    final table = await LiveTable.open(tester, estimation());
    await tester.tap(tab);
    await tester.pumpAndSettle();
    for (final look in TableLook.choices) {
      await table.container.read(tableLookProvider.notifier).choose(look);
      await tester.pumpAndSettle();
      Color? colour(Finder finder) =>
          (tester.widget<Container>(finder).decoration! as BoxDecoration).color;
      expect(tester.widget<Material>(sheet).color, look.box, reason: look.id);
      expect(colour(face), look.accent, reason: look.id);
      expect(colour(find.byKey(const ValueKey('seat-score-1'))), look.accent, reason: look.id);
      final total = tester.widget<Text>(find.byKey(const ValueKey('strip-total-0')));
      expect(total.style!.color, look.accent, reason: look.id);
    }
  });

  testWidgets('a quick flick is enough', (tester) async {
    await LiveTable.open(tester, estimation());
    await tester.fling(tab, const Offset(0, 60), 1200);
    await tester.pumpAndSettle();
    expect(sheet, findsOneWidget);
    await tester.fling(tab, const Offset(0, -60), 1200);
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
  });

  testWidgets('with reduced motion it opens and closes at once', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await LiveTable.open(tester, estimation());
    await tester.tap(tab);
    await tester.pump();
    expect(tester.getTopLeft(face).dy, closeTo(tester.getRect(sheet).bottom, 1));
    await tester.tap(tab);
    await tester.pump();
    expect(sheet, findsNothing);
  });

  testWidgets('a deal that does not match its code is flagged', (tester) async {
    final view = estimation();
    (view['view']! as Map<String, Object?>)['history'] = [roundRecord(salt: '00' * 32)];
    await LiveTable.open(tester, view);
    await tester.tap(tab);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('deal-failed')), findsOneWidget);
  });

  testWidgets('hangs under the status bar, and stays a strip in a wide or a short window', (
    tester,
  ) async {
    tester.view.padding = const FakeViewPadding(top: 40);
    await LiveTable.open(tester, estimation(rounds: 17));
    expect(tester.getTopLeft(face).dy, 40);
    for (final size in const [Size(2000, 1000), Size(800, 400)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      await tester.tap(tab);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(sheet).width, lessThanOrEqualTo(560));
      expect(tester.getCenter(sheet).dx, size.width / 2);
      expect(tester.getRect(sheet).top, 0);
      await tester.tap(tab);
      await tester.pumpAndSettle();
    }
    expect(ScoreStrip.settle, lessThanOrEqualTo(const Duration(milliseconds: 300)));
  });
}

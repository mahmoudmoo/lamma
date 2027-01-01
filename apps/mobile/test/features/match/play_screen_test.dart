import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/match/presentation/live/motion/fan_hand.dart';
import 'package:lamma/features/match/presentation/live/score_felt.dart';
import 'package:lamma/l10n/gen/app_localizations_ar.dart';
import 'package:lamma/l10n/gen/app_localizations_en.dart';

import '../../helpers/fonts.dart';
import 'live_table.dart';
import 'match_fixtures.dart';

/// Jan 1 (Mahmoud, LAM-93): on a phone held sideways, in both games, every player's bid and
/// tricks won show in big numbers, the player's own too, beside their cards with their score and
/// whose turn it is; the cards are bigger and the call popup a size smaller.
void main() {
  setUpAll(loadAppFonts);
  const phone = Size(800, 360);

  String textIn(WidgetTester tester, Finder of, Key key) =>
      tester.widget<Text>(find.descendant(of: of, matching: find.byKey(key))).data!;

  for (final locale in const [Locale('en'), Locale('ar')]) {
    final l10n = locale.languageCode == 'ar' ? AppLocalizationsAr() : AppLocalizationsEn();
    group('${locale.languageCode}:', () {
      testWidgets('Estimation: every seat shows what it bid and won, the player beside the hand', (
        tester,
      ) async {
        await LiveTable.open(tester, estimationPlaying(), size: phone, locale: locale);
        expect(tester.takeException(), isNull);
        Finder seat(int i) => find.byKey(ValueKey('seat-count-$i'));
        // Seat 1 said Dash, seat 2 said 3, seat 3 called 12; they won 1, 3 and 4.
        expect(textIn(tester, seat(1), const Key('count-bid')), l10n.tableDash);
        expect(textIn(tester, seat(1), const Key('count-won')), '1');
        expect(textIn(tester, seat(2), const Key('count-bid')), '3');
        expect(textIn(tester, seat(2), const Key('count-won')), '3');
        expect(textIn(tester, seat(3), const Key('count-bid')), '12');
        expect(textIn(tester, seat(3), const Key('count-won')), '4');
        expect(
          find.descendant(of: seat(3), matching: find.byKey(const Key('count-dots'))),
          findsOneWidget,
        );
        // The player's own panel: score, turn, and their bid of 3 with 2 won.
        final panel = find.byKey(const Key('table-my-panel'));
        expect(
          find.descendant(of: panel, matching: find.byKey(const ValueKey('seat-score-0'))),
          findsOneWidget,
        );
        expect(
          find.descendant(of: panel, matching: find.byKey(const Key('table-turn'))),
          findsOneWidget,
        );
        expect(textIn(tester, panel, const Key('count-bid')), '3');
        expect(textIn(tester, panel, const Key('count-won')), '2');
        // Beside the hand, above it, and clear of every other seat.
        final box = tester.getRect(panel);
        expect(box.bottom, lessThanOrEqualTo(tester.getRect(find.byType(FanHand)).top + 1));
        for (final i in [1, 2, 3]) {
          expect(box.overlaps(tester.getRect(find.byKey(ValueKey('seat-$i')))), isFalse);
        }
      });

      testWidgets('Tarneeb: the buying team shows the bid, the other team its tricks', (
        tester,
      ) async {
        await LiveTable.open(tester, tarneebPlaying(), size: phone, locale: locale);
        expect(tester.takeException(), isNull);
        Finder seat(int i) => find.byKey(ValueKey('seat-count-$i'));
        // Seat 1 bought 12; seat 3 is its partner. Seats 0 and 2 bid nothing and have 4 tricks.
        for (final i in [1, 3]) {
          expect(textIn(tester, seat(i), const Key('count-bid')), '12');
          expect(textIn(tester, seat(i), const Key('count-won')), '6');
        }
        expect(
          find.descendant(of: seat(2), matching: find.byKey(const Key('count-bid'))),
          findsNothing,
        );
        expect(textIn(tester, seat(2), const Key('count-won')), '4');
        final panel = find.byKey(const Key('table-my-panel'));
        expect(textIn(tester, panel, const Key('count-won')), '4');
        expect(
          find.descendant(of: panel, matching: find.byKey(const ValueKey('seat-score-0'))),
          findsOneWidget,
        );
      });

      testWidgets('the call popup is a size smaller and the cards bigger', (tester) async {
        await LiveTable.open(
          tester,
          estimationCalling(),
          size: const Size(915, 412),
          locale: locale,
        );
        expect(tester.takeException(), isNull);
        final popup = tester.getRect(find.byKey(const Key('table-popup')));
        expect(
          popup.width,
          lessThanOrEqualTo(ScoreFelt.popupWidth * ScoreFelt.sidewaysPopupScale + 0.5),
        );
        // Clear of the score tab over the bar.
        expect(popup.top, greaterThanOrEqualTo(ScoreFelt.barHeight - 26));
        expect(FanHand.cardWidthOf(low: true), 86);
        // Before the player's panel there is no count: nobody has bid yet.
        expect(find.byKey(const ValueKey('seat-count-0')), findsNothing);
        expect(find.byKey(const Key('table-my-panel')), findsOneWidget);
      });

      testWidgets('the cards played to the table are drawn bigger than before', (tester) async {
        await LiveTable.open(
          tester,
          estimationPlaying(mine: true),
          size: const Size(915, 412),
          locale: locale,
        );
        final played = tester.getRect(find.byKey(ValueKey('trick-card-${card(9, 'h')}')));
        // They were 52 px wide until Jan 1.
        expect(played.width, greaterThan(60));
      });
    });
  }
}

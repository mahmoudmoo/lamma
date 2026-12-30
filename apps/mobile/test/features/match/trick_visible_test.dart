import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/match/presentation/live/motion/fan_hand.dart';
import 'package:lamma/features/match/presentation/playing_card_view.dart';

import '../../helpers/fonts.dart';
import 'live_table.dart';
import 'match_fixtures.dart';

/// Dec 30 (Mahmoud, after the hand went across the bottom): the cards played to the table show on
/// every phone, upright or sideways, each with its corner in view, above the hand.
void main() {
  setUpAll(loadAppFonts);
  for (final (game, view) in [
    ('Estimation', () => estimationPlaying(mine: true)),
    ('Tarneeb', () => tarneebPlaying(mine: true)),
  ]) {
    for (final size in const [
      Size(360, 800),
      Size(412, 915),
      Size(800, 360),
      Size(915, 412),
      Size(740, 340),
    ]) {
      for (final locale in const [Locale('en'), Locale('ar')]) {
        testWidgets('$game, ${locale.languageCode}, ${size.width.toInt()}×${size.height.toInt()}: '
            'all four played cards show', (tester) async {
          final table = await LiveTable.open(tester, view(), size: size, locale: locale);
          expect(tester.takeException(), isNull);
          final screen = Offset.zero & size;
          final handTop = tester.getRect(find.byType(FanHand)).top;
          final played = [
            for (final rank in [2, 5, 9, 14])
              tester.getRect(find.byKey(ValueKey('trick-card-${card(rank, 'h')}'))),
          ];
          for (final (i, rect) in played.indexed) {
            final who = 'seat $i: $rect';
            // Played cards are a little smaller than the hand's, never so small they can't be read.
            expect(rect.width, greaterThan(40), reason: who);
            expect(rect.height, greaterThan(40 * PlayingCardView.aspect), reason: who);
            expect(screen.contains(rect.topLeft) && screen.contains(rect.bottomRight), isTrue);
            expect(rect.bottom, lessThanOrEqualTo(handTop), reason: '$who is under the hand');
          }
          // The corner that names a card is never under another card drawn over it.
          final cards = find.byWidgetPredicate(
            (w) =>
                w is Positioned &&
                w.key is ValueKey &&
                '${(w.key! as ValueKey).value}'.startsWith('trick-card-'),
          );
          final order = [for (final e in cards.evaluate()) tester.getRect(find.byWidget(e.widget))];
          for (final (i, rect) in order.indexed) {
            final corner = Rect.fromLTWH(rect.left + 4, rect.top + 4, 10, 16);
            for (final over in order.skip(i + 1)) {
              expect(over.overlaps(corner), isFalse, reason: 'corner of $rect is under $over');
            }
          }
          table.expectSeatsClear('cards on the table');
          final turn = find.byKey(const Key('table-turn'));
          final tab = find.byKey(const Key('score-strip-tab-face'));
          expect(tester.getRect(turn).overlaps(tester.getRect(tab)), isFalse);
          for (final key in const ['table-round', 'table-trump', 'table-balance', 'team-strip']) {
            final part = find.byKey(Key(key));
            if (part.evaluate().isEmpty) continue;
            final rect = tester.getRect(part);
            expect(rect.overlaps(tester.getRect(tab)), isFalse, reason: '$key under the tab');
            expect(rect.overlaps(tester.getRect(turn)), isFalse, reason: '$key over the turn');
            // Tarneeb's strip has lines of 12 px type: a little smaller, still read.
            expect(rect.height, greaterThan(10), reason: '$key is too small to read: $rect');
          }
        });
      }
    }
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/presentation/playing_card_view.dart';
import 'package:lamma/features/match/presentation/suit_icon.dart';

import '../../helpers/fonts.dart';
import 'match_fixtures.dart';

void main() {
  setUpAll(loadAppFonts);

  Widget sheet(Widget child) => MaterialApp(
    debugShowCheckedModeBanner: false,
    home: Center(
      child: RepaintBoundary(
        key: const Key('golden'),
        child: ColoredBox(
          color: LammaColors.felt,
          child: Padding(padding: const EdgeInsets.all(16), child: child),
        ),
      ),
    ),
  );

  testWidgets('card faces: every suit, a ten, a dimmed and a chosen card', (tester) async {
    await tester.pumpWidget(
      sheet(
        Wrap(
          spacing: 10,
          runSpacing: 12,
          children: [
            PlayingCardView(card: PlayingCard(card(14, 's'))),
            PlayingCardView(card: PlayingCard(card(10, 'h'))),
            PlayingCardView(card: PlayingCard(card(12, 'c'))),
            PlayingCardView(card: PlayingCard(card(7, 'd'))),
            PlayingCardView(card: PlayingCard(card(11, 'h')), dimmed: true),
            PlayingCardView(card: PlayingCard(card(13, 's')), selected: true),
            PlayingCardView(card: PlayingCard(card(2, 'c')), width: 42),
            PlayingCardView(card: PlayingCard(card(9, 'd')), width: 72),
          ],
        ),
      ),
    );
    await expectLater(
      find.byKey(const Key('golden')),
      matchesGoldenFile('goldens/playing_cards.png'),
    );
    expect(find.bySemanticsLabel('A ♠'), findsOneWidget);
  });

  testWidgets('suit signs, on white and on the felt', (tester) async {
    await tester.pumpWidget(
      sheet(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ColoredBox(
              color: Colors.white,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [for (final suit in Suit.values) SuitIcon(suit, size: 40)],
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final suit in Suit.values)
                  SuitIcon(
                    suit,
                    size: 40,
                    color: suit.isRed ? const Color(0xFFFF8A80) : Colors.white,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    await expectLater(find.byKey(const Key('golden')), matchesGoldenFile('goldens/suits.png'));
  });
}

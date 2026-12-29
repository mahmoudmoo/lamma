import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/features/looks/presentation/look_paint.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/presentation/playing_card_view.dart';

/// A small table in the look around it, drawn with the table's own background, cards and colours, so
/// it cannot promise something the table does not show.
class LookThumbnail extends StatelessWidget {
  const LookThumbnail({super.key});

  /// The drawing's own size; it scales to cover the place it is given.
  static const _size = Size(190, 250);

  /// Rank and suit of the cards in the middle (top, left, right) and in the hand.
  static const List<(int, Suit)> _trick = [(10, Suit.hearts), (5, Suit.hearts), (14, Suit.hearts)];
  static const List<(int, Suit)> _hand = [
    (14, Suit.spades),
    (12, Suit.spades),
    (13, Suit.hearts),
    (11, Suit.clubs),
    (4, Suit.diamonds),
  ];

  @override
  Widget build(BuildContext context) {
    final look = TableLookScope.of(context);
    Widget seat(double x, double y, {bool turn = false}) => Positioned(
      left: x - 15,
      top: y - 15,
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: const Color(0xFFD9D2C3),
          shape: BoxShape.circle,
          border: Border.all(color: turn ? look.accent : look.box, width: 2.5),
        ),
        child: const Icon(Icons.person, size: 18, color: LammaColors.ink),
      ),
    );
    Widget card(double x, double y, double degrees, (int, Suit) face) => Positioned(
      left: x - 16,
      top: y - 16 * PlayingCardView.aspect,
      child: Transform.rotate(
        angle: degrees * math.pi / 180,
        child: PlayingCardView(card: _cardOf(face), width: 32),
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        const LookBackground(),
        FittedBox(
          child: SizedBox.fromSize(
            size: _size,
            // A table does not mirror in Arabic.
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  seat(95, 26),
                  seat(26, 100, turn: true),
                  seat(164, 100),
                  card(95, 76, 3, _trick[0]),
                  card(68, 106, -9, _trick[1]),
                  card(122, 106, 8, _trick[2]),
                  const Positioned(left: 14, top: 134, child: CardBackView(width: 26)),
                  for (final (i, face) in _hand.indexed)
                    card(95 + (i - 2) * 28, 206 + (i - 2) * (i - 2) * 2.0, (i - 2) * 6, face),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  static PlayingCard _cardOf((int, Suit) face) => PlayingCard(face.$2.index * 13 + face.$1 - 2);
}

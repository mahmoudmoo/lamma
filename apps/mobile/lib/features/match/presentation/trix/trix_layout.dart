import 'package:flutter/material.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/domain/trix_models.dart';
import 'package:lamma/features/match/presentation/playing_card_view.dart';

/// TRIX_RULES §8 — the four rows on the felt, one per suit, each from its lowest card on the
/// table to its highest, with the Jack it grew from.
class TrixLayout extends StatelessWidget {
  const TrixLayout({required this.rows, super.key});

  final List<TrixRow?> rows;

  static const cardWidth = 38.0;
  static const _step = 16.0;

  @override
  Widget build(BuildContext context) {
    final look = TableLookScope.of(context);
    // Cards do not mirror in Arabic: low on the left, high on the right.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        key: const Key('trix-layout'),
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final suit in Suit.values)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: SizedBox(
                key: ValueKey('trix-row-${suit.name}'),
                width: cardWidth + _step * 12,
                height: cardWidth * PlayingCardView.aspect,
                child: _row(suit, rows[suit.index], look.box),
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(Suit suit, TrixRow? row, Color empty) {
    if (row == null) {
      return Align(
        alignment: const Alignment(0.5, 0),
        child: Container(
          width: cardWidth,
          height: cardWidth * PlayingCardView.aspect,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: empty,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: Colors.white24),
          ),
          child: Text(
            'J${suit.glyph}',
            style: const TextStyle(
              fontSize: 10,
              color: Colors.white54,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }
    // Every row has a place for each rank, so the rows line up: 2 on the left, the ace right.
    return Stack(
      children: [
        for (var rank = row.low; rank <= row.high; rank++)
          Positioned(
            left: (rank - 2) * _step,
            child: PlayingCardView(card: PlayingCard(suit.index * 13 + rank - 2), width: cardWidth),
          ),
      ],
    );
  }
}

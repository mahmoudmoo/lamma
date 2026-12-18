import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/presentation/suit_icon.dart';

/// A card face, drawn in the app: rank and suit in the top corner, a large suit sign in the
/// opposite one. Always laid out left to right, like a real card.
class PlayingCardView extends StatelessWidget {
  const PlayingCardView({
    required this.card,
    this.width = 56,
    this.dimmed = false,
    this.selected = false,
    super.key,
  });

  final PlayingCard card;
  final double width;

  /// Not playable now: drawn faded.
  final bool dimmed;

  /// Chosen and waiting for the second tap: outlined in gold.
  final bool selected;

  /// Height to width of every card.
  static const double aspect = 82 / 56;

  @override
  Widget build(BuildContext context) {
    final color = card.suit.isRed ? LammaColors.redSuit : LammaColors.ink;
    final scale = width / 56;
    return Semantics(
      label: '${card.rankLabel} ${card.suit.symbol}',
      child: Opacity(
        opacity: dimmed ? 0.55 : 1,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Container(
            width: width,
            height: width * aspect,
            decoration: BoxDecoration(
              color: LammaColors.surface,
              borderRadius: BorderRadius.circular(8 * scale),
              border: Border.all(
                color: selected ? LammaColors.gold : const Color(0xFFC9C2B2),
                width: selected ? 2.5 : 1,
              ),
              boxShadow: const [
                BoxShadow(color: Color(0x40000000), offset: Offset(-2, 2), blurRadius: 6),
              ],
            ),
            padding: EdgeInsets.fromLTRB(5 * scale, 3 * scale, 5 * scale, 4 * scale),
            child: ExcludeSemantics(
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    top: 0,
                    child: Column(
                      children: [
                        Text(
                          card.rankLabel,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            color: color,
                            fontSize: 17 * scale,
                            fontWeight: FontWeight.w700,
                            height: 1.05,
                            letterSpacing: card.rank == 10 ? -1 : 0,
                            decoration: TextDecoration.none,
                          ),
                        ),
                        SuitIcon(card.suit, size: 13 * scale, color: color),
                      ],
                    ),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: SuitIcon(card.suit, size: 22 * scale, color: color),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

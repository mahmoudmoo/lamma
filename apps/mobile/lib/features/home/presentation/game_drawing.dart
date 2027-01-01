import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/presentation/playing_card_view.dart';

/// The picture on a game's card: the app's own playing cards, with a coin that asks "5?" for
/// Estimation (say how many tricks you will take) and a crown for Tarneeb (the trump suit rules).
///
/// It scales to the width it is given, and says nothing to screen readers.
class GameDrawing extends StatelessWidget {
  const GameDrawing(this.game, {super.key});

  final GameType game;

  static const _size = Size(180, 132);
  static const _cardWidth = 60.0;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: AspectRatio(
        aspectRatio: _size.aspectRatio,
        child: FittedBox(
          // Part of the picture, not text to read: it does not grow with the text size.
          child: MediaQuery.withNoTextScaling(
            child: SizedBox.fromSize(
              size: _size,
              // Cards do not mirror in Arabic.
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: switch (game) {
                    GameType.estimation => [
                      _card(44, 82, -14, 13, Suit.hearts),
                      _card(136, 82, 14, 10, Suit.diamonds),
                      _card(90, 72, 0, 14, Suit.spades),
                      Positioned(
                        left: 127,
                        top: 2,
                        child: _Coin(context.l10n.homeEstimationCoin, Directionality.of(context)),
                      ),
                    ],
                    // Trix: the K♥ between two queens.
                    GameType.trix => [
                      _card(52, 84, -14, 12, Suit.spades),
                      _card(128, 84, 14, 12, Suit.diamonds),
                      _card(90, 74, 0, 13, Suit.hearts),
                    ],
                    GameType.tarneeb => [
                      _card(65, 84, -9, 14, Suit.spades),
                      _card(115, 84, 9, 13, Suit.spades),
                      const Positioned(
                        left: 65,
                        top: 0,
                        child: CustomPaint(size: Size(50, 34), painter: _CrownPainter()),
                      ),
                    ],
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// A card with its middle at [x], [y].
  static Widget _card(double x, double y, double degrees, int rank, Suit suit) => Positioned(
    left: x - _cardWidth / 2,
    top: y - _cardWidth * PlayingCardView.aspect / 2,
    child: Transform.rotate(
      angle: degrees * math.pi / 180,
      child: PlayingCardView(card: PlayingCard(suit.index * 13 + rank - 2), width: _cardWidth),
    ),
  );
}

const _gold = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0xFFF6C869), LammaColors.gold],
);

class _Coin extends StatelessWidget {
  const _Coin(this.text, this.direction);

  final String text;

  /// The language's own: the drawing around the coin is always left to right.
  final TextDirection direction;

  @override
  Widget build(BuildContext context) => Container(
    width: 42,
    height: 42,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: _gold,
      border: Border.all(color: const Color(0xFFB87E1F), width: 1.5),
      boxShadow: const [BoxShadow(color: Color(0x40000000), offset: Offset(0, 2), blurRadius: 5)],
    ),
    child: Text(
      text,
      textDirection: direction,
      style: const TextStyle(
        color: LammaColors.ink,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        height: 1.1,
      ),
    ),
  );
}

class _CrownPainter extends CustomPainter {
  const _CrownPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 50, size.height / 34);
    final crown =
        Path()
          ..moveTo(6, 32)
          ..lineTo(3, 10)
          ..lineTo(15, 19)
          ..lineTo(25, 5)
          ..lineTo(35, 19)
          ..lineTo(47, 10)
          ..lineTo(44, 32)
          ..close();
    final edge =
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 1.5
          ..color = const Color(0xFFB87E1F);
    final fill = Paint()..shader = _gold.createShader(const Rect.fromLTWH(0, 0, 50, 34));
    canvas
      ..drawShadow(crown, const Color(0xFF000000), 2, true)
      ..drawPath(crown, fill)
      ..drawPath(crown, edge)
      ..drawLine(const Offset(5.5, 26), const Offset(44.5, 26), edge);
    for (final tip in const [Offset(3, 9), Offset(25, 4), Offset(47, 9)]) {
      canvas
        ..drawCircle(tip, 2.8, fill)
        ..drawCircle(tip, 2.8, edge);
    }
  }

  @override
  bool shouldRepaint(_CrownPainter old) => false;
}

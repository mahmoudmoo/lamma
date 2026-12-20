import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/features/match/domain/playing_card.dart';

/// A suit sign drawn as a vector, so it looks the same on every phone and in every font.
class SuitIcon extends StatelessWidget {
  const SuitIcon(this.suit, {this.size = 16, this.color, super.key});

  final Suit suit;
  final double size;

  /// Defaults to red for ♥ ♦ and ink for ♠ ♣.
  final Color? color;

  @override
  Widget build(BuildContext context) => Semantics(
    label: suit.symbol,
    child: CustomPaint(
      size: Size.square(size),
      painter: _SuitPainter(suit, color ?? (suit.isRed ? LammaColors.redSuit : LammaColors.ink)),
    ),
  );
}

class _SuitPainter extends CustomPainter {
  const _SuitPainter(this.suit, this.color);

  final Suit suit;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..scale(size.width / 24, size.height / 24)
      ..drawPath(pathOf(suit), Paint()..color = color);
  }

  static Path pathOf(Suit suit) => switch (suit) {
    Suit.hearts =>
      Path()
        ..moveTo(12, 21.5)
        ..cubicTo(5, 16, 1.5, 12.5, 1.5, 8)
        ..cubicTo(1.5, 4.8, 4, 2.5, 7, 2.5)
        ..cubicTo(9.2, 2.5, 11, 3.8, 12, 5.8)
        ..cubicTo(13, 3.8, 14.8, 2.5, 17, 2.5)
        ..cubicTo(20, 2.5, 22.5, 4.8, 22.5, 8)
        ..cubicTo(22.5, 12.5, 19, 16, 12, 21.5)
        ..close(),
    Suit.diamonds =>
      Path()
        ..moveTo(12, 1.5)
        ..quadraticBezierTo(16, 7.5, 20, 12)
        ..quadraticBezierTo(16, 16.5, 12, 22.5)
        ..quadraticBezierTo(8, 16.5, 4, 12)
        ..quadraticBezierTo(8, 7.5, 12, 1.5)
        ..close(),
    Suit.spades =>
      Path()
        ..moveTo(12, 1.5)
        ..cubicTo(17, 6.5, 22, 10, 22, 14)
        ..cubicTo(22, 17, 19.6, 18.8, 17.2, 18.8)
        ..cubicTo(15.6, 18.8, 14.2, 18, 13.3, 16.8)
        ..lineTo(14.6, 22.5)
        ..lineTo(9.4, 22.5)
        ..lineTo(10.7, 16.8)
        ..cubicTo(9.8, 18, 8.4, 18.8, 6.8, 18.8)
        ..cubicTo(4.4, 18.8, 2, 17, 2, 14)
        ..cubicTo(2, 10, 7, 6.5, 12, 1.5)
        ..close(),
    Suit.clubs =>
      Path()
        ..addOval(Rect.fromCircle(center: const Offset(12, 6.8), radius: 5))
        ..addOval(Rect.fromCircle(center: const Offset(6.6, 14), radius: 5))
        ..addOval(Rect.fromCircle(center: const Offset(17.4, 14), radius: 5))
        ..addRect(const Rect.fromLTWH(10.6, 9, 2.8, 6))
        ..moveTo(11, 15)
        ..lineTo(9.4, 22.5)
        ..lineTo(14.6, 22.5)
        ..lineTo(13, 15)
        ..close(),
  };

  @override
  bool shouldRepaint(_SuitPainter old) => old.suit != suit || old.color != color;
}

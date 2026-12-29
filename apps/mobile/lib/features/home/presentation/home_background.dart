import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/features/looks/domain/look_drawing.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/presentation/suit_icon.dart';

/// The content of the dark home keeps to the middle of a wide window.
const homeMaxWidth = 640.0;

/// The table behind the dark home (preview: home 3): the classic felt's cloth in a deeper green, with
/// two soft circles behind the game cards and large, faint suits around them.
///
/// Text is written straight on it, so it keeps to the brightness limit in `look_drawing.dart`.
void paintHomeBackground(Canvas canvas, Size size, EdgeInsets safe) {
  final area = Offset.zero & size;
  canvas.drawRect(area, fillOf(LammaColors.feltDark));
  final centre = Offset(size.width / 2, safe.top + math.min(size.height * 0.4, 340));
  final radius = math.min(size.width * 0.8, 520).toDouble();
  canvas
    ..drawCircle(centre, radius, fillOf(LammaColors.feltLight.withValues(alpha: 0.42)))
    ..drawCircle(centre, radius * 0.62, fillOf(LammaColors.feltLight.withValues(alpha: 0.42)));

  void suit(Suit suit, Offset at, double side, double turn) {
    canvas
      ..save()
      ..translate(centre.dx + at.dx, centre.dy + at.dy)
      ..rotate(turn)
      ..scale(side / 24)
      ..translate(-12, -12)
      ..drawPath(suitPath(suit), fillOf(const Color(0x0FFFFFFF)))
      ..restore();
  }

  // The room on each side of the content.
  final beside = (size.width - homeMaxWidth) / 2;
  if (beside < 180) {
    final side = radius * 0.62;
    suit(Suit.diamonds, Offset(radius * 0.46, -radius * 0.72), side, 0.12);
    suit(Suit.clubs, Offset(-radius * 0.46, radius * 0.98), side, -0.12);
  } else {
    final side = math.min<double>(beside * 0.75, 320);
    final x = (homeMaxWidth + beside) / 2;
    suit(Suit.spades, Offset(-x, -side * 0.45), side, -0.16);
    suit(Suit.diamonds, Offset(x, -side * 0.5), side, 0.12);
    suit(Suit.clubs, Offset(-x, side), side, -0.12);
    suit(Suit.hearts, Offset(x, side * 1.05), side, 0.14);
  }
  paintCloth(canvas, area);
  paintDarkEdges(canvas, size, const Color(0x9904271C));
}

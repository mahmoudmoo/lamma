import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:lamma/features/looks/domain/look_drawing.dart';

/// Football stadium (preview: look 11): a mown pitch at night under the floodlights. No real team or
/// brand is shown.
void paintFootballStadium(Canvas canvas, Size size, EdgeInsets safe) {
  final area = Offset.zero & size;
  final middle = TableCentre(size);
  final unit = middle.unit;
  canvas.drawRect(area, fillOf(const Color(0xFF1B5627)));
  final band = size.height / 8;
  for (var i = 1; i < 8; i += 2) {
    canvas.drawRect(Rect.fromLTWH(0, i * band, size.width, band), fillOf(const Color(0xFF13431D)));
  }
  _paintGrass(canvas, size);
  paintGlow(canvas, middle.centre, middle.radius * 2, const Color(0x332F8F3E));
  paintDarkEdges(canvas, size, const Color(0xB3051A0A));

  // Chalk, dimmed by the night; only the touchline at the edge is bright.
  const chalk = Color(0xFF5A655B);
  final line = strokeOf(chalk, 2);
  final centre = middle.centre;
  canvas
    ..drawLine(Offset(6, centre.dy), Offset(size.width - 6, centre.dy), line)
    ..drawCircle(centre, 58 * unit, line)
    ..drawCircle(centre, 3.5 * unit, fillOf(chalk));
  final pitch = safe.deflateRect(area).deflate(5);
  for (final top in const [true, false]) {
    canvas
      ..save()
      ..translate(size.width / 2, top ? pitch.top : pitch.bottom)
      ..scale(1, top ? 1 : -1)
      ..drawRect(Rect.fromLTRB(-58 * unit, 0, 58 * unit, 62 * unit), line)
      ..drawRect(Rect.fromLTRB(-28 * unit, 0, 28 * unit, 24 * unit), line)
      ..drawCircle(Offset(0, 44 * unit), 2 * unit, fillOf(chalk))
      ..drawArc(
        Rect.fromCircle(center: Offset(0, 44 * unit), radius: 30 * unit),
        math.asin(0.6),
        math.pi - 2 * math.asin(0.6),
        false,
        line,
      )
      ..restore();
  }
  if (pitch.shortestSide > 40) {
    canvas.drawRect(pitch, strokeOf(const Color(0xCCFFFFFF), 2));
    for (final (at, start) in [
      (pitch.topLeft, 0.0),
      (pitch.topRight, math.pi / 2),
      (pitch.bottomRight, math.pi),
      (pitch.bottomLeft, math.pi * 1.5),
    ]) {
      canvas.drawArc(
        Rect.fromCircle(center: at, radius: 9 * unit),
        start,
        math.pi / 2,
        false,
        line,
      );
    }
  }
}

/// Short blades, darker and lighter than the pitch.
void _paintGrass(Canvas canvas, Size size) {
  final random = math.Random(11);
  final count = (size.width * size.height / 45).round();
  for (final (dark, blades) in [(true, Path()), (false, Path())]) {
    for (var i = 0; i < count / 2; i++) {
      blades
        ..moveTo(random.nextDouble() * size.width, random.nextDouble() * size.height)
        ..relativeLineTo((random.nextDouble() - 0.5) * 2, -2 - random.nextDouble() * 3);
    }
    canvas.drawPath(
      blades,
      strokeOf(dark ? const Color(0x38000000) : const Color(0x1C7FC98A), 0.8),
    );
  }
}

/// Red with a football.
void paintFootballStadiumCardBack(Canvas canvas, Size size) {
  const white = Color(0xFFFFFFFF);
  const ink = Color(0xFF1B1F1D);
  paintCardBack(canvas, size, const Color(0xFFA32D2D), (canvas, half) {
    for (var i = -2; i <= 2; i++) {
      canvas.drawRect(
        Rect.fromLTWH(i * 10 - 2.5, -half.height, 5, half.height * 2),
        fillOf(const Color(0xFF8C2323)),
      );
    }
    paintCardBackBorder(canvas, half, white);
    const radius = 15.0;
    final ball = Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: radius));
    canvas
      ..drawPath(ball, fillOf(white))
      ..save()
      ..clipPath(ball)
      ..drawPath(_pentagon(5.6), fillOf(ink));
    around(canvas, 5, () {
      canvas
        ..drawLine(const Offset(0, -5), const Offset(0, -10.5), strokeOf(ink, 1.1))
        ..drawPath(_pentagon(5).shift(const Offset(0, 15)), fillOf(ink));
    });
    canvas
      ..restore()
      ..drawPath(ball, strokeOf(ink, 1));
  });
}

Path _pentagon(double radius) => polygonOf([
  for (var i = 0; i < 5; i++) Offset.fromDirection(i * 2 * math.pi / 5 - math.pi / 2, radius),
]);

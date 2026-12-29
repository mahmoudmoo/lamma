import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:lamma/features/looks/domain/look_drawing.dart';

/// Space (preview: look 12): two nebulas, stars, a ringed planet and a small blue one.
void paintSpace(Canvas canvas, Size size, EdgeInsets safe) {
  final area = Offset.zero & size;
  final middle = TableCentre(size);
  final unit = middle.unit;
  canvas.drawRect(area, fillOf(const Color(0xFF120E2B)));
  void nebula(double x, double y, Color color) {
    canvas
      ..save()
      ..translate(size.width * x, size.height * y)
      ..rotate(-25 * math.pi / 180);
    for (final (scale, alpha) in const [(1.0, 0.4), (0.62, 0.45)]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: size.width * 1.1 * scale,
          height: size.height * 0.27 * scale,
        ),
        fillOf(color.withValues(alpha: alpha))
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 26 * unit * scale),
      );
    }
    canvas.restore();
  }

  nebula(0.25, 0.3, const Color(0xFF55309A));
  nebula(0.78, 0.7, const Color(0xFF1F5E8C));
  paintDarkEdges(canvas, size, const Color(0x99070514));
  paintStars(canvas, area, 12, const Color(0xFF60607A));
  // A few larger stars with rays.
  final random = math.Random(13);
  for (var i = 0; i < 9; i++) {
    final at = Offset(random.nextDouble() * size.width, random.nextDouble() * size.height);
    canvas.drawPath(
      starOf(4.5 * unit, points: 4, inner: 0.22).shift(at),
      fillOf(const Color(0xFF60607A)),
    );
  }
  middle.draw(
    canvas,
    () => paintDashedCircle(canvas, 82, 90, strokeOf(const Color(0xFF4B4768), 1.2)),
  );

  void at(double x, double y, double scale, VoidCallback paint) {
    canvas
      ..save()
      ..translate(size.width * x, size.height * y)
      ..scale(unit * scale);
    paint();
    canvas.restore();
  }

  at(
    0.8,
    0.275,
    1,
    () => _paintPlanet(
      canvas,
      light: const Color(0xFF8A5227),
      dark: const Color(0xFF3A1C10),
      band: const Color(0xFF6A3718),
      ring: const Color(0xFF6E6048),
    ),
  );
  at(0.16, 0.63, 1, () {
    canvas.drawCircle(Offset.zero, 11, _ball(11, const Color(0xFF3F6580), const Color(0xFF122437)));
  });
}

/// A ball lit from the upper left.
Paint _ball(double radius, Color light, Color dark) =>
    Paint()
      ..shader = ui.Gradient.radial(
        Offset(-radius * 0.35, -radius * 0.4),
        radius * 1.5,
        [light, dark],
        const [0.1, 1],
      );

/// A banded planet of radius 19 around the origin, with a tilted ring that passes behind it.
void _paintPlanet(
  Canvas canvas, {
  required Color light,
  required Color dark,
  required Color band,
  required Color ring,
}) {
  const radius = 19.0;
  final circle = Rect.fromCenter(center: Offset.zero, width: 66, height: 15);
  final disc = Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: radius));
  canvas
    ..save()
    ..rotate(-18 * math.pi / 180)
    ..drawArc(circle, math.pi, math.pi, false, strokeOf(ring, 2.4))
    ..drawPath(disc, _ball(radius, light, dark))
    ..save()
    ..clipPath(disc);
  for (final (y, width) in const [(-9.0, 2.6), (-3.0, 1.6), (9.0, 3.0)]) {
    canvas.drawArc(
      Rect.fromCenter(center: Offset(0, y - 3), width: 46, height: 10),
      0,
      math.pi,
      false,
      strokeOf(band.withValues(alpha: 0.7), width),
    );
  }
  canvas
    ..restore()
    ..drawArc(circle, 0, math.pi, false, strokeOf(ring, 2.4))
    ..restore();
}

/// Violet with the ringed planet and stars.
void paintSpaceCardBack(Canvas canvas, Size size) {
  const gold = Color(0xFFF0B94D);
  paintCardBack(canvas, size, const Color(0xFF3C2A86), (canvas, half) {
    paintCardBackBorder(canvas, half, gold);
    for (final (x, y, radius) in const [
      (-13.0, -24.0, 3.6),
      (12.0, -18.0, 2.4),
      (-12.0, 19.0, 2.4),
      (13.0, 25.0, 3.6),
      (1.0, -28.0, 1.6),
      (-3.0, 28.0, 1.6),
    ]) {
      canvas.drawPath(
        starOf(radius, points: 4, inner: 0.35).shift(Offset(x, y)),
        fillOf(const Color(0xFFFFFFFF)),
      );
    }
    canvas.scale(0.58);
    _paintPlanet(
      canvas,
      light: const Color(0xFFF2A35F),
      dark: const Color(0xFF9A4A1E),
      band: const Color(0xFFB5622B),
      ring: const Color(0xFFF5D9A8),
    );
  });
}

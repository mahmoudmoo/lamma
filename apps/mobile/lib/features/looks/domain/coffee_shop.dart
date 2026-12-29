import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:lamma/features/looks/domain/look_drawing.dart';

const _groove = Color(0xFF1C0E05);
const _engraving = Color(0xB3301D07);

/// Coffee shop (preview: look 2): an old wooden table with a round engraved brass tray on it.
void paintCoffeeShop(Canvas canvas, Size size, EdgeInsets safe) {
  final middle = TableCentre(size);
  _paintPlanks(canvas, size, 42 * middle.unit);
  paintDarkEdges(canvas, size, const Color(0xCC180B03));
  middle.draw(canvas, () => _paintTray(canvas));
}

void _paintPlanks(Canvas canvas, Size size, double width) {
  // Seeded: the wood is the same on every start.
  final random = math.Random(79);
  final first = (size.width / 2) % width - width;
  for (var left = first; left < size.width; left += width) {
    final plank = Rect.fromLTWH(left, 0, width, size.height);
    final shade =
        Color.lerp(const Color(0xFF55301A), const Color(0xFF663D1F), random.nextDouble())!;
    canvas
      ..save()
      ..clipRect(plank)
      ..drawRect(plank, fillOf(shade));
    // The grain runs along the plank and bends a little; it is denser on one side.
    final lean = random.nextDouble() * width;
    for (var i = 0; i < 26; i++) {
      final x = left + width * random.nextDouble();
      final bend = (random.nextDouble() - 0.5) * width * 0.3;
      final near = 1 - (x - left - lean).abs() / width;
      canvas.drawPath(
        Path()
          ..moveTo(x, 0)
          ..cubicTo(
            x + bend,
            size.height * 0.3,
            x - bend,
            size.height * 0.65,
            x + bend / 2,
            size.height,
          ),
        strokeOf(
          (i % 4 == 0 ? const Color(0xFF7A4A26) : _groove).withValues(alpha: 0.1 + near * 0.28),
          0.6 + random.nextDouble() * 1.4,
        ),
      );
    }
    final knot = Offset(left + width * 0.5, size.height * random.nextDouble());
    for (var ring = 1; ring < 5; ring++) {
      canvas.drawOval(
        Rect.fromCenter(center: knot, width: width * 0.06 * ring, height: width * 0.17 * ring),
        strokeOf(_groove.withValues(alpha: 0.42 - ring * 0.07), 1.2),
      );
    }
    canvas
      ..restore()
      ..drawLine(plank.topLeft, plank.bottomLeft, strokeOf(_groove, 2))
      ..drawLine(
        plank.topLeft.translate(1.6, 0),
        plank.bottomLeft.translate(1.6, 0),
        strokeOf(const Color(0x33A66A38), 1),
      );
  }
}

void _paintTray(Canvas canvas) {
  const edge = 82.0;
  canvas
    ..drawCircle(
      const Offset(0, 5),
      edge + 1,
      fillOf(const Color(0xB3000000))..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    )
    ..drawCircle(
      Offset.zero,
      edge,
      // Hammered metal catches the light in several directions.
      Paint()
        ..shader = ui.Gradient.sweep(
          Offset.zero,
          const [
            Color(0xFF7B5B22),
            Color(0xFF5F4418),
            Color(0xFF7B5B22),
            Color(0xFF62471A),
            Color(0xFF7B5B22),
            Color(0xFF5A4016),
            Color(0xFF7B5B22),
          ],
          const [0, 0.14, 0.32, 0.5, 0.66, 0.85, 1],
        ),
    )
    // The raised rim.
    ..drawCircle(Offset.zero, edge - 0.8, strokeOf(const Color(0xFF7E5E25), 1.6))
    ..drawCircle(Offset.zero, edge - 9, strokeOf(const Color(0xFF38240A), 1.4))
    ..drawCircle(Offset.zero, edge - 10.4, strokeOf(const Color(0xFF7E5E25), 0.9))
    ..drawCircle(Offset.zero, edge - 24, strokeOf(_engraving, 0.8))
    ..drawCircle(Offset.zero, 24, strokeOf(_engraving, 0.8));
  paintDashedCircle(canvas, edge - 4.8, 60, strokeOf(_engraving, 3.4), part: 0.45);
  final line = strokeOf(_engraving, 0.9);
  around(canvas, 16, () {
    canvas
      ..drawOval(Rect.fromCenter(center: const Offset(0, -41), width: 13, height: 32), line)
      ..drawOval(Rect.fromCenter(center: const Offset(0, -41), width: 5, height: 18), line)
      ..drawCircle(const Offset(0, -64.5), 3.2, line);
  });
  canvas
    ..drawPath(starOf(21), line)
    ..drawPath(starOf(12), line);
}

/// Teal with a brass rosette, like the tray.
void paintCoffeeShopCardBack(Canvas canvas, Size size) {
  const brass = Color(0xFFE8C07A);
  paintCardBack(canvas, size, const Color(0xFF1F5C66), (canvas, half) {
    paintCardBackBorder(canvas, half, brass);
    canvas
      ..drawCircle(Offset.zero, 18, strokeOf(brass, 1))
      ..drawCircle(Offset.zero, 4, fillOf(brass));
    around(canvas, 12, () {
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(0, -10.5), width: 5, height: 12),
        strokeOf(brass, 0.9),
      );
    });
    for (final y in [-half.height + 10, half.height - 10]) {
      canvas.drawCircle(Offset(0, y), 2.4, fillOf(brass));
    }
  });
}

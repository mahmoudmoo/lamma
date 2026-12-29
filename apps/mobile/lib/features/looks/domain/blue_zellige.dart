import 'package:flutter/widgets.dart';
import 'package:lamma/features/looks/domain/look_drawing.dart';

const _gold = Color(0xFF735B32);

/// Blue zellige (preview: look 13): Moroccan tiles around a plain blue circle with a gold star of
/// crossed squares. The tiles stay close to each other in tone, so cards and names stand out.
void paintBlueZellige(Canvas canvas, Size size, EdgeInsets safe) {
  final area = Offset.zero & size;
  final middle = TableCentre(size);
  canvas.drawRect(area, fillOf(const Color(0xFF0F4164)));
  final step = 42 * middle.unit;
  final columns = (size.width / 2 / step).ceil();
  final rows = (size.height / 2 / step).ceil() + 1;
  for (var row = -rows; row <= rows; row++) {
    for (var column = -columns; column <= columns; column++) {
      canvas
        ..save()
        ..translate(middle.centre.dx + column * step, middle.centre.dy + row * step)
        ..scale(middle.unit);
      _paintTile(canvas);
      canvas.restore();
    }
  }
  paintDarkEdges(canvas, size, const Color(0xBF04182A));
  middle.draw(canvas, () => _paintMiddle(canvas));
  paintFrame(canvas, size, safe, const Color(0xCCF2D08A));
}

void _paintTile(Canvas canvas) {
  const grout = Color(0xFF0A2C45);
  canvas
    // The cross between four stars.
    ..drawPath(
      starOf(9, points: 4, inner: 0.6).shift(const Offset(21, 21)),
      fillOf(const Color(0xFF17587F)),
    )
    ..drawPath(starOf(9, points: 4, inner: 0.6).shift(const Offset(21, 21)), strokeOf(grout, 0.7))
    ..drawPath(starOf(19.8), fillOf(const Color(0xFF295672)))
    ..drawPath(starOf(19.8), strokeOf(grout, 1))
    ..drawPath(starOf(11.3), fillOf(const Color(0xFF145F5E)))
    ..drawPath(starOf(11.3), strokeOf(grout, 0.8))
    // Glaze: the upper half of each star catches a little light.
    ..drawPath(
      Path.combine(
        PathOperation.intersect,
        starOf(10.4),
        Path()..addRect(const Rect.fromLTRB(-12, -12, 12, -1)),
      ),
      fillOf(const Color(0x0FFFFFFF)),
    )
    ..drawCircle(Offset.zero, 3.4, fillOf(_gold));
}

void _paintMiddle(Canvas canvas) {
  canvas
    ..drawCircle(
      const Offset(0, 3),
      86,
      fillOf(const Color(0x99000000))..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    )
    ..drawCircle(Offset.zero, 84, fillOf(const Color(0xFF0A324E)));
  paintGlow(canvas, Offset.zero, 80, const Color(0x66185B84));
  around(canvas, 32, () {
    canvas.drawPath(
      polygonOf(const [Offset(0, -82), Offset(4, -78), Offset(0, -74), Offset(-4, -78)]),
      fillOf(const Color(0xFF145F5E)),
    );
  });
  canvas
    ..drawCircle(Offset.zero, 84, strokeOf(_gold, 2.4))
    ..drawCircle(Offset.zero, 72, strokeOf(_gold, 1));
  // Four crossed squares.
  around(
    canvas,
    16,
    () => canvas.drawLine(
      const Offset(-47, -47),
      const Offset(47, -47),
      strokeOf(const Color(0xFF55564B), 0.9),
    ),
  );
  canvas
    ..drawPath(starOf(26), fillOf(const Color(0xFF145F5E)))
    ..drawPath(starOf(26), strokeOf(_gold, 1))
    ..drawPath(starOf(13), fillOf(const Color(0xFF0A324E)));
}

/// Terracotta with a star tile.
void paintBlueZelligeCardBack(Canvas canvas, Size size) {
  const gold = Color(0xFFF2D08A);
  const clay = Color(0xFFC2593B);
  const blue = Color(0xFF0F4C75);
  paintCardBack(canvas, size, clay, (canvas, half) {
    for (var row = -2; row <= 2; row++) {
      for (var column = -1; column <= 1; column++) {
        final at = Offset(column * 22, row * 18.5);
        canvas.drawPath(starOf(9).shift(at), strokeOf(const Color(0xFFE59A7C), 0.8));
      }
    }
    paintCardBackBorder(canvas, half, gold);
    canvas
      ..drawPath(starOf(18), fillOf(clay))
      ..drawPath(starOf(18), strokeOf(gold, 1.2))
      ..drawPath(starOf(13.5), fillOf(blue))
      ..drawPath(starOf(8.5), fillOf(const Color(0xFF1D9E9A)))
      ..drawCircle(Offset.zero, 3, fillOf(gold));
  });
}

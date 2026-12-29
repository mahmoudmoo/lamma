import 'package:flutter/widgets.dart';
import 'package:lamma/features/looks/domain/look_drawing.dart';

const _line = Color(0xFF5E4F3E);

/// Ramadan night (preview: look 3): lit lanterns hanging in a starry blue night, and a star of
/// crossed squares under the cards.
void paintRamadanNight(Canvas canvas, Size size, EdgeInsets safe) {
  final area = Offset.zero & size;
  final middle = TableCentre(size);
  canvas.drawRect(area, fillOf(const Color(0xFF1B2350)));
  paintGlow(canvas, middle.centre, middle.radius * 1.9, const Color(0xCC34428A));
  paintDarkEdges(canvas, size, const Color(0xD9080B22));
  paintStars(canvas, area, 3, const Color(0xFF595E7D));
  middle.draw(canvas, () {
    around(canvas, 32, () => canvas.drawLine(_corner, _nextCorner, strokeOf(_line, 0.8)));
    canvas
      ..drawCircle(Offset.zero, 76, strokeOf(_line, 1.4))
      ..drawCircle(Offset.zero, 80, strokeOf(_line, 0.6));
  });
  // Below the header, on both sides of the seat at the top.
  for (final (x, y, scale) in const [(0.12, 0.25, 1.5), (0.29, 0.18, 1.1), (0.87, 0.23, 1.4)]) {
    final at = Offset(size.width * x, size.height * y);
    canvas.drawLine(Offset(at.dx, 0), at, strokeOf(const Color(0xFF6A5230), 1.2));
    final unit = middle.unit * scale;
    paintGlow(canvas, at.translate(0, 15 * unit), 32 * unit, const Color(0x59B07A28));
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(unit);
    _paintLantern(canvas, metal: const Color(0xFF7A5A22), glass: const Color(0xFF7E4A12));
    canvas.restore();
  }
}

/// The sides of eight squares, turned a little from each other.
const _corner = Offset(-50, -50);
const _nextCorner = Offset(50, -50);

/// A tin lantern 30 units tall that hangs from the origin.
void _paintLantern(Canvas canvas, {required Color metal, required Color glass}) {
  final tin = fillOf(metal);
  final body = polygonOf(const [
    Offset(-6, 9),
    Offset(6, 9),
    Offset(8, 14),
    Offset(5.5, 26),
    Offset(-5.5, 26),
    Offset(-8, 14),
  ]);
  const bars = Color(0xFF3D1C08);
  canvas
    ..drawCircle(const Offset(0, 1.6), 1.6, strokeOf(metal, 0.9))
    ..drawPath(
      Path()
        ..moveTo(-6.5, 9)
        ..quadraticBezierTo(-5, 4.5, 0, 3)
        ..quadraticBezierTo(5, 4.5, 6.5, 9)
        ..close(),
      tin,
    )
    ..drawPath(body, fillOf(glass))
    ..save()
    ..clipPath(body);
  paintGlow(canvas, const Offset(0, 18), 7, metal);
  canvas
    ..restore()
    ..drawLine(const Offset(-2.4, 9), const Offset(-2.4, 26), strokeOf(bars, 0.8))
    ..drawLine(const Offset(2.4, 9), const Offset(2.4, 26), strokeOf(bars, 0.8))
    ..drawLine(const Offset(-8, 14), const Offset(8, 14), strokeOf(bars, 0.9))
    ..drawPath(body, strokeOf(metal, 1.1))
    ..drawRect(const Rect.fromLTRB(-6.5, 25.6, 6.5, 28), tin)
    ..drawCircle(const Offset(0, 29.6), 1.4, tin);
}

/// Purple with a gold lantern under a crescent.
void paintRamadanNightCardBack(Canvas canvas, Size size) {
  const gold = Color(0xFFF0B94D);
  paintCardBack(canvas, size, const Color(0xFF6A2C70), (canvas, half) {
    paintCardBackBorder(canvas, half, gold);
    canvas
      ..save()
      ..translate(0, -21)
      ..drawPath(crescentOf(6.5), fillOf(gold))
      ..translate(0, 10)
      ..scale(1.25);
    _paintLantern(canvas, metal: gold, glass: const Color(0xFFD9822B));
    canvas.restore();
    for (final (x, y) in const [(-14.0, -20.0), (14.0, -20.0), (-15.0, 6.0), (15.0, 6.0)]) {
      canvas.drawPath(starOf(2.6, points: 4, inner: 0.4).shift(Offset(x, y)), fillOf(gold));
    }
  });
}

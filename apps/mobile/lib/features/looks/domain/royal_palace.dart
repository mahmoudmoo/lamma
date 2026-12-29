import 'package:flutter/widgets.dart';
import 'package:lamma/features/looks/domain/look_drawing.dart';

const _gold = Color(0xFF7D5E22);

/// Royal palace (preview: look 7): purple damask inside a double gold frame, and a crown on the foot
/// of a dark oval.
void paintRoyalPalace(Canvas canvas, Size size, EdgeInsets safe) {
  final area = Offset.zero & size;
  final middle = TableCentre(size);
  canvas.drawRect(area, fillOf(const Color(0xFF43164A)));
  final across = 32 * middle.unit;
  final down = 34 * middle.unit;
  final columns = (size.width / 2 / across).ceil() + 1;
  final rows = (size.height / 2 / down).ceil() + 1;
  for (var row = -rows; row <= rows; row++) {
    for (var column = -columns; column <= columns; column++) {
      canvas
        ..save()
        ..translate(
          middle.centre.dx + (column + (row.isOdd ? 0.5 : 0)) * across,
          middle.centre.dy + row * down,
        )
        ..scale(middle.unit);
      _paintDamask(canvas);
      canvas.restore();
    }
  }
  paintCloth(canvas, area);
  paintGlow(canvas, middle.centre, middle.radius * 1.8, const Color(0x336B2A73));
  paintDarkEdges(canvas, size, const Color(0xCC1A051E));
  middle.draw(canvas, () {
    Rect oval(double inset) =>
        Rect.fromCenter(center: Offset.zero, width: 156 - inset * 2, height: 180 - inset * 2);
    canvas
      ..drawOval(oval(0), fillOf(const Color(0xE6230928)))
      ..drawOval(oval(0), strokeOf(_gold, 1.8))
      ..drawOval(oval(5), strokeOf(const Color(0xFF5A4030), 0.8))
      ..translate(0, 97);
    _paintCrown(canvas, gold: _gold, dark: const Color(0xFF4A3412), jewel: const Color(0xFF8E2A3E));
  });
  paintFrame(canvas, size, safe, const Color(0xFFE8C15A), inset: 4.5, width: 2);
  paintFrame(canvas, size, safe, _gold, inset: 10, width: 1);
}

/// A lozenge of leaves, close to the purple under it.
void _paintDamask(Canvas canvas) {
  const light = Color(0xFF562060);
  Path leaf(double width, double height) =>
      Path()
        ..moveTo(0, -height)
        ..quadraticBezierTo(width * 0.35, -height * 0.35, width, 0)
        ..quadraticBezierTo(width * 0.35, height * 0.35, 0, height)
        ..quadraticBezierTo(-width * 0.35, height * 0.35, -width, 0)
        ..quadraticBezierTo(-width * 0.35, -height * 0.35, 0, -height);
  canvas
    ..drawPath(
      polygonOf(const [Offset(0, -14), Offset(9.5, 0), Offset(0, 14), Offset(-9.5, 0)]),
      fillOf(light),
    )
    ..drawPath(leaf(7.5, 11), fillOf(const Color(0xFF3E1445)))
    ..drawPath(leaf(3.4, 5.5), fillOf(light));
}

/// A crown 32 units wide that stands on the origin.
void _paintCrown(Canvas canvas, {required Color gold, required Color dark, required Color jewel}) {
  final crown = polygonOf(const [
    Offset(-14, 0),
    Offset(-17, -19),
    Offset(-7.5, -10),
    Offset(0, -24),
    Offset(7.5, -10),
    Offset(17, -19),
    Offset(14, 0),
  ]);
  canvas
    ..drawPath(crown.shift(const Offset(0, 1.6)), fillOf(const Color(0x80000000)))
    ..drawPath(crown, fillOf(gold))
    ..drawPath(crown, strokeOf(dark, 0.8))
    ..drawLine(const Offset(-14.6, -5), const Offset(14.6, -5), strokeOf(dark, 0.9));
  for (final tip in const [Offset(-17, -20), Offset(0, -25.5), Offset(17, -20)]) {
    canvas.drawCircle(tip, 2.4, fillOf(gold));
  }
  for (final x in const [-8.5, 0.0, 8.5]) {
    canvas.drawCircle(Offset(x, -2.4), 1.5, fillOf(jewel));
  }
}

/// Almost black purple with two gold lines and the crown.
void paintRoyalPalaceCardBack(Canvas canvas, Size size) {
  const gold = Color(0xFFE8C15A);
  paintCardBack(canvas, size, const Color(0xFF2C0B32), (canvas, half) {
    for (var y = -36.0; y <= 36; y += 12) {
      for (var x = -24.0; x <= 24; x += 12) {
        canvas.drawPath(
          starOf(5, points: 4, inner: 0.55).shift(Offset(x, y)),
          fillOf(const Color(0xFF5A2262)),
        );
      }
    }
    paintCardBackBorder(canvas, half, gold, inset: 2.5);
    paintCardBackBorder(canvas, half, gold.withValues(alpha: 0.6), inset: 5);
    final oval = Rect.fromCenter(center: Offset.zero, width: 34, height: 44);
    canvas
      ..drawOval(oval, fillOf(const Color(0xFF2C0B32)))
      ..drawOval(oval, strokeOf(gold, 1))
      ..translate(0, 9)
      ..scale(0.72);
    _paintCrown(canvas, gold: gold, dark: const Color(0xFF7A5A1C), jewel: const Color(0xFFB03A55));
  });
}

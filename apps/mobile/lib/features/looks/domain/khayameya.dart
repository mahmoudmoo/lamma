import 'package:flutter/widgets.dart';
import 'package:lamma/features/looks/domain/look_drawing.dart';

const _gold = Color(0xFF7A5524);

/// Khayameya (preview: look 4): the red cloth of Egyptian tents with sewn-on stars, and a plain round
/// piece in the middle. The stars stay close to the red, so cards and names stand out from them.
void paintKhayameya(Canvas canvas, Size size, EdgeInsets safe) {
  final area = Offset.zero & size;
  final middle = TableCentre(size);
  canvas.drawRect(area, fillOf(const Color(0xFF7B2020)));
  final step = 42 * middle.unit;
  final columns = (size.width / 2 / step).ceil();
  final rows = (size.height / 2 / step).ceil() + 1;
  for (var row = -rows; row <= rows; row++) {
    for (var column = -columns; column <= columns; column++) {
      canvas
        ..save()
        ..translate(middle.centre.dx + column * step, middle.centre.dy + row * step)
        ..scale(middle.unit);
      _paintStar(canvas, blue: (row + column).isOdd);
      canvas.restore();
    }
  }
  paintDarkEdges(canvas, size, const Color(0xBF330909));
  middle.draw(canvas, () => _paintMiddle(canvas));
  paintCloth(canvas, area);
  paintFrame(canvas, size, safe, const Color(0xCCFAC775));
}

void _paintStar(Canvas canvas, {required bool blue}) {
  final star = starOf(14);
  final cloth = blue ? const Color(0xFF26405F) : const Color(0xFF7C4A22);
  canvas
    ..drawPath(star.shift(const Offset(0, 1)), fillOf(const Color(0x59000000)))
    ..drawPath(star, fillOf(cloth))
    ..drawPath(
      starOf(11.4),
      strokeOf(blue ? const Color(0xFF475B72) : const Color(0xFF4F2A12), 0.7),
    )
    ..drawCircle(Offset.zero, 5, fillOf(const Color(0xFF6B5A4C)))
    ..drawPath(starOf(4, inner: 0.45), fillOf(cloth))
    // A small diamond where four stars meet.
    ..drawPath(
      starOf(4.5, points: 4, inner: 0.5).shift(const Offset(21, 21)),
      fillOf(const Color(0xFF5A1515)),
    );
}

void _paintMiddle(Canvas canvas) {
  canvas
    ..drawCircle(
      const Offset(0, 3),
      86,
      fillOf(const Color(0x99000000))..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    )
    ..drawCircle(Offset.zero, 84, fillOf(const Color(0xFF5E1515)));
  around(canvas, 36, () => canvas.drawCircle(const Offset(0, -79), 4.6, strokeOf(_gold, 1)));
  canvas
    ..drawCircle(Offset.zero, 73, fillOf(const Color(0xFF5E1515)))
    ..drawCircle(Offset.zero, 84, strokeOf(_gold, 2))
    ..drawCircle(Offset.zero, 73, strokeOf(_gold, 1.2));
  final petal =
      Path()
        ..moveTo(0, -66)
        ..quadraticBezierTo(10, -52, 0, -36)
        ..quadraticBezierTo(-10, -52, 0, -66);
  around(canvas, 12, () {
    canvas
      ..drawPath(petal, fillOf(const Color(0xFF74401F)))
      ..drawPath(petal, strokeOf(const Color(0xFF3F0D0D), 0.6));
  });
  // The stitches that hold it.
  paintDashedCircle(canvas, 70, 90, strokeOf(const Color(0xFF705341), 0.8));
  canvas
    ..drawPath(starOf(30), strokeOf(_gold, 1.2))
    ..drawPath(starOf(24), fillOf(const Color(0xFF20364F)))
    ..drawPath(starOf(12), fillOf(const Color(0xFF74401F)));
}

/// Blue cloth with a sewn-on star in gold, cream and red.
void paintKhayameyaCardBack(Canvas canvas, Size size) {
  const gold = Color(0xFFFAC775);
  const cream = Color(0xFFF5F1E8);
  paintCardBack(canvas, size, const Color(0xFF1F4E79), (canvas, half) {
    paintCardBackBorder(canvas, half, gold);
    for (final x in [-half.width, half.width]) {
      for (final y in [-half.height, half.height]) {
        canvas.drawPath(starOf(13).shift(Offset(x, y)), fillOf(const Color(0xFFA32D2D)));
      }
    }
    canvas
      ..drawPath(starOf(18), fillOf(gold))
      ..drawPath(starOf(14), fillOf(const Color(0xFFA32D2D)))
      ..drawPath(starOf(9), fillOf(cream))
      ..drawPath(starOf(5), fillOf(const Color(0xFF1F4E79)));
    for (final y in const [-27.0, 27.0]) {
      canvas.drawPath(starOf(4, points: 4, inner: 0.5).shift(Offset(0, y)), fillOf(cream));
    }
  });
}

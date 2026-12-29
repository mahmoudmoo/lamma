import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:lamma/features/looks/domain/look_drawing.dart';

const _night = Color(0xFF0D0B1E);
const _cyan = Color(0xFF007068);
const _pink = Color(0xFFA32066);

/// Neon (preview: look 8): a cyan and a pink tube around the cards, over a grid that runs to the
/// horizon. Only the tube at the very edge is at full brightness.
void paintNeon(Canvas canvas, Size size, EdgeInsets safe) {
  final area = Offset.zero & size;
  final middle = TableCentre(size);
  canvas.drawRect(area, fillOf(_night));
  _paintGrid(canvas, size);
  middle.draw(canvas, () {
    void tube(double radius, Color color, double width, {int? dashes}) {
      for (final (extra, alpha, blur) in const [
        (9.0, 0.5, 9.0),
        (3.0, 0.5, 2.5),
        (0.0, 1.0, 0.0),
      ]) {
        final paint = strokeOf(color.withValues(alpha: alpha), width + extra)
          ..strokeCap = StrokeCap.round;
        if (blur > 0) paint.maskFilter = MaskFilter.blur(BlurStyle.normal, blur);
        if (dashes == null) {
          canvas.drawCircle(Offset.zero, radius, paint);
        } else {
          paintDashedCircle(canvas, radius, dashes, paint, part: 0.72);
        }
      }
    }

    canvas.drawCircle(Offset.zero, 82, fillOf(const Color(0xB30D0B1E)));
    tube(82, _cyan, 2.6);
    tube(72, _pink, 1.8, dashes: 9);
  });
  paintFrame(canvas, size, safe, const Color(0x40007A72), inset: 6, width: 9);
  paintFrame(canvas, size, safe, const Color(0xFF3CF2E0), inset: 4, width: 2);
}

void _paintGrid(Canvas canvas, Size size) {
  final horizon = size.height * 0.62;
  final floor = Rect.fromLTRB(0, horizon, size.width, size.height);
  canvas.drawRect(
    floor,
    Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x59A32066), Color(0x00A32066)],
        stops: [0, 0.35],
      ).createShader(floor),
  );
  const line = Color(0xFF6B1B50);
  final step = math.max(size.width, 360) / 15;
  final reach = (size.width / 2 / step).ceil();
  canvas
    ..save()
    ..clipRect(floor);
  for (var i = -reach; i <= reach; i++) {
    canvas.drawLine(
      Offset(size.width / 2 + i * step, horizon),
      Offset(size.width / 2 + i * step * 4.2, size.height),
      strokeOf(line, 1.2),
    );
  }
  const rows = 9;
  for (var i = 0; i < rows; i++) {
    final y = horizon + floor.height * math.pow(i / rows, 1.7);
    canvas.drawLine(Offset(0, y), Offset(size.width, y), strokeOf(line, 1.2));
  }
  canvas
    ..restore()
    ..drawLine(floor.topLeft, floor.topRight, strokeOf(_pink, 1.6));
}

/// Night blue with glowing rings.
void paintNeonCardBack(Canvas canvas, Size size) {
  const cyan = Color(0xFF3CF2E0);
  const pink = Color(0xFFFF3FA4);
  paintCardBack(canvas, size, _night, (canvas, half) {
    for (var i = -3; i <= 3; i++) {
      canvas
        ..drawLine(
          Offset(i * 8, -half.height),
          Offset(i * 8, half.height),
          strokeOf(const Color(0xFF4A1A45), 0.7),
        )
        ..drawLine(
          Offset(-half.width, i * 11),
          Offset(half.width, i * 11),
          strokeOf(const Color(0xFF4A1A45), 0.7),
        );
    }
    paintCardBackBorder(canvas, half, cyan);
    canvas
      ..drawCircle(Offset.zero, 17, fillOf(_night))
      ..drawCircle(Offset.zero, 17, strokeOf(cyan.withValues(alpha: 0.3), 4))
      ..drawCircle(Offset.zero, 17, strokeOf(cyan, 1.4))
      ..drawPath(starOf(11, points: 4, inner: 0.4), strokeOf(pink.withValues(alpha: 0.35), 3.4))
      ..drawPath(starOf(11, points: 4, inner: 0.4), strokeOf(pink, 1.3));
  });
}

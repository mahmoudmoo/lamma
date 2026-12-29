import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:lamma/features/looks/domain/look_drawing.dart';

/// Nile night (preview: look 9): the city's lights and a crescent over dark water, with a felucca.
void paintNileNight(Canvas canvas, Size size, EdgeInsets safe) {
  final middle = TableCentre(size);
  final unit = middle.unit;
  final shore = size.height * 0.335;
  final sky = Rect.fromLTRB(0, 0, size.width, shore);
  final water = Rect.fromLTRB(0, shore, size.width, size.height);
  canvas
    ..drawRect(sky, _down(sky, const [Color(0xFF0C1530), Color(0xFF1E3559)]))
    ..drawRect(
      water,
      _down(water, const [Color(0xFF17435C), Color(0xFF0E2F44), Color(0xFF071926)]),
    );
  paintStars(canvas, Rect.fromLTRB(0, 0, size.width, shore * 0.8), 9, const Color(0xFF646A80));
  final moon = Offset(size.width * 0.86, size.height * 0.215);
  paintGlow(canvas, moon, 34 * unit, const Color(0x4DA08A50));
  canvas.drawPath(crescentOf(13 * unit).shift(moon), fillOf(const Color(0xFF6E6040)));

  final random = math.Random(9);
  _paintCity(canvas, size.width, shore, unit, random);
  // Light on the water: under the moon, and thin ripples everywhere.
  for (var i = 0; i < 16; i++) {
    final y = shore + 8 * unit + i * 8 * unit;
    final width = (26 - i) * unit * (0.6 + random.nextDouble() * 0.6);
    final x = moon.dx + (random.nextDouble() - 0.5) * 10 * unit;
    _ripple(
      canvas,
      Offset(x, y),
      width,
      const Color(0xFF7A6A44).withValues(alpha: 0.75 - i * 0.04),
    );
  }
  final ripples = (size.width * water.height / 5200).round();
  for (var i = 0; i < ripples; i++) {
    final at = Offset(random.nextDouble() * size.width, shore + random.nextDouble() * water.height);
    _ripple(canvas, at, (14 + random.nextDouble() * 26) * unit, const Color(0x5A4F7F96));
  }
  paintDarkEdges(canvas, size, const Color(0x99040E18));
  canvas
    ..save()
    ..translate(size.width * 0.17, size.height * 0.665)
    ..scale(unit * 1.15);
  _paintFelucca(
    canvas,
    sail: const Color(0xFF5E646A),
    seam: const Color(0xFF3B444C),
    hull: const Color(0xFF5A351B),
  );
  canvas.restore();
}

Paint _down(Rect area, List<Color> colors) =>
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: colors,
      ).createShader(area);

void _ripple(Canvas canvas, Offset at, double width, Color color) => canvas.drawLine(
  at.translate(-width / 2, 0),
  at.translate(width / 2, 0),
  strokeOf(color, 1.4)..strokeCap = StrokeCap.round,
);

/// Dark roofs along the far bank; now and then a dome with its minaret.
void _paintCity(Canvas canvas, double width, double shore, double unit, math.Random random) {
  final wall = fillOf(const Color(0xFF060F1C));
  final light = fillOf(const Color(0xFF755B28));
  var x = 0.0;
  for (var i = 0; x < width; i++) {
    if (i % 5 == 2) {
      final base = shore - 11 * unit;
      final minaret = x + 26 * unit;
      canvas
        ..drawRect(Rect.fromLTRB(x, base, x + 22 * unit, shore), wall)
        ..drawArc(
          Rect.fromLTWH(x + 3 * unit, base - 9 * unit, 16 * unit, 18 * unit),
          math.pi,
          math.pi,
          true,
          wall,
        )
        ..drawRect(
          Rect.fromLTRB(minaret - 2 * unit, shore - 34 * unit, minaret + 2 * unit, shore),
          wall,
        )
        ..drawRect(
          Rect.fromLTRB(
            minaret - 3.2 * unit,
            shore - 27 * unit,
            minaret + 3.2 * unit,
            shore - 25 * unit,
          ),
          wall,
        )
        ..drawPath(
          polygonOf([
            Offset(minaret - 2.4 * unit, shore - 34 * unit),
            Offset(minaret, shore - 42 * unit),
            Offset(minaret + 2.4 * unit, shore - 34 * unit),
          ]),
          wall,
        );
      x += 31 * unit;
      continue;
    }
    final wide = (13 + random.nextDouble() * 9) * unit;
    final tall = (10 + random.nextDouble() * 20) * unit;
    canvas.drawRect(Rect.fromLTWH(x, shore - tall, wide, tall), wall);
    for (var y = shore - tall + 4 * unit; y < shore - 4 * unit; y += 6 * unit) {
      for (var window = x + 3 * unit; window < x + wide - 3 * unit; window += 5 * unit) {
        if (random.nextDouble() < 0.4) {
          canvas.drawRect(Rect.fromLTWH(window, y, 1.8 * unit, 2.2 * unit), light);
        }
      }
    }
    x += wide + unit;
  }
}

/// A river boat 44 units wide whose waterline is at the origin.
void _paintFelucca(Canvas canvas, {required Color sail, required Color seam, required Color hull}) {
  final cloth =
      Path()
        ..moveTo(-4, -8)
        ..lineTo(-4, -64)
        ..quadraticBezierTo(24, -38, 17, -8)
        ..close();
  canvas
    ..drawOval(const Rect.fromLTRB(-24, -1, 24, 6), fillOf(const Color(0x59000000)))
    ..drawPath(cloth, fillOf(sail))
    ..save()
    ..clipPath(cloth);
  for (var y = -52.0; y < -8; y += 11) {
    canvas.drawLine(Offset(-6, y - 3), Offset(26, y + 3), strokeOf(seam, 0.7));
  }
  canvas
    ..restore()
    ..drawLine(const Offset(-4, -66), const Offset(-4, -4), strokeOf(hull, 1.6))
    ..drawPath(
      Path()
        ..moveTo(-24, -9)
        ..quadraticBezierTo(0, -4, 23, -9)
        ..quadraticBezierTo(18, 3, 10, 3)
        ..lineTo(-13, 3)
        ..quadraticBezierTo(-20, 2, -24, -9),
      fillOf(hull),
    );
}

/// River green with the felucca under a crescent.
void paintNileNightCardBack(Canvas canvas, Size size) {
  const gold = Color(0xFFF0D28A);
  paintCardBack(canvas, size, const Color(0xFF1D6A72), (canvas, half) {
    for (var row = 0; row < 3; row++) {
      final wave = Path()..moveTo(-32, 21.0 + row * 6);
      for (var i = 0; i < 8; i++) {
        wave.relativeQuadraticBezierTo(4, -4, 8, 0);
      }
      canvas.drawPath(wave, strokeOf(gold.withValues(alpha: 0.75), 1));
    }
    canvas
      ..drawPath(crescentOf(5.5).shift(const Offset(-10, -22)), fillOf(gold))
      ..save()
      ..translate(1, 15)
      ..scale(0.66);
    _paintFelucca(
      canvas,
      sail: const Color(0xFFF5F1E8),
      seam: const Color(0xFFC9BD9E),
      hull: const Color(0xFF4A2A14),
    );
    canvas.restore();
    paintCardBackBorder(canvas, half, gold);
  });
}

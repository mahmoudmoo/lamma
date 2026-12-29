import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:lamma/app/theme.dart';

/// Classic felt (preview: look 1): woven green cloth lit from the middle, darker at the edges, inside
/// a thin gold frame.
void paintClassicFelt(Canvas canvas, Size size, EdgeInsets safe) {
  final area = Offset.zero & size;
  canvas.drawRect(area, Paint()..color = LammaColors.felt);
  _paintCloth(canvas, area);
  canvas
    ..drawRect(
      area,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0, -0.1),
          radius: 0.62,
          colors: [Color(0x731D7A5B), Color(0x000F5A43)],
        ).createShader(area, textDirection: TextDirection.ltr),
    )
    // An ellipse as tall as the table, so all four corners darken alike on any screen.
    ..save()
    ..translate(size.width / 2, size.height * 0.45)
    ..scale(size.width, size.height)
    ..drawRect(
      const Rect.fromLTRB(-0.5, -0.45, 0.5, 0.55),
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          0.75,
          const [Color(0x0004271C), Color(0x0004271C), Color(0xD904271C)],
          const [0, 0.36, 1],
        ),
    )
    ..restore();
  final frame = safe.deflateRect(area).deflate(5);
  if (frame.shortestSide > 40) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(frame, Radius.circular(math.min(18, frame.width * 0.08))),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = LammaColors.gold.withValues(alpha: 0.5),
    );
  }
}

/// The side of the repeated piece of cloth, and how many pixels draw each unit of it.
const _tile = 144.0;
const _tileScale = 2.0;

/// Fills [area] with cloth: threads both ways, every other one darker, and
/// fine lint. One small tile is drawn and repeated, so a large window costs no more than a phone.
void _paintCloth(Canvas canvas, Rect area) {
  final recorder = ui.PictureRecorder();
  final tile = Canvas(recorder)..scale(_tileScale);
  // Seeded: the cloth is the same on every start.
  final random = math.Random(78);
  const thread = 1.5;
  for (var i = 0; i * thread < _tile; i++) {
    final at = i * thread;
    for (final upright in const [true, false]) {
      // Every other thread is the dark one: a run of dark threads would show as a stripe, and the
      // repeated stripes as a pattern of squares.
      final strength = i.isOdd ? 0.09 + random.nextDouble() * 0.05 : random.nextDouble() * 0.03;
      tile.drawRect(
        upright ? Rect.fromLTWH(at, 0, thread, _tile) : Rect.fromLTWH(0, at, _tile, thread),
        Paint()..color = Color.fromRGBO(0, 0, 0, strength),
      );
    }
  }
  void lint(int count, Color color) {
    final points = Float32List(count * 2);
    for (var i = 0; i < points.length; i++) {
      points[i] = random.nextDouble() * _tile;
    }
    tile.drawRawPoints(
      ui.PointMode.points,
      points,
      Paint()
        ..color = color
        ..strokeWidth = 1,
    );
  }

  lint(3200, const Color(0x2E000000));
  lint(700, const Color(0x0AFFFFFF));
  final picture = recorder.endRecording();
  final pixels = (_tile * _tileScale).round();
  final image = picture.toImageSync(pixels, pixels);
  picture.dispose();
  final shrink = Matrix4.diagonal3Values(1 / _tileScale, 1 / _tileScale, 1);
  canvas.drawRect(
    area,
    Paint()
      ..shader = ui.ImageShader(
        image,
        TileMode.repeated,
        TileMode.repeated,
        shrink.storage,
        filterQuality: FilterQuality.medium,
      ),
  );
  image.dispose();
}

/// Red with a gold lattice and a diamond in the middle, inside the white edge of a real card.
void paintClassicFeltCardBack(Canvas canvas, Size size) {
  final unit = size.width / 56;
  final card = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(8 * unit));
  final inner = card.deflate(3.5 * unit);
  canvas
    ..drawRRect(card, Paint()..color = const Color(0xFFFFFFFF))
    ..drawRRect(
      card.deflate(0.5 * unit),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = unit
        ..color = const Color(0xFFC9C2B2),
    )
    ..save()
    ..clipRRect(inner)
    ..drawRRect(inner, Paint()..color = const Color(0xFF8E2A2A));
  final gold =
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8 * unit
        ..color = LammaColors.gold.withValues(alpha: 0.6);
  final step = 8 * unit;
  for (var x = -size.height; x < size.width + size.height; x += step) {
    canvas
      ..drawLine(Offset(x, 0), Offset(x + size.height, size.height), gold)
      ..drawLine(Offset(x, size.height), Offset(x + size.height, 0), gold);
  }
  final centre = size.center(Offset.zero);
  Path diamond(double half) =>
      Path()..addPolygon([
        centre.translate(0, -half * 1.5),
        centre.translate(half, 0),
        centre.translate(0, half * 1.5),
        centre.translate(-half, 0),
      ], true);
  canvas
    ..drawPath(diamond(12 * unit), Paint()..color = const Color(0xFF8E2A2A))
    ..drawPath(diamond(12 * unit), gold..color = LammaColors.gold)
    ..drawPath(diamond(6 * unit), Paint()..color = LammaColors.gold)
    ..restore();
}

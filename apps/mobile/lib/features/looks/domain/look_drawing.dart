import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// What the painters of several looks share.
///
/// Text is written straight on the table, so nothing a look paints may be brighter than about 0.12
/// in relative luminance, except in the outer 8 px. Ornaments are therefore drawn in deep, opaque
/// tones: see-through lines would add up to a bright spot where they cross.

/// Where the cards meet, and the circle around them that most looks decorate.
class TableCentre {
  TableCentre(Size size)
    : centre = Offset(size.width / 2, size.height * 0.46),
      radius = math.min(size.width * 0.4, size.height * 0.2);

  final Offset centre;
  final double radius;

  /// One unit of the approved previews, whose circle has a radius of 82.
  double get unit => radius / 82;

  /// Runs [paint] with the centre as the origin, in preview units.
  void draw(Canvas canvas, void Function() paint) {
    canvas
      ..save()
      ..translate(centre.dx, centre.dy)
      ..scale(unit);
    paint();
    canvas.restore();
  }
}

Paint fillOf(Color color) => Paint()..color = color;

Paint strokeOf(Color color, double width) =>
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = color;

Path polygonOf(List<Offset> points) => Path()..addPolygon(points, true);

/// A star with [points] tips around the origin. The default [inner] is the eight-pointed star of two
/// crossed squares.
Path starOf(double radius, {int points = 8, double inner = 0.7654}) => polygonOf([
  for (var i = 0; i < points * 2; i++)
    Offset.fromDirection(i * math.pi / points - math.pi / 2, i.isEven ? radius : radius * inner),
]);

/// A crescent around the origin, open to the upper right.
Path crescentOf(double radius) => Path.combine(
  PathOperation.difference,
  Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: radius)),
  Path()..addOval(
    Rect.fromCircle(center: Offset(radius * 0.42, -radius * 0.24), radius: radius * 0.82),
  ),
);

/// Runs [paint] [count] times around the origin.
void around(Canvas canvas, int count, VoidCallback paint) {
  canvas.save();
  for (var i = 0; i < count; i++) {
    paint();
    canvas.rotate(2 * math.pi / count);
  }
  canvas.restore();
}

/// [count] dashes on a circle around the origin; each covers [part] of its share.
void paintDashedCircle(Canvas canvas, double radius, int count, Paint paint, {double part = 0.5}) {
  final share = 2 * math.pi / count;
  final circle = Rect.fromCircle(center: Offset.zero, radius: radius);
  for (var i = 0; i < count; i++) {
    canvas.drawArc(circle, i * share, share * part, false, paint);
  }
}

/// Light around [centre] that fades to nothing at [radius].
void paintGlow(Canvas canvas, Offset centre, double radius, Color color) => canvas.drawCircle(
  centre,
  radius,
  Paint()..shader = ui.Gradient.radial(centre, radius, [color, color.withValues(alpha: 0)]),
);

/// Darkens the table towards its edges, up to [dark] in the corners: an ellipse as tall as the
/// table, so all four corners darken alike on any screen.
void paintDarkEdges(Canvas canvas, Size size, Color dark) {
  final none = dark.withValues(alpha: 0);
  canvas
    ..save()
    ..translate(size.width / 2, size.height * 0.45)
    ..scale(size.width, size.height)
    ..drawRect(
      const Rect.fromLTRB(-0.5, -0.45, 0.5, 0.55),
      Paint()
        ..shader = ui.Gradient.radial(Offset.zero, 0.75, [none, none, dark], const [0, 0.36, 1]),
    )
    ..restore();
}

/// A thin line around the table, clear of what the phone covers.
void paintFrame(
  Canvas canvas,
  Size size,
  EdgeInsets safe,
  Color color, {
  double inset = 5,
  double width = 1.5,
}) {
  final frame = safe.deflateRect(Offset.zero & size).deflate(inset);
  if (frame.shortestSide <= 40) return;
  canvas.drawRRect(
    RRect.fromRectAndRadius(frame, Radius.circular(math.min(18, frame.width * 0.08))),
    strokeOf(color, width),
  );
}

/// Night sky: about one star per 2000 square pixels of [area], every fifth one larger.
void paintStars(Canvas canvas, Rect area, int seed, Color color) {
  final random = math.Random(seed);
  final count = (area.width * area.height / 2000).round();
  for (var i = 0; i < count; i++) {
    final at =
        area.topLeft + Offset(random.nextDouble() * area.width, random.nextDouble() * area.height);
    canvas.drawCircle(
      at,
      i % 5 == 0 ? 1.5 : 0.8,
      fillOf(color.withValues(alpha: 0.4 + random.nextDouble() * 0.6)),
    );
  }
}

/// A card back: [fill] inside the white edge of a real card, then [art] on it. The art's origin is
/// the middle of the card; `half` is half the filled part, on a card 56 units wide.
void paintCardBack(
  Canvas canvas,
  Size size,
  Color fill,
  void Function(Canvas canvas, Size half) art,
) {
  final unit = size.width / 56;
  final card = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(8 * unit));
  final inner = card.deflate(3.5 * unit);
  canvas
    ..drawRRect(card, fillOf(const Color(0xFFFFFFFF)))
    ..drawRRect(card.deflate(0.5 * unit), strokeOf(const Color(0xFFC9C2B2), unit))
    ..save()
    ..clipRRect(inner)
    ..drawRRect(inner, fillOf(fill))
    ..translate(size.width / 2, size.height / 2)
    ..scale(unit);
  art(canvas, Size(inner.width / unit / 2, inner.height / unit / 2));
  canvas.restore();
}

/// The thin line inside the edge of a card back.
void paintCardBackBorder(Canvas canvas, Size half, Color color, {double inset = 3}) =>
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset.zero,
          width: (half.width - inset) * 2,
          height: (half.height - inset) * 2,
        ),
        const Radius.circular(3),
      ),
      strokeOf(color, 0.9),
    );

/// The side of the repeated piece of cloth, and how many pixels draw each unit of it.
const _tile = 144.0;
const _tileScale = 2.0;

/// Fills [area] with cloth: threads both ways, every other one darker, and
/// fine lint. One small tile is drawn and repeated, so a large window costs no more than a phone.
void paintCloth(Canvas canvas, Rect area) {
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

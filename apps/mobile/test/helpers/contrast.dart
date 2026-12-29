import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:lamma/features/looks/domain/table_look.dart';

/// WCAG 2.x contrast between two opaque colours.
double contrast(Color a, Color b) {
  final (one, two) = (a.computeLuminance(), b.computeLuminance());
  return (math.max(one, two) + 0.05) / (math.min(one, two) + 0.05);
}

/// WCAG AA: normal text, and large text or a shape that carries meaning.
const text = 4.5;
const shape = 3.0;

/// The brightest pixel [paint] leaves on [under] inside its frame, round corners left out: the worst
/// place for light text.
Future<Color> brightest(Color under, TablePainter paint, Size size) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..drawRect(Offset.zero & size, Paint()..color = under);
  paint(canvas, size, EdgeInsets.zero);
  final width = size.width.toInt();
  final height = size.height.toInt();
  final image = await recorder.endRecording().toImage(width, height);
  final bytes = (await image.toByteData())!;
  image.dispose();
  const frame = 8;
  const corner = 24;
  var top = Colors.black;
  for (var y = frame; y < height - frame; y++) {
    for (var x = frame; x < width - frame; x++) {
      final inCorner = math.min(x, width - 1 - x) < corner && math.min(y, height - 1 - y) < corner;
      if (inCorner) continue;
      final at = (y * width + x) * 4;
      final colour = Color.fromARGB(
        255,
        bytes.getUint8(at),
        bytes.getUint8(at + 1),
        bytes.getUint8(at + 2),
      );
      if (colour.computeLuminance() > top.computeLuminance()) top = colour;
    }
  }
  return top;
}

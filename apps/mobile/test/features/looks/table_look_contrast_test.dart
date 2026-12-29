import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/features/looks/domain/table_look.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';

/// WCAG 2.x contrast between two opaque colours.
double contrast(Color a, Color b) {
  final (one, two) = (a.computeLuminance(), b.computeLuminance());
  return (math.max(one, two) + 0.05) / (math.min(one, two) + 0.05);
}

/// WCAG AA: normal text, and large text or a shape that carries meaning.
const text = 4.5;
const shape = 3.0;

/// The brightest pixel of [look]'s table inside its frame, round corners left out: the worst place
/// for light text.
Future<Color> brightest(TableLook look, Size size) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..drawRect(Offset.zero & size, Paint()..color = look.table);
  look.background!(canvas, size, EdgeInsets.zero);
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

/// Runs over every look, so a new one cannot skip it.
void main() {
  test('looks have their own ids', () {
    expect({for (final look in TableLook.choices) look.id}, hasLength(TableLook.choices.length));
  });

  for (final look in TableLook.choices) {
    group(look.id, () {
      // Two phones, and a computer's window on the web.
      for (final size in const [Size(360, 800), Size(412, 915), Size(1280, 720)]) {
        test('is readable on the painted table at ${size.width.toInt()} px', () async {
          final table = await brightest(look, size);
          void on(String what, Color colour, double least) => expect(
            contrast(colour, table),
            greaterThanOrEqualTo(least),
            reason: '$what on the table',
          );
          on('names and turns', Colors.white, text);
          on('quiet text', look.softText, text);
          on('titles and countdowns', look.accentOnTable, text);
          on('the ring of the seat to move', look.accent, shape);
          on('the empty place', look.outline, shape);
          on('white cards', LammaColors.surface, text);
          // The faded card a player cannot play now is still a card.
          final faded = Color.lerp(table, LammaColors.surface, 0.55)!;
          on('faded cards', faded, shape);
        });
      }

      test('is readable on its boxes and badges', () {
        void on(String what, Color colour, Color under, double least) =>
            expect(contrast(colour, under), greaterThanOrEqualTo(least), reason: what);
        for (final (name, colour) in [
          ('white', Colors.white),
          ('quiet text', look.softText),
          ('labels', look.label),
          ('the team', look.partner),
          ('the buyer', look.accent),
          ('light red suits', suitColorFor(Suit.hearts, onDark: true)),
        ]) {
          on('$name on a box', colour, look.box, text);
        }
        on('a podium step', look.softText, look.boxLight, text);
        on('ink on the accent', LammaColors.ink, look.accent, text);
        on('ink on the team', LammaColors.ink, look.partner, text);
        on('the auto badge', look.onAuto, look.auto, text);
      });
    });
  }
}

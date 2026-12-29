import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/features/looks/domain/table_look.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';

import '../../helpers/contrast.dart';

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
          final table = await brightest(look.table, look.background!, size);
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
          ('the buyer, points won and totals', look.accent),
          ('light red suits and points lost', suitColorFor(Suit.hearts, onDark: true)),
        ]) {
          on('$name on a box', colour, look.box, text);
        }
        on('a podium step', look.softText, look.boxLight, text);
        // The scores beside the players and the strip's tab (LAM-81).
        on('ink on the accent', LammaColors.ink, look.accent, text);
        on('ink on the team', LammaColors.ink, look.partner, text);
        on('the auto badge', look.onAuto, look.auto, text);
      });
    });
  }
}

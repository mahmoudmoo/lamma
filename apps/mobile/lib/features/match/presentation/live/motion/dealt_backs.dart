import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lamma/features/looks/domain/table_look.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/match/presentation/live/motion/card_back_image.dart';
import 'package:lamma/features/match/presentation/live/motion/table_motion.dart';

/// The other seats' cards on their way from the middle of the table during a deal. Only backs, and
/// the same thirteen for every seat: it knows nothing about anybody's cards.
class DealtBacks extends StatelessWidget {
  const DealtBacks({required this.motion, required this.mySeat, super.key});

  final TableMotion motion;
  final int mySeat;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(
        key: motion.middle,
        painter: _BacksPainter(
          motion: motion,
          mySeat: mySeat,
          look: TableLookScope.of(context),
          density: MediaQuery.devicePixelRatioOf(context),
        ),
        size: Size.infinite,
      ),
    ),
  );
}

class _BacksPainter extends CustomPainter {
  _BacksPainter({
    required this.motion,
    required this.mySeat,
    required this.look,
    required this.density,
  }) : super(repaint: motion.deal);

  final TableMotion motion;
  final int mySeat;
  final TableLook look;
  final double density;

  @override
  void paint(Canvas canvas, Size size) {
    final deal = motion.deal.value;
    if (deal >= 1) return;
    final own = motion.middle.currentContext?.findRenderObject();
    if (own is! RenderBox) return;
    final middle = size.center(Offset.zero);
    for (var seat = 0; seat < 4; seat++) {
      if (seat == mySeat) continue;
      final to = TableMotion.centreOf(motion.seat(seat), own);
      if (to == null) continue;
      for (var card = 0; card < 13; card++) {
        final part = DealTimes.flown(deal, card);
        if (part <= 0 || part >= 1) continue;
        final flown = flightCurve.transform(part);
        final centre = Offset.lerp(middle, to, flown)!;
        canvas
          ..save()
          ..translate(centre.dx, centre.dy)
          ..rotate(math.pi / 2 * flown)
          ..scale(1 - flown / 2);
        CardBackImage.paintCentred(canvas, motion.backs.of(look, density));
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_BacksPainter old) =>
      old.motion != motion || old.mySeat != mySeat || old.look != look || old.density != density;
}

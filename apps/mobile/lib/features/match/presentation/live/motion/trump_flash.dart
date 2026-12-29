import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/presentation/live/motion/moving_card.dart';
import 'package:lamma/features/match/presentation/live/motion/table_motion.dart';
import 'package:lamma/features/match/presentation/playing_card_view.dart';

/// Whether the last card of [plays] cuts the trick: a trump on another suit's lead, higher than any
/// trump before it (GAME_RULES §5.3, TARNEEB_RULES §5.3). Never in a round without a trump.
bool isTrumpCut(List<TrickPlay> plays, Suit? trump) {
  if (trump == null || plays.length < 2 || plays.first.card.suit == trump) return false;
  final last = plays.last.card;
  return last.suit == trump &&
      plays
          .take(plays.length - 1)
          .every((play) => play.card.suit != trump || play.card.rank < last.rank);
}

/// A trump that just cut a trick (LAM-83): what the ring opens around and what the shake moves.
@immutable
class TrumpCut {
  const TrumpCut({required this.centre, required this.tilt, required this.others});

  /// Where the trump lies, as the trick's own box ([TableMotion.trick]) measures.
  final Offset centre;
  final double tilt;

  /// The other cards of the trick, each with the direction the trump pushes it in.
  final Map<PlayingCard, Offset> others;

  /// From the trump's first moment in the air until it hits the table: a little before its flight
  /// ends, when it is as good as there.
  static const impact = Duration(milliseconds: 220);
  static const ring = Duration(milliseconds: 300);
  static const shake = Duration(milliseconds: 260);

  /// One flash runs at a time, so there are never more than two in a second.
  static final Duration total = impact + ring;

  /// How far a card is pushed, and how far the ring opens.
  static const _push = 6.0;
  static const double _turn = 4 * math.pi / 180;
  static const _spread = 26.0;

  static double _part(double value, Duration length) =>
      ((total.inMicroseconds * value - impact.inMicroseconds) / length.inMicroseconds).clamp(0, 1);

  /// How the shake draws [card] when the flash is at [value]: pushed away, back, and at rest.
  CardPose shaken(PlayingCard card, double value) {
    final push = others[card];
    final part = _part(value, shake);
    if (push == null || part <= 0 || part >= 1) return CardPose.rest;
    final now = math.sin(3 * math.pi * part) * (1 - part) * (1 - part);
    return CardPose(shift: push * (_push * now), angle: (push.dx < 0 ? -1 : 1) * _turn * now);
  }
}

/// The gold ring that opens around a trump as it cuts a trick. It lies under the seats and the
/// cards, so it covers neither a score nor a card.
class TrumpRing extends StatefulWidget {
  const TrumpRing({required this.motion, super.key});

  final TableMotion motion;

  @override
  State<TrumpRing> createState() => _TrumpRingState();
}

class _TrumpRingState extends State<TrumpRing> {
  final GlobalKey _canvas = GlobalKey(debugLabel: 'trump ring');

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(
        key: _canvas,
        painter: _RingPainter(
          motion: widget.motion,
          canvas: _canvas,
          color: TableLookScope.of(context).accent,
          edge: TableLookScope.of(context).accentOnTable,
        ),
        size: Size.infinite,
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.motion,
    required this.canvas,
    required this.color,
    required this.edge,
  }) : super(repaint: motion.flash);

  final TableMotion motion;
  final GlobalKey canvas;
  final Color color;
  final Color edge;

  @override
  void paint(Canvas canvas, Size size) {
    final cut = motion.trumpCut;
    final value = motion.flash.value;
    final part = TrumpCut._part(value, TrumpCut.ring);
    if (cut == null || part <= 0 || part >= 1) return;
    final own = this.canvas.currentContext?.findRenderObject();
    if (own is! RenderBox) return;
    final centre = TableMotion.pointOf(motion.trick, cut.centre, own);
    final beside = TableMotion.pointOf(motion.trick, cut.centre + const Offset(1, 0), own);
    if (centre == null || beside == null) return;
    final card = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset.zero,
        width: tableCardWidth,
        height: tableCardWidth * PlayingCardView.aspect,
      ),
      const Radius.circular(7),
    );
    final open = card.inflate(TrumpCut._spread * Curves.easeOutCubic.transform(part));
    final left = 1 - part;
    canvas
      ..save()
      ..translate(centre.dx, centre.dy)
      ..rotate(cut.tilt)
      // The trick is drawn smaller where the table is short.
      ..scale((beside - centre).distance)
      ..drawDRRect(open, card, Paint()..color = color.withValues(alpha: 0.85 * left))
      ..drawRRect(
        open,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1 + 2 * left
          ..color = edge.withValues(alpha: left),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.motion != motion || old.color != color || old.edge != edge;
}

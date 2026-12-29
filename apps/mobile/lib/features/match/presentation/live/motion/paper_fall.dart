import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/match/presentation/live/motion/match_end.dart';
import 'package:lamma/features/match/presentation/live/motion/table_motion.dart';

/// Coloured paper for the winners: half of it bursts from behind the title, half falls from above.
/// It lies behind the results and is gone after [MatchEndTimes.paper].
class PaperFall extends StatefulWidget {
  const PaperFall({required this.motion, super.key});

  final MatchEndMotion motion;

  @override
  State<PaperFall> createState() => _PaperFallState();
}

class _PaperFallState extends State<PaperFall> {
  final GlobalKey _canvas = GlobalKey(debugLabel: 'paper');
  final List<PaperPiece> _pieces = PaperPiece.make(math.Random());

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(
        key: _canvas,
        painter: PaperPainter(
          motion: widget.motion,
          canvas: _canvas,
          pieces: _pieces,
          accent: TableLookScope.of(context).accent,
        ),
        size: Size.infinite,
      ),
    ),
  );
}

/// One piece of paper; all its numbers are chosen once, and where it is follows from the time.
@immutable
class PaperPiece {
  PaperPiece._(math.Random random, {required this.color, required this.bursts})
    : across = random.nextDouble() * 2 - 1,
      speed = random.nextDouble(),
      delay = bursts ? 0 : random.nextDouble() * 0.6,
      size = Size(6 + random.nextDouble() * 3, 10 + random.nextDouble() * 4),
      phase = random.nextDouble() * 2 * math.pi,
      turn = (random.nextDouble() - 0.5) * 8,
      flip = 3 + random.nextDouble() * 4;

  /// A phone's worth of paper is the first [phone] of them; a wide window takes all.
  static List<PaperPiece> make(math.Random random) => [
    for (var i = 0; i < wide; i++) PaperPiece._(random, color: i ~/ 2 % 4, bursts: i.isEven),
  ];

  static const phone = 80;
  static const wide = 160;

  /// Which of the four colours.
  final int color;

  /// Thrown from the title, or falling from above.
  final bool bursts;

  /// Its direction sideways, -1 to 1.
  final double across;
  final double speed;

  /// Seconds.
  final double delay;
  final Size size;
  final double phase;

  /// Radians a second: turning on the screen, and tumbling (about once a second at most).
  final double turn;
  final double flip;

  /// How fast the air stops a throw.
  static const _drag = 3.5;

  /// Where the piece is [seconds] after the paper started, on a table of [table].
  Offset at(double seconds, Size table, Offset title) {
    final t = math.max(0, seconds - delay);
    final sway = math.sin(t * 3 + phase) * 9;
    if (!bursts) {
      final width = math.min(table.width, 1300);
      return Offset(
        table.width / 2 + across * width / 2 + sway,
        -16 + t * table.height * (0.42 + 0.34 * speed),
      );
    }
    // Thrown, slowed by the air, then falling at a steady speed.
    final thrown = 1 - math.exp(-_drag * t);
    final reach = (table.width * 0.52).clamp(150, 520) * (0.3 + 0.7 * speed);
    final angle = math.pi * (0.5 + 0.62 * across);
    final fall = (t - thrown / _drag) * table.height * (0.32 + 0.2 * (1 - speed));
    return title +
        Offset(
          math.cos(angle) * reach * thrown + sway * thrown,
          -math.sin(angle) * math.min(reach, 170) * thrown + fall,
        );
  }
}

/// Draws the paper at the moment the end of the match is at.
@visibleForTesting
class PaperPainter extends CustomPainter {
  PaperPainter({
    required this.motion,
    required this.canvas,
    required this.pieces,
    required this.accent,
  }) : super(repaint: motion.time);

  final MatchEndMotion motion;
  final GlobalKey canvas;
  final List<PaperPiece> pieces;
  final Color accent;

  /// The paper fades out over the end of its fall, and this near to what has to stay readable.
  static const _fade = 0.2;
  static const _near = 16.0;

  /// From a piece's middle to its corner, at most.
  static const _reach = 9.0;

  @override
  void paint(Canvas canvas, Size size) {
    final part = motion.part(MatchEndTimes.paperFrom, MatchEndTimes.paper);
    if (part <= 0 || part >= 1) return;
    final own = this.canvas.currentContext?.findRenderObject();
    if (own is! RenderBox) return;
    final seconds = part * MatchEndTimes.paper.inMilliseconds / 1000;
    final title = TableMotion.centreOf(motion.title, own) ?? Offset(size.width / 2, 90);
    final clear = [
      for (final context in motion.clear)
        if (context.findRenderObject() case final RenderBox box when box.attached && box.hasSize)
          MatrixUtils.transformRect(box.getTransformTo(own), Offset.zero & box.size),
    ];
    final colors = [
      accent,
      const Color(0xFFF5F1E8),
      const Color(0xFFD8443B),
      const Color(0xFFA9D1C1),
    ];
    final leaving = math.min(1, (1 - part) / _fade);
    final paint = Paint();
    for (final piece in pieces.take(size.width < 700 ? PaperPiece.phone : PaperPiece.wide)) {
      final place = piece.at(seconds, size, title);
      if (place.dy < -14 || place.dy > size.height + 14) continue;
      var alpha = leaving.toDouble();
      for (final rect in clear) {
        final dx = math.max(0, math.max(rect.left - place.dx, place.dx - rect.right));
        final dy = math.max(0, math.max(rect.top - place.dy, place.dy - rect.bottom));
        final near = (math.sqrt(dx * dx + dy * dy) - _reach) / _near;
        alpha *= near.clamp(0, 1);
      }
      if (alpha <= 0) continue;
      final t = seconds - piece.delay;
      canvas
        ..save()
        ..translate(place.dx, place.dy)
        ..rotate(piece.phase + piece.turn * t)
        // Tumbling: never edge-on, which would make it blink.
        ..scale(1, 0.3 + 0.7 * math.cos(piece.phase + piece.flip * t).abs());
      paint.color = colors[piece.color].withValues(alpha: alpha);
      canvas
        ..drawRect(
          Rect.fromCenter(center: Offset.zero, width: piece.size.width, height: piece.size.height),
          paint,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(PaperPainter old) => old.motion != motion || old.accent != accent;
}

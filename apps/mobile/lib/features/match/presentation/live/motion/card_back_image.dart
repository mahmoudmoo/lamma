import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:lamma/features/looks/domain/table_look.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/match/presentation/live/motion/table_motion.dart';
import 'package:lamma/features/match/presentation/playing_card_view.dart';

/// One look's card back, drawn once and kept as an image. A back is a fine pattern and a deal shows
/// up to three dozen at a time: drawing each of them in every frame made a deal stutter on a
/// computer without graphics acceleration.
class CardBackImage {
  static const Size size = Size(tableCardWidth, tableCardWidth * PlayingCardView.aspect);

  ui.Image? _image;
  TableLook? _look;
  double? _density;

  /// The back of [look] for a screen of [density], drawn again only when one of them changed.
  ui.Image of(TableLook look, double density) {
    final kept = _image;
    if (kept != null && _look == look && _density == density) return kept;
    kept?.dispose();
    final recorder = ui.PictureRecorder();
    look.cardBack(Canvas(recorder)..scale(density), size);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
      (size.width * density).ceil(),
      (size.height * density).ceil(),
    );
    picture.dispose();
    _look = look;
    _density = density;
    return _image = image;
  }

  /// Draws [back] around the canvas's origin.
  static void paintCentred(Canvas canvas, ui.Image back) => canvas.drawImageRect(
    back,
    Offset.zero & Size(back.width.toDouble(), back.height.toDouble()),
    Rect.fromCenter(center: Offset.zero, width: size.width, height: size.height),
    Paint()..filterQuality = FilterQuality.medium,
  );

  void dispose() {
    _image?.dispose();
    _image = null;
  }
}

/// A card lying face down on the table.
class FaceDownCard extends StatelessWidget {
  const FaceDownCard({required this.backs, super.key});

  final CardBackImage backs;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      borderRadius: BorderRadius.all(Radius.circular(8)),
      boxShadow: [BoxShadow(color: Color(0x40000000), offset: Offset(-2, 2), blurRadius: 6)],
    ),
    child: CustomPaint(
      size: CardBackImage.size,
      painter: _FaceDownPainter(
        backs,
        TableLookScope.of(context),
        MediaQuery.devicePixelRatioOf(context),
      ),
    ),
  );
}

class _FaceDownPainter extends CustomPainter {
  const _FaceDownPainter(this.backs, this.look, this.density);

  final CardBackImage backs;
  final TableLook look;
  final double density;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    CardBackImage.paintCentred(canvas, backs.of(look, density));
  }

  @override
  bool shouldRepaint(_FaceDownPainter old) => old.look != look || old.density != density;
}

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:lamma/features/looks/domain/table_look.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/match/presentation/playing_card_view.dart';

/// The table itself, filling its place in the look around it.
class LookBackground extends StatelessWidget {
  const LookBackground({this.safe = EdgeInsets.zero, super.key});

  /// What the phone covers at the edges (see [TablePainter]).
  final EdgeInsets safe;

  @override
  Widget build(BuildContext context) {
    final look = TableLookScope.of(context);
    return PaintedOnce(color: look.table, paint: look.background, safe: safe);
  }
}

/// A background that fills its place with [color] and then [paint].
///
/// The painter may be slow (cloth, ornaments), so it runs once: its picture is kept as an image and
/// drawn again only when the painter, the size or the screen's density changes. The repaint boundary
/// keeps what moves above it from redrawing it.
class PaintedOnce extends StatefulWidget {
  const PaintedOnce({
    required this.color,
    required this.paint,
    this.safe = EdgeInsets.zero,
    super.key,
  });

  final Color color;
  final TablePainter? paint;

  /// What the phone covers at the edges (see [TablePainter]).
  final EdgeInsets safe;

  @override
  State<PaintedOnce> createState() => _PaintedOnceState();
}

class _PaintedOnceState extends State<PaintedOnce> {
  _BackgroundPainter? _painter;

  @override
  void dispose() {
    _painter?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final next = _BackgroundPainter(
      color: widget.color,
      background: widget.paint,
      safe: widget.safe,
      density: MediaQuery.devicePixelRatioOf(context),
    );
    if (_painter?.sameAs(next) != true) {
      _painter?.dispose();
      _painter = next;
    }
    return RepaintBoundary(child: CustomPaint(painter: _painter, size: Size.infinite));
  }
}

class _BackgroundPainter extends CustomPainter {
  _BackgroundPainter({
    required this.color,
    required this.background,
    required this.safe,
    required this.density,
  });

  final Color color;
  final TablePainter? background;
  final EdgeInsets safe;
  final double density;

  ui.Image? _image;
  Size? _size;

  bool sameAs(_BackgroundPainter other) =>
      other.color == color &&
      other.background == background &&
      other.safe == safe &&
      other.density == density;

  void dispose() {
    _image?.dispose();
    _image = null;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final area = Offset.zero & size;
    canvas.drawRect(area, Paint()..color = color);
    final background = this.background;
    if (background == null) return;
    if (_image == null || _size != size) {
      _image?.dispose();
      final recorder = ui.PictureRecorder();
      background(Canvas(recorder)..scale(density), size, safe);
      final picture = recorder.endRecording();
      _image = picture.toImageSync((size.width * density).ceil(), (size.height * density).ceil());
      _size = size;
      picture.dispose();
    }
    canvas.drawImageRect(
      _image!,
      Offset.zero & (size * density),
      area,
      Paint()..filterQuality = FilterQuality.low,
    );
  }

  @override
  bool shouldRepaint(_BackgroundPainter old) => !identical(old, this);
}

/// The back of a card in the look around it.
class CardBackView extends StatelessWidget {
  const CardBackView({required this.width, super.key});

  final double width;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(width, width * PlayingCardView.aspect),
    painter: _CardBackPainter(TableLookScope.of(context)),
  );
}

class _CardBackPainter extends CustomPainter {
  const _CardBackPainter(this.look);

  final TableLook look;

  @override
  void paint(Canvas canvas, Size size) => look.cardBack(canvas, size);

  @override
  bool shouldRepaint(_CardBackPainter old) => old.look != look;
}

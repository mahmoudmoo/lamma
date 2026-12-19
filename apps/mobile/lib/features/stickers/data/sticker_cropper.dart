import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Largest side of a cropped sticker, as the API stores it (`STICKER_MAX_SIZE_PX`).
const stickerMaxSide = 512;

/// Whether [bytes] are a GIF, which goes up as it is so its animation stays.
bool isGif(Uint8List bytes) =>
    bytes.length >= 4 &&
    bytes[0] == 0x47 &&
    bytes[1] == 0x49 &&
    bytes[2] == 0x46 &&
    bytes[3] == 0x38;

/// Measures and crops pictures on the device. A seam for tests: widget tests can't decode
/// pictures inside their fake clock, so they swap in a fake.
class StickerCropper {
  const StickerCropper();

  /// The picture's size in pixels.
  Future<Size> measure(Uint8List bytes) async {
    final image = await _decode(bytes);
    try {
      return Size(image.width.toDouble(), image.height.toDouble());
    } finally {
      image.dispose();
    }
  }

  /// The [square] of the picture (in its pixels) as a PNG of at most [stickerMaxSide] a side.
  Future<Uint8List> crop(Uint8List bytes, Rect square) async {
    final image = await _decode(bytes);
    final side = math.max(1, math.min(stickerMaxSide, square.width.round()));
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawImageRect(
      image,
      square,
      Rect.fromLTWH(0, 0, side.toDouble(), side.toDouble()),
      ui.Paint()..filterQuality = ui.FilterQuality.high,
    );
    final picture = recorder.endRecording();
    final out = await picture.toImage(side, side);
    try {
      final data = await out.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    } finally {
      image.dispose();
      out.dispose();
      picture.dispose();
    }
  }

  static Future<ui.Image> _decode(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }
}

final stickerCropperProvider = Provider<StickerCropper>((ref) => const StickerCropper());

/// The square a [viewport]-sided frame shows of a picture of [image] size, laid out to cover the
/// frame and then moved and zoomed by [transform]. In the picture's pixels, kept inside it.
Rect visibleSquare({required Size image, required double viewport, required Matrix4 transform}) {
  final fit = viewport / math.min(image.width, image.height);
  final inverse = Matrix4.inverted(transform);
  final topLeft = MatrixUtils.transformPoint(inverse, Offset.zero) / fit;
  final scale = transform.getMaxScaleOnAxis();
  final side = math.min(viewport / (scale * fit), math.min(image.width, image.height));
  final left = topLeft.dx.clamp(0, image.width - side).toDouble();
  final top = topLeft.dy.clamp(0, image.height - side).toDouble();
  return Rect.fromLTWH(left, top, side, side);
}

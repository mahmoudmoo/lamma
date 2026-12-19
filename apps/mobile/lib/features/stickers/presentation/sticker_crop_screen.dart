import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/stickers/data/sticker_cropper.dart';

/// Lets the player frame a picture in a square (pinch and drag), and returns the square as a PNG
/// of at most 512 px, or null when they back out.
Future<Uint8List?> showStickerCrop(BuildContext context, Uint8List bytes) =>
    Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(fullscreenDialog: true, builder: (_) => StickerCropScreen(bytes: bytes)),
    );

class StickerCropScreen extends ConsumerStatefulWidget {
  const StickerCropScreen({required this.bytes, super.key});

  final Uint8List bytes;

  @override
  ConsumerState<StickerCropScreen> createState() => _StickerCropScreenState();
}

class _StickerCropScreenState extends ConsumerState<StickerCropScreen> {
  final _transform = TransformationController();
  late final Future<Size> _size = ref.read(stickerCropperProvider).measure(widget.bytes);
  double? _framedFor;
  bool _busy = false;

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  Future<void> _use(Size image, double viewport) async {
    setState(() => _busy = true);
    final square = visibleSquare(image: image, viewport: viewport, transform: _transform.value);
    final png = await ref.read(stickerCropperProvider).crop(widget.bytes, square);
    if (mounted) Navigator.of(context).pop(png);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: LammaColors.ink,
      appBar: AppBar(
        backgroundColor: LammaColors.ink,
        foregroundColor: Colors.white,
        title: Text(l10n.stickersCropTitle),
      ),
      body: FutureBuilder<Size>(
        future: _size,
        builder: (context, snapshot) {
          final image = snapshot.data;
          if (image == null) {
            return Center(
              child:
                  snapshot.hasError
                      ? Text(
                        l10n.stickersUnsupported,
                        key: const Key('sticker-crop-failed'),
                        style: const TextStyle(color: Colors.white),
                      )
                      : const CircularProgressIndicator(color: Colors.white),
            );
          }
          return LayoutBuilder(
            builder: (context, constraints) {
              final viewport = math.min(constraints.maxWidth - 32, 360).toDouble();
              final fit = viewport / math.min(image.width, image.height);
              final shown = Size(image.width * fit, image.height * fit);
              if (_framedFor != viewport) {
                // Start centred on the picture.
                _framedFor = viewport;
                _transform.value =
                    Matrix4.identity()
                      ..translate((viewport - shown.width) / 2, (viewport - shown.height) / 2);
              }
              return Column(
                children: [
                  const SizedBox(height: 24),
                  Center(
                    child: Container(
                      key: const Key('sticker-crop-frame'),
                      width: viewport,
                      height: viewport,
                      decoration: BoxDecoration(border: Border.all(color: Colors.white, width: 2)),
                      child: ClipRect(
                        child: InteractiveViewer(
                          transformationController: _transform,
                          constrained: false,
                          maxScale: 6,
                          child: Image.memory(
                            widget.bytes,
                            width: shown.width,
                            height: shown.height,
                            fit: BoxFit.fill,
                            gaplessPlayback: true,
                            errorBuilder:
                                (context, error, stack) =>
                                    const ColoredBox(color: Color(0xFF3A3A3A)),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      l10n.stickersCropHint,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xFFCFC8B8)),
                    ),
                  ),
                  const Spacer(),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          key: const Key('sticker-crop-use'),
                          onPressed: _busy ? null : () => unawaited(_use(image, viewport)),
                          style: FilledButton.styleFrom(
                            backgroundColor: LammaColors.gold,
                            foregroundColor: LammaColors.ink,
                            minimumSize: const Size.fromHeight(48),
                          ),
                          child: Text(l10n.stickersCropUse),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

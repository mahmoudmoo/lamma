import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

/// Picks a picture for a new sticker from the gallery. A seam for tests: widget tests swap in a
/// fake that returns bytes, since the platform picker can't run there.
class StickerPicker {
  const StickerPicker([this._picker]);

  final ImagePicker? _picker;

  /// The picture's bytes as they are (an animated GIF stays animated), or null when the player
  /// backs out. A still picture is cropped and scaled down in the app before it goes out.
  Future<Uint8List?> pick() async {
    final file = await (_picker ?? ImagePicker()).pickImage(source: ImageSource.gallery);
    return file?.readAsBytes();
  }
}

final stickerPickerProvider = Provider<StickerPicker>((ref) => const StickerPicker());

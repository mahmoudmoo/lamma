import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

/// Where a new profile picture comes from.
enum AvatarSource { camera, gallery }

/// Picks a picture from the camera or the gallery. A seam for tests: widget tests swap in a fake
/// that returns bytes, since the platform pickers can't run there.
class AvatarPicker {
  const AvatarPicker([this._picker]);

  final ImagePicker? _picker;

  /// The picked picture's bytes, or null when the player backs out.
  ///
  /// The picker scales the picture down to 1024 px and re-compresses it, so a phone photo of
  /// several MB arrives well under the API's 2 MB limit; the API then makes the 256 px avatar.
  Future<Uint8List?> pick(AvatarSource source) async {
    final file = await (_picker ?? ImagePicker()).pickImage(
      source: source == AvatarSource.camera ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 85,
      preferredCameraDevice: CameraDevice.front,
    );
    return file?.readAsBytes();
  }
}

final avatarPickerProvider = Provider<AvatarPicker>((ref) => const AvatarPicker());

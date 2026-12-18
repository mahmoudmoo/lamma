import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lamma/features/profile/data/avatar_picker.dart';

class _Picker extends ImagePicker {
  _Picker(this.file);

  final XFile? file;
  final calls = <(ImageSource, double?, double?, int?, CameraDevice)>[];

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    calls.add((source, maxWidth, maxHeight, imageQuality, preferredCameraDevice));
    return file;
  }
}

void main() {
  test('picks a scaled-down picture and returns its bytes', () async {
    final picker = _Picker(XFile.fromData(Uint8List.fromList([7, 8, 9])));
    final bytes = await AvatarPicker(picker).pick(AvatarSource.gallery);

    expect(bytes, [7, 8, 9]);
    expect(picker.calls.single, (ImageSource.gallery, 1024.0, 1024.0, 85, CameraDevice.front));
  });

  test('the camera source opens the camera; backing out gives null', () async {
    final picker = _Picker(null);
    expect(await AvatarPicker(picker).pick(AvatarSource.camera), isNull);
    expect(picker.calls.single.$1, ImageSource.camera);
  });
}

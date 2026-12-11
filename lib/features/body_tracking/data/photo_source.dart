import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

/// Origem das fotos de progresso (substituida nos testes).
abstract interface class PhotoSource {
  bool get supportsCamera;

  /// JPEG reduzido (lado maior ~1280 px) ou `null` se a pessoa cancelar.
  Future<Uint8List?> pick({required bool fromCamera});
}

final class ImagePickerPhotoSource implements PhotoSource {
  ImagePickerPhotoSource({
    ImagePicker? picker,
    this.maxSide = 1280,
    this.quality = 82,
  }) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  /// Lado maior da imagem reduzida, em px.
  final double maxSide;

  /// Qualidade JPEG (0-100).
  final int quality;

  @override
  bool get supportsCamera =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<Uint8List?> pick({required bool fromCamera}) async {
    final file = await _picker.pickImage(
      source: fromCamera && supportsCamera
          ? ImageSource.camera
          : ImageSource.gallery,
      maxWidth: maxSide,
      maxHeight: maxSide,
      imageQuality: quality,
      preferredCameraDevice: CameraDevice.rear,
    );
    return file?.readAsBytes();
  }
}

final photoSourceProvider = Provider<PhotoSource>((ref) {
  return ImagePickerPhotoSource();
});

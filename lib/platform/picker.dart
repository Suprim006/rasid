import 'package:image_picker/image_picker.dart' as ip;

/// Camera and gallery. Both return cache copies of the chosen images.
abstract class Picker {
  /// Null when the user backs out.
  Future<String?> pickCamera();

  /// Empty when the user backs out.
  Future<List<String>> pickGallery();
}

class ImagePickerPicker implements Picker {
  final _picker = ip.ImagePicker();

  @override
  Future<String?> pickCamera() async =>
      (await _picker.pickImage(source: ip.ImageSource.camera))?.path;

  @override
  Future<List<String>> pickGallery() async => [
    for (final f in await _picker.pickMultiImage()) f.path,
  ];
}

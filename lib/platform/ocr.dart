import '../domain/ocr_types.dart';

/// Reads the text of one image. The ML Kit adapter implements it on the phone; tests use a fake.
abstract class OcrEngine {
  Future<OcrResult> read(String imagePath, OcrScript script);
  Future<void> close();
}

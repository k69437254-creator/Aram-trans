import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// استخراج نص حقيقي من الصور باستخدام محرك Google ML Kit (يعمل محليًا على الجهاز).
class OcrService {
  static final TextRecognizer _recognizer =
      TextRecognizer(script: TextRecognitionScript.latin);

  static Future<String> extractText(String imagePath) async {
    final input = InputImage.fromFilePath(imagePath);
    final result = await _recognizer.processImage(input);
    return result.text;
  }

  static void dispose() {
    _recognizer.close();
  }
}

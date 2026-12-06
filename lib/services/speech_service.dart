import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';

/// خدمة صوتية حقيقية: تسجيل ميكروفون حي + تحويله لنص، وكذلك نطق الترجمة.
class SpeechService {
  static final stt.SpeechToText _speech = stt.SpeechToText();
  static final FlutterTts _tts = FlutterTts();
  static bool _ready = false;

  static Future<bool> init() async {
    _ready = await _speech.initialize();
    return _ready;
  }

  static bool get isListening => _speech.isListening;

  /// يبدأ الاستماع الحي؛ onResult يُستدعى بشكل متكرر بالنص الجزئي ثم النهائي.
  static Future<void> startListening({
    required void Function(String text, bool isFinal) onResult,
    String localeId = 'en_US',
  }) async {
    if (!_ready) await init();
    await _speech.listen(
      localeId: localeId,
      onResult: (r) => onResult(r.recognizedWords, r.finalResult),
      listenFor: const Duration(minutes: 5),
      pauseFor: const Duration(seconds: 4),
    );
  }

  static Future<void> stopListening() => _speech.stop();

  static Future<void> speak(String text, {String langCode = 'ar'}) async {
    await _tts.setLanguage(_ttsLocale(langCode));
    await _tts.setSpeechRate(0.46);
    await _tts.speak(text);
  }

  static Future<void> stopSpeaking() => _tts.stop();

  static String _ttsLocale(String code) {
    switch (code) {
      case 'ar':
        return 'ar-SA';
      case 'en':
        return 'en-US';
      case 'fr':
        return 'fr-FR';
      case 'es':
        return 'es-ES';
      case 'de':
        return 'de-DE';
      case 'tr':
        return 'tr-TR';
      default:
        return 'en-US';
    }
  }
}

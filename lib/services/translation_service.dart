import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:google_mlkit_translation/google_mlkit_translation.dart';
import 'package:google_mlkit_language_id/google_mlkit_language_id.dart';
import 'slang_service.dart';

class TranslationResult {
  final String text;
  final String? detectedLang;
  TranslationResult(this.text, {this.detectedLang});
}

/// خدمة ترجمة حقيقية تعمل بالكامل على الجهاز (On-Device) عبر محرك ترجمة جوجل
/// المحلي: بلا أي مفتاح API يُطلب من المستخدم، وبلا حدّ لعدد الطلبات، وبلا اتصال
/// إنترنت مطلوب بعد تنزيل حزمة اللغة مرة واحدة فقط لكل لغة.
/// يبقى هناك احتياطي عبر الإنترنت (بلا مفتاح أيضًا) يُستخدم تلقائيًا وبصمت
/// فقط إذا تعذّر تنزيل نموذج اللغة المحلي لأي سبب (مثل انعدام الاتصال تمامًا
/// في أول استخدام لتلك اللغة تحديدًا).
class TranslationService {
  static final OnDeviceTranslatorModelManager _modelManager =
      OnDeviceTranslatorModelManager();
  static final Map<String, OnDeviceTranslator> _translators = {};
  static LanguageIdentifier? _langId;

  /// كل اللغات المعروضة في التطبيق مدعومة محليًا بمحرك الترجمة على الجهاز.
  static const Map<String, TranslateLanguage> supportedLocalLanguages = {
    'ar': TranslateLanguage.arabic,
    'en': TranslateLanguage.english,
    'fr': TranslateLanguage.french,
    'es': TranslateLanguage.spanish,
    'de': TranslateLanguage.german,
    'tr': TranslateLanguage.turkish,
    'fa': TranslateLanguage.persian,
    'ur': TranslateLanguage.urdu,
    'hi': TranslateLanguage.hindi,
    'zh-CN': TranslateLanguage.chinese,
    'ja': TranslateLanguage.japanese,
    'ko': TranslateLanguage.korean,
    'ru': TranslateLanguage.russian,
    'pt': TranslateLanguage.portuguese,
    'it': TranslateLanguage.italian,
  };

  static bool isSupportedLocally(String code) => supportedLocalLanguages.containsKey(code);

  static Future<bool> isModelDownloaded(String code) async {
    final lang = supportedLocalLanguages[code];
    if (lang == null) return false;
    return _modelManager.isModelDownloaded(lang.bcpCode);
  }

  static Future<void> ensureLanguageReady(String code) async {
    final lang = supportedLocalLanguages[code];
    if (lang == null) return;
    final downloaded = await _modelManager.isModelDownloaded(lang.bcpCode);
    if (!downloaded) {
      await _modelManager.downloadModel(lang.bcpCode, isWifiRequired: false);
    }
  }

  /// يُستخدم من شاشة الإعدادات لتنزيل كل نماذج اللغات دفعة واحدة مسبقًا،
  /// بحيث لا ينتظر المستخدم أي تنزيل لاحقًا أثناء الترجمة الفعلية.
  static Future<void> downloadAllModels({void Function(String code)? onEach}) async {
    for (final code in supportedLocalLanguages.keys) {
      await ensureLanguageReady(code);
      onEach?.call(code);
    }
  }

  static Future<String> detectLanguage(String text) async {
    _langId ??= LanguageIdentifier(confidenceThreshold: 0.4);
    final code = await _langId!.identifyLanguage(text);
    if (code == 'und' || code.isEmpty) return 'en';
    if (code.startsWith('zh')) return 'zh-CN';
    return code;
  }

  static OnDeviceTranslator _translatorFor(String source, String target) {
    final key = '$source>$target';
    return _translators.putIfAbsent(
      key,
      () => OnDeviceTranslator(
        sourceLanguage: supportedLocalLanguages[source] ?? TranslateLanguage.english,
        targetLanguage: supportedLocalLanguages[target] ?? TranslateLanguage.arabic,
      ),
    );
  }

  static Future<TranslationResult> translate({
    required String text,
    required String sourceLang,
    required String targetLang,
  }) async {
    if (text.trim().isEmpty) return TranslationResult('');

    var actualSource = sourceLang;
    if (sourceLang == 'auto') {
      actualSource = await detectLanguage(text);
    }

    // Preserve the source register for profanity. For a standalone term that
    // ML Kit commonly echoes, use the explicit Arabic lexical equivalent.
    if (actualSource == 'en' && targetLang == 'ar') {
      final direct = await SlangService.directArabicProfanityTranslation(text);
      if (direct != null) {
        return TranslationResult(direct, detectedLang: actualSource);
      }
    }

    // تطبيع العامية والاختصارات الأمريكية إلى صياغة واضحة قبل الترجمة نفسها،
    // فقط عندما يكون النص الأصلي إنجليزيًا، حتى تُفهَم اللهجة بدقة ولا تُترجَم
    // حرفيًا كلمة بكلمة.
    var textToTranslate = text;
    if (actualSource == 'en') {
      textToTranslate = await SlangService.normalizeEnglishSlang(text);
    }

    if (isSupportedLocally(actualSource) && isSupportedLocally(targetLang)) {
      try {
        await ensureLanguageReady(actualSource);
        await ensureLanguageReady(targetLang);
        final translator = _translatorFor(actualSource, targetLang);
        var result = await translator.translateText(textToTranslate);
        if (actualSource == 'en' && _sameForEchoCheck(result, textToTranslate)) {
          try {
            final online = await _translateOnlineFallback(
              text: text,
              sourceLang: actualSource,
              targetLang: targetLang,
            );
            if (!_sameForEchoCheck(online.text, text)) result = online.text;
          } catch (_) {
            // Keep the local result and use the lexical fallback below.
          }
        }
        result = await SlangService.replaceEchoedProfanity(
          sourceText: text,
          translatedText: result,
          targetLang: targetLang,
        );
        if (actualSource == 'en' && _sameForEchoCheck(result, text)) {
          final direct = await SlangService.directArabicProfanityTranslation(text);
          if (direct != null) result = direct;
        }
        return TranslationResult(result, detectedLang: actualSource);
      } catch (_) {
        // تجاهل الخطأ والانتقال للاحتياطي عبر الإنترنت أدناه بصمت
      }
    }
    final online = await _translateOnlineFallback(
      text: textToTranslate,
      sourceLang: actualSource,
      targetLang: targetLang,
    );
    var result = await SlangService.replaceEchoedProfanity(
      sourceText: text,
      translatedText: online.text,
      targetLang: targetLang,
    );
    if (actualSource == 'en' && _sameForEchoCheck(result, text)) {
      final direct = await SlangService.directArabicProfanityTranslation(text);
      if (direct != null) result = direct;
    }
    return TranslationResult(result, detectedLang: actualSource);
  }

  /// Document translation uses the downloaded on-device model only. Unlike
  /// interactive single-text translation, it never sends document contents to
  /// the online fallback if a local model is unavailable or fails.
  static Future<TranslationResult> translateLocalOnly({
    required String text,
    required String sourceLang,
    required String targetLang,
    String surroundingContext = '',
    FileGlossaryProfile? fileGlossary,
  }) async {
    if (text.trim().isEmpty) return TranslationResult('');

    var actualSource = sourceLang;
    if (sourceLang == 'auto') actualSource = await detectLanguage(text);
    if (!isSupportedLocally(actualSource) ||
        !isSupportedLocally(targetLang)) {
      throw UnsupportedError(
        'اللغة المحددة غير مدعومة في الترجمة المحلية: $actualSource → $targetLang',
      );
    }

    if (actualSource == 'en' && targetLang == 'ar') {
      final direct = await SlangService.directArabicProfanityTranslation(text);
      if (direct != null) {
        return TranslationResult(direct, detectedLang: actualSource);
      }
    }

    var textToTranslate = text;
    if (actualSource == 'en') {
      textToTranslate = await SlangService.normalizeEnglishSlang(
        text,
        context: surroundingContext,
        fileGlossary: fileGlossary,
      );
    }
    await ensureLanguageReady(actualSource);
    await ensureLanguageReady(targetLang);
    final translator = _translatorFor(actualSource, targetLang);
    var result = await translator.translateText(textToTranslate);
    result = await SlangService.replaceEchoedProfanity(
      sourceText: text,
      translatedText: result,
      targetLang: targetLang,
    );
    if (actualSource == 'en' && _sameForEchoCheck(result, text)) {
      final direct = await SlangService.directArabicProfanityTranslation(text);
      if (direct != null) result = direct;
    }
    return TranslationResult(result, detectedLang: actualSource);
  }

  static bool _sameForEchoCheck(String first, String second) {
    String normalize(String value) => value
        .toLowerCase()
        .replaceAll(RegExp(r'[\s.,!?;:…"“”\u0027()\[\]{}-]+'), '');
    return normalize(first) == normalize(second);
  }

  /// يقسّم النصوص الطويلة جدًا (مستندات بآلاف الصفحات) إلى دفعات آمنة،
  /// مع الحفاظ على حدود الفقرات قدر الإمكان.
  static List<String> chunkText(String text, {int maxChars = 4500}) {
    if (maxChars < 1) throw ArgumentError.value(maxChars, 'maxChars');
    if (text.length <= maxChars) return [text];
    final chunks = <String>[];
    var start = 0;
    while (start < text.length) {
      var end = (start + maxChars).clamp(0, text.length).toInt();
      if (end < text.length) {
        final minimumBreak = start + (maxChars ~/ 2);
        final newline = text.lastIndexOf('\n', end - 1);
        if (newline >= minimumBreak) {
          end = newline + 1;
        } else {
          final whitespace = text.lastIndexOf(RegExp(r'\s'), end - 1);
          if (whitespace >= minimumBreak) end = whitespace + 1;
        }
      }
      if (end <= start) end = (start + maxChars).clamp(0, text.length).toInt();
      chunks.add(text.substring(start, end));
      start = end;
    }
    return chunks;
  }

  /// ترجمة نص طويل جدًا مع تقرير تقدّم حي. بما أن الترجمة تتم على الجهاز،
  /// لا توجد قيود على عدد الطلبات، والسرعة تعتمد فقط على معالج الهاتف.
  static Future<String> translateLongText({
    required String fullText,
    required String sourceLang,
    required String targetLang,
    void Function(double progress)? onProgress,
  }) async {
    final chunks = chunkText(fullText);
    final out = StringBuffer();
    for (var i = 0; i < chunks.length; i++) {
      String translated = '';
      try {
        final r = await translate(text: chunks[i], sourceLang: sourceLang, targetLang: targetLang);
        translated = r.text;
      } catch (e) {
        translated = chunks[i]; // في أسوأ الحالات نُبقي المقطع كما هو بدل إيقاف العملية بالكامل
      }
      out.writeln(translated);
      onProgress?.call((i + 1) / chunks.length);
    }
    return out.toString().trim();
  }

  /// احتياطي عبر الإنترنت بلا أي مفتاح (نفس أسلوب جوجل ترانسليت العام)،
  /// يُستخدم فقط إذا تعذّر تنزيل النموذج المحلي لأي سبب نادر.
  static Future<TranslationResult> _translateOnlineFallback({
    required String text,
    required String sourceLang,
    required String targetLang,
  }) async {
    final uri = Uri.https('translate.googleapis.com', '/translate_a/single', {
      'client': 'gtx',
      'sl': sourceLang == 'auto' ? 'auto' : sourceLang,
      'tl': targetLang,
      'dt': 't',
      'q': text,
    });
    final res = await http.get(uri);
    if (res.statusCode != 200) {
      throw Exception('تعذّر الاتصال بأي محرك ترجمة حاليًا (${res.statusCode})');
    }
    final data = jsonDecode(utf8.decode(res.bodyBytes));
    final buffer = StringBuffer();
    for (final seg in data[0]) {
      buffer.write(seg[0]);
    }
    return TranslationResult(buffer.toString());
  }
}

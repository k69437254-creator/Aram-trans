import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarjuman_pro/services/slang_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SlangService', () {
    test('bundles 10,000 unique slang terms', () async {
      final raw = await rootBundle.loadString('assets/data/slang_glossary.json');
      final rows = jsonDecode(raw) as List<dynamic>;
      final terms = rows
          .map((row) => (row['match'] as String).toLowerCase())
          .toSet();
      expect(terms.length, 10000);
    });

    test('expands a common American colloquial expression', () async {
      final result = await SlangService.normalizeEnglishSlang('finna leave');
      expect(result.toLowerCase(), contains('about to'));
    });

    test('does not soften profanity before the MT model receives it', () async {
      final result = await SlangService.normalizeEnglishSlang('Fucker');
      expect(result, 'Fucker');
    });

    test('direct fallback translates the standalone echoed profanity', () async {
      final result = await SlangService.directArabicProfanityTranslation('Fucker!');
      expect(result, 'يا ابن القحبة');
    });

    test('replaces only a vulgar term echoed by the model', () async {
      final result = await SlangService.replaceEchoedProfanity(
        sourceText: 'He is a fucker.',
        translatedText: 'هو fucker.',
        targetLang: 'ar',
      );
      expect(result, 'هو يا ابن القحبة.');
    });
  });
}

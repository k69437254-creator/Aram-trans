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

    test('expands common social abbreviations into translatable context',
        () async {
      final result = await SlangService.normalizeEnglishSlang('idk tbh, ngl');
      expect(result.toLowerCase(), anyOf(contains("i don't know"), contains('i do not know')));
      expect(result, contains('to be honest'));
      expect(result, contains('not going to lie'));
    });

    test('uses neighboring context to choose an ambiguous dictionary sense',
        () async {
      final result = await SlangService.normalizeEnglishSlang(
        'That was like hot dog down a hallway.',
        context: 'They were having sex.',
      );
      expect(result, contains('the hot dog represents a penis'));
    });

    test('uses the document-specific glossary prior for ambiguous senses',
        () async {
      final raw = await rootBundle.loadString('assets/data/slang_glossary.json');
      final rows = (jsonDecode(raw) as List<dynamic>)
          .where((row) =>
              (row['match'] as String).toLowerCase() ==
              'hot dog down a hallway')
          .toList();
      expect(rows.length, greaterThan(1));
      final selectedMeaning = rows.last['expand'] as String;
      final profile = FileGlossaryProfile.fromRows(<Map<String, dynamic>>[
        {
          'term': 'hot dog down a hallway',
          'meaning': selectedMeaning,
          'occurrences': 40,
          'contextWords': ['unusual-document-context'],
        },
      ]);

      final result = await SlangService.normalizeEnglishSlang(
        'hot dog down a hallway',
        fileGlossary: profile,
      );

      expect(result, contains(selectedMeaning));
    });

    test('extracts only known file terms with counts and local examples',
        () async {
      final glossary = await SlangService.extractFileGlossary(
        'No cap, I am finna go.\nNo cap, this is the truth.',
      );
      final noCap = glossary.firstWhere(
        (entry) => (entry['term'] as String).toLowerCase() == 'no cap',
      );
      expect(noCap['occurrences'], 2);
      expect((noCap['meaning'] as String).isNotEmpty, isTrue);
      expect((noCap['examples'] as List).isNotEmpty, isTrue);
      expect((noCap['contextWords'] as List).isNotEmpty, isTrue);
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

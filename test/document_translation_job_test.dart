import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tarjuman_pro/services/document_translation_job_service.dart';
import 'package:tarjuman_pro/services/translation_service.dart';

void main() {
  group('Document translation job persistence', () {
    test('round-trips progress and error state through JSON', () {
      const original = DocumentTranslationJob(
        id: 'job-id',
        fileName: 'dialogues.txt',
        sourcePath: '/private/source.txt',
        extractedPath: '/private/source.txt',
        sourceHash: 'sha256',
        sourceLang: 'en',
        targetLang: 'ar',
        totalChunks: 100,
        completedChunks: 37,
        totalLines: 495000,
        completedLines: 182300,
        recognizedGlossaryTerms: 120,
        status: 'paused',
        lastError: 'test failure',
        updatedAt: '2026-12-07T00:00:00Z',
      );
      final encoded = jsonEncode(original.toJson());
      final decoded = DocumentTranslationJob.fromJson(
        jsonDecode(encoded) as Map<String, dynamic>,
      );

      expect(decoded.id, original.id);
      expect(decoded.completedChunks, 37);
      expect(decoded.completedLines, 182300);
      expect(decoded.progress, closeTo(0.37, 0.0001));
      expect(decoded.lastError, 'test failure');
    });
  });

  group('Document chunking', () {
    test('preserves the exact input when chunks are rejoined', () {
      const source =
          'First line with dialogue.\r\nSecond line is longer than the limit.\nThird line.';
      final chunks = TranslationService.chunkText(source, maxChars: 18);

      expect(chunks.length, greaterThan(1));
      expect(chunks.join(), source);
      expect(chunks.every((chunk) => chunk.length <= 18), isTrue);
    });
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'document_service.dart';
import 'slang_service.dart';
import 'translation_service.dart';

/// A resumable, app-private translation job. Source material and glossary
/// examples are kept on-device; document chunks never use the web fallback.
class DocumentTranslationJob {
  final String id;
  final String fileName;
  final String sourcePath;
  final String extractedPath;
  final String sourceHash;
  final String sourceLang;
  final String targetLang;
  final int totalChunks;
  final int completedChunks;
  final int totalLines;
  final int completedLines;
  final int recognizedGlossaryTerms;
  final String status;
  final String? lastError;
  final String updatedAt;

  const DocumentTranslationJob({
    required this.id,
    required this.fileName,
    required this.sourcePath,
    required this.extractedPath,
    required this.sourceHash,
    required this.sourceLang,
    required this.targetLang,
    required this.totalChunks,
    required this.completedChunks,
    required this.totalLines,
    required this.completedLines,
    required this.recognizedGlossaryTerms,
    required this.status,
    required this.updatedAt,
    this.lastError,
  });

  double get progress => totalChunks == 0 ? 1 : completedChunks / totalChunks;
  bool get isComplete => status == 'completed' || completedChunks >= totalChunks;

  DocumentTranslationJob copyWith({
    int? totalChunks,
    int? completedChunks,
    int? completedLines,
    int? recognizedGlossaryTerms,
    String? status,
    String? lastError,
    bool clearError = false,
    String? updatedAt,
  }) =>
      DocumentTranslationJob(
        id: id,
        fileName: fileName,
        sourcePath: sourcePath,
        extractedPath: extractedPath,
        sourceHash: sourceHash,
        sourceLang: sourceLang,
        targetLang: targetLang,
        totalChunks: totalChunks ?? this.totalChunks,
        completedChunks: completedChunks ?? this.completedChunks,
        totalLines: totalLines,
        completedLines: completedLines ?? this.completedLines,
        recognizedGlossaryTerms:
            recognizedGlossaryTerms ?? this.recognizedGlossaryTerms,
        status: status ?? this.status,
        updatedAt: updatedAt ?? this.updatedAt,
        lastError: clearError ? null : lastError ?? this.lastError,
      );

  Map<String, Object?> toJson() => {
        'version': 1,
        'id': id,
        'fileName': fileName,
        'sourcePath': sourcePath,
        'extractedPath': extractedPath,
        'sourceHash': sourceHash,
        'sourceLang': sourceLang,
        'targetLang': targetLang,
        'totalChunks': totalChunks,
        'completedChunks': completedChunks,
        'totalLines': totalLines,
        'completedLines': completedLines,
        'recognizedGlossaryTerms': recognizedGlossaryTerms,
        'status': status,
        'lastError': lastError,
        'updatedAt': updatedAt,
      };

  factory DocumentTranslationJob.fromJson(Map<String, dynamic> json) =>
      DocumentTranslationJob(
        id: json['id'] as String,
        fileName: json['fileName'] as String,
        sourcePath: json['sourcePath'] as String,
        extractedPath: json['extractedPath'] as String,
        sourceHash: json['sourceHash'] as String,
        sourceLang: json['sourceLang'] as String,
        targetLang: json['targetLang'] as String,
        totalChunks: (json['totalChunks'] as num?)?.toInt() ?? 0,
        completedChunks: (json['completedChunks'] as num?)?.toInt() ?? 0,
        totalLines: (json['totalLines'] as num?)?.toInt() ?? 0,
        completedLines: (json['completedLines'] as num?)?.toInt() ?? 0,
        recognizedGlossaryTerms:
            (json['recognizedGlossaryTerms'] as num?)?.toInt() ?? 0,
        status: json['status'] as String? ?? 'paused',
        lastError: json['lastError'] as String?,
        updatedAt: json['updatedAt'] as String? ?? '',
      );
}

class DocumentTranslationPreview {
  final int chunkIndex;
  final String source;
  final String translated;
  final List<DocumentTranslationPair> pairs;

  const DocumentTranslationPreview({
    required this.chunkIndex,
    required this.source,
    required this.translated,
    this.pairs = const [],
  });
}

class DocumentTranslationPair {
  final String source;
  final String translated;

  const DocumentTranslationPair({
    required this.source,
    required this.translated,
  });
}

class DocumentTranslationJobService {
  static const int chunkSize = 4500;
  static const int previewPageSize = 4;
  static final Set<String> _pauseRequests = <String>{};
  static final Set<String> _activeJobs = <String>{};
  static String? _cachedJobId;
  static List<String>? _cachedChunks;
  static String? _cachedGlossaryJobId;
  static FileGlossaryProfile? _cachedGlossary;

  static Future<Directory> _root() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory(p.join(support.path, 'translation_jobs'));
    await directory.create(recursive: true);
    return directory;
  }

  static String _safeName(String value) =>
      value.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');

  static Future<File> _manifestFile(String id) async =>
      File(p.join((await _root()).path, id, 'job.json'));

  static Future<File> _chunkFile(String id, int index) async {
    final directory = Directory(p.join((await _root()).path, id, 'chunks'));
    await directory.create(recursive: true);
    return File(p.join(directory.path, '${index.toString().padLeft(7, '0')}.txt'));
  }

  static Future<List<String>> _chunksFor(DocumentTranslationJob job) async {
    if (_cachedJobId == job.id && _cachedChunks != null) return _cachedChunks!;
    final source = File(job.extractedPath);
    if (!await source.exists()) {
      throw const FileSystemException('ملف المصدر المحفوظ غير موجود.');
    }
    final chunks = TranslationService.chunkText(
      await source.readAsString(),
      maxChars: chunkSize,
    );
    _cachedJobId = job.id;
    _cachedChunks = chunks;
    return chunks;
  }

  static Future<FileGlossaryProfile?> _glossaryFor(
    DocumentTranslationJob job,
  ) async {
    if (_cachedGlossaryJobId == job.id) return _cachedGlossary;
    try {
      final root = await _root();
      final file = File(p.join(root.path, job.id, 'file_glossary.json'));
      var rows = await readFileGlossary(job.id);
      final needsRefresh = !await file.exists() ||
          rows.any((row) => !row.containsKey('contextWords') ||
              ((row['meaning'] as String?) ?? '').toLowerCase().contains('used to'));
      if (needsRefresh) {
        final source = File(job.extractedPath);
        if (await source.exists()) {
          final glossary = await SlangService.extractFileGlossary(
            await source.readAsString(),
          );
          await file.writeAsString(jsonEncode(glossary), flush: true);
          rows = glossary
              .map((row) => Map<String, dynamic>.from(row))
              .toList(growable: false);
          await _save(job.copyWith(
            recognizedGlossaryTerms: rows.length,
            updatedAt: DateTime.now().toUtc().toIso8601String(),
          ));
        }
      }
      _cachedGlossaryJobId = job.id;
      _cachedGlossary = rows.isEmpty ? null : FileGlossaryProfile.fromRows(rows);
      return _cachedGlossary;
    } catch (_) {
      // The dictionary profile is an enhancement; a bad local cache must not
      // prevent translation with the bundled lexicon and adjacent context.
      _cachedGlossaryJobId = job.id;
      _cachedGlossary = null;
      return null;
    }
  }

  static Future<void> _save(DocumentTranslationJob job) async {
    final file = await _manifestFile(job.id);
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(jsonEncode(job.toJson()), flush: true);
    if (await file.exists()) await file.delete();
    await temporary.rename(file.path);
  }

  static Future<DocumentTranslationJob> _readManifest(File file) async {
    final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    return DocumentTranslationJob.fromJson(json);
  }

  static Future<DocumentTranslationJob> _reconcile(
    DocumentTranslationJob job,
  ) async {
    var completed = 0;
    for (; completed < job.totalChunks; completed++) {
      final part = await _chunkFile(job.id, completed);
      if (!await part.exists()) break;
    }
    if (completed != job.completedChunks) {
      var completedLines = 0;
      final extracted = File(job.extractedPath);
      if (completed > 0 && await extracted.exists()) {
        final chunks = TranslationService.chunkText(
          await extracted.readAsString(),
          maxChars: chunkSize,
        );
        for (var index = 0; index < completed && index < chunks.length; index++) {
          completedLines += _countLines(chunks[index]);
        }
      }
      job = job.copyWith(
        completedChunks: completed,
        completedLines: completedLines,
        status: completed >= job.totalChunks ? 'completed' : 'paused',
        clearError: true,
        updatedAt: DateTime.now().toUtc().toIso8601String(),
      );
      await _save(job);
    }
    return job;
  }

  static Future<List<DocumentTranslationJob>> listJobs() async {
    final root = await _root();
    final jobs = <DocumentTranslationJob>[];
    await for (final entity in root.list(followLinks: false)) {
      if (entity is! Directory) continue;
      final file = File(p.join(entity.path, 'job.json'));
      if (!await file.exists()) continue;
      try {
        jobs.add(await _reconcile(await _readManifest(file)));
      } catch (_) {
        // An incomplete manifest is ignored; temporary metadata is never shown.
      }
    }
    jobs.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return jobs;
  }

  /// Copies an imported file into app-private storage and either creates a job
  /// or returns the existing job for the same source and language pair.
  static Future<DocumentTranslationJob> importFile({
    required String pickedPath,
    required String fileName,
    required String sourceLang,
    required String targetLang,
    void Function(String message)? onStatus,
  }) async {
    final pickedFile = File(pickedPath);
    if (!await pickedFile.exists()) {
      throw const FileSystemException('لم يعد الملف المحدد متاحًا.');
    }
    onStatus?.call('جارٍ فحص الملف وحفظ نسخة آمنة على الجهاز…');
    final sourceHash = (await sha256.bind(pickedFile.openRead()).first).toString();
    final id = sha256
        .convert(utf8.encode('$sourceHash|$sourceLang|$targetLang'))
        .toString()
        .substring(0, 24);
    final manifest = await _manifestFile(id);
    if (await manifest.exists()) {
      final existing = await _reconcile(await _readManifest(manifest));
      final extracted = File(existing.extractedPath);
      if (await extracted.exists()) return existing;
    }

    final root = await _root();
    final jobDirectory = Directory(p.join(root.path, id));
    await jobDirectory.create(recursive: true);
    final extension = p.extension(fileName).isEmpty ? '.txt' : p.extension(fileName);
    final sourceCopy = File(p.join(jobDirectory.path, 'source$extension'));
    await pickedFile.copy(sourceCopy.path);

    onStatus?.call('جارٍ استخراج النص وبناء فهرس المصطلحات المحلي…');
    final rawText = await DocumentService.extractText(sourceCopy.path);
    if (rawText.trim().isEmpty) {
      throw const FormatException('لم يُعثر على نص قابل للترجمة داخل الملف.');
    }
    final extractedFile = extension.toLowerCase() == '.txt'
        ? sourceCopy
        : File(p.join(jobDirectory.path, 'extracted.txt'));
    if (extractedFile.path != sourceCopy.path) {
      await extractedFile.writeAsString(rawText, flush: true);
    }
    final chunks = TranslationService.chunkText(rawText, maxChars: chunkSize);
    _cachedJobId = id;
    _cachedChunks = chunks;
    final nonEmptyLines = const LineSplitter()
        .convert(rawText)
        .where((line) => line.trim().isNotEmpty)
        .length;
    final sample = chunks.firstWhere((chunk) => chunk.trim().isNotEmpty);
    final resolvedSource = sourceLang == 'auto'
        ? await TranslationService.detectLanguage(sample)
        : sourceLang;
    final initial = DocumentTranslationJob(
      id: id,
      fileName: p.basename(fileName),
      sourcePath: sourceCopy.path,
      extractedPath: extractedFile.path,
      sourceHash: sourceHash,
      sourceLang: resolvedSource,
      targetLang: targetLang,
      totalChunks: chunks.length,
      completedChunks: 0,
      totalLines: nonEmptyLines,
      completedLines: 0,
      recognizedGlossaryTerms: 0,
      status: 'paused',
      updatedAt: DateTime.now().toUtc().toIso8601String(),
    );
    await _save(initial);

    try {
      onStatus?.call('جارٍ تحليل المصطلحات المعروفة في هذا الملف محليًا…');
      final glossary = await SlangService.extractFileGlossary(rawText);
      final glossaryFile = File(p.join(jobDirectory.path, 'file_glossary.json'));
      await glossaryFile.writeAsString(jsonEncode(glossary), flush: true);
      final updated = initial.copyWith(
        recognizedGlossaryTerms: glossary.length,
        updatedAt: DateTime.now().toUtc().toIso8601String(),
      );
      _cachedGlossaryJobId = id;
      _cachedGlossary = FileGlossaryProfile.fromRows(
        glossary.map((row) => Map<String, dynamic>.from(row)),
      );
      await _save(updated);
      return updated;
    } catch (error) {
      // The translation still uses the full bundled glossary if the local
      // report cannot be generated; do not block the user's translation.
      return initial.copyWith(
        lastError: 'تعذر إنشاء ملخص القاموس: $error',
        updatedAt: DateTime.now().toUtc().toIso8601String(),
      );
    }
  }

  static Future<DocumentTranslationJob?> loadJob(String id) async {
    final file = await _manifestFile(id);
    if (!await file.exists()) return null;
    return _reconcile(await _readManifest(file));
  }

  static List<String> _sentenceSegments(String text) {
    final segments = text
        .split(RegExp(r'(?<=[.!?؟。！？…])\s+|\r?\n+'))
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList(growable: false);
    return segments.isEmpty ? <String>[text.trim()] : segments;
  }

  static String _encodePairs(List<Map<String, String>> pairs) => jsonEncode({
        'version': 2,
        'pairs': pairs,
      });

  static Future<List<Map<String, String>>> _readPairs(
    File file,
    String source,
  ) async {
    final raw = await file.readAsString();
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final rows = decoded['pairs'];
      if (rows is List) {
        final pairs = rows
            .whereType<Map<String, dynamic>>()
            .map((row) => <String, String>{
                  'source': row['source'] as String? ?? '',
                  'translation': row['translation'] as String? ?? '',
                })
            .where((row) => row['source']!.isNotEmpty)
            .toList(growable: false);
        if (pairs.isNotEmpty) return pairs;
      }
    } catch (_) {
      // Older jobs stored plain translated text; keep them readable.
    }
    return <Map<String, String>>[
      {'source': source.trim(), 'translation': raw.trim()},
    ];
  }

  /// Translates one stored chunk at a time and commits each result atomically.
  /// Closing the screen/app may interrupt the current chunk; completed chunks
  /// are retained and the interrupted chunk is retried on the next resume.
  static Future<DocumentTranslationJob> translateOrResume(
    String id, {
    void Function(DocumentTranslationJob job)? onProgress,
  }) async {
    if (!_activeJobs.add(id)) {
      throw StateError('هذه المهمة قيد المعالجة بالفعل.');
    }
    try {
      final loadedJob = await loadJob(id);
      if (loadedJob == null) throw StateError('تعذر العثور على مهمة الترجمة.');
      var job = loadedJob;
      final chunks = await _chunksFor(job);
      final fileGlossary = await _glossaryFor(job);
      if (chunks.length != job.totalChunks) {
        job = job.copyWith(
          totalChunks: chunks.length,
          completedChunks: 0,
          status: 'paused',
          clearError: true,
          updatedAt: DateTime.now().toUtc().toIso8601String(),
        );
        await _save(job);
      }
      _pauseRequests.remove(id);
      job = job.copyWith(
        status: 'running',
        clearError: true,
        updatedAt: DateTime.now().toUtc().toIso8601String(),
      );
      await _save(job);
      onProgress?.call(job);

      var completedLines = 0;
      for (var index = 0; index < job.completedChunks; index++) {
        completedLines += _countLines(chunks[index]);
      }
      for (var index = job.completedChunks; index < chunks.length; index++) {
        if (_pauseRequests.contains(id)) {
          job = job.copyWith(
            status: 'paused',
            updatedAt: DateTime.now().toUtc().toIso8601String(),
          );
          await _save(job);
          onProgress?.call(job);
          return job;
        }
        final before = index == 0 ? '' : _tail(chunks[index - 1], 700);
        final after = index + 1 >= chunks.length ? '' : _head(chunks[index + 1], 700);
        final context = [before, after].where((part) => part.isNotEmpty).join('\n');
        try {
          final pairs = <Map<String, String>>[];
          final sentences = _sentenceSegments(chunks[index]);
          for (var sentenceIndex = 0; sentenceIndex < sentences.length; sentenceIndex++) {
            final sentenceBefore = sentenceIndex == 0
                ? context
                : sentences[sentenceIndex - 1];
            final sentenceAfter = sentenceIndex + 1 >= sentences.length
                ? ''
                : sentences[sentenceIndex + 1];
            final result = await TranslationService.translateLocalOnly(
              text: sentences[sentenceIndex],
              sourceLang: job.sourceLang,
              targetLang: job.targetLang,
              surroundingContext: [sentenceBefore, sentenceAfter]
                  .where((part) => part.isNotEmpty)
                  .join('\n'),
              fileGlossary: fileGlossary,
            );
            pairs.add({
              'source': sentences[sentenceIndex],
              'translation': result.text.trim(),
            });
          }
          final partFile = await _chunkFile(id, index);
          final temporary = File('${partFile.path}.tmp');
          await temporary.writeAsString(
            _encodePairs(pairs),
            flush: true,
          );
          if (await partFile.exists()) await partFile.delete();
          await temporary.rename(partFile.path);
          job = job.copyWith(
            completedChunks: index + 1,
            completedLines: completedLines + _countLines(chunks[index]),
            status: 'running',
            clearError: true,
            updatedAt: DateTime.now().toUtc().toIso8601String(),
          );
          await _save(job);
          completedLines += _countLines(chunks[index]);
          onProgress?.call(job);
        } catch (error) {
          job = job.copyWith(
            status: 'failed',
            lastError: error.toString(),
            updatedAt: DateTime.now().toUtc().toIso8601String(),
          );
          await _save(job);
          onProgress?.call(job);
          return job;
        }
        await Future<void>.delayed(const Duration(milliseconds: 8));
      }
      job = job.copyWith(
        status: 'completed',
        completedChunks: chunks.length,
        completedLines: job.totalLines,
        updatedAt: DateTime.now().toUtc().toIso8601String(),
      );
      await _save(job);
      onProgress?.call(job);
      return job;
    } finally {
      _activeJobs.remove(id);
    }
  }

  static void requestPause(String id) => _pauseRequests.add(id);

  static Future<List<DocumentTranslationPreview>> readPreviewPage(
    String id, {
    int page = 0,
  }) async {
    final job = await loadJob(id);
    if (job == null || job.completedChunks == 0) return const [];
    final chunks = await _chunksFor(job);
    final end = job.completedChunks - (page * previewPageSize);
    if (end <= 0) return const [];
    final start = (end - previewPageSize).clamp(0, end).toInt();
    final previews = <DocumentTranslationPreview>[];
    for (var index = start; index < end; index++) {
      final partFile = await _chunkFile(id, index);
      if (!await partFile.exists()) continue;
      final pairs = await _readPairs(partFile, chunks[index]);
      previews.add(DocumentTranslationPreview(
        chunkIndex: index,
        source: chunks[index],
        translated: pairs.map((pair) => pair['translation']!).join('\n'),
        pairs: pairs
            .map((pair) => DocumentTranslationPair(
                  source: pair['source']!,
                  translated: pair['translation']!,
                ))
            .toList(growable: false),
      ));
    }
    return previews;
  }

  static Future<List<Map<String, dynamic>>> readFileGlossary(String id) async {
    final root = await _root();
    final file = File(p.join(root.path, id, 'file_glossary.json'));
    if (!await file.exists()) return const [];
    final value = jsonDecode(await file.readAsString()) as List<dynamic>;
    return value.whereType<Map<String, dynamic>>().toList(growable: false);
  }

  static Future<File> exportPartialResult(String id) async {
    final job = await loadJob(id);
    if (job == null) throw StateError('تعذر العثور على مهمة الترجمة.');
    final documents = await getApplicationDocumentsDirectory();
    final exportDirectory = Directory(p.join(documents.path, 'TarjumanExports'));
    await exportDirectory.create(recursive: true);
    final base = _safeName(p.basenameWithoutExtension(job.fileName));
    final output = File(p.join(
      exportDirectory.path,
      '${base}_${job.targetLang}_${job.completedChunks}of${job.totalChunks}.txt',
    ));
    final sink = output.openWrite();
    try {
      final chunks = await _chunksFor(job);
      for (var index = 0; index < job.completedChunks; index++) {
        final part = await _chunkFile(id, index);
        if (!await part.exists()) break;
        final pairs = await _readPairs(part, chunks[index]);
        for (final pair in pairs) {
          sink.writeln('[الأصل]');
          sink.writeln(pair['source']);
          sink.writeln('[الترجمة]');
          sink.writeln(pair['translation']);
          sink.writeln('');
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    return output;
  }

  /// يترجم قائمة كبيرة دون إطلاق عشرات عمليات ML Kit في اللحظة نفسها.
  /// يمكن تمرير أكثر من 30 مهمة؛ الطابور غير محدود اصطناعيًا، وأربعة عمال
  /// متوازية تحفظ السرعة وتمنع استنزاف الذاكرة على الهواتف المتوسطة.
  static Future<List<DocumentTranslationJob>> translateMany(
    Iterable<String> ids, {
    int parallelism = 4,
    void Function(DocumentTranslationJob job)? onProgress,
  }) async {
    final queue = ids.toList(growable: false);
    if (queue.isEmpty) return const [];
    final workerCount = parallelism.clamp(1, 8).toInt();
    var cursor = 0;
    final results = <DocumentTranslationJob>[];

    Future<void> worker() async {
      while (true) {
        final index = cursor++;
        if (index >= queue.length) return;
        final result = await translateOrResume(queue[index], onProgress: onProgress);
        results.add(result);
      }
    }

    await Future.wait(List<Future<void>>.generate(
      workerCount > queue.length ? queue.length : workerCount,
      (_) => worker(),
    ));
    results.sort((a, b) => a.fileName.compareTo(b.fileName));
    return results;
  }

  /// يدمج النتائج المكتملة أو الجزئية في ملف واحد، مع فواصل واضحة بين الملفات.
  static Future<File> mergeResults(Iterable<String> ids, {String? fileName}) async {
    final jobs = <DocumentTranslationJob>[];
    for (final id in ids) {
      final job = await loadJob(id);
      if (job != null && job.completedChunks > 0) jobs.add(job);
    }
    if (jobs.isEmpty) throw StateError('لا توجد نتائج محفوظة للدمج.');
    final documents = await getApplicationDocumentsDirectory();
    final directory = Directory(p.join(documents.path, 'TarjumanExports'));
    await directory.create(recursive: true);
    final output = File(p.join(directory.path, _safeName(fileName ?? 'tarjuman_merged') + '.txt'));
    final sink = output.openWrite();
    try {
      for (var fileIndex = 0; fileIndex < jobs.length; fileIndex++) {
        final job = jobs[fileIndex];
        final chunks = await _chunksFor(job);
        sink.writeln('===== ${job.fileName} (${job.targetLang}) =====');
        for (var index = 0; index < job.completedChunks; index++) {
          final part = await _chunkFile(job.id, index);
          if (!await part.exists()) break;
          final pairs = await _readPairs(part, chunks[index]);
          for (final pair in pairs) {
            sink.writeln('\n[الأصل]');
            sink.writeln(pair['source']);
            sink.writeln('[الترجمة]');
            sink.writeln(pair['translation']);
          }
        }
        if (fileIndex + 1 < jobs.length) sink.writeln('\n');
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    return output;
  }

  static String _tail(String text, int maxChars) =>
      text.length <= maxChars ? text : text.substring(text.length - maxChars);

  static String _head(String text, int maxChars) =>
      text.length <= maxChars ? text : text.substring(0, maxChars);

  static int _countLines(String text) => const LineSplitter()
      .convert(text)
      .where((line) => line.trim().isNotEmpty)
      .length;

  static String _endingSeparator(String source, bool isFinalChunk) {
    final trailing = RegExp(r'[\s\r\n]+$').firstMatch(source)?.group(0) ?? '';
    final lineBreaks = '\n'.allMatches(trailing).length;
    if (lineBreaks > 0) return List<String>.filled(lineBreaks, '\n').join();
    if (trailing.isNotEmpty) return ' ';
    return isFinalChunk ? '' : ' ';
  }
}

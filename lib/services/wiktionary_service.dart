import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

/// Optional, separately downloaded Wiktionary sense database.
/// The database is never bundled into the APK.
class WiktionaryService {
  static const String releaseTag = 'wiktionary-en-cstr-2025-11-21';
  static const String archiveName = 'aram-trans-wiktionary-en.sqlite.gz';
  static const String expectedSha256 =
      '7923cc563a51c5749bb5bc68d543de597933a96ad16ef08164a8676de7761972';
  static const int expectedArchiveBytes = 102256973;
  static const int expectedDatabaseBytes = 473526272;
  static const String downloadUrl =
      'https://github.com/k69437254-creator/Aram-trans/releases/download/$releaseTag/$archiveName';

  static Database? _database;
  static Future<Database?>? _databaseFuture;
  static bool _downloadInProgress = false;
  static Future<void> _databaseQueue = Future<void>.value();

  static Future<T> _withDatabaseLock<T>(Future<T> Function() action) {
    final previous = _databaseQueue;
    final gate = Completer<void>();
    _databaseQueue = gate.future;
    return () async {
      await previous;
      try {
        return await action();
      } finally {
        gate.complete();
      }
    }();
  }

  static Future<File> _databaseFile() async {
    final directory = await getApplicationSupportDirectory();
    return File(p.join(directory.path, 'wiktionary-en.sqlite'));
  }

  static Future<bool> isInstalled() async {
    try {
      final file = await _databaseFile();
      return file.exists();
    } catch (_) {
      return false;
    }
  }

  static Future<int?> installedBytes() async {
    try {
      final file = await _databaseFile();
      if (!await file.exists()) return null;
      return file.length();
    } catch (_) {
      return null;
    }
  }

  static Future<Database?> _openDatabaseIfInstalled() async {
    if (_database != null) return _database;
    if (_databaseFuture != null) return _databaseFuture!;
    _databaseFuture = () async {
      final file = await _databaseFile();
      if (!await file.exists()) return null;
      final db = await openDatabase(file.path, readOnly: true, singleInstance: true);
      _database = db;
      return db;
    }();
    try {
      return await _databaseFuture;
    } catch (_) {
      return null;
    } finally {
      _databaseFuture = null;
    }
  }

  /// Streams the compressed release asset to app-private storage, verifies it,
  /// decompresses to a temporary SQLite file and atomically installs it.
  static Future<void> downloadPack({
    void Function(int receivedBytes, int totalBytes)? onProgress,
    void Function(String status)? onStatus,
  }) async {
    if (_downloadInProgress) {
      throw StateError('تنزيل القاموس جارٍ بالفعل.');
    }
    _downloadInProgress = true;
    late final File databaseFile;
    late final File archiveFile;
    late final File temporaryDatabase;
    try {
      databaseFile = await _databaseFile();
      final directory = databaseFile.parent;
      await directory.create(recursive: true);
      archiveFile = File(p.join(directory.path, '$archiveName.part'));
      temporaryDatabase = File('${databaseFile.path}.installing');
      if (await archiveFile.exists()) await archiveFile.delete();
      if (await temporaryDatabase.exists()) await temporaryDatabase.delete();
    } catch (_) {
      _downloadInProgress = false;
      rethrow;
    }

    final client = http.Client();
    try {
      onStatus?.call('جارٍ تنزيل حزمة القاموس…');
      final request = http.Request('GET', Uri.parse(downloadUrl));
      final response = await client.send(request);
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('تعذّر تنزيل الحزمة (${response.statusCode})');
      }
      final totalBytes = response.contentLength ?? expectedArchiveBytes;
      var receivedBytes = 0;
      final sink = archiveFile.openWrite();
      try {
        await for (final chunk in response.stream) {
          sink.add(chunk);
          receivedBytes += chunk.length;
          onProgress?.call(receivedBytes, totalBytes);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      if (totalBytes > 0 && receivedBytes != totalBytes) {
        throw const HttpException('اكتمل تنزيل غير صالح أو غير مكتمل؛ أعد المحاولة.');
      }
      onStatus?.call('جارٍ التحقق من سلامة الملف…');
      final digest = await sha256.bind(archiveFile.openRead()).first;
      if (digest.toString().toLowerCase() != expectedSha256.toLowerCase()) {
        throw const FormatException('فشل التحقق من سلامة ملف القاموس.');
      }

      onStatus?.call('اكتمل التنزيل؛ جارٍ تجهيز القاموس على الجهاز…');
      final output = temporaryDatabase.openWrite();
      try {
        await gzip.decoder.bind(archiveFile.openRead()).pipe(output);
      } catch (_) {
        await output.close();
        rethrow;
      }
      await archiveFile.delete();

      final validationDb = await openDatabase(
        temporaryDatabase.path,
        readOnly: true,
        singleInstance: false,
      );
      try {
        final countRows = await validationDb.rawQuery('SELECT COUNT(*) AS n FROM senses');
        final senseCount = (countRows.first['n'] as int?) ?? 0;
        if (senseCount < 1000000) {
          throw FormatException('عدد سجلات القاموس غير متوقع: $senseCount');
        }
        await validationDb.rawQuery(
          'SELECT value FROM pack_info WHERE key = ?',
          ['source_snapshot'],
        );
      } finally {
        await validationDb.close();
      }

      await _withDatabaseLock(() async {
        final backupDatabase = File('${databaseFile.path}.previous');
        await _database?.close();
        _database = null;
        if (await backupDatabase.exists() && !await databaseFile.exists()) {
          await backupDatabase.rename(databaseFile.path);
        } else if (await backupDatabase.exists()) {
          await backupDatabase.delete();
        }
        var movedPrevious = false;
        try {
          if (await databaseFile.exists()) {
            await databaseFile.rename(backupDatabase.path);
            movedPrevious = true;
          }
          await temporaryDatabase.rename(databaseFile.path);
        } catch (_) {
          if (movedPrevious &&
              !await databaseFile.exists() &&
              await backupDatabase.exists()) {
            await backupDatabase.rename(databaseFile.path);
          }
          rethrow;
        }
        if (movedPrevious && await backupDatabase.exists()) {
          try {
            await backupDatabase.delete();
          } catch (_) {
            // Keep the previous valid database if cleanup is temporarily blocked.
          }
        }
      });
      onStatus?.call('اكتمل تثبيت قاموس Wiktionary.');
    } catch (_) {
      if (await archiveFile.exists()) await archiveFile.delete();
      if (await temporaryDatabase.exists()) await temporaryDatabase.delete();
      rethrow;
    } finally {
      client.close();
      _downloadInProgress = false;
    }
  }

  static Future<void> deletePack() async {
    if (_downloadInProgress) {
      throw StateError('لا يمكن حذف القاموس أثناء تنزيله.');
    }
    await _withDatabaseLock(() async {
      await _database?.close();
      _database = null;
      _databaseFuture = null;
      final file = await _databaseFile();
      final leftovers = <File>[
        file,
        File('${file.path}.installing'),
        File('${file.path}.previous'),
        File(p.join(file.parent.path, '$archiveName.part')),
      ];
      for (final leftover in leftovers) {
        if (await leftover.exists()) await leftover.delete();
      }
    });
  }

  /// Adds a concise Wiktionary gloss only when the source labels the sense as
  /// slang, colloquial, informal, vulgar, internet/texting, dialectal, or
  /// regional. General dictionary senses are retained in the database but are
  /// not substituted into ordinary translation text.
  static Future<String> expandLabeledColloquialisms(
    String text, {
    String context = '',
  }) => _withDatabaseLock(
        () => _expandLabeledColloquialisms(text, context: context),
      );

  static Future<String> _expandLabeledColloquialisms(
    String text, {
    String context = '',
  }) async {
    if (text.isEmpty) return text;
    final db = await _openDatabaseIfInstalled();
    if (db == null) return text;

    final words = RegExp(r"[A-Za-z0-9]+(?:['’][A-Za-z0-9]+)*")
        .allMatches(text)
        .toList(growable: false);
    if (words.isEmpty) return text;

    final candidates = <String>{};
    for (var start = 0; start < words.length; start++) {
      for (var end = start; end < words.length && end < start + 4; end++) {
        if (end > start) {
          final gap = text.substring(words[end - 1].end, words[end].start);
          if (!RegExp(r'^[\s-]+$').hasMatch(gap)) break;
        }
        final term = text.substring(words[start].start, words[end].end)
            .toLowerCase()
            .replaceAll('’', "'");
        candidates.add(term);
      }
    }
    if (candidates.isEmpty) return text;

    final found = <String, List<Map<String, Object?>>>{};
    final candidateList = candidates.toList(growable: false);
    for (var offset = 0; offset < candidateList.length; offset += 400) {
      final chunk = candidateList.skip(offset).take(400).toList(growable: false);
      final placeholders = List.filled(chunk.length, '?').join(',');
      final rows = await db.rawQuery(
        'SELECT term_norm, definition, labels FROM senses '
        'WHERE slang_relevant = 1 AND term_norm IN ($placeholders)',
        chunk,
      );
      for (final row in rows) {
        final key = row['term_norm'] as String;
        (found[key] ??= <Map<String, Object?>>[]).add(row);
      }
      final aliasRows = await db.rawQuery(
        'SELECT a.form_norm AS term_norm, s.definition, s.labels '
        'FROM aliases a JOIN senses s ON s.term_norm = a.lemma_norm '
        'WHERE s.slang_relevant = 1 AND a.form_norm IN ($placeholders)',
        chunk,
      );
      for (final row in aliasRows) {
        final key = row['term_norm'] as String;
        final senses = found[key] ??= <Map<String, Object?>>[];
        final definition = row['definition'];
        if (!senses.any((sense) => sense['definition'] == definition)) {
          senses.add(row);
        }
      }
    }
    if (found.isEmpty) return text;

    final output = StringBuffer();
    var cursor = 0;
    var index = 0;
    while (index < words.length) {
      var bestEnd = -1;
      List<Map<String, Object?>>? bestSenses;
      final maxEnd = (index + 3).clamp(0, words.length - 1).toInt();
      for (var end = maxEnd; end >= index; end--) {
        var validGap = true;
        for (var gapIndex = index + 1; gapIndex <= end; gapIndex++) {
          if (!RegExp(r'^[\s-]+$').hasMatch(
              text.substring(words[gapIndex - 1].end, words[gapIndex].start))) {
            validGap = false;
            break;
          }
        }
        if (!validGap) continue;
        final term = text.substring(words[index].start, words[end].end)
            .toLowerCase()
            .replaceAll('’', "'");
        final senses = found[term];
        if (senses != null) {
          bestEnd = end;
          bestSenses = senses;
          break;
        }
      }
      if (bestEnd < index || bestSenses == null) {
        index++;
        continue;
      }

      final first = words[index];
      final last = words[bestEnd];
      output.write(text.substring(cursor, first.start));
      output.write(_selectContextualGloss(
        bestSenses,
        text,
        first.start,
        last.end,
        context: context,
      ));
      cursor = last.end;
      index = bestEnd + 1;
    }
    output.write(text.substring(cursor));
    return output.toString();
  }

  static String _selectContextualGloss(
    List<Map<String, Object?>> senses,
    String text,
    int start,
    int end, {
    String context = '',
  }) {
    const stopWords = <String>{
      'a', 'an', 'and', 'are', 'as', 'at', 'be', 'been', 'but', 'by', 'for',
      'from', 'had', 'has', 'have', 'he', 'her', 'his', 'i', 'in', 'is', 'it',
      'me', 'my', 'of', 'on', 'or', 'our', 'she', 'that', 'the', 'their',
      'them', 'they', 'this', 'to', 'was', 'we', 'were', 'with', 'you', 'your',
    };
    final left = start > 100 ? start - 100 : 0;
    final right = end + 100 < text.length ? end + 100 : text.length;
    final nearby = RegExp(r"[A-Za-z0-9]+(?:['’][A-Za-z0-9]+)*")
        .allMatches(text.substring(left, right).toLowerCase())
        .map((match) => match[0]!.replaceAll('’', "'"))
        .where((word) => !stopWords.contains(word))
        .toSet();
    if (context.isNotEmpty) {
      nearby.addAll(RegExp(r"[A-Za-z0-9]+(?:['’][A-Za-z0-9]+)*")
          .allMatches(context.toLowerCase())
          .map((match) => match[0]!.replaceAll('’', "'"))
          .where((word) => !stopWords.contains(word)));
    }
    Map<String, Object?> selected = senses.first;
    var bestScore = -1;
    for (final sense in senses) {
      final searchable = '${sense['definition'] ?? ''} ${sense['labels'] ?? ''}'
          .toLowerCase();
      final terms = RegExp(r"[A-Za-z0-9]+(?:['’][A-Za-z0-9]+)*")
          .allMatches(searchable)
          .map((match) => match[0]!.replaceAll('’', "'"))
          .where((word) => !stopWords.contains(word))
          .toSet();
      final score = terms.intersection(nearby).length;
      if (score > bestScore) {
        bestScore = score;
        selected = sense;
      }
    }
    var gloss = (selected['definition'] as String? ?? '').trim();
    if (gloss.length > 240) {
      final sentenceEnd = gloss.indexOf(RegExp(r'[.!?]'));
      gloss = sentenceEnd > 30 && sentenceEnd <= 240
          ? gloss.substring(0, sentenceEnd + 1)
          : '${gloss.substring(0, 237).trimRight()}…';
    }
    return gloss.isEmpty ? text.substring(start, end) : gloss;
  }
}

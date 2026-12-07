import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'wiktionary_service.dart';

/// Normalizes known American colloquialisms and abbreviations before local MT.
/// Ambiguous senses are selected using cues from the current text and, for
/// document jobs, neighboring source lines. File summaries stay app-private.
class SlangService {
  static _TrieNode? _root;
  static Map<String, String>? _arabicProfanity;
  static final RegExp _wordPattern =
      RegExp(r"[A-Za-z0-9]+(?:['’][A-Za-z0-9]+)*");
  static final RegExp _joinerPattern = RegExp(r'^[\s-]+$');
  static const Map<String, String> _socialExpansions = <String, String>{
    'idk': 'I do not know',
    'imo': 'in my opinion',
    'imho': 'in my honest opinion',
    'tbh': 'to be honest',
    'ngl': 'not going to lie',
    'brb': 'be right back',
    'btw': 'by the way',
    'fyi': 'for your information',
    'rn': 'right now',
    'irl': 'in real life',
    'lmk': 'let me know',
    'dm me': 'send me a private message',
    'fr': 'for real',
    'no cap': 'this is completely true, with no exaggeration',
    'lowkey': 'quietly or somewhat',
    'highkey': 'openly and strongly',
    'sus': 'suspicious or untrustworthy',
    'ghosted': 'stopped replying and disappeared',
    'flexing': 'showing off',
    'salty': 'upset or resentful',
    'based': 'confidently expressing an unapologetic opinion',
    'ratioed': 'received much more disagreement than support online',
    'goated': 'regarded as one of the greatest',
  };
  static const Set<String> _contextStopWords = <String>{
    'a', 'an', 'and', 'are', 'as', 'at', 'be', 'been', 'but', 'by', 'for',
    'from', 'had', 'has', 'have', 'he', 'her', 'his', 'i', 'in', 'is', 'it',
    'me', 'my', 'of', 'on', 'or', 'our', 'she', 'that', 'the', 'their',
    'them', 'they', 'this', 'to', 'was', 'we', 'were', 'with', 'you', 'your',
  };

  static Future<void> _ensureLoaded() async {
    if (_root != null) return;
    final raw = await rootBundle.loadString('assets/data/slang_glossary.json');
    final list = (jsonDecode(raw) as List)
        .map((dynamic item) {
          final row = item as Map<String, dynamic>;
          final cues = (row['cues'] as List<dynamic>?)
                  ?.whereType<String>()
                  .map((word) => word.toLowerCase())
                  .toSet() ??
              <String>{};
          return _Entry(
            row['match'] as String,
            _compactMeaning(row['expand'] as String),
            cues,
          );
        })
        .toList(growable: true);
    list.addAll(_socialExpansions.entries.map((entry) => _Entry(
          entry.key,
          entry.value,
          const <String>{},
        )));

    final root = _TrieNode();
    for (final entry in list) {
      final words = _wordPattern
          .allMatches(entry.match.toLowerCase().replaceAll('’', "'"))
          .map((m) => m[0]!)
          .toList(growable: false);
      if (words.isEmpty) continue;
      var node = root;
      for (final word in words) {
        node = node.children.putIfAbsent(word, _TrieNode.new);
      }
      (node.senses ??= <_Entry>[]).add(entry);
    }
    _root = root;
  }

  static Future<void> _ensureArabicProfanityLoaded() async {
    if (_arabicProfanity != null) return;
    final raw = await rootBundle
        .loadString('assets/data/profanity_translations.json');
    final rows = jsonDecode(raw) as List<dynamic>;
    _arabicProfanity = {
      for (final row in rows)
        (row['match'] as String).toLowerCase(): row['arabic'] as String,
    };
  }

  /// Expands matched slang without touching unmatched words or profanity.
  /// [context] is never inserted into the text being translated; it only adds
  /// evidence when a dictionary term has multiple senses.
  static Future<String> normalizeEnglishSlang(
    String text, {
    String context = '',
    FileGlossaryProfile? fileGlossary,
  }) async {
    await _ensureLoaded();
    await _ensureArabicProfanityLoaded();
    final root = _root;
    if (root == null || text.isEmpty) return text;

    final words = _wordPattern.allMatches(text).toList(growable: false);
    if (words.isEmpty) return text;
    final output = StringBuffer();
    var cursor = 0;
    var i = 0;

    while (i < words.length) {
      var node = root;
      var j = i;
      var bestEnd = -1;
      List<_Entry>? bestSenses;
      while (j < words.length) {
        if (j > i) {
          final gap = text.substring(words[j - 1].end, words[j].start);
          if (!_joinerPattern.hasMatch(gap)) break;
        }
        final key = words[j][0]!.toLowerCase().replaceAll('’', "'");
        final next = node.children[key];
        if (next == null) break;
        node = next;
        if (node.senses != null) {
          bestEnd = j;
          bestSenses = node.senses;
        }
        j++;
      }

      if (bestEnd < i || bestSenses == null) {
        i++;
        continue;
      }

      final first = words[i];
      final last = words[bestEnd];
      final matchedTerm = text.substring(first.start, last.end).toLowerCase();
      // Do not soften profanity into a neutral definition before translation.
      if (_arabicProfanity!.containsKey(matchedTerm)) {
        i = bestEnd + 1;
        continue;
      }
      output.write(text.substring(cursor, first.start));
      final normalizedTerm = matchedTerm.replaceAll('’', "'");
      output.write(_selectSense(
        bestSenses,
        text,
        first.start,
        last.end,
        context: context,
        fileSenses: fileGlossary?.sensesFor(normalizedTerm),
      ).expand);
      cursor = last.end;
      i = bestEnd + 1;
    }

    output.write(text.substring(cursor));
    return WiktionaryService.expandLabeledColloquialisms(
      output.toString(),
      context: context,
    );
  }

  /// Dictionary definitions are evidence for the MT model, not text to show
  /// the user. Remove meta-language such as "used to indicate" so the model
  /// receives the actual concept instead of translating the glossary label.
  static String _compactMeaning(String meaning) {
    var value = meaning.trim();
    value = value.replaceFirst(
      RegExp(r'^(?:(?:a |an )?(?:term|phrase|expression) )?(?:is )?used to (?:indicate|describe|refer to|denote)\s+', caseSensitive: false),
      '',
    );
    value = value.replaceFirst(
      RegExp(r'^(?:a |an )?(?:term|phrase|expression) for\s+', caseSensitive: false),
      '',
    );
    value = value.replaceFirst(
      RegExp(r'^(?:it )?means\s+', caseSensitive: false),
      '',
    );
    value = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    return value.isEmpty ? meaning.trim() : value;
  }

  /// Scans a source document against the bundled slang lexicon and returns the
  /// senses actually matched, usage counts, and a few local source examples.
  /// It does not invent definitions for unknown expressions.
  static Future<List<Map<String, Object?>>> extractFileGlossary(
    String text, {
    int limit = 20000,
    int exampleLimit = 2,
  }) async {
    await _ensureLoaded();
    final root = _root;
    if (root == null || text.isEmpty) return const [];

    final lines = const LineSplitter().convert(text);
    final stats = <String, _FileGlossaryStat>{};
    for (var lineIndex = 0; lineIndex < lines.length; lineIndex++) {
      final line = lines[lineIndex];
      if (line.trim().isEmpty) continue;
      final words = _wordPattern.allMatches(line).toList(growable: false);
      if (words.isEmpty) continue;
      final context = [
        if (lineIndex > 0) lines[lineIndex - 1],
        line,
        if (lineIndex + 1 < lines.length) lines[lineIndex + 1],
      ].join('\n');

      var i = 0;
      while (i < words.length) {
        var node = root;
        var j = i;
        var bestEnd = -1;
        List<_Entry>? bestSenses;
        while (j < words.length) {
          if (j > i) {
            final gap = line.substring(words[j - 1].end, words[j].start);
            if (!_joinerPattern.hasMatch(gap)) break;
          }
          final key = words[j][0]!.toLowerCase().replaceAll('’', "'");
          final next = node.children[key];
          if (next == null) break;
          node = next;
          if (node.senses != null) {
            bestEnd = j;
            bestSenses = node.senses;
          }
          j++;
        }
        if (bestEnd < i || bestSenses == null) {
          i++;
          continue;
        }

        final first = words[i];
        final last = words[bestEnd];
        final selected = _selectSense(
          bestSenses,
          line,
          first.start,
          last.end,
          context: context,
        );
        final key = '${selected.match.toLowerCase()}\u001f${selected.expand}';
        final stat = stats.putIfAbsent(
          key,
          () => _FileGlossaryStat(selected.match, selected.expand),
        );
        stat.occurrences++;
        final excluded = _wordPattern
            .allMatches(line.substring(first.start, last.end).toLowerCase())
            .map((match) => match[0]!.replaceAll('’', "'"))
            .toSet();
        for (final match in _wordPattern.allMatches(context.toLowerCase())) {
          final word = match[0]!.replaceAll('’', "'");
          if (!_contextStopWords.contains(word) && !excluded.contains(word)) {
            stat.contextCounts.update(word, (count) => count + 1,
                ifAbsent: () => 1);
          }
        }
        final example = line.trim();
        if (stat.examples.length < exampleLimit &&
            example.isNotEmpty &&
            !stat.examples.contains(example)) {
          stat.examples.add(example.length > 260
              ? '${example.substring(0, 257).trimRight()}…'
              : example);
        }
        i = bestEnd + 1;
      }
    }

    final ordered = stats.values.toList()
      ..sort((a, b) {
        final byCount = b.occurrences.compareTo(a.occurrences);
        return byCount != 0 ? byCount : a.term.compareTo(b.term);
      });
    return ordered.take(limit).map((stat) => <String, Object?>{
          'term': stat.term,
          'meaning': _compactMeaning(stat.meaning),
          'occurrences': stat.occurrences,
          'contextWords': stat.topContextWords,
          'examples': stat.examples,
        }).toList(growable: false);
  }

  static _Entry _selectSense(
    List<_Entry> senses,
    String text,
    int start,
    int end, {
    String context = '',
    Map<String, FileGlossarySenseProfile>? fileSenses,
  }) {
    if (senses.length == 1) return senses.first;
    final left = start > 100 ? start - 100 : 0;
    final right = end + 100 < text.length ? end + 100 : text.length;
    final nearby = _wordPattern
        .allMatches(text.substring(left, right).toLowerCase())
        .map((m) => m[0]!.replaceAll('’', "'"))
        .toSet();
    if (context.isNotEmpty) {
      nearby.addAll(_wordPattern
          .allMatches(context.toLowerCase())
          .map((m) => m[0]!.replaceAll('’', "'")));
    }
    var selected = senses.first;
    var bestScore = -1;
    for (final sense in senses) {
      final fileSense = fileSenses?[sense.expand];
      final fileEvidence = ((fileSense?.contextWords.intersection(nearby).length ??
                      0) *
                  10 +
              (fileSense?.occurrences ?? 0).clamp(0, 9))
          .clamp(0, 99)
          .toInt();
      final score = sense.cues.intersection(nearby).length * 100 + fileEvidence;
      if (score > bestScore) {
        bestScore = score;
        selected = sense;
      }
    }
    return selected;
  }

  /// Direct fallback for a standalone vulgar term when the MT model echoes it.
  static Future<String?> directArabicProfanityTranslation(String text) async {
    await _ensureArabicProfanityLoaded();
    final key = text
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'^[\s.,!?;:…]+|[\s.,!?;:…]+$'), '');
    return _arabicProfanity![key];
  }

  /// If ML Kit echoes a known English vulgar term in an Arabic translation,
  /// replace only the echoed term with its uncensored Arabic equivalent.
  static Future<String> replaceEchoedProfanity({
    required String sourceText,
    required String translatedText,
    required String targetLang,
  }) async {
    if (targetLang != 'ar' || translatedText.isEmpty) return translatedText;
    await _ensureArabicProfanityLoaded();
    final map = _arabicProfanity!;
    final patterns = map.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    final expression = RegExp(
      r'\b(' + patterns.map(RegExp.escape).join('|') + r')\b',
      caseSensitive: false,
    );
    final sourceLower = sourceText.toLowerCase();
    return translatedText.replaceAllMapped(expression, (match) {
      final key = match[0]!.toLowerCase();
      if (!RegExp(r'\b' + RegExp.escape(key) + r'\b', caseSensitive: false)
          .hasMatch(sourceLower)) {
        return match[0]!;
      }
      return map[key] ?? match[0]!;
    });
  }
}

class _Entry {
  final String match;
  final String expand;
  final Set<String> cues;
  const _Entry(this.match, this.expand, this.cues);
}

class _TrieNode {
  final Map<String, _TrieNode> children = <String, _TrieNode>{};
  List<_Entry>? senses;
}

class _FileGlossaryStat {
  final String term;
  final String meaning;
  int occurrences = 0;
  final List<String> examples = <String>[];
  final Map<String, int> contextCounts = <String, int>{};

  _FileGlossaryStat(this.term, this.meaning);

  List<String> get topContextWords {
    final entries = contextCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries.take(24).map((entry) => entry.key).toList(growable: false);
  }
}

class FileGlossarySenseProfile {
  final int occurrences;
  final Set<String> contextWords;

  const FileGlossarySenseProfile({
    required this.occurrences,
    required this.contextWords,
  });
}

class FileGlossaryProfile {
  final Map<String, Map<String, FileGlossarySenseProfile>> _terms;

  const FileGlossaryProfile._(this._terms);

  factory FileGlossaryProfile.fromRows(Iterable<Map<String, dynamic>> rows) {
    final terms = <String, Map<String, FileGlossarySenseProfile>>{};
    for (final row in rows) {
      final rawTerm = row['term'];
      final rawMeaning = row['meaning'];
      if (rawTerm is! String || rawMeaning is! String) continue;
      final term = rawTerm.toLowerCase().replaceAll('’', "'").trim();
      final words = (row['contextWords'] as List<dynamic>?)
              ?.whereType<String>()
              .map((word) => word.toLowerCase())
              .toSet() ??
          <String>{};
      final occurrences = (row['occurrences'] as num?)?.toInt() ?? 0;
      (terms[term] ??= <String, FileGlossarySenseProfile>{})[rawMeaning] =
          FileGlossarySenseProfile(
        occurrences: occurrences,
        contextWords: words,
      );
    }
    return FileGlossaryProfile._(terms);
  }

  Map<String, FileGlossarySenseProfile>? sensesFor(String term) =>
      _terms[term.toLowerCase().replaceAll('’', "'").trim()];
}

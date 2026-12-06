import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import 'wiktionary_service.dart';

/// Normalizes American colloquialisms and abbreviations before ML Kit.
/// The bundled glossary contains term definitions and compact context cues;
/// matching is longest-first and selects a sense using nearby words.
class SlangService {
  static _TrieNode? _root;
  static Map<String, String>? _arabicProfanity;
  static final RegExp _wordPattern =
      RegExp(r"[A-Za-z0-9]+(?:['’][A-Za-z0-9]+)*");
  static final RegExp _joinerPattern = RegExp(r'^[\s-]+$');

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
            row['expand'] as String,
            cues,
          );
        })
        .toList(growable: false);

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

  /// Expands colloquial English into a concise sense definition for ML Kit.
  /// Multiword expressions are matched before shorter terms; where a term has
  /// several senses, context words near its occurrence select the best fit.
  static Future<String> normalizeEnglishSlang(String text) async {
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
      output.write(_selectSense(bestSenses, text, first.start, last.end).expand);
      cursor = last.end;
      i = bestEnd + 1;
    }

    output.write(text.substring(cursor));
    return WiktionaryService.expandLabeledColloquialisms(output.toString());
  }

  static _Entry _selectSense(
    List<_Entry> senses,
    String text,
    int start,
    int end,
  ) {
    if (senses.length == 1) return senses.first;
    final left = start > 100 ? start - 100 : 0;
    final right = end + 100 < text.length ? end + 100 : text.length;
    final nearby = _wordPattern
        .allMatches(text.substring(left, right).toLowerCase())
        .map((m) => m[0]!.replaceAll('’', "'"))
        .toSet();
    var selected = senses.first;
    var bestScore = -1;
    for (final sense in senses) {
      final score = sense.cues.intersection(nearby).length;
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

import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;

/// يحوّل التعابير العامية والاختصارات الأمريكية الحديثة إلى صياغة إنجليزية
/// واضحة قبل إرسالها لمحرك الترجمة، لأن محركات الترجمة الآلية (محلية كانت
/// أو سحابية) تميل لترجمة هذه التعابير حرفيًا كلمة بكلمة فتفقد معناها الحقيقي.
/// كل هذا يعمل من قاموس محلي مُجمَّع داخل التطبيق، بلا أي اتصال إنترنت.
class SlangService {
  static List<_Entry>? _entries;
  static RegExp? _combinedRegex;
  static Map<String, String>? _lookup;

  static Future<void> _ensureLoaded() async {
    if (_entries != null) return;
    final raw = await rootBundle.loadString('assets/data/slang_glossary.json');
    final list = (jsonDecode(raw) as List)
        .map((e) => _Entry(e['match'] as String, e['expand'] as String))
        .toList();
    // الأطول أولًا حتى تُطابَق العبارات متعددة الكلمات ("no cap") قبل الكلمة
    // المفردة التي قد تكون جزءًا منها ("cap").
    list.sort((a, b) => b.match.length.compareTo(a.match.length));
    _entries = list;
    _lookup = {for (final e in list) e.match.toLowerCase(): e.expand};
    final pattern = list.map((e) => RegExp.escape(e.match)).join('|');
    _combinedRegex = RegExp(r'\b(' + pattern + r')\b', caseSensitive: false);
  }

  /// يُطبَّق فقط على النصوص الإنجليزية (أو العامية الأمريكية) قبل ترجمتها.
  static Future<String> normalizeEnglishSlang(String text) async {
    await _ensureLoaded();
    final regex = _combinedRegex;
    final lookup = _lookup;
    if (regex == null || lookup == null) return text;
    return text.replaceAllMapped(regex, (m) {
      final key = m[0]!.toLowerCase();
      return lookup[key] ?? m[0]!;
    });
  }
}

class _Entry {
  final String match;
  final String expand;
  _Entry(this.match, this.expand);
}

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/theme.dart';
import '../core/constants.dart';
import '../services/translation_service.dart';
import '../widgets/gradient_background.dart';
import '../widgets/language_selector.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _sourceLang = 'auto';
  String _targetLang = 'ar';
  bool _downloading = false;
  double _downloadProgress = 0;
  String _downloadStatus = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sp = await SharedPreferences.getInstance();
    setState(() {
      _sourceLang = sp.getString(PrefKeys.sourceLang) ?? 'auto';
      _targetLang = sp.getString(PrefKeys.targetLang) ?? 'ar';
    });
  }

  Future<void> _save() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(PrefKeys.sourceLang, _sourceLang);
    await sp.setString(PrefKeys.targetLang, _targetLang);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ اللغتين الافتراضيتين')),
      );
    }
  }

  Future<void> _downloadAll() async {
    setState(() {
      _downloading = true;
      _downloadProgress = 0;
      _downloadStatus = 'جارِ تجهيز نماذج اللغات…';
    });
    final total = TranslationService.supportedLocalLanguages.length;
    var done = 0;
    await TranslationService.downloadAllModels(onEach: (code) {
      done++;
      final label = kLanguages.firstWhere((l) => l.code == code, orElse: () => const LangOption('', '')).label;
      setState(() {
        _downloadProgress = done / total;
        _downloadStatus = 'تم تجهيز: $label ($done/$total)';
      });
    });
    setState(() {
      _downloading = false;
      _downloadStatus = 'كل اللغات جاهزة الآن للعمل بلا إنترنت نهائيًا';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: GradientBackground(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.arrow_forward_rounded, color: AppColors.textPrimary),
                ),
                const Text('الإعدادات',
                    style: TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
              ]),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.bgCardAlt,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: const [
                    Icon(Icons.phonelink_lock_rounded, color: AppColors.gold, size: 20),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'الترجمة تعمل بالكامل على جهازك مباشرة. لا يوجد أي مفتاح API ولا حساب مطلوب، ولا حدّ لعدد الترجمات.',
                        style: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              const Text('اللغتان الافتراضيتان',
                  style: TextStyle(color: AppColors.gold, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                      child: LanguageSelector(
                          value: _sourceLang,
                          onChanged: (v) => setState(() => _sourceLang = v))),
                  const SizedBox(width: 8),
                  Expanded(
                      child: LanguageSelector(
                          value: _targetLang,
                          allowAuto: false,
                          onChanged: (v) => setState(() => _targetLang = v))),
                ],
              ),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: _save, child: const Text('حفظ')),
              const SizedBox(height: 28),
              const Text('العمل بلا إنترنت نهائيًا',
                  style: TextStyle(color: AppColors.gold, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              const Text(
                'بشكل افتراضي يتم تنزيل نموذج أي لغة تلقائيًا عند أول استخدام لها فقط. '
                'إن أردت تجهيز كل اللغات دفعة واحدة الآن (مثلًا قبل سفر بلا إنترنت)، اضغط الزر أدناه.',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _downloading ? null : _downloadAll,
                icon: const Icon(Icons.download_for_offline_rounded),
                label: Text(_downloading ? 'جارِ التنزيل…' : 'تنزيل كل اللغات الآن'),
              ),
              if (_downloadStatus.isNotEmpty) ...[
                const SizedBox(height: 12),
                if (_downloading)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: LinearProgressIndicator(
                      value: _downloadProgress,
                      backgroundColor: AppColors.bgCardAlt,
                      color: AppColors.gold,
                      minHeight: 8,
                    ),
                  ),
                const SizedBox(height: 8),
                Text(_downloadStatus, style: const TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

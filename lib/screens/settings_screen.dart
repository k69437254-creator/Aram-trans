import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';
import '../core/theme.dart';
import '../core/constants.dart';
import '../services/translation_service.dart';
import '../services/wiktionary_service.dart';
import '../services/live_translation_service.dart';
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
  bool _liveTranslation = false;
  bool _autoResumeJobs = true;
  bool _downloading = false;
  double _downloadProgress = 0;
  String _downloadStatus = '';
  bool _dictionaryDownloading = false;
  bool _dictionaryInstalled = false;
  int _dictionaryReceivedBytes = 0;
  int _dictionaryTotalBytes = WiktionaryService.expectedArchiveBytes;
  int? _dictionaryInstalledBytes;
  String _dictionaryStatus = '';

  @override
  void initState() {
    super.initState();
    _load();
    _refreshDictionaryStatus();
  }

  Future<void> _refreshDictionaryStatus() async {
    final installed = await WiktionaryService.isInstalled();
    final bytes = await WiktionaryService.installedBytes();
    if (!mounted) return;
    setState(() {
      _dictionaryInstalled = installed;
      _dictionaryInstalledBytes = bytes;
    });
  }

  Future<void> _downloadDictionary() async {
    setState(() {
      _dictionaryDownloading = true;
      _dictionaryReceivedBytes = 0;
      _dictionaryTotalBytes = WiktionaryService.expectedArchiveBytes;
      _dictionaryStatus = 'جارٍ بدء تنزيل حزمة القاموس…';
    });
    try {
      await WiktionaryService.downloadPack(
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _dictionaryReceivedBytes = received;
            if (total > 0) _dictionaryTotalBytes = total;
          });
        },
        onStatus: (status) {
          if (mounted) setState(() => _dictionaryStatus = status);
        },
      );
      await _refreshDictionaryStatus();
      if (mounted) setState(() => _dictionaryStatus = 'اكتمل تنزيل القاموس وتثبيته.');
    } catch (error) {
      if (mounted) setState(() => _dictionaryStatus = 'تعذّر تنزيل القاموس: $error');
    } finally {
      if (mounted) setState(() => _dictionaryDownloading = false);
    }
  }

  Future<void> _deleteDictionary() async {
    try {
      await WiktionaryService.deletePack();
      await _refreshDictionaryStatus();
      if (mounted) setState(() => _dictionaryStatus = 'تم حذف القاموس وتحرير مساحة التخزين.');
    } catch (error) {
      if (mounted) setState(() => _dictionaryStatus = 'تعذّر حذف القاموس: $error');
    }
  }

  String _formatBytes(int? bytes) {
    if (bytes == null || bytes <= 0) return 'غير معروف بعد';
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} غيغابايت';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(0)} ميغابايت';
  }

  Future<void> _showDictionaryLicense() async {
    final notice = await rootBundle.loadString('assets/data/WIKTIONARY_DATA_NOTICE.md');
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('مصدر القاموس وترخيصه'),
        content: SizedBox(
          width: double.maxFinite,
          height: 320,
          child: SingleChildScrollView(child: SelectableText(notice)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }

  Future<void> _load() async {
    final sp = await SharedPreferences.getInstance();
    setState(() {
      _sourceLang = sp.getString(PrefKeys.sourceLang) ?? 'auto';
      _targetLang = sp.getString(PrefKeys.targetLang) ?? 'ar';
      _liveTranslation = sp.getBool(PrefKeys.liveTranslation) ?? false;
      _autoResumeJobs = sp.getBool(PrefKeys.autoResumeJobs) ?? true;
    });
  }

  Future<void> _save() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(PrefKeys.sourceLang, _sourceLang);
    await sp.setString(PrefKeys.targetLang, _targetLang);
    await sp.setBool(PrefKeys.liveTranslation, _liveTranslation);
    await sp.setBool(PrefKeys.autoResumeJobs, _autoResumeJobs);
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
        child: SingleChildScrollView(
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
              const Text('الترجمة الحية عبر التطبيقات',
                  style: TextStyle(color: AppColors.gold, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              const Text(
                'فعّل زر المساعد أو إشعار الترجمة من Android ليظهر فوق التطبيقات. يطلب التطبيق إذن الظهور فوق التطبيقات صراحة، ولا يقرأ محتوى أي تطبيق دون تفعيل المستخدم.',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _liveTranslation,
                activeColor: AppColors.gold,
                title: const Text('تفعيل الترجمة الحية', style: TextStyle(color: AppColors.textPrimary)),
                subtitle: const Text('استمر في وضع الترجمة حتى توقفه يدويًا', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                onChanged: (value) async {
                  if (value && !await LiveTranslationService.requestOverlayPermission()) {
                    if (mounted) setState(() => _liveTranslation = false);
                    return;
                  }
                  final enabled = await LiveTranslationService.setLiveTranslationEnabled(value);
                  if (mounted) {
                    setState(() => _liveTranslation = value && enabled);
                    if (value && !enabled) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تعذر تشغيل المساعد العائم. تم إبقاء الترجمة الحية متوقفة لحماية التطبيق.')),
                      );
                    }
                  }
                  await _save();
                },
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _autoResumeJobs,
                activeColor: AppColors.gold,
                title: const Text('استئناف المهام تلقائيًا', style: TextStyle(color: AppColors.textPrimary)),
                subtitle: const Text('إعادة فتح المهام المتوقفة من آخر مقطع محفوظ', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                onChanged: (value) async {
                  setState(() => _autoResumeJobs = value);
                  await _save();
                },
              ),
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
              const SizedBox(height: 28),
              const Text('قاموس Wiktionary الاختياري',
                  style: TextStyle(color: AppColors.gold, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              const Text(
                'يوفر تعريفات إنجليزية عامة وسياقات استعمال، وليس كل محتواه عامية أمريكية. '
                'مصدره لقطة 21 نوفمبر 2025. الحزمة تضم 2,009,043 سجلًا إجمالًا: '
                '1,381,485 تعريفًا و627,558 ربطًا للصيغ، تشمل 622,360 صيغة فريدة؛ وليست مليوني تعريف مستقل. '
                'يُنزل كملف منفصل عن APK ولا يُحمّل تلقائياً. اتصال الإنترنت مطلوب للتنزيل.',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
              ),
              TextButton.icon(
                onPressed: _showDictionaryLicense,
                icon: const Icon(Icons.info_outline_rounded, size: 18),
                label: const Text('مصدر البيانات والإسناد والترخيص'),
              ),
              const SizedBox(height: 8),
              Text(
                'حجم التنزيل المضغوط: ${_formatBytes(WiktionaryService.expectedArchiveBytes)} '
                '(نحو 97.5 MiB، تنزيل منفصل عن APK)',
                style: const TextStyle(color: AppColors.textMuted, fontSize: 12.5),
              ),
              Text(
                'الحجم التقريبي بعد التثبيت: ${_formatBytes(WiktionaryService.expectedDatabaseBytes)}',
                style: const TextStyle(color: AppColors.textMuted, fontSize: 12.5),
              ),
              if (_dictionaryInstalledBytes != null)
                Text(
                  'المساحة المستخدمة بعد التثبيت: ${_formatBytes(_dictionaryInstalledBytes)}',
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 12.5),
                ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                onPressed: _dictionaryDownloading ||
                        _dictionaryInstalled
                    ? null
                    : _downloadDictionary,
                icon: const Icon(Icons.menu_book_rounded),
                label: Text(_dictionaryInstalled
                    ? 'القاموس مثبت بالفعل'
                    : _dictionaryDownloading
                        ? 'جارٍ تنزيل القاموس…'
                        : 'تنزيل قاموس Wiktionary'),
              ),
              if (_dictionaryInstalled) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _dictionaryDownloading ? null : _deleteDictionary,
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('حذف القاموس وتحرير المساحة'),
                ),
              ],
              if (_dictionaryDownloading) ...[
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: _dictionaryTotalBytes > 0
                      ? (_dictionaryReceivedBytes / _dictionaryTotalBytes)
                          .clamp(0.0, 1.0)
                          .toDouble()
                      : null,
                  backgroundColor: AppColors.bgCardAlt,
                  color: AppColors.gold,
                  minHeight: 8,
                ),
                const SizedBox(height: 6),
                Text(
                  '${_formatBytes(_dictionaryReceivedBytes)} / ${_formatBytes(_dictionaryTotalBytes)}',
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
              ],
              if (_dictionaryStatus.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(_dictionaryStatus,
                    style: const TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
              ],
            ],
          ),
          ),
        ),
      ),
    );
  }
}

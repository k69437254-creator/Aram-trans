/// قائمة اللغات المدعومة (الكود + الاسم المعروض بالعربية)
class LangOption {
  final String code;
  final String label;
  const LangOption(this.code, this.label);
}

const List<LangOption> kLanguages = [
  LangOption('auto', 'كشف تلقائي'),
  LangOption('ar', 'العربية'),
  LangOption('en', 'الإنجليزية'),
  LangOption('fr', 'الفرنسية'),
  LangOption('es', 'الإسبانية'),
  LangOption('de', 'الألمانية'),
  LangOption('tr', 'التركية'),
  LangOption('fa', 'الفارسية'),
  LangOption('ur', 'الأردية'),
  LangOption('hi', 'الهندية'),
  LangOption('zh-CN', 'الصينية'),
  LangOption('ja', 'اليابانية'),
  LangOption('ko', 'الكورية'),
  LangOption('ru', 'الروسية'),
  LangOption('pt', 'البرتغالية'),
  LangOption('it', 'الإيطالية'),
];

/// مفاتيح التخزين المحلي (SharedPreferences)
class PrefKeys {
  static const sourceLang = 'source_lang';
  static const targetLang = 'target_lang';
  static const liveTranslation = 'live_translation_enabled';
  static const autoResumeJobs = 'auto_resume_jobs';
}

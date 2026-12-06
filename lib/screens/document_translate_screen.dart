import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../core/theme.dart';
import '../services/document_service.dart';
import '../services/translation_service.dart';
import '../widgets/gradient_background.dart';
import '../widgets/language_selector.dart';

class DocumentTranslateScreen extends StatefulWidget {
  const DocumentTranslateScreen({super.key});
  @override
  State<DocumentTranslateScreen> createState() => _DocumentTranslateScreenState();
}

class _DocumentTranslateScreenState extends State<DocumentTranslateScreen> {
  String? _fileName;
  String _sourceLang = 'auto';
  String _targetLang = 'ar';
  double _progress = 0;
  bool _working = false;
  String _status = '';
  String? _resultText;
  String? _resultPath;

  Future<void> _pickFile() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'docx', 'txt'],
    );
    if (res == null || res.files.single.path == null) return;
    final path = res.files.single.path!;
    setState(() {
      _fileName = res.files.single.name;
      _resultText = null;
      _resultPath = null;
      _progress = 0;
    });
    await _processDocument(path);
  }

  Future<void> _processDocument(String path) async {
    setState(() {
      _working = true;
      _status = 'جارِ استخراج النص من الملف…';
    });
    try {
      final rawText = await DocumentService.extractText(path);
      if (rawText.trim().isEmpty) {
        setState(() {
          _working = false;
          _status = 'لم يتم العثور على نص قابل للاستخراج في هذا الملف.';
        });
        return;
      }
      setState(() => _status = 'جارِ الترجمة على الجهاز… قد يستغرق وقتًا للمستندات الكبيرة جدًا');
      final translated = await TranslationService.translateLongText(
        fullText: rawText,
        sourceLang: _sourceLang,
        targetLang: _targetLang,
        onProgress: (p) => setState(() => _progress = p),
      );
      setState(() {
        _resultText = translated;
        _working = false;
        _status = 'اكتملت الترجمة بنجاح';
      });
    } catch (e) {
      setState(() {
        _working = false;
        _status = 'حدث خطأ أثناء المعالجة: $e';
      });
    }
  }

  Future<void> _exportPdf() async {
    if (_resultText == null) return;
    final file = await DocumentService.exportAsPdf(
        _resultText!, (_fileName ?? 'ترجمة').replaceAll('.', '_'));
    setState(() => _resultPath = file.path);
    await Share.shareXFiles([XFile(file.path)], text: 'المستند المترجم من ترجمان');
  }

  Future<void> _exportTxt() async {
    if (_resultText == null) return;
    final file = await DocumentService.exportAsTxt(
        _resultText!, (_fileName ?? 'ترجمة').replaceAll('.', '_'));
    setState(() => _resultPath = file.path);
    await Share.shareXFiles([XFile(file.path)], text: 'المستند المترجم من ترجمان');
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
                const Text('ترجمة المستندات',
                    style: TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
              ]),
              const SizedBox(height: 12),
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
              const SizedBox(height: 20),
              InkWell(
                onTap: _working ? null : _pickFile,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    gradient: AppColors.gradientCard,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                        color: AppColors.gold.withOpacity(0.35), style: BorderStyle.solid),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.upload_file_rounded, color: AppColors.gold, size: 34),
                      const SizedBox(height: 10),
                      Text(
                        _fileName ?? 'اختر ملف PDF أو Word أو نصي لترجمته كاملًا',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.textPrimary),
                      ),
                      const SizedBox(height: 4),
                      const Text('يدعم حتى آلاف الصفحات عبر التقسيم الذكي للنص',
                          style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              if (_working || _status.isNotEmpty) ...[
                Text(_status, style: const TextStyle(color: AppColors.textMuted)),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: LinearProgressIndicator(
                    value: _working && _progress > 0 ? _progress : null,
                    backgroundColor: AppColors.bgCardAlt,
                    color: AppColors.gold,
                    minHeight: 8,
                  ),
                ),
                const SizedBox(height: 16),
              ],
              if (_resultText != null)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.bgCard,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: SingleChildScrollView(
                            child: Text(_resultText!,
                                style: const TextStyle(color: AppColors.textPrimary, height: 1.6)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: _exportPdf,
                              icon: const Icon(Icons.picture_as_pdf_rounded),
                              label: const Text('تصدير PDF'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _exportTxt,
                              style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.textPrimary,
                                  side: const BorderSide(color: AppColors.gold)),
                              icon: const Icon(Icons.description_rounded),
                              label: const Text('تصدير نصي'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

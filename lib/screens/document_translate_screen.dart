import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/theme.dart';
import '../services/document_service.dart';
import '../services/document_translation_job_service.dart';
import '../services/native_export_service.dart';
import '../widgets/gradient_background.dart';
import '../widgets/language_selector.dart';

class DocumentTranslateScreen extends StatefulWidget {
  const DocumentTranslateScreen({super.key});

  @override
  State<DocumentTranslateScreen> createState() =>
      _DocumentTranslateScreenState();
}

class _DocumentTranslateScreenState extends State<DocumentTranslateScreen> {
  String _sourceLang = 'en';
  String _targetLang = 'ar';
  String _status = '';
  bool _working = false;
  bool _exporting = false;
  bool _loadingJobs = true;
  int _previewPage = 0;
  DocumentTranslationJob? _job;
  List<DocumentTranslationJob> _jobs = const [];
  List<DocumentTranslationPreview> _previews = const [];
  List<Map<String, dynamic>> _glossary = const [];
  final Set<String> _runningBatchIds = <String>{};

  @override
  void initState() {
    super.initState();
    _refreshJobs().then((_) => _resumePendingJobs());
  }

  Future<void> _resumePendingJobs() async {
    final preferences = await SharedPreferences.getInstance();
    if (!(preferences.getBool('auto_resume_jobs') ?? true) || !mounted) return;
    final pending = _jobs.where((job) => !job.isComplete && job.completedChunks > 0).toList();
    if (pending.isEmpty) return;
    setState(() {
      _job = pending.first;
      _status = 'استئناف تلقائي من آخر مقطع محفوظ…';
    });
    await _loadArtifacts(pending.first.id);
    await _runJobs(pending);
  }

  Future<void> _refreshJobs({String? selectId}) async {
    final jobs = await DocumentTranslationJobService.listJobs();
    if (!mounted) return;
    DocumentTranslationJob? selected;
    if (selectId != null) {
      for (final candidate in jobs) {
        if (candidate.id == selectId) selected = candidate;
      }
    } else if (_job != null) {
      for (final candidate in jobs) {
        if (candidate.id == _job!.id) selected = candidate;
      }
    }
    setState(() {
      _jobs = jobs;
      _job = selected;
      _loadingJobs = false;
    });
    if (selected != null) await _loadArtifacts(selected.id);
  }

  Future<void> _loadArtifacts(String id) async {
    final results = await Future.wait<Object>([
      DocumentTranslationJobService.readPreviewPage(id, page: _previewPage),
      DocumentTranslationJobService.readFileGlossary(id),
    ]);
    if (!mounted || _job?.id != id) return;
    setState(() {
      _previews = results[0] as List<DocumentTranslationPreview>;
      _glossary = results[1] as List<Map<String, dynamic>>;
    });
  }

  Future<void> _pickFiles() async {
    if (_working) return;
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['txt', 'pdf', 'docx'],
      allowMultiple: true,
    );
    if (result == null || result.files.isEmpty) return;
    final picked = result.files.where((file) => file.path != null).toList();
    if (picked.isEmpty) return;
    setState(() {
      _loadingJobs = true;
      _status = 'جارٍ تجهيز ${picked.length} ملفًا…';
      _previewPage = 0;
      _previews = const [];
      _glossary = const [];
    });
    try {
      final imported = <DocumentTranslationJob>[];
      for (var index = 0; index < picked.length; index++) {
        final file = picked[index];
        final job = await DocumentTranslationJobService.importFile(
          pickedPath: file.path!,
          fileName: file.name,
          sourceLang: _sourceLang,
          targetLang: _targetLang,
          onStatus: (message) {
            if (mounted) setState(() => _status = '${index + 1}/${picked.length}: $message');
          },
        );
        imported.add(job);
      }
      if (!mounted) return;
      setState(() {
        _job = imported.first;
        _sourceLang = imported.first.sourceLang;
        _loadingJobs = false;
        _status = 'تم حفظ ${imported.length} مهمة. يبدأ الطابور المتوازي الآن.';
      });
      await _refreshJobs(selectId: imported.first.id);
      final pending = imported.where((job) => !job.isComplete).toList();
      if (pending.isNotEmpty) await _runJobs(pending);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingJobs = false;
        _working = false;
        _status = 'تعذر تجهيز الملفات: $error';
      });
    }
  }

  Future<void> _runJobs(List<DocumentTranslationJob> jobs) async {
    if (_working || jobs.isEmpty) return;
    setState(() {
      _working = true;
      _status = 'تعمل ${jobs.length} مهمة عبر أربعة عمال متوازيين؛ كل مقطع محفوظ فورًا.';
    });
    _runningBatchIds
      ..clear()
      ..addAll(jobs.map((job) => job.id));
    try {
      final finished = await DocumentTranslationJobService.translateMany(
        jobs.map((job) => job.id),
        onProgress: (updated) {
          if (!mounted) return;
          if (_job?.id == updated.id) setState(() => _job = updated);
          if (updated.completedChunks == 1 || updated.status != 'running') {
            _loadArtifacts(updated.id);
          }
        },
      );
      if (!mounted) return;
      setState(() {
        _working = false;
        _status = 'اكتملت دفعة الترجمة وحُفظت ${finished.length} نتيجة داخل المكتبة.';
      });
      _runningBatchIds.clear();
      await _refreshJobs(selectId: _job?.id);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _status = 'توقفت الدفعة، لكن الأجزاء المكتملة محفوظة ويمكن استئنافها: $error';
      });
      _runningBatchIds.clear();
      await _refreshJobs(selectId: _job?.id);
    }
  }

  Future<void> _runJob(DocumentTranslationJob job) async {
    if (_working) return;
    setState(() {
      _working = true;
      _job = job;
      _status = 'الترجمة على الجهاز فقط؛ سيُحفظ كل مقطع فور اكتماله.';
      _previewPage = 0;
    });
    _runningBatchIds
      ..clear()
      ..add(job.id);
    try {
      final finished = await DocumentTranslationJobService.translateOrResume(
        job.id,
        onProgress: (updated) {
          if (!mounted) return;
          setState(() => _job = updated);
          if (updated.completedChunks == 1 ||
              updated.completedChunks % 20 == 0 ||
              updated.status != 'running') {
            _loadArtifacts(updated.id);
          }
          if (updated.status == 'paused') {
            setState(() => _status = 'أُوقفت المهمة؛ تقدمك محفوظ ويمكنك الاستئناف.');
          } else if (updated.status == 'failed') {
            setState(() => _status = 'توقف التنفيذ عند خطأ؛ الأجزاء السابقة محفوظة.');
          } else if (updated.status == 'completed') {
            setState(() => _status = 'اكتملت ترجمة جميع المقاطع وحُفظت محليًا.');
          }
        },
      );
      if (!mounted) return;
      setState(() {
        _job = finished;
        _working = false;
      });
      _runningBatchIds.clear();
      await _refreshJobs(selectId: finished.id);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _status = 'توقف التنفيذ؛ يمكنك المحاولة مجددًا دون فقد الأجزاء المحفوظة. $error';
      });
      _runningBatchIds.clear();
      await _refreshJobs(selectId: job.id);
    }
  }

  void _pauseJob() {
    if (!_working || _runningBatchIds.isEmpty) return;
    for (final id in _runningBatchIds) {
      DocumentTranslationJobService.requestPause(id);
    }
    setState(() => _status = 'سيُوقف التطبيق بعد حفظ المقطع الجاري…');
  }

  Future<void> _selectJob(DocumentTranslationJob job) async {
    if (_working) return;
    setState(() {
      _job = job;
      _previewPage = 0;
      _sourceLang = job.sourceLang;
      _targetLang = job.targetLang;
    });
    await _loadArtifacts(job.id);
  }

  Future<void> _changePreviewPage(int delta) async {
    final job = _job;
    if (job == null) return;
    final next = (_previewPage + delta).clamp(0, job.completedChunks).toInt();
    setState(() => _previewPage = next);
    await _loadArtifacts(job.id);
  }

  Future<void> _shareText() async {
    final job = _job;
    if (job == null || job.completedChunks == 0 || _exporting) return;
    setState(() {
      _exporting = true;
      _status = 'جارٍ إنشاء ملف TXT داخل مجلد تصدير ترجمان برو…';
    });
    try {
      final file = await DocumentTranslationJobService.exportPartialResult(job.id);
      if (!await file.exists() || await file.length() == 0) {
        throw StateError('تم إنشاء ملف فارغ؛ لم تُقرأ المقاطع المحفوظة.');
      }
      final saved = await NativeExportService.saveToDevice(
        path: file.path,
        fileName: p.basename(file.path),
        mimeType: 'text/plain',
      );
      if (saved) {
        if (mounted) _showMessage('تم حفظ ملف TXT على الهاتف بنجاح.');
        return;
      }
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'text/plain')],
        subject: 'ترجمة ${job.fileName}',
        text: job.isComplete
            ? 'الترجمة المكتملة من ترجمان برو'
            : 'ترجمة جزئية محفوظة: ${job.completedChunks} من ${job.totalChunks} مقطع',
      );
      if (mounted) _showMessage('تم تجهيز ملف TXT وفتح خيارات الحفظ والمشاركة.');
    } catch (error) {
      _showMessage('تعذر إنشاء الملف النصي: $error');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _sharePdf() async {
    final job = _job;
    if (job == null || job.completedChunks == 0 || _exporting) return;
    setState(() {
      _exporting = true;
      _status = 'جارٍ إنشاء ملف PDF…';
    });
    try {
      final textFile =
          await DocumentTranslationJobService.exportPartialResult(job.id);
      if (await textFile.length() > 2 * 1024 * 1024) {
        _showMessage('النتيجة كبيرة؛ استخدم التصدير النصي لتجنب استهلاك ذاكرة الهاتف.');
        return;
      }
      final pdf = await DocumentService.exportAsPdf(
        await textFile.readAsString(),
        '${job.fileName}_${job.targetLang}',
      );
      if (!await pdf.exists() || await pdf.length() == 0) {
        throw StateError('تم إنشاء ملف PDF فارغ.');
      }
      final saved = await NativeExportService.saveToDevice(
        path: pdf.path,
        fileName: p.basename(pdf.path),
        mimeType: 'application/pdf',
      );
      if (saved) {
        if (mounted) _showMessage('تم حفظ ملف PDF على الهاتف بنجاح.');
        return;
      }
      await Share.shareXFiles(
        [XFile(pdf.path, mimeType: 'application/pdf')],
        subject: 'ترجمة ${job.fileName} بصيغة PDF',
        text: 'الترجمة بصيغة PDF من ترجمان برو',
      );
      if (mounted) _showMessage('تم تجهيز ملف PDF وفتح خيارات الحفظ والمشاركة.');
    } catch (error) {
      _showMessage('تعذر إنشاء ملف PDF: $error');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _mergeAllResults() async {
    final completed = _jobs.where((job) => job.completedChunks > 0).toList();
    if (completed.isEmpty) {
      _showMessage('لا توجد نتائج محفوظة للدمج بعد.');
      return;
    }
    try {
      final file = await DocumentTranslationJobService.mergeResults(
        completed.map((job) => job.id),
        fileName: 'tarjuman_merged_${DateTime.now().millisecondsSinceEpoch}',
      );
      await Share.shareXFiles(
        [XFile(file.path)],
        text: 'ملف ترجمان برو المدموج — الأصل ثم الترجمة لكل ملف',
      );
    } catch (error) {
      _showMessage('تعذر دمج الملفات: $error');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _statusFor(DocumentTranslationJob job) {
    switch (job.status) {
      case 'running':
        return 'قيد الترجمة';
      case 'completed':
        return 'مكتملة';
      case 'failed':
        return 'توقفت بسبب خطأ — قابلة للاستئناف';
      case 'paused':
      default:
        return job.completedChunks == 0 ? 'جاهزة' : 'متوقفة — قابلة للاستئناف';
    }
  }

  Widget _sectionTitle(String title, {String? subtitle}) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w800)),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(subtitle,
                  style: const TextStyle(
                      color: AppColors.textMuted, fontSize: 12)),
            ],
          ],
        ),
      );

  @override
  void dispose() {
    if (_working) {
      for (final id in _runningBatchIds) {
        DocumentTranslationJobService.requestPause(id);
      }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final job = _job;
    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ListView(
              children: [
                Row(children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_forward_rounded,
                        color: AppColors.textPrimary),
                  ),
                  const Expanded(
                    child: Text(
                      'ترجمة الملفات',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'تحديث المهام المحفوظة',
                    onPressed: _working ? null : _refreshJobs,
                    icon: const Icon(Icons.refresh_rounded,
                        color: AppColors.gold),
                  ),
                ]),
                const Text(
                  'تُعالج المستندات على الجهاز، وتُحفظ المقاطع المكتملة للاستئناف والمعاينة.',
                  style: TextStyle(color: AppColors.textMuted, height: 1.45),
                ),
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(
                    child: LanguageSelector(
                      value: _sourceLang,
                      onChanged: _working
                          ? (_) {}
                          : (value) => setState(() => _sourceLang = value),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: LanguageSelector(
                      value: _targetLang,
                      allowAuto: false,
                      onChanged: _working
                          ? (_) {}
                          : (value) => setState(() => _targetLang = value),
                    ),
                  ),
                ]),
                const SizedBox(height: 14),
                InkWell(
                  onTap: _working || _loadingJobs ? null : _pickFiles,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: AppColors.gradientCard,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.gold.withOpacity(0.4)),
                    ),
                    child: Column(children: [
                      const Icon(Icons.upload_file_rounded,
                          color: AppColors.gold, size: 32),
                      const SizedBox(height: 8),
                      const Text(
                        'اختر ملفًا أو أكثر من TXT أو PDF أو Word',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'يدعم دفعات تتجاوز 30 ملفًا؛ تُحفظ كل نتيجة وتُستأنف تلقائيًا.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: AppColors.textMuted, fontSize: 12),
                      ),
                    ]),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _working || _jobs.isEmpty ? null : _mergeAllResults,
                  icon: const Icon(Icons.merge_type_rounded),
                  label: const Text('دمج كل النتائج المحفوظة في ملف واحد'),
                ),
                if (_status.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(_status,
                      style: const TextStyle(
                          color: AppColors.textMuted, height: 1.4)),
                ],
                if (_loadingJobs && _job == null) ...[
                  const SizedBox(height: 12),
                  const LinearProgressIndicator(color: AppColors.gold),
                ],
                if (job != null) ...[
                  _sectionTitle('المهمة المحددة',
                      subtitle: '${job.fileName} — ${_statusFor(job)}'),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.bgCard,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${(job.progress * 100).toStringAsFixed(1)}%',
                              style: const TextStyle(
                                color: AppColors.gold,
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Flexible(
                              child: Text(
                                '${job.completedLines} من ${job.totalLines} سطرًا • ${job.completedChunks} من ${job.totalChunks} مقطع',
                                textAlign: TextAlign.end,
                                style: const TextStyle(
                                    color: AppColors.textMuted, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: job.progress,
                            minHeight: 9,
                            backgroundColor: AppColors.bgCardAlt,
                            color: AppColors.gold,
                          ),
                        ),
                        if (job.lastError != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            job.lastError!,
                            style: const TextStyle(
                                color: Colors.orangeAccent, fontSize: 12),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            if (_working)
                              OutlinedButton.icon(
                                onPressed: _pauseJob,
                                icon: const Icon(Icons.pause_rounded),
                                label: const Text('إيقاف آمن'),
                              )
                            else if (!job.isComplete)
                              ElevatedButton.icon(
                                onPressed: () => _runJob(job),
                                icon: const Icon(Icons.play_arrow_rounded),
                                label: Text(job.completedChunks == 0
                                    ? 'ابدأ الترجمة'
                                    : 'استأنف من نقطة التوقف'),
                              ),
                            if (job.completedChunks > 0) ...[
                              OutlinedButton.icon(
                                onPressed: _exporting ? null : _shareText,
                                icon: const Icon(Icons.description_rounded),
                                label: Text(_exporting ? 'جارٍ التصدير…' : 'تصدير TXT'),
                              ),
                              OutlinedButton.icon(
                                onPressed: _exporting ? null : _sharePdf,
                                icon: const Icon(Icons.picture_as_pdf_rounded),
                                label: Text(_exporting ? 'جارٍ التصدير…' : 'تصدير PDF'),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (_glossary.isNotEmpty) ...[
                    _sectionTitle(
                      'قاموس هذا الملف',
                      subtitle:
                          'ملف سياقي محلي من المعاني والكلمات التي تكررت حول المصطلحات؛ يساعد في ترجيحها أثناء الترجمة ولا يُرسل إلى خادم.',
                    ),
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.bgCard,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: ExpansionTile(
                        iconColor: AppColors.gold,
                        collapsedIconColor: AppColors.gold,
                        title: Text(
                          '${_glossary.length} مدخلًا معروفًا — أكثرها تكرارًا أولًا',
                          style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w700),
                        ),
                        children: _glossary.take(40).map((entry) {
                          final examples = (entry['examples'] as List<dynamic>? ??
                                  const <dynamic>[])
                              .whereType<String>()
                              .toList();
                          return ListTile(
                            dense: true,
                            title: Text(
                              '${entry['term']} → ${entry['meaning']}',
                              style: const TextStyle(
                                  color: AppColors.textPrimary, fontSize: 13),
                            ),
                            subtitle: Text(
                              'التكرار: ${entry['occurrences']}${examples.isEmpty ? '' : '\nمثال: ${examples.first}'}',
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: AppColors.textMuted, fontSize: 11),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                  if (_previews.isNotEmpty) ...[
                    _sectionTitle(
                      'المقاطع المنجزة',
                      subtitle:
                          'تصفح الأصل والترجمة لما حُفظ بالفعل. الأحدث يظهر أولًا.',
                    ),
                    ..._previews.map((preview) => Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.bgCard,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'المقطع ${preview.chunkIndex + 1}',
                                style: const TextStyle(
                                    color: AppColors.gold,
                                    fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 6),
                              ...((preview.pairs.isEmpty
                                      ? [DocumentTranslationPair(
                                          source: preview.source,
                                          translated: preview.translated,
                                        )]
                                      : preview.pairs)
                                  .map((pair) => Container(
                                        margin: const EdgeInsets.only(bottom: 10),
                                        padding: const EdgeInsets.all(11),
                                        decoration: BoxDecoration(
                                          color: AppColors.bgCardAlt,
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(
                                            color: AppColors.gold.withOpacity(0.14),
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.stretch,
                                          children: [
                                            SelectableText(
                                              pair.source,
                                              style: const TextStyle(
                                                color: AppColors.textMuted,
                                                fontSize: 12,
                                                height: 1.45,
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            const Divider(
                                              height: 1,
                                              color: AppColors.bgCard,
                                            ),
                                            const SizedBox(height: 6),
                                            SelectableText(
                                              pair.translated,
                                              textDirection: TextDirection.rtl,
                                              style: const TextStyle(
                                                color: AppColors.textPrimary,
                                                height: 1.55,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ))),
                            ],
                          ),
                        )),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton.icon(
                          onPressed: _previewPage *
                                      DocumentTranslationJobService
                                          .previewPageSize +
                                  DocumentTranslationJobService
                                      .previewPageSize <
                              job.completedChunks
                              ? () => _changePreviewPage(1)
                              : null,
                          icon: const Icon(Icons.arrow_back_rounded),
                          label: const Text('مقاطع أقدم'),
                        ),
                        TextButton.icon(
                          onPressed: _previewPage > 0
                              ? () => _changePreviewPage(-1)
                              : null,
                          icon: const Icon(Icons.arrow_forward_rounded),
                          label: const Text('مقاطع أحدث'),
                        ),
                      ],
                    ),
                  ],
                ],
                if (_jobs.isNotEmpty) ...[
                  _sectionTitle('المهام المحفوظة',
                      subtitle: 'يمكن فتح مهمة غير مكتملة واستئنافها لاحقًا.'),
                  ..._jobs.take(10).map((saved) => Card(
                        color: AppColors.bgCard,
                        child: ListTile(
                          onTap: _working ? null : () => _selectJob(saved),
                          leading: Icon(
                            saved.isComplete
                                ? Icons.check_circle_outline_rounded
                                : Icons.history_rounded,
                            color: saved.isComplete
                                ? AppColors.gold
                                : AppColors.textMuted,
                          ),
                          title: Text(saved.fileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: AppColors.textPrimary)),
                          subtitle: Text(
                            '${_statusFor(saved)} • ${(saved.progress * 100).toStringAsFixed(1)}%',
                            style: const TextStyle(color: AppColors.textMuted),
                          ),
                          trailing: const Icon(Icons.chevron_left_rounded,
                              color: AppColors.textMuted),
                        ),
                      )),
                ],
                if (_jobs.isEmpty && !_loadingJobs) ...[
                  const SizedBox(height: 22),
                  const Center(
                    child: Text(
                      'لا توجد مهام محفوظة. اختر ملفًا لبدء ترجمة قابلة للاستئناف.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.textMuted),
                    ),
                  ),
                ],
                const SizedBox(height: 28),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

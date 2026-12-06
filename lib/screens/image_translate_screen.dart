import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../core/theme.dart';
import '../services/ocr_service.dart';
import '../services/translation_service.dart';
import '../widgets/gradient_background.dart';
import '../widgets/language_selector.dart';

class ImageTranslateScreen extends StatefulWidget {
  const ImageTranslateScreen({super.key});
  @override
  State<ImageTranslateScreen> createState() => _ImageTranslateScreenState();
}

class _ImageTranslateScreenState extends State<ImageTranslateScreen> {
  final _picker = ImagePicker();
  File? _image;
  String _extracted = '';
  String _translated = '';
  String _targetLang = 'ar';
  bool _working = false;

  Future<void> _pick(ImageSource source) async {
    final x = await _picker.pickImage(source: source, imageQuality: 92);
    if (x == null) return;
    setState(() {
      _image = File(x.path);
      _extracted = '';
      _translated = '';
      _working = true;
    });
    try {
      final text = await OcrService.extractText(x.path);
      setState(() => _extracted = text);
      if (text.trim().isNotEmpty) {
        final r = await TranslationService.translate(
          text: text,
          sourceLang: 'auto',
          targetLang: _targetLang,
        );
        setState(() => _translated = r.text);
      }
    } catch (e) {
      setState(() => _translated = 'تعذّرت ترجمة النص المستخرج: $e');
    } finally {
      setState(() => _working = false);
    }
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
                const Text('ترجمة الصور',
                    style: TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
              ]),
              const SizedBox(height: 10),
              LanguageSelector(
                  value: _targetLang,
                  allowAuto: false,
                  onChanged: (v) => setState(() => _targetLang = v)),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _pick(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_rounded),
                      label: const Text('التقاط صورة'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pick(ImageSource.gallery),
                      style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.textPrimary,
                          side: const BorderSide(color: AppColors.gold)),
                      icon: const Icon(Icons.photo_library_rounded),
                      label: const Text('من المعرض'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (_image != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Image.file(_image!, height: 170, width: double.infinity, fit: BoxFit.cover),
                ),
              const SizedBox(height: 16),
              if (_working)
                const Center(child: CircularProgressIndicator(color: AppColors.gold)),
              if (!_working && _translated.isNotEmpty)
                Expanded(
                  child: SingleChildScrollView(
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: AppColors.gradientCard,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('الترجمة',
                              style: TextStyle(color: AppColors.gold, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 8),
                          Text(_translated,
                              style: const TextStyle(
                                  color: AppColors.textPrimary, fontSize: 16, height: 1.6)),
                          const Divider(height: 28, color: Colors.white12),
                          const Text('النص الأصلي المستخرج',
                              style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                          const SizedBox(height: 4),
                          Text(_extracted,
                              style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

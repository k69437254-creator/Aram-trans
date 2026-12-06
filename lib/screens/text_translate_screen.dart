import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/theme.dart';
import '../core/constants.dart';
import '../services/translation_service.dart';
import '../widgets/gradient_background.dart';
import '../widgets/language_selector.dart';

class TextTranslateScreen extends StatefulWidget {
  const TextTranslateScreen({super.key});
  @override
  State<TextTranslateScreen> createState() => _TextTranslateScreenState();
}

class _TextTranslateScreenState extends State<TextTranslateScreen> {
  final _controller = TextEditingController();
  String _sourceLang = 'auto';
  String _targetLang = 'ar';
  String _output = '';
  bool _loading = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final sp = await SharedPreferences.getInstance();
    setState(() {
      _sourceLang = sp.getString(PrefKeys.sourceLang) ?? 'auto';
      _targetLang = sp.getString(PrefKeys.targetLang) ?? 'ar';
    });
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () => _translate(text));
  }

  Future<void> _translate(String text) async {
    if (text.trim().isEmpty) {
      setState(() => _output = '');
      return;
    }
    setState(() => _loading = true);
    try {
      final r = await TranslationService.translate(
        text: text,
        sourceLang: _sourceLang,
        targetLang: _targetLang,
      );
      if (mounted) setState(() => _output = r.text);
    } catch (e) {
      if (mounted) setState(() => _output = 'تعذّر إتمام الترجمة: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _swap() {
    if (_sourceLang == 'auto') return;
    setState(() {
      final tmp = _sourceLang;
      _sourceLang = _targetLang;
      _targetLang = tmp;
      final tmpText = _controller.text;
      _controller.text = _output;
      _output = tmpText;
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
                const Text('ترجمة النصوص',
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
                  SwapLanguagesButton(onTap: _swap),
                  const SizedBox(width: 8),
                  Expanded(
                      child: LanguageSelector(
                          value: _targetLang,
                          allowAuto: false,
                          onChanged: (v) => setState(() => _targetLang = v))),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                decoration: BoxDecoration(
                  color: AppColors.bgCard,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: TextField(
                  controller: _controller,
                  onChanged: _onChanged,
                  maxLines: 6,
                  style: const TextStyle(color: AppColors.textPrimary, fontSize: 16),
                  decoration: const InputDecoration(
                    hintText: 'اكتب أو الصق النص هنا… حتى لو كان طويلًا جدًا',
                    hintStyle: TextStyle(color: AppColors.textMuted),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.all(18),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: AppColors.gradientCard,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.gold.withOpacity(0.25)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('الترجمة',
                              style: TextStyle(color: AppColors.gold, fontWeight: FontWeight.w700)),
                          if (_loading)
                            const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: AppColors.gold))
                          else
                            IconButton(
                              icon: const Icon(Icons.copy_rounded,
                                  color: AppColors.textMuted, size: 20),
                              onPressed: _output.isEmpty
                                  ? null
                                  : () => Clipboard.setData(ClipboardData(text: _output)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: SingleChildScrollView(
                          child: Text(_output,
                              style: const TextStyle(
                                  color: AppColors.textPrimary, fontSize: 17, height: 1.6)),
                        ),
                      ),
                    ],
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

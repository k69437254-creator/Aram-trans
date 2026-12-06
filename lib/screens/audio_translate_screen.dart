import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../core/theme.dart';
import '../services/speech_service.dart';
import '../services/translation_service.dart';
import '../widgets/gradient_background.dart';
import '../widgets/language_selector.dart';

class AudioTranslateScreen extends StatefulWidget {
  const AudioTranslateScreen({super.key});
  @override
  State<AudioTranslateScreen> createState() => _AudioTranslateScreenState();
}

class _AudioTranslateScreenState extends State<AudioTranslateScreen> {
  String _sourceLang = 'en';
  String _targetLang = 'ar';
  String _heard = '';
  String _translated = '';
  bool _listening = false;

  Future<void> _toggleListening() async {
    if (_listening) {
      await SpeechService.stopListening();
      setState(() => _listening = false);
      return;
    }
    final ok = await SpeechService.init();
    if (!ok) return;
    setState(() {
      _listening = true;
      _heard = '';
      _translated = '';
    });
    await SpeechService.startListening(
      localeId: _localeFor(_sourceLang),
      onResult: (text, isFinal) async {
        setState(() => _heard = text);
        if (isFinal && text.trim().isNotEmpty) {
          final r = await TranslationService.translate(
            text: text,
            sourceLang: _sourceLang,
            targetLang: _targetLang,
          );
          setState(() => _translated = r.text);
          await SpeechService.speak(r.text, langCode: _targetLang);
        }
      },
    );
  }

  String _localeFor(String code) {
    switch (code) {
      case 'ar':
        return 'ar-SA';
      case 'en':
        return 'en-US';
      case 'fr':
        return 'fr-FR';
      case 'es':
        return 'es-ES';
      default:
        return 'en-US';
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
                const Text('ترجمة الصوت',
                    style: TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
              ]),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                      child: LanguageSelector(
                          value: _sourceLang,
                          allowAuto: false,
                          onChanged: (v) => setState(() => _sourceLang = v))),
                  const SizedBox(width: 8),
                  Expanded(
                      child: LanguageSelector(
                          value: _targetLang,
                          allowAuto: false,
                          onChanged: (v) => setState(() => _targetLang = v))),
                ],
              ),
              const SizedBox(height: 30),
              Center(
                child: GestureDetector(
                  onTap: _toggleListening,
                  child: Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: _listening ? AppColors.gradientGold : AppColors.gradientCard,
                      border: Border.all(color: AppColors.gold, width: 2),
                    ),
                    child: Icon(
                      _listening ? Icons.stop_rounded : Icons.mic_rounded,
                      size: 46,
                      color: _listening ? const Color(0xFF231806) : AppColors.gold,
                    ),
                  ),
                ).animate(target: _listening ? 1 : 0).scale(
                    begin: const Offset(1, 1), end: const Offset(1.08, 1.08), duration: 600.ms),
              ),
              const SizedBox(height: 10),
              Center(
                child: Text(_listening ? 'جارِ الاستماع… تحدّث الآن' : 'اضغط لبدء التحدث',
                    style: const TextStyle(color: AppColors.textMuted)),
              ),
              const SizedBox(height: 28),
              if (_heard.isNotEmpty)
                _bubble(title: 'ما تم سماعه', content: _heard, muted: true),
              const SizedBox(height: 12),
              if (_translated.isNotEmpty)
                Expanded(child: _bubble(title: 'الترجمة', content: _translated, muted: false)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bubble({required String title, required String content, required bool muted}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: muted ? AppColors.bgCardAlt : AppColors.bgCard,
        borderRadius: BorderRadius.circular(18),
        border: muted ? null : Border.all(color: AppColors.gold.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: TextStyle(color: muted ? AppColors.textMuted : AppColors.gold, fontSize: 12)),
          const SizedBox(height: 6),
          Text(content,
              style: TextStyle(
                  color: AppColors.textPrimary, fontSize: muted ? 14 : 18, height: 1.5)),
        ],
      ),
    );
  }
}

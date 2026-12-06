import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../core/theme.dart';
import '../widgets/gradient_background.dart';
import '../widgets/feature_card.dart';
import 'text_translate_screen.dart';
import 'document_translate_screen.dart';
import 'image_translate_screen.dart';
import 'audio_translate_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: GradientBackground(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('ترجمان',
                          style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w900,
                              color: AppColors.textPrimary))
                          .animate()
                          .fadeIn()
                          .slideX(begin: -0.1, end: 0),
                      const Text('ترجمة حرفية. عميقة. بلا حدود.',
                          style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
                    ],
                  ),
                  InkWell(
                    onTap: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const SettingsScreen())),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.bgCard,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(Icons.tune_rounded, color: AppColors.gold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              Expanded(
                child: GridView.count(
                  crossAxisCount: 2,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 16,
                  childAspectRatio: 0.92,
                  children: [
                    FeatureCard(
                      index: 0,
                      icon: Icons.chat_bubble_rounded,
                      title: 'ترجمة النصوص',
                      subtitle: 'رسائل ومحادثات فورية',
                      highlighted: true,
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => const TextTranslateScreen())),
                    ),
                    FeatureCard(
                      index: 1,
                      icon: Icons.description_rounded,
                      title: 'ترجمة المستندات',
                      subtitle: 'PDF وWord حتى آلاف الصفحات',
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => const DocumentTranslateScreen())),
                    ),
                    FeatureCard(
                      index: 2,
                      icon: Icons.image_search_rounded,
                      title: 'ترجمة الصور',
                      subtitle: 'استخراج النص وترجمته فورًا',
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => const ImageTranslateScreen())),
                    ),
                    FeatureCard(
                      index: 3,
                      icon: Icons.mic_rounded,
                      title: 'ترجمة الصوت',
                      subtitle: 'تحدّث واستمع للترجمة مباشرة',
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => const AudioTranslateScreen())),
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

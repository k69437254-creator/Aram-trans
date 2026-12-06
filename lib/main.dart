import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'core/theme.dart';
import 'screens/home_screen.dart';

void main() {
  runApp(const TarjumanApp());
}

class TarjumanApp extends StatelessWidget {
  const TarjumanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ترجمان برو',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox(),
      ),
      home: const _SplashGate(),
    );
  }
}

/// شاشة افتتاحية سينمائية قصيرة قبل الانتقال للرئيسية
class _SplashGate extends StatefulWidget {
  const _SplashGate();
  @override
  State<_SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<_SplashGate> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 1400), () {
      if (mounted) {
        Navigator.of(context).pushReplacement(
          PageRouteBuilder(
            transitionDuration: const Duration(milliseconds: 700),
            pageBuilder: (_, anim, __) => const HomeScreen(),
            transitionsBuilder: (_, anim, __, child) =>
                FadeTransition(opacity: anim, child: child),
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgDeep,
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.gradientMain),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(
                  gradient: AppColors.gradientGold,
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: [
                    BoxShadow(color: AppColors.gold.withOpacity(0.5), blurRadius: 40),
                  ],
                ),
                child: const Icon(Icons.translate_rounded, color: Color(0xFF231806), size: 46),
              ).animate().scale(duration: 600.ms, curve: Curves.easeOutBack).then().shimmer(
                  duration: 900.ms, color: Colors.white.withOpacity(0.4)),
              const SizedBox(height: 22),
              const Text('ترجمان',
                      style: TextStyle(
                          fontSize: 30, fontWeight: FontWeight.w900, color: AppColors.textPrimary))
                  .animate()
                  .fadeIn(delay: 300.ms, duration: 500.ms),
              const SizedBox(height: 6),
              const Text('ترجمة حرفية. عميقة. بلا حدود.',
                      style: TextStyle(color: AppColors.textMuted))
                  .animate()
                  .fadeIn(delay: 550.ms, duration: 500.ms),
            ],
          ),
        ),
      ),
    );
  }
}

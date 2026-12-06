import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// ألوان الهوية البصرية الفخمة للتطبيق: خلفية كونية داكنة + لمسة ذهبية
class AppColors {
  static const bgDeep = Color(0xFF0B0A17);
  static const bgCard = Color(0xFF17142B);
  static const bgCardAlt = Color(0xFF1F1A38);
  static const indigo = Color(0xFF5B3EC9);
  static const violet = Color(0xFF8A4FD1);
  static const gold = Color(0xFFE9C26E);
  static const goldSoft = Color(0xFFF2D9A4);
  static const textPrimary = Color(0xFFF4F1FB);
  static const textMuted = Color(0xFFA79FC4);
  static const success = Color(0xFF53C98B);
  static const danger = Color(0xFFE2635B);

  static const gradientMain = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [Color(0xFF241A4A), Color(0xFF0B0A17), Color(0xFF140F2A)],
  );

  static const gradientGold = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [gold, Color(0xFFC98F3E)],
  );

  static const gradientCard = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [bgCardAlt, bgCard],
  );
}

class AppTheme {
  static ThemeData get dark {
    final base = ThemeData.dark(useMaterial3: true);
    final arabicText = GoogleFonts.tajawalTextTheme(base.textTheme).apply(
      bodyColor: AppColors.textPrimary,
      displayColor: AppColors.textPrimary,
    );

    return base.copyWith(
      scaffoldBackgroundColor: AppColors.bgDeep,
      colorScheme: base.colorScheme.copyWith(
        primary: AppColors.violet,
        secondary: AppColors.gold,
        surface: AppColors.bgCard,
        error: AppColors.danger,
      ),
      textTheme: arabicText,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
      ),
      cardTheme: CardThemeData(
        color: AppColors.bgCard,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.bgCardAlt,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.gold,
          foregroundColor: const Color(0xFF231806),
          elevation: 0,
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 22),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: GoogleFonts.tajawal(fontWeight: FontWeight.w700, fontSize: 16),
        ),
      ),
      useMaterial3: true,
    );
  }
}

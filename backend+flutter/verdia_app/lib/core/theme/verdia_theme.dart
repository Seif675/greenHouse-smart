import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  static const Color bg = Color(0xFF06130F);
  static const Color bgDark = Color(0xFF030A07);
  static const Color cardBg = Color(0x94081812);
  static const Color fieldBg = Color(0x12FFFFFF);
  static const Color line = Color(0x2EFFFFFF);

  // Palette verte ELJNINAA
  static const Color primary = Color(0xFF2FBF71);
  static const Color primaryBright = Color(0xFF34C97B);
  static const Color primaryDeep = Color(0xFF1B9A5C);
  static const Color primaryLight = Color(0xFF7BE0A8);

  static const Color emerald = primary;
  static const Color emeraldBright = primaryBright;
  static const Color emeraldDeep = primaryDeep;
  static const Color emeraldLight = primaryLight;

  static const Color textPrimary = Color(0xFFF2F7F4);
  static const Color textMuted = Color(0xFFA9BDB2);
  static const Color placeholder = Color(0xFF7F968A);
  static const Color amber = Color(0xFFF5B942);
  static const Color red = Color(0xFFFF6B6B);
  static const Color buttonText = Color(0xFF04150D);
  static const Color growLamp = Color(0xFFFF7AE0);
}

class AppTheme {
  static ThemeData get darkTheme {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.bg,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.emerald,
        secondary: AppColors.emeraldLight,
        surface: AppColors.bg,
        error: AppColors.red,
      ),
      textTheme: GoogleFonts.interTextTheme(base.textTheme).apply(
        bodyColor: AppColors.textPrimary,
        displayColor: AppColors.textPrimary,
      ),
    );
  }
}

typedef VerdiaColors = AppColors;
typedef VerdiaTheme = AppTheme;

import 'package:material_ui/material_ui.dart';

class AppColors {
  // Primary Heather & Aubergine tones
  static const aubergine = Color(0xFF5E2A4A);
  static const aubergineLight = Color(0xFF8C4A73);
  static const aubergineDark = Color(0xFF3E1830);

  // Fell & Trail Terrain tones
  static const brackenGreen = Color(0xFF2D5A3C);
  static const peatBrown = Color(0xFF4A3B32);
  static const gritstone = Color(0xFF6E5644);

  // Surfaces
  static const limestoneBg = Color(0xFFF6F5F0);
  static const deepPeatBg = Color(0xFF141614);

  // FRA Category Pin Colours
  static const catA = Color(0xFF8E244D); // Steepest (Rowan/Aubergine)
  static const catB = Color(0xFFC87D20); // Medium (Gorse/Ochre)
  static const catC = Color(0xFF2D5A3C); // Gentle/Trail (Bracken)
}

class AppTheme {
  static ThemeData lightTheme() {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.aubergine,
        primary: AppColors.aubergine,
        secondary: AppColors.brackenGreen,
        tertiary: AppColors.peatBrown,
        surface: AppColors.limestoneBg,
      ),
    );

    return base.copyWith(
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        selectedColor: AppColors.aubergine,
        backgroundColor: Colors.white.withValues(alpha: 0.75),
        labelStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    );
  }
}

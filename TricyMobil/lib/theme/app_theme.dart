import 'package:material_ui/material_ui.dart';

class AppColors {
  static const bg = Color(0xFF070908);
  static const surface = Color(0xFF0D1210);
  static const card = Color(0xFF121915);
  static const cardAlt = Color(0xFF18211C);
  static const line = Color(0xFF233029);
  static const lineStrong = Color(0xFF2E4036);

  static const text = Color(0xFFF3F7F4);
  static const textSecondary = Color(0xFF94A69B);
  static const muted = Color(0xFF66786E);

  static const emerald = Color(0xFF22C55E);
  static const emeraldBright = Color(0xFF4ADE80);
  static const emeraldDeep = Color(0xFF15803D);
  static const emeraldSurface = Color(0xFF0D2317);
  static const emeraldBorder = Color(0xFF1F5434);

  // Backward-compatible alias mapped to brand emerald
  static const lime = emerald;
  static const limeMuted = emeraldDeep;
  static const limeSurface = emeraldSurface;
  static const limeBorder = emeraldBorder;

  static const amber = Color(0xFFF59E0B);
  static const amberSurface = Color(0xFF261C0A);
  static const cyan = Color(0xFF38BDF8);
  static const cyanSurface = Color(0xFF0C222D);
  static const rose = Color(0xFFF472B6);
  static const danger = Color(0xFFEF4444);
  static const dangerSurface = Color(0xFF2A1214);
}

class CategoryStyle {
  final IconData icon;
  final Color color;

  const CategoryStyle(this.icon, this.color);

  static CategoryStyle of(String category) {
    switch (category.toLowerCase()) {
      case 'spor':
        return const CategoryStyle(Icons.fitness_center_rounded, AppColors.emeraldBright);
      case 'su':
        return const CategoryStyle(Icons.water_drop_rounded, AppColors.cyan);
      case 'beslenme':
        return const CategoryStyle(Icons.restaurant_rounded, AppColors.amber);
      case 'uyku':
        return const CategoryStyle(Icons.bedtime_rounded, Color(0xFFA78BFA));
      case 'odak':
        return const CategoryStyle(Icons.center_focus_strong_rounded, Color(0xFF34D399));
      case 'sağlık':
        return const CategoryStyle(Icons.favorite_outline_rounded, AppColors.rose);
      default:
        return const CategoryStyle(Icons.check_circle_outline_rounded, AppColors.textSecondary);
    }
  }
}

class AppTheme {
  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.bg,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.emerald,
        secondary: AppColors.emeraldBright,
        surface: AppColors.card,
        error: AppColors.danger,
        onPrimary: Color(0xFF041409),
        onSecondary: Color(0xFF041409),
        onSurface: AppColors.text,
        outline: AppColors.line,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: AppColors.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.line),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.line,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.cardAlt,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        labelStyle: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
        hintStyle: const TextStyle(color: AppColors.muted, fontSize: 13.5),
        prefixIconColor: AppColors.muted,
        suffixIconColor: AppColors.muted,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.emerald, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.danger),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.emerald,
          foregroundColor: const Color(0xFF041409),
          disabledBackgroundColor: AppColors.cardAlt,
          disabledForegroundColor: AppColors.muted,
          textStyle: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 14.5,
            letterSpacing: 0.1,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.text,
          side: const BorderSide(color: AppColors.lineStrong),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.emeraldBright,
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.cardAlt,
        selectedColor: AppColors.emeraldSurface,
        side: const BorderSide(color: AppColors.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        labelStyle: const TextStyle(
          color: AppColors.text,
          fontWeight: FontWeight.w600,
          fontSize: 12.5,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.lineStrong),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: const Color(0xFF102418),
        contentTextStyle: const TextStyle(
          color: AppColors.text,
          fontWeight: FontWeight.w600,
          fontSize: 13.5,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.emeraldBorder),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: AppColors.emerald,
        inactiveTrackColor: AppColors.line,
        thumbColor: AppColors.emeraldBright,
        overlayColor: AppColors.emerald.withValues(alpha: 0.18),
      ),
    );
  }
}

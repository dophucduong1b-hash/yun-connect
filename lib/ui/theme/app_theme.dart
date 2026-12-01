import 'package:material_ui/material_ui.dart';

/// Bảng màu tối giản chuẩn Apple HIG cho YunConnect (Sáng/Tối đồng nhất, tuyệt đối không gradient).
class AppColors {
  AppColors._();

  static const Color background = Color(0xFFFFFFFF);
  static const Color backgroundDark = Color(0xFF0A0E17);

  static const Color groupedBg = Color(0xFFF5F5F7);
  static const Color groupedBgDark = Color(0xFF0A0E17);

  static const Color primary = Color(0xFF007AFF);
  static const Color primaryDark = Color(0xFF0A84FF);
  static const Color iconBlue = Color(0xFF007AFF);
  static const Color iconBlueDark = Color(0xFF409CFF);
  static const Color primarySoft = Color(0xFFE8F2FF);
  static const Color primarySoftDark = Color(0xFF172B4D);
  static const Color primaryTint = Color(0xFFF2F7FF);
  static const Color primaryTintDark = Color(0xFF111B2E);

  static const Color text = Color(0xFF1D1D1F);
  static const Color textDark = Color(0xFFF5F5F7);
  static const Color textMuted = Color(0xFF86868B);
  static const Color textMutedDark = Color(0xFF8E99AD);
  static const Color chevron = Color(0xFFC7C7CC);
  static const Color chevronDark = Color(0xFF48536B);

  static const Color glassFill = Color(0xFFFFFFFF);
  static const Color surfaceDark = Color(0xFF141B2A);
  static const Color glassFillStrong = Color(0xFFFFFFFF);
  static const Color surfaceStrongDark = Color(0xFF1B2436);
  static const Color glassFillSoft = Color(0xFFF5F5F7);
  static const Color surfaceSoftDark = Color(0xFF101624);
  static const Color navGlassFill = Color(0xFFF2F2F7);
  static const Color navGlassFillDark = Color(0xFF151D2E);
  static const Color navPillFill = Color(0xFFFFFFFF);
  static const Color navPillFillDark = Color(0xFF23304A);

  static const Color ringFill = Color(0x05007AFF);
  static const Color ringFillDark = Color(0x0D0A84FF);
  static const Color ringBorder = Color(0x18007AFF);
  static const Color ringBorderDark = Color(0x280A84FF);

  static const Color glassBorder = Color(0xFFE5E5EA);
  static const Color glassBorderDark = Color(0xFF232E44);
  static const Color glassBorderSubtle = Color(0xFFEFEFF4);
  static const Color glassDivider = Color(0xFFE5E5EA);
  static const Color glassDividerDark = Color(0xFF212B40);

  static const Color shadow = Color(0x0E000000);
  static const Color shadowDark = Color(0x45000000);
  static const Color shadowAmbient = Color(0x08000000);
  static const Color primaryShadow = Color(0x2E007AFF);

  static const Color success = Color(0xFF34C759);
  static const Color progressText = Color(0xFF007AFF);
  static const Color progressTextDark = Color(0xFF409CFF);
  static const Color toggleOff = Color(0x3D787880);
  static const Color danger = Color(0xFFFF3B30);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color groupedBgOf(BuildContext context) =>
      isDark(context) ? groupedBgDark : groupedBg;

  static Color surfaceOf(BuildContext context) =>
      isDark(context) ? surfaceDark : glassFill;

  static Color surfaceStrongOf(BuildContext context) =>
      isDark(context) ? surfaceStrongDark : glassFillStrong;

  static Color surfaceSoftOf(BuildContext context) =>
      isDark(context) ? surfaceSoftDark : glassFillSoft;

  static Color navTrackOf(BuildContext context) =>
      isDark(context) ? navGlassFillDark : navGlassFill;

  static Color navPillOf(BuildContext context) =>
      isDark(context) ? navPillFillDark : navPillFill;

  static Color primaryOf(BuildContext context) =>
      isDark(context) ? primaryDark : primary;

  static Color iconBlueOf(BuildContext context) =>
      isDark(context) ? iconBlueDark : iconBlue;

  static Color progressTextOf(BuildContext context) =>
      isDark(context) ? progressTextDark : progressText;

  static Color primarySoftOf(BuildContext context) =>
      isDark(context) ? primarySoftDark : primarySoft;

  static Color primaryTintOf(BuildContext context) =>
      isDark(context) ? primaryTintDark : primaryTint;

  static Color textOf(BuildContext context) =>
      isDark(context) ? textDark : text;

  static Color textMutedOf(BuildContext context) =>
      isDark(context) ? textMutedDark : textMuted;

  static Color chevronOf(BuildContext context) =>
      isDark(context) ? chevronDark : chevron;

  static Color ringFillOf(BuildContext context) =>
      isDark(context) ? ringFillDark : ringFill;

  static Color ringBorderOf(BuildContext context) =>
      isDark(context) ? ringBorderDark : ringBorder;

  static Color borderOf(BuildContext context) =>
      isDark(context) ? glassBorderDark : glassBorder;

  static Color dividerOf(BuildContext context) =>
      isDark(context) ? glassDividerDark : glassDivider;

  static Color shadowOf(BuildContext context) =>
      isDark(context) ? shadowDark : shadow;
}

/// Cấu hình Material 3 theme sáng/tối tối giản chuẩn Apple cho YunConnect.
class AppTheme {
  AppTheme._();

  static ThemeData light() {
    final baseScheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: Brightness.light,
    ).copyWith(
      primary: AppColors.primary,
      surface: Colors.white,
      onSurface: AppColors.text,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: baseScheme,
      scaffoldBackgroundColor: AppColors.background,
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: AppColors.glassBorder, width: 0.8),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.glassFillSoft,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.glassBorder, width: 0.7),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.4),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        insetPadding: const EdgeInsets.fromLTRB(20, 0, 20, 102),
        backgroundColor: AppColors.text,
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
    );
  }

  static ThemeData dark() {
    final baseScheme = ColorScheme.fromSeed(
      seedColor: AppColors.primaryDark,
      brightness: Brightness.dark,
    ).copyWith(
      primary: AppColors.primaryDark,
      onPrimary: Colors.white,
      surface: AppColors.surfaceDark,
      onSurface: AppColors.textDark,
      surfaceContainerHigh: AppColors.surfaceStrongDark,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: baseScheme,
      scaffoldBackgroundColor: AppColors.backgroundDark,
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surfaceDark,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: const TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          color: AppColors.textDark,
        ),
        contentTextStyle: const TextStyle(
          fontSize: 14,
          color: AppColors.textMutedDark,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: AppColors.glassBorderDark, width: 0.8),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surfaceDark,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceSoftDark,
        hintStyle: const TextStyle(color: AppColors.textMutedDark),
        labelStyle: const TextStyle(color: AppColors.textMutedDark),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.glassBorderDark, width: 0.7),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primaryDark, width: 1.4),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.surfaceSoftDark,
        selectedColor: AppColors.primarySoftDark,
        side: const BorderSide(color: AppColors.glassBorderDark, width: 0.7),
        labelStyle: const TextStyle(color: AppColors.textDark),
        secondaryLabelStyle: const TextStyle(color: AppColors.primaryDark),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        insetPadding: const EdgeInsets.fromLTRB(20, 0, 20, 102),
        backgroundColor: AppColors.navPillFillDark,
        contentTextStyle: const TextStyle(color: AppColors.textDark),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
    );
  }
}

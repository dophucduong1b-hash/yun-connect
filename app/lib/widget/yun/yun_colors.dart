import 'package:flutter/material.dart';

/// Color palette matching YunzyShare's crisp flat light & dark design (zero gradients).
class YunColors {
  YunColors._();

  static const Color background = Color(0xFFFFFFFF);
  static const Color backgroundDark = Color(0xFF0E1525);

  static const Color primary = Color(0xFF1F6FEB);
  static const Color primaryDark = Color(0xFF4D94FF);
  static const Color iconBlue = Color(0xFF2F7DF6);
  static const Color iconBlueDark = Color(0xFF60A5FA);
  static const Color primarySoft = Color(0xFFE3EEFF);
  static const Color primarySoftDark = Color(0xFF1E355B);
  static const Color primaryTint = Color(0xFFF5F9FF);
  static const Color primaryTintDark = Color(0xFF14223B);

  static const Color text = Color(0xFF0B1B33);
  static const Color textDark = Color(0xFFF1F5FB);
  static const Color textMuted = Color(0xFF55627A);
  static const Color textMutedDark = Color(0xFF94A3B8);
  static const Color chevron = Color(0xFF8A96AB);
  static const Color chevronDark = Color(0xFF64748B);

  static const Color glassFill = Color(0xFFFFFFFF);
  static const Color surfaceDark = Color(0xFF172236);
  static const Color glassFillStrong = Color(0xFFFFFFFF);
  static const Color surfaceStrongDark = Color(0xFF1C2942);
  static const Color glassFillSoft = Color(0xFFF8FAFF);
  static const Color surfaceSoftDark = Color(0xFF131D30);
  static const Color navGlassFill = Color(0xFFF1F4F9);
  static const Color navGlassFillDark = Color(0xFF152033);
  static const Color navPillFill = Color(0xFFFFFFFF);
  static const Color navPillFillDark = Color(0xFF243554);

  static const Color ringFill = Color(0x091F6FEB);
  static const Color ringFillDark = Color(0x144D94FF);
  static const Color ringBorder = Color(0x1F1F6FEB);
  static const Color ringBorderDark = Color(0x334D94FF);

  static const Color glassBorder = Color(0x1A284682);
  static const Color glassBorderDark = Color(0x2B90B4E8);
  static const Color glassBorderSubtle = Color(0x14284682);
  static const Color glassDivider = Color(0x14284682);
  static const Color glassDividerDark = Color(0x2190B4E8);

  static const Color shadow = Color(0x14284682);
  static const Color shadowDark = Color(0x52000000);
  static const Color shadowAmbient = Color(0x0F284682);

  static const Color success = Color(0xFF34C759);
  static const Color progressText = Color(0xFF1D63D8);
  static const Color progressTextDark = Color(0xFF60A5FA);
  static const Color toggleOff = Color(0x477887A0);
  static const Color danger = Color(0xFFE5484D);

  static bool isDark(BuildContext context) => Theme.of(context).brightness == Brightness.dark;

  static Color backgroundOf(BuildContext context) => isDark(context) ? backgroundDark : background;

  static Color surfaceOf(BuildContext context) => isDark(context) ? surfaceDark : glassFill;

  static Color surfaceStrongOf(BuildContext context) => isDark(context) ? surfaceStrongDark : glassFillStrong;

  static Color surfaceSoftOf(BuildContext context) => isDark(context) ? surfaceSoftDark : glassFillSoft;

  static Color navTrackOf(BuildContext context) => isDark(context) ? navGlassFillDark : navGlassFill;

  static Color navPillOf(BuildContext context) => isDark(context) ? navPillFillDark : navPillFill;

  static Color primaryOf(BuildContext context) => isDark(context) ? primaryDark : primary;

  static Color iconBlueOf(BuildContext context) => isDark(context) ? iconBlueDark : iconBlue;

  static Color progressTextOf(BuildContext context) => isDark(context) ? progressTextDark : progressText;

  static Color primarySoftOf(BuildContext context) => isDark(context) ? primarySoftDark : primarySoft;

  static Color primaryTintOf(BuildContext context) => isDark(context) ? primaryTintDark : primaryTint;

  static Color textOf(BuildContext context) => isDark(context) ? textDark : text;

  static Color textMutedOf(BuildContext context) => isDark(context) ? textMutedDark : textMuted;

  static Color chevronOf(BuildContext context) => isDark(context) ? chevronDark : chevron;

  static Color ringFillOf(BuildContext context) => isDark(context) ? ringFillDark : ringFill;

  static Color ringBorderOf(BuildContext context) => isDark(context) ? ringBorderDark : ringBorder;

  static Color borderOf(BuildContext context) => isDark(context) ? glassBorderDark : glassBorder;

  static Color dividerOf(BuildContext context) => isDark(context) ? glassDividerDark : glassDivider;

  static Color shadowOf(BuildContext context) => isDark(context) ? shadowDark : shadow;
}

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Nền trắng tinh khiết (hoặc nền tối khi người dùng chọn Giao diện Tối) — không dùng gradient.
class GlassBackground extends StatelessWidget {
  const GlassBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return IgnorePointer(
      child: ColoredBox(
        color: isDark ? AppColors.backgroundDark : AppColors.background,
        child: const SizedBox.expand(),
      ),
    );
  }
}

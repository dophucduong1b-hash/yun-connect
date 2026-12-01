import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Nút icon tròn gọn gàng chuẩn Apple iOS/macOS (không bóng nặng, nền xám nhạt tinh tế).
class GlassIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Widget? customChild;
  final Color? iconColor;
  final double size;

  const GlassIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onPressed,
    this.customChild,
    this.iconColor,
    this.size = 38,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: size,
        height: size,
        child: Material(
          color: AppColors.surfaceSoftOf(context),
          shape: CircleBorder(
            side: BorderSide(color: AppColors.borderOf(context), width: 0.6),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            splashColor: const Color(0x18007AFF),
            child: Center(
              child: customChild ??
                  Icon(
                    icon,
                    size: 18,
                    color: iconColor ?? AppColors.textOf(context),
                  ),
            ),
          ),
        ),
      ),
    );
  }
}

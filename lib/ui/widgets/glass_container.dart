import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Bề mặt phẳng sắc nét tối giản kiểu Apple (viền mảnh hairline, mặc định không đổ bóng nặng, không gradient).
class GlassContainer extends StatelessWidget {
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final bool blur;
  final double sigma;
  final Color? fill;
  final Color? borderColor;
  final double borderWidth;
  final bool elevated;
  final VoidCallback? onTap;

  const GlassContainer({
    super.key,
    required this.child,
    this.radius = 20,
    this.padding = const EdgeInsets.all(16),
    this.blur = false,
    this.sigma = 16,
    this.fill,
    this.borderColor,
    this.borderWidth = 0.75,
    this.elevated = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    final resolvedFill = fill ?? AppColors.surfaceOf(context);
    final resolvedBorder = borderColor ?? AppColors.borderOf(context);
    final isDark = AppColors.isDark(context);

    final decoration = BoxDecoration(
      color: resolvedFill,
      borderRadius: borderRadius,
      border: borderWidth > 0 ? Border.all(color: resolvedBorder, width: borderWidth) : null,
    );

    final Widget inner = onTap != null
        ? Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: borderRadius,
              splashColor: const Color(0x18007AFF),
              highlightColor: const Color(0x0D007AFF),
              child: Padding(
                padding: padding,
                child: child,
              ),
            ),
          )
        : Padding(
            padding: padding,
            child: child,
          );

    Widget content = DecoratedBox(
      decoration: decoration,
      child: inner,
    );

    if (blur) {
      content = BackdropFilter(
        filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: content,
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: elevated
            ? [
                BoxShadow(
                  color: AppColors.shadowOf(context),
                  blurRadius: 20,
                  spreadRadius: -4,
                  offset: const Offset(0, 8),
                ),
                if (!isDark)
                  const BoxShadow(
                    color: AppColors.shadowAmbient,
                    blurRadius: 4,
                    offset: Offset(0, 1),
                  ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: content,
      ),
    );
  }
}

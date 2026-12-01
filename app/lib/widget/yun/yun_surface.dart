import 'package:flutter/material.dart';
import 'package:localsend_app/widget/yun/yun_colors.dart';

/// Clean flat surface container with subtle hairline border and soft elevation shadow (zero gradients).
class YunSurface extends StatelessWidget {
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final Color? fill;
  final Color? borderColor;
  final double borderWidth;
  final bool elevated;
  final VoidCallback? onTap;

  const YunSurface({
    super.key,
    required this.child,
    this.radius = 24,
    this.padding = const EdgeInsets.all(16),
    this.fill,
    this.borderColor,
    this.borderWidth = 1.1,
    this.elevated = true,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    final resolvedFill = fill ?? YunColors.surfaceOf(context);
    final resolvedBorder = borderColor ?? YunColors.borderOf(context);
    final isDark = YunColors.isDark(context);

    final Widget inner = onTap != null
        ? Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: borderRadius,
              splashColor: const Color(0x1F1F6FEB),
              highlightColor: const Color(0x121F6FEB),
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

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: elevated
            ? [
                BoxShadow(
                  color: YunColors.shadowOf(context),
                  blurRadius: 24,
                  spreadRadius: -2,
                  offset: const Offset(0, 10),
                ),
                if (!isDark)
                  const BoxShadow(
                    color: YunColors.shadowAmbient,
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: resolvedFill,
            borderRadius: borderRadius,
            border: Border.all(color: resolvedBorder, width: borderWidth),
          ),
          child: inner,
        ),
      ),
    );
  }
}

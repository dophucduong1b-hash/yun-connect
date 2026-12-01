import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'yunzy_header.dart';

/// Mục hiển thị trên thanh điều hướng nổi [GlassNavBar].
class GlassNavItem {
  final IconData icon;
  final IconData selectedIcon;
  final String label;

  const GlassNavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });
}

/// Thanh điều hướng nổi 3 tab tinh giản chuẩn Apple iOS 18.
class GlassNavBar extends StatelessWidget {
  final List<GlassNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final int? statusDotIndex;
  final Color? statusDotColor;
  final YunzyFormFactor formFactor;

  const GlassNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onChanged,
    this.statusDotIndex,
    this.statusDotColor,
    this.formFactor = YunzyFormFactor.mobile,
  });

  @override
  Widget build(BuildContext context) {
    final isMobile = formFactor == YunzyFormFactor.mobile;
    final isTablet = formFactor == YunzyFormFactor.tablet;

    final double inset = isMobile ? 5.0 : 6.0;
    final double barRadius = 999.0;
    final double pillHeight = isMobile ? 46.0 : (isTablet ? 52.0 : 48.0);
    final double pillRadius = 999.0;
    final double inactiveWidth = isMobile ? 64.0 : (isTablet ? 86.0 : 80.0);
    final double activePadH = isMobile ? 20.0 : (isTablet ? 26.0 : 22.0);
    final double iconSize = isMobile ? 20.0 : (isTablet ? 22.0 : 21.0);
    final double labelSize = isMobile ? 14.0 : (isTablet ? 15.0 : 14.5);

    final isDark = AppColors.isDark(context);

    return RepaintBoundary(
      child: Container(
        padding: EdgeInsets.all(inset),
        decoration: BoxDecoration(
          color: AppColors.navTrackOf(context),
          borderRadius: BorderRadius.circular(barRadius),
          border: Border.all(color: AppColors.borderOf(context), width: 0.7),
          boxShadow: [
            BoxShadow(
              color: AppColors.shadowOf(context),
              blurRadius: 22,
              offset: const Offset(0, 8),
            ),
            if (!isDark)
              const BoxShadow(
                color: AppColors.shadowAmbient,
                blurRadius: 3,
                offset: Offset(0, 1),
              ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              _NavPillItem(
                item: items[i],
                selected: i == selectedIndex,
                showDot: statusDotIndex == i && i != selectedIndex,
                dotColor: statusDotColor ?? AppColors.primaryOf(context),
                pillHeight: pillHeight,
                pillRadius: pillRadius,
                inactiveWidth: inactiveWidth,
                activePadH: activePadH,
                iconSize: iconSize,
                labelSize: labelSize,
                onTap: () => onChanged(i),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _NavPillItem extends StatelessWidget {
  final GlassNavItem item;
  final bool selected;
  final bool showDot;
  final Color dotColor;
  final double pillHeight;
  final double pillRadius;
  final double inactiveWidth;
  final double activePadH;
  final double iconSize;
  final double labelSize;
  final VoidCallback onTap;

  const _NavPillItem({
    required this.item,
    required this.selected,
    required this.showDot,
    required this.dotColor,
    required this.pillHeight,
    required this.pillRadius,
    required this.inactiveWidth,
    required this.activePadH,
    required this.iconSize,
    required this.labelSize,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final child = Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(pillRadius),
        splashColor: const Color(0x18007AFF),
        highlightColor: const Color(0x0D007AFF),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          height: pillHeight,
          constraints: BoxConstraints(
            minWidth: selected ? inactiveWidth + 14 : inactiveWidth,
          ),
          padding: EdgeInsets.symmetric(
            horizontal: selected ? activePadH : 0,
          ),
          decoration: BoxDecoration(
            color: selected ? AppColors.navPillOf(context) : Colors.transparent,
            borderRadius: BorderRadius.circular(pillRadius),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: AppColors.isDark(context)
                          ? const Color(0x33000000)
                          : const Color(0x14000000),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Center(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: iconSize + 6,
                    height: iconSize + 6,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Icon(
                          selected ? item.selectedIcon : item.icon,
                          size: iconSize,
                          color: selected
                              ? AppColors.primaryOf(context)
                              : AppColors.textMutedOf(context),
                        ),
                        if (showDot)
                          Positioned(
                            right: 0,
                            top: 1,
                            child: Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: dotColor,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppColors.navTrackOf(context),
                                  width: 1,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (selected) ...[
                    const SizedBox(width: 7),
                    Text(
                      item.label,
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: labelSize,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                        color: AppColors.primaryOf(context),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return selected ? child : Tooltip(message: item.label, child: child);
  }
}

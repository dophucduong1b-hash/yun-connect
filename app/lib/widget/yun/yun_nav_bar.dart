import 'package:flutter/material.dart';
import 'package:localsend_app/widget/yun/yun_colors.dart';
import 'package:localsend_app/widget/yun/yun_header.dart';

class YunNavItem {
  final IconData icon;
  final IconData selectedIcon;
  final String label;

  const YunNavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });
}

/// Floating 3-tab bottom dock matching YunzyShare:
/// Selected tab expands into a white/navy pill with icon + primary label;
/// inactive tabs show icon only (+ optional status dot).
class YunNavBar extends StatelessWidget {
  final List<YunNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final int? statusDotIndex;
  final Color? statusDotColor;
  final YunFormFactor formFactor;

  const YunNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onChanged,
    this.statusDotIndex,
    this.statusDotColor,
    this.formFactor = YunFormFactor.mobile,
  });

  @override
  Widget build(BuildContext context) {
    final isMobile = formFactor == YunFormFactor.mobile;
    final isTablet = formFactor == YunFormFactor.tablet;

    final double inset = isMobile ? 6.0 : 8.0;
    final double barRadius = isMobile ? 38.0 : 44.0;
    final double pillHeight = isMobile ? 52.0 : (isTablet ? 58.0 : 54.0);
    final double pillRadius = isMobile ? 28.0 : (isTablet ? 32.0 : 30.0);
    final double inactiveWidth = isMobile ? 72.0 : (isTablet ? 98.0 : 90.0);
    final double activePadH = isMobile ? 22.0 : (isTablet ? 30.0 : 26.0);
    final double iconSize = isMobile ? 22.0 : (isTablet ? 26.0 : 24.0);
    final double labelSize = isMobile ? 14.5 : (isTablet ? 16.5 : 15.5);

    final isDark = YunColors.isDark(context);

    return RepaintBoundary(
      child: Container(
        padding: EdgeInsets.all(inset),
        decoration: BoxDecoration(
          color: YunColors.navTrackOf(context),
          borderRadius: BorderRadius.circular(barRadius),
          border: Border.all(color: YunColors.borderOf(context), width: 1.0),
          boxShadow: [
            BoxShadow(
              color: YunColors.shadowOf(context),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
            if (!isDark)
              const BoxShadow(
                color: YunColors.shadowAmbient,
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
                dotColor: statusDotColor ?? YunColors.success,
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
  final YunNavItem item;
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
        splashColor: const Color(0x1F1F6FEB),
        highlightColor: const Color(0x121F6FEB),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.fastOutSlowIn,
          height: pillHeight,
          constraints: BoxConstraints(
            minWidth: selected ? inactiveWidth + 16 : inactiveWidth,
          ),
          padding: EdgeInsets.symmetric(
            horizontal: selected ? activePadH : 0,
          ),
          decoration: BoxDecoration(
            color: selected ? YunColors.navPillOf(context) : Colors.transparent,
            borderRadius: BorderRadius.circular(pillRadius),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: YunColors.isDark(context) ? const Color(0x40000000) : const Color(0x24284682),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Center(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.fastOutSlowIn,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: iconSize + 8,
                    height: iconSize + 6,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Icon(
                          selected ? item.selectedIcon : item.icon,
                          size: iconSize,
                          color: selected ? YunColors.primaryOf(context) : YunColors.textMutedOf(context),
                        ),
                        if (showDot)
                          Positioned(
                            right: 1,
                            top: 1,
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: dotColor,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: YunColors.navTrackOf(context),
                                  width: 1.2,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (selected) ...[
                    const SizedBox(width: 8),
                    Text(
                      item.label,
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: labelSize,
                        fontWeight: FontWeight.w600,
                        color: YunColors.primaryOf(context),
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

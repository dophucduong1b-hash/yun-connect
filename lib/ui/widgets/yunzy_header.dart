import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../history/history_tab.dart';
import '../theme/app_theme.dart';

/// 3 nhóm kích thước thiết bị trong YunConnect.
enum YunzyFormFactor { mobile, tablet, desktop }

/// Xác định form factor dựa trên chiều rộng cửa sổ & hệ điều hành.
YunzyFormFactor resolveYunzyFormFactor(
  double maxWidth, {
  YunzyFormFactor? override,
}) {
  if (override != null) return override;
  if (maxWidth < 680) return YunzyFormFactor.mobile;
  final isDesktopOs = Platform.isMacOS || Platform.isWindows || Platform.isLinux;
  return isDesktopOs ? YunzyFormFactor.desktop : YunzyFormFactor.tablet;
}

class YunzyFormFactorScope extends InheritedWidget {
  final YunzyFormFactor? overrideFactor;

  const YunzyFormFactorScope({
    super.key,
    required this.overrideFactor,
    required super.child,
  });

  static YunzyFormFactor? of(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<YunzyFormFactorScope>()
        ?.overrideFactor;
  }

  @override
  bool updateShouldNotify(covariant YunzyFormFactorScope oldWidget) {
    return overrideFactor != oldWidget.overrideFactor;
  }
}

/// Thanh tiêu đề tối giản kiểu Apple:
/// Tiêu đề lớn tinh gọn bên trái · tùy chọn hàng pill ở giữa trên desktop · cụm hành động gọn nhẹ bên phải.
class YunzyHeader extends StatelessWidget {
  final String title;
  final YunzyFormFactor formFactor;
  final Widget? centerChild;
  final List<Widget> leadingActions;
  final bool showHttpsBadge;
  final bool showHistoryButton;

  const YunzyHeader({
    super.key,
    required this.title,
    required this.formFactor,
    this.centerChild,
    this.leadingActions = const [],
    this.showHttpsBadge = true,
    this.showHistoryButton = true,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isMobile = formFactor == YunzyFormFactor.mobile;
    final isTablet = formFactor == YunzyFormFactor.tablet;

    final double titleSize = isMobile ? 28 : (isTablet ? 34 : 32);
    final double hPad = isMobile ? 20 : 28;
    final double topPad = isMobile ? 12 : 18;
    final double pillHeight = isMobile ? 34 : 36;

    final titleWidget = Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: titleSize,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.8,
        color: AppColors.textOf(context),
      ),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, topPad, hPad, 4),
      child: Row(
        children: [
          if (centerChild != null) ...[
            titleWidget,
            const SizedBox(width: 14),
            Expanded(child: Center(child: centerChild)),
            const SizedBox(width: 14),
          ] else
            Expanded(child: titleWidget),
          for (final action in leadingActions) ...[
            action,
            const SizedBox(width: 8),
          ],
          if (showHttpsBadge) ...[
            _HttpsStatusPill(height: pillHeight, compact: isMobile),
            if (showHistoryButton) SizedBox(width: isMobile ? 8 : 10),
          ],
          if (showHistoryButton)
            _CircularHeaderButton(
              size: pillHeight,
              icon: Icons.history_rounded,
              tooltip: l10n.tabHistory,
              onPressed: () => showHistoryModal(context),
            ),
        ],
      ),
    );
  }
}

class _HttpsStatusPill extends StatelessWidget {
  final double height;
  final bool compact;

  const _HttpsStatusPill({required this.height, required this.compact});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceSoftOf(context),
        borderRadius: BorderRadius.circular(height / 2),
        border: Border.all(color: AppColors.borderOf(context), width: 0.6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.lock_outline_rounded,
            size: compact ? 13.5 : 15,
            color: AppColors.primaryOf(context),
          ),
          SizedBox(width: compact ? 4 : 5),
          Text(
            'TLS',
            style: TextStyle(
              fontSize: compact ? 11.5 : 12.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.3,
              color: AppColors.textMutedOf(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _CircularHeaderButton extends StatelessWidget {
  final double size;
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  const _CircularHeaderButton({
    required this.size,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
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
              child: Icon(
                icon,
                size: 18,
                color: AppColors.textOf(context),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Mở hộp thoại Lịch sử truyền khi người dùng bấm nút đồng hồ ở góc trên phải.
Future<void> showHistoryModal(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final size = MediaQuery.of(dialogContext).size;
      final maxW = (size.width - 32).clamp(280.0, 620.0);
      final maxH = (size.height - 64).clamp(320.0, 600.0);
      return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        backgroundColor: AppColors.surfaceOf(dialogContext),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: AppColors.borderOf(dialogContext), width: 0.8),
        ),
        child: SizedBox(
          width: maxW,
          height: maxH,
          child: const ClipRRect(
            borderRadius: BorderRadius.all(Radius.circular(24)),
            child: HistoryTab(embeddedModal: true),
          ),
        ),
      );
    },
  );
}

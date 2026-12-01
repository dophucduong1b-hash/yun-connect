import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/pages/receive_history_page.dart';
import 'package:localsend_app/provider/network/server/server_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_app/widget/yun/yun_colors.dart';
import 'package:localsend_app/widget/yun/yun_surface.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

/// Responsive device classes matching YunzyShare's layout architecture.
enum YunFormFactor { mobile, tablet, desktop }

YunFormFactor resolveYunFormFactor(
  double maxWidth, {
  YunFormFactor? override,
}) {
  if (override != null) return override;
  if (maxWidth < 680) return YunFormFactor.mobile;
  final isDesktopOs = !kIsWeb && (Platform.isMacOS || Platform.isWindows || Platform.isLinux);
  return isDesktopOs ? YunFormFactor.desktop : YunFormFactor.tablet;
}

class YunFormFactorScope extends InheritedWidget {
  final YunFormFactor? overrideFactor;

  const YunFormFactorScope({
    super.key,
    required this.overrideFactor,
    required super.child,
  });

  static YunFormFactor? of(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<YunFormFactorScope>()?.overrideFactor;
  }

  static YunFormFactor resolve(BuildContext context, double maxWidth) {
    return resolveYunFormFactor(maxWidth, override: of(context));
  }

  @override
  bool updateShouldNotify(covariant YunFormFactorScope oldWidget) {
    return overrideFactor != oldWidget.overrideFactor;
  }
}

/// Top header bar matching YunzyShare:
/// Large bold title on left, optional center widget on Desktop, HTTPS/HTTP status pill + History button on right.
class YunHeader extends StatelessWidget {
  final String title;
  final YunFormFactor formFactor;
  final Widget? centerChild;
  final List<Widget> leadingActions;
  final bool showStatusPill;
  final bool showHistoryButton;
  final VoidCallback? onTapHistory;

  const YunHeader({
    super.key,
    required this.title,
    required this.formFactor,
    this.centerChild,
    this.leadingActions = const [],
    this.showStatusPill = true,
    this.showHistoryButton = true,
    this.onTapHistory,
  });

  @override
  Widget build(BuildContext context) {
    final isMobile = formFactor == YunFormFactor.mobile;
    final isTablet = formFactor == YunFormFactor.tablet;

    final double titleSize = isMobile ? 32 : (isTablet ? 38 : 36);
    final double hPad = isMobile ? 18 : 28;
    final double topPad = isMobile ? 14 : 22;
    final double pillHeight = isMobile ? 40 : 44;

    final titleWidget = Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: titleSize,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.6,
        color: YunColors.textOf(context),
      ),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, topPad, hPad, 0),
      child: Row(
        children: [
          if (centerChild != null) ...[
            titleWidget,
            const SizedBox(width: 12),
            Expanded(child: Center(child: centerChild)),
            const SizedBox(width: 12),
          ] else
            Expanded(child: titleWidget),
          for (final action in leadingActions) ...[
            action,
            SizedBox(width: isMobile ? 6 : 8),
          ],
          if (showStatusPill) ...[
            _ProtocolStatusPill(height: pillHeight, compact: isMobile),
            SizedBox(width: isMobile ? 6 : 8),
          ],
          if (showHistoryButton)
            YunCircularHeaderButton(
              size: pillHeight,
              icon: Icons.history_rounded,
              tooltip: t.receiveHistoryPage.title,
              onPressed: onTapHistory ?? () => showReceiveHistoryModal(context),
            ),
        ],
      ),
    );
  }
}

class _ProtocolStatusPill extends StatelessWidget {
  final double height;
  final bool compact;

  const _ProtocolStatusPill({required this.height, required this.compact});

  @override
  Widget build(BuildContext context) {
    final ref = context.ref;
    final isHttps = ref.watch(settingsProvider.select((s) => s.https));
    final isRunning = ref.watch(serverProvider.select((s) => s != null));
    final Color tint = !isRunning
        ? YunColors.textMutedOf(context)
        : (isHttps ? YunColors.primaryOf(context) : YunColors.success);

    return Tooltip(
      message: isRunning
          ? (isHttps ? 'HTTPS (${t.general.online})' : 'HTTP (${t.general.online})')
          : t.general.offline,
      child: SizedBox(
        height: height,
        child: YunSurface(
          radius: height / 2,
          elevated: true,
          padding: EdgeInsets.symmetric(horizontal: compact ? 11 : 15),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isHttps ? Icons.shield_outlined : Icons.wifi_tethering_rounded,
                size: compact ? 15 : 17,
                color: tint,
              ),
              SizedBox(width: compact ? 5 : 6),
              Text(
                isHttps ? 'HTTPS' : 'HTTP',
                style: TextStyle(
                  fontSize: compact ? 12 : 13.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: tint,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class YunCircularHeaderButton extends StatelessWidget {
  final double size;
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color? iconColor;

  const YunCircularHeaderButton({
    super.key,
    required this.size,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: size,
        height: size,
        child: YunSurface(
          radius: size / 2,
          padding: EdgeInsets.zero,
          onTap: onPressed,
          child: Center(
            child: Icon(
              icon,
              size: size * 0.48,
              color: iconColor ?? YunColors.primaryOf(context),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens Receive History in a rounded-32 modal dialog on wider screens, or pushes full page on small mobile.
Future<void> showReceiveHistoryModal(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  if (size.width < 600) {
    return context.push(() => const ReceiveHistoryPage());
  }
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final dSize = MediaQuery.of(dialogContext).size;
      final maxW = (dSize.width - 32).clamp(280.0, 640.0);
      final maxH = (dSize.height - 64).clamp(320.0, 620.0);
      return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        backgroundColor: YunColors.surfaceOf(dialogContext),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(32),
          side: BorderSide(color: YunColors.borderOf(dialogContext), width: 1.2),
        ),
        child: SizedBox(
          width: maxW,
          height: maxH,
          child: const ClipRRect(
            borderRadius: BorderRadius.all(Radius.circular(32)),
            child: ReceiveHistoryPage(embeddedModal: true),
          ),
        ),
      );
    },
  );
}

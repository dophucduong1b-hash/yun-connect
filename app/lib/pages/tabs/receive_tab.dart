import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/pages/home_page.dart';
import 'package:localsend_app/pages/home_page_controller.dart';
import 'package:localsend_app/pages/web_share_page.dart';
import 'package:localsend_app/provider/animation_provider.dart';
import 'package:localsend_app/provider/device_info_provider.dart';
import 'package:localsend_app/provider/local_ip_provider.dart';
import 'package:localsend_app/provider/network/server/server_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_app/util/device_type_ext.dart';
import 'package:localsend_app/util/ip_helper.dart';
import 'package:localsend_app/widget/yun/yun_colors.dart';
import 'package:localsend_app/widget/yun/yun_header.dart';
import 'package:localsend_app/widget/yun/yun_radar_hub.dart';
import 'package:localsend_app/widget/yun/yun_surface.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

class ReceiveTab extends StatefulWidget {
  const ReceiveTab({super.key});

  @override
  State<ReceiveTab> createState() => _ReceiveTabState();
}

class _ReceiveTabState extends State<ReceiveTab> {
  bool _showAdvanced = false;

  Future<void> _editAliasDialog(String currentAlias) async {
    final controller = TextEditingController(text: currentAlias);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t.settingsTab.network.alias),
        content: TextField(
          controller: controller,
          autofocus: true,
          onSubmitted: (val) => Navigator.of(dialogContext).pop(val.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(t.general.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text.trim()),
            child: Text(t.general.confirm),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result != null && result.isNotEmpty && mounted) {
      await context.ref.notifier(settingsProvider).setAlias(result);
      if (context.ref.read(serverProvider) != null) {
        await context.ref.notifier(serverProvider).restartServerFromSettings();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ref = context.ref;
    final alias = context.watch(settingsProvider.select((s) => s.alias));
    final quickSave = context.watch(settingsProvider.select((s) => s.quickSave));
    final quickSaveFromFavorites = context.watch(settingsProvider.select((s) => s.quickSaveFromFavorites));
    final serverState = context.watch(serverProvider);
    final localIps = context.watch(localIpProvider.select((s) => s.localIps));
    final animations = context.watch(animationProvider);
    final activeTab = context.watch(homePageControllerProvider.select((state) => state.currentTab));
    final selfDeviceType = context.watch(deviceInfoProvider.select((d) => d.deviceType));

    final isOnline = serverState != null;
    final displayAlias = serverState?.alias ?? alias;
    final shortIds = localIps.map((ip) => '#${ip.visualId}').toSet().join(' ');
    final primaryIp = localIps.isNotEmpty ? localIps.first : null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final formFactor = YunFormFactorScope.resolve(context, constraints.maxWidth);
        final isMobile = formFactor == YunFormFactor.mobile;
        final isTablet = formFactor == YunFormFactor.tablet;
        final double headerBtnSize = isMobile ? 38 : 42;
        final double hubSize = isMobile ? 168 : (isTablet ? 210 : 196);

        return Column(
          children: [
            YunHeader(
              title: t.receiveTab.title,
              formFactor: formFactor,
              leadingActions: [
                YunCircularHeaderButton(
                  size: headerBtnSize,
                  icon: Icons.language_rounded,
                  tooltip: t.receiveTab.link,
                  onPressed: () async {
                    await context.push(() => const WebSharePage());
                  },
                ),
                YunCircularHeaderButton(
                  key: const ValueKey('info-btn'),
                  size: headerBtnSize,
                  icon: _showAdvanced ? Icons.info_rounded : Icons.info_outline_rounded,
                  tooltip: t.receiveTab.infoBox.ip,
                  onPressed: () => setState(() => _showAdvanced = !_showAdvanced),
                ),
              ],
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    isMobile ? 18 : 28,
                    12,
                    isMobile ? 18 : 28,
                    112,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: isMobile ? 460 : 540),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        YunRadarHub(
                          icon: selfDeviceType.icon,
                          active: isOnline,
                          pulse: isOnline && animations && activeTab == HomeTab.receive,
                          size: hubSize,
                          tooltip: isOnline ? t.general.online : t.general.offline,
                          onTap: () => setState(() => _showAdvanced = !_showAdvanced),
                        ),
                        const SizedBox(height: 10),
                        // Online indicator + editable alias
                        InkWell(
                          onTap: () => _editAliasDialog(displayAlias),
                          borderRadius: BorderRadius.circular(14),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 9,
                                  height: 9,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isOnline ? YunColors.success : YunColors.textMutedOf(context),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    displayAlias,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: isMobile ? 28 : 34,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.6,
                                      color: YunColors.textOf(context),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(
                                  Icons.edit_outlined,
                                  size: 16,
                                  color: YunColors.textMutedOf(context),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        // #visualId + primary IP pill (tap to copy)
                        YunSurface(
                          radius: 18,
                          elevated: false,
                          fill: YunColors.primaryTintOf(context),
                          borderColor: YunColors.borderOf(context),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                          onTap: primaryIp == null
                              ? null
                              : () async {
                                  final text = '$primaryIp:${serverState?.port ?? 53317}';
                                  await Clipboard.setData(ClipboardData(text: text));
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(t.general.copiedToClipboard)),
                                    );
                                  }
                                },
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isOnline ? Icons.tag_rounded : Icons.cloud_off_rounded,
                                size: 15,
                                color: isOnline ? YunColors.primaryOf(context) : YunColors.textMutedOf(context),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  !isOnline
                                      ? t.general.offline
                                      : (shortIds.isNotEmpty
                                          ? (primaryIp != null ? '$shortIds · $primaryIp' : shortIds)
                                          : (primaryIp ?? t.general.unknown)),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: isOnline ? YunColors.primaryOf(context) : YunColors.textMutedOf(context),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 22),
                        // Quick Save 3-option pill bar
                        YunSurface(
                          radius: 22,
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                t.general.quickSave,
                                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: YunColors.textMutedOf(context),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: YunColors.navTrackOf(context),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(
                                  children: [
                                    _QuickSaveSegment(
                                      label: t.receiveTab.quickSave.off,
                                      selected: !quickSave && !quickSaveFromFavorites,
                                      onTap: () async {
                                        await ref.notifier(settingsProvider).setQuickSave(false);
                                        await ref.notifier(settingsProvider).setQuickSaveFromFavorites(false);
                                      },
                                    ),
                                    _QuickSaveSegment(
                                      label: t.receiveTab.quickSave.favorites,
                                      selected: quickSaveFromFavorites,
                                      onTap: () async {
                                        await ref.notifier(settingsProvider).setQuickSave(false);
                                        await ref.notifier(settingsProvider).setQuickSaveFromFavorites(true);
                                      },
                                    ),
                                    _QuickSaveSegment(
                                      label: t.receiveTab.quickSave.on,
                                      selected: quickSave,
                                      onTap: () async {
                                        await ref.notifier(settingsProvider).setQuickSave(true);
                                        await ref.notifier(settingsProvider).setQuickSaveFromFavorites(false);
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        // Web Share card
                        YunSurface(
                          radius: 20,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                          onTap: () async {
                            await context.push(() => const WebSharePage());
                          },
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: YunColors.primarySoftOf(context),
                                ),
                                child: Icon(
                                  Icons.qr_code_2_rounded,
                                  size: 20,
                                  color: YunColors.primaryOf(context),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  t.receiveTab.link,
                                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: YunColors.textOf(context),
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.chevron_right_rounded,
                                color: YunColors.chevronOf(context),
                              ),
                            ],
                          ),
                        ),
                        // Expandable Network Info panel
                        AnimatedCrossFade(
                          crossFadeState: _showAdvanced ? CrossFadeState.showSecond : CrossFadeState.showFirst,
                          duration: const Duration(milliseconds: 200),
                          firstChild: const SizedBox.shrink(),
                          secondChild: Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: YunSurface(
                              radius: 20,
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _InfoRow(
                                    label: t.receiveTab.infoBox.alias,
                                    value: serverState?.alias ?? '-',
                                  ),
                                  Divider(height: 18, color: YunColors.dividerOf(context)),
                                  _InfoRow(
                                    label: t.receiveTab.infoBox.ip,
                                    value: localIps.isEmpty ? t.general.unknown : localIps.join('\n'),
                                  ),
                                  Divider(height: 18, color: YunColors.dividerOf(context)),
                                  _InfoRow(
                                    label: t.receiveTab.infoBox.port,
                                    value: serverState?.port.toString() ?? '-',
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _QuickSaveSegment extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _QuickSaveSegment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          decoration: BoxDecoration(
            color: selected ? YunColors.navPillOf(context) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: YunColors.isDark(context) ? const Color(0x36000000) : const Color(0x18284682),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? YunColors.primaryOf(context) : YunColors.textMutedOf(context),
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 84,
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: YunColors.textMutedOf(context),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: SelectableText(
            value,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: YunColors.textOf(context),
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

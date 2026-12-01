import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/persistence/receive_history_entry.dart';
import 'package:localsend_app/pages/home_page.dart';
import 'package:localsend_app/pages/home_page_controller.dart';
import 'package:localsend_app/pages/receive_page.dart';
import 'package:localsend_app/pages/web_share_page.dart';
import 'package:localsend_app/provider/animation_provider.dart';
import 'package:localsend_app/provider/local_ip_provider.dart';
import 'package:localsend_app/provider/network/server/server_provider.dart';
import 'package:localsend_app/provider/receive_history_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_app/util/file_type_ext.dart';
import 'package:localsend_app/util/ip_helper.dart';
import 'package:localsend_app/util/native/open_file.dart';
import 'package:localsend_app/widget/yun/yun_colors.dart';
import 'package:localsend_app/widget/yun/yun_header.dart';
import 'package:localsend_app/widget/yun/yun_radar_hub.dart';
import 'package:localsend_app/widget/yun/yun_surface.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:localsend_isolates/model/session_status.dart';
import 'package:localsend_isolates/util/file_size_helper.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

class ReceiveTab extends StatefulWidget {
  const ReceiveTab({super.key});

  @override
  State<ReceiveTab> createState() => _ReceiveTabState();
}

class _ReceiveTabState extends State<ReceiveTab> {
  bool _showDetails = false;
  bool _togglingServer = false;

  Future<void> _toggleServer(bool isOnline) async {
    if (_togglingServer) return;
    setState(() => _togglingServer = true);
    try {
      final server = context.ref.notifier(serverProvider);
      if (isOnline) {
        await server.stopServer();
      } else {
        await server.startServerFromSettings();
      }
    } finally {
      if (mounted) {
        setState(() => _togglingServer = false);
      }
    }
  }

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
      final ref = context.ref;
      await ref.notifier(settingsProvider).setAlias(result);
      if (ref.read(serverProvider) != null) {
        await ref.notifier(serverProvider).restartServerFromSettings();
      }
    }
  }

  Future<void> _showQuickSaveSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        return Consumer(
          builder: (context, ref) {
            final quickSave = ref.watch(settingsProvider.select((s) => s.quickSave));
            final quickSaveFromFavorites = ref.watch(settingsProvider.select((s) => s.quickSaveFromFavorites));
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: YunColors.dividerOf(context),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      t.general.quickSave,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: YunColors.textOf(context),
                      ),
                    ),
                    const SizedBox(height: 14),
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
            );
          },
        );
      },
    );
  }

  Future<void> _copyText(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t.general.copiedToClipboard)),
      );
    }
  }

  Future<void> _handleRecentTap(ReceiveHistoryEntry entry) async {
    if (entry.isMessage) {
      final vm = ViewProvider((ref) {
        return ReceivePageVm(
          status: SessionStatus.waiting,
          sender: Device(
            signalingId: null,
            ip: '0.0.0.0',
            version: '1.0.0',
            port: 8080,
            https: false,
            fingerprint: 'history',
            alias: entry.senderAlias,
            deviceModel: '',
            deviceType: DeviceType.web,
            download: true,
            channels: const [],
          ),
          showSenderInfo: false,
          files: const [],
          message: entry.fileName,
          onAccept: () {},
          onDecline: () {},
          onClose: () {},
        );
      });
      await context.push(() => ReceivePage(vm));
      return;
    }

    if (entry.path != null) {
      await openFile(
        context,
        entry.fileType,
        entry.path!,
        onDeleteTap: () => context.redux(receiveHistoryProvider).dispatchAsync(RemoveHistoryEntryAction(entry.id)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final alias = context.watch(settingsProvider.select((s) => s.alias));
    final quickSave = context.watch(settingsProvider.select((s) => s.quickSave));
    final quickSaveFromFavorites = context.watch(settingsProvider.select((s) => s.quickSaveFromFavorites));
    final serverState = context.watch(serverProvider);
    final localIps = context.watch(localIpProvider.select((s) => s.localIps));
    final animations = context.watch(animationProvider);
    final activeTab = context.watch(homePageControllerProvider.select((state) => state.currentTab));
    final recentReceived = context.watch(receiveHistoryProvider).take(4).toList(growable: false);

    final isOnline = serverState != null;
    final displayAlias = serverState?.alias ?? alias;
    final shortIds = localIps.map((ip) => '#${ip.visualId}').toSet().join(' ');
    final primaryIp = localIps.isNotEmpty ? localIps.first : null;
    final port = serverState?.port ?? context.watch(settingsProvider.select((s) => s.port));

    final String quickSaveLabel = quickSave
        ? '${t.general.quickSave}: ${t.receiveTab.quickSave.on}'
        : quickSaveFromFavorites
            ? '${t.general.quickSave}: ${t.receiveTab.quickSave.favorites}'
            : '${t.general.quickSave}: ${t.receiveTab.quickSave.off}';
    final bool quickSaveEnabled = quickSave || quickSaveFromFavorites;

    final String identityLine = !isOnline
        ? '$displayAlias · ${t.general.offline}'
        : [
            displayAlias,
            if (shortIds.isNotEmpty) shortIds,
            if (primaryIp != null) '$primaryIp:$port',
          ].join(' · ');

    return LayoutBuilder(
      builder: (context, constraints) {
        final formFactor = YunFormFactorScope.resolve(context, constraints.maxWidth);
        final isMobile = formFactor == YunFormFactor.mobile;
        final hPad = isMobile ? 16.0 : 32.0;
        final double hubSize = isMobile ? 148.0 : 176.0;

        return Column(
          children: [
            YunHeader(
              title: t.receiveTab.title,
              formFactor: formFactor,
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 112),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      children: [
                        YunRadarHub(
                          icon: Icons.download_rounded,
                          active: isOnline,
                          pulse: isOnline && animations && activeTab == HomeTab.receive,
                          loading: _togglingServer,
                          size: hubSize,
                          tooltip: isOnline ? t.general.online : t.general.offline,
                          onTap: _togglingServer ? null : () => _toggleServer(isOnline),
                        ),
                        const SizedBox(height: 14),
                        InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: _togglingServer ? null : () => _toggleServer(isOnline),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isOnline ? YunColors.success : YunColors.textMutedOf(context),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  isOnline ? t.general.online : t.general.offline,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: YunColors.textOf(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: primaryIp == null ? null : () => _copyText('$primaryIp:$port'),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            child: Text(
                              identityLine,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: YunColors.textMutedOf(context),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            YunSurface(
                              radius: 18,
                              elevated: false,
                              fill: YunColors.primaryTintOf(context),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                              onTap: _showQuickSaveSheet,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.bolt_rounded,
                                    size: 16,
                                    color: quickSaveEnabled ? YunColors.success : YunColors.textMutedOf(context),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    quickSaveLabel,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: YunColors.textOf(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            YunSurface(
                              radius: 18,
                              elevated: false,
                              fill: YunColors.primarySoftOf(context),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                              onTap: () async => context.push(() => const WebSharePage()),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.qr_code_2_rounded,
                                    size: 16,
                                    color: YunColors.primaryOf(context),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    t.receiveTab.link,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: YunColors.primaryOf(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            YunSurface(
                              key: const ValueKey('info-btn'),
                              radius: 18,
                              elevated: false,
                              fill: YunColors.primaryTintOf(context),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                              onTap: () => setState(() => _showDetails = !_showDetails),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _showDetails ? Icons.info_rounded : Icons.info_outline_rounded,
                                    size: 16,
                                    color: YunColors.primaryOf(context),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    t.receiveTab.infoBox.ip,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: YunColors.textOf(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        AnimatedCrossFade(
                          crossFadeState: _showDetails ? CrossFadeState.showSecond : CrossFadeState.showFirst,
                          duration: const Duration(milliseconds: 200),
                          firstChild: const SizedBox.shrink(),
                          secondChild: Padding(
                            padding: const EdgeInsets.only(top: 14),
                            child: YunSurface(
                              radius: 24,
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _InfoRow(
                                          label: t.receiveTab.infoBox.alias,
                                          value: displayAlias,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: t.settingsTab.network.alias,
                                        icon: Icon(
                                          Icons.edit_outlined,
                                          size: 18,
                                          color: YunColors.primaryOf(context),
                                        ),
                                        onPressed: () => _editAliasDialog(displayAlias),
                                      ),
                                    ],
                                  ),
                                  Divider(height: 16, color: YunColors.dividerOf(context)),
                                  _InfoRow(
                                    label: t.receiveTab.infoBox.ip,
                                    value: localIps.isEmpty ? t.general.unknown : localIps.join('\n'),
                                  ),
                                  Divider(height: 16, color: YunColors.dividerOf(context)),
                                  _InfoRow(
                                    label: t.receiveTab.infoBox.port,
                                    value: '$port${shortIds.isNotEmpty ? ' · $shortIds' : ''}',
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      OutlinedButton.icon(
                                        onPressed: _togglingServer
                                            ? null
                                            : () => context.ref.notifier(serverProvider).restartServerFromSettings(),
                                        icon: const Icon(Icons.refresh_rounded, size: 17),
                                        label: Text(t.general.restart),
                                      ),
                                      const SizedBox(width: 8),
                                      FilledButton.icon(
                                        onPressed: _togglingServer ? null : () => _toggleServer(isOnline),
                                        icon: Icon(
                                          isOnline ? Icons.stop_rounded : Icons.play_arrow_rounded,
                                          size: 18,
                                        ),
                                        label: Text(isOnline ? t.general.stop : t.general.start),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (recentReceived.isNotEmpty) ...[
                          const SizedBox(height: 20),
                          YunSurface(
                            radius: 28,
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              children: [
                                for (var i = 0; i < recentReceived.length; i++) ...[
                                  if (i > 0) const SizedBox(height: 10),
                                  _RecentEntryRow(
                                    entry: recentReceived[i],
                                    onTap: () => _handleRecentTap(recentReceived[i]),
                                    onQuickCopy: recentReceived[i].isMessage
                                        ? () => _copyText(recentReceived[i].fileName)
                                        : null,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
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

class _RecentEntryRow extends StatelessWidget {
  final ReceiveHistoryEntry entry;
  final VoidCallback onTap;
  final VoidCallback? onQuickCopy;

  const _RecentEntryRow({
    required this.entry,
    required this.onTap,
    this.onQuickCopy,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = YunColors.textOf(context);
    final mutedColor = YunColors.textMutedOf(context);
    final primaryColor = YunColors.primaryOf(context);
    final primarySoftColor = YunColors.primarySoftOf(context);

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: primarySoftColor,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                entry.isMessage ? Icons.notes_rounded : entry.fileType.icon,
                color: YunColors.iconBlueOf(context),
                size: 21,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${entry.fileSize.asReadableFileSize} · ${entry.senderAlias} · ${entry.timestampString(context)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: mutedColor,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            if (onQuickCopy != null)
              Tooltip(
                message: t.general.copy,
                child: InkWell(
                  borderRadius: BorderRadius.circular(11),
                  onTap: onQuickCopy,
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: primarySoftColor,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      Icons.content_copy_rounded,
                      size: 17,
                      color: primaryColor,
                    ),
                  ),
                ),
              )
            else
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: primarySoftColor,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  Icons.open_in_new_rounded,
                  size: 17,
                  color: primaryColor,
                ),
              ),
          ],
        ),
      ),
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

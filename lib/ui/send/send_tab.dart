import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errors.dart';
import '../../core/path_sanitizer.dart';
import '../../l10n/app_localizations.dart';
import '../../models/device_info.dart';
import '../../models/transfer/transfer_models.dart';
import '../../providers/app_providers.dart';
import '../../providers/transfer_providers.dart';
import '../../services/storage/android_file_bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_container.dart';
import '../widgets/glass_icon_button.dart';
import '../widgets/radar_device_orbit.dart';
import '../widgets/transfer_sheets.dart';
import '../widgets/yunzy_header.dart';

/// Tab Gửi tối giản chuẩn Apple (Desktop: 4 pill giữa header; Tablet: radar + hàng đợi; Mobile: radar + 4 ô gọn).
class SendTab extends ConsumerWidget {
  const SendTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final discovery = ref.watch(discoveryProvider);
    final queue = ref.watch(sendQueueProvider);
    final transferState = ref.watch(transferControllerProvider);
    final devices = discovery.sortedDevices;
    final activeProgress = transferState.activeProgress;

    return LayoutBuilder(
      builder: (context, constraints) {
        final formFactor = resolveYunzyFormFactor(
          constraints.maxWidth,
          override: YunzyFormFactorScope.of(context),
        );
        final isDesktop = formFactor == YunzyFormFactor.desktop;
        final isTablet = formFactor == YunzyFormFactor.tablet;
        final isMobile = formFactor == YunzyFormFactor.mobile;

        final horizontalPills = <Widget>[
          _SourcePill(
            icon: Icons.insert_drive_file_outlined,
            label: l10n.pickFiles,
            busy: queue.isPicking,
            height: 38,
            onTap: () => _pickFiles(context, ref),
          ),
          _SourcePill(
            icon: Icons.folder_outlined,
            label: l10n.pickFolder,
            busy: queue.isPicking,
            height: 38,
            onTap: () => _pickFolder(context, ref),
          ),
          _SourcePill(
            icon: Icons.text_fields_rounded,
            label: l10n.pickText,
            busy: queue.isPicking,
            height: 38,
            onTap: () => _composeText(context, ref),
          ),
          _SourcePill(
            icon: Icons.content_paste_rounded,
            label: l10n.pickClipboard,
            busy: queue.isPicking,
            height: 38,
            onTap: () => _addFromClipboard(context, ref),
          ),
        ];

        final leadingActions = <Widget>[
          GlassIconButton(
            icon: Icons.add_link_rounded,
            tooltip: l10n.enterIp,
            size: isMobile ? 34 : 36,
            onPressed: () => _showEnterIpDialog(context, ref),
          ),
          GlassIconButton(
            icon: Icons.refresh_rounded,
            tooltip: l10n.refresh,
            size: isMobile ? 34 : 36,
            onPressed: () => ref.read(discoveryProvider.notifier).refresh(),
          ),
        ];

        final radarWidget = RadarDeviceOrbit(
          devices: devices,
          selfDeviceType: currentDeviceType(),
          isScanning: discovery.isScanning,
          queue: queue,
          activeSendProgress:
              activeProgress?.direction == TransferDirection.send
                  ? activeProgress
                  : null,
          onRefresh: () => ref.read(discoveryProvider.notifier).refresh(),
          onTapDevice: (dev) => _onTapDevice(context, ref, dev),
          onTapQueue: () => _showQueueSheet(context, ref),
          onClearQueue: () => ref.read(sendQueueProvider.notifier).clear(),
          onEnterIp: () => _showEnterIpDialog(context, ref),
        );

        return Column(
          children: [
            YunzyHeader(
              title: l10n.tabSend,
              formFactor: formFactor,
              leadingActions: leadingActions,
              showHttpsBadge: false,
              showHistoryButton: false,
              centerChild: isDesktop
                  ? SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: _withSpacing(horizontalPills, 8),
                      ),
                    )
                  : null,
            ),
            Expanded(
              child: isTablet
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(32, 12, 32, 102),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                Expanded(child: radarWidget),
                                const SizedBox(height: 12),
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: _withSpacing(horizontalPills, 8),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 24),
                          SizedBox(
                            width: 300,
                            child: _TabletSendingPanel(
                              queue: queue,
                              activeProgress:
                                  activeProgress?.direction ==
                                          TransferDirection.send
                                      ? activeProgress
                                      : null,
                              onClearQueue: () => ref
                                  .read(sendQueueProvider.notifier)
                                  .clear(),
                              onRemoveItem: (id) => ref
                                  .read(sendQueueProvider.notifier)
                                  .removeItem(id),
                              onCancelTransfer: () => ref
                                  .read(transferControllerProvider.notifier)
                                  .cancelActive(),
                            ),
                          ),
                        ],
                      ),
                    )
                  : isMobile
                      ? Column(
                          children: [
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                child: radarWidget,
                              ),
                            ),
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                18,
                                4,
                                18,
                                MediaQuery.paddingOf(context).bottom + 94,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: _MobileActionCard(
                                      icon: Icons.insert_drive_file_outlined,
                                      label: l10n.pickFiles,
                                      busy: queue.isPicking,
                                      onTap: () => _pickFiles(context, ref),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _MobileActionCard(
                                      icon: Icons.folder_outlined,
                                      label: l10n.pickFolder,
                                      busy: queue.isPicking,
                                      onTap: () => _pickFolder(context, ref),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _MobileActionCard(
                                      icon: Icons.text_fields_rounded,
                                      label: l10n.pickText,
                                      busy: queue.isPicking,
                                      onTap: () => _composeText(context, ref),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _MobileActionCard(
                                      icon: Icons.content_paste_rounded,
                                      label: l10n.pickClipboard,
                                      busy: queue.isPicking,
                                      onTap: () =>
                                          _addFromClipboard(context, ref),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        )
                      : Padding(
                          padding: const EdgeInsets.fromLTRB(32, 8, 32, 102),
                          child: Center(child: radarWidget),
                        ),
            ),
          ],
        );
      },
    );
  }

  List<Widget> _withSpacing(List<Widget> children, double gap) {
    if (children.isEmpty) return const [];
    final out = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) out.add(SizedBox(width: gap));
      out.add(children[i]);
    }
    return out;
  }

  Future<void> _pickFiles(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(sendQueueProvider.notifier).pickFiles();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e')),
        );
      }
    }
  }

  Future<void> _pickFolder(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    try {
      final picked = await ref.read(sendQueueProvider.notifier).pickFolder();
      if (picked.isEmpty && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.folderEmpty)),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e')),
        );
      }
    }
  }

  Future<void> _composeText(
    BuildContext context,
    WidgetRef ref, {
    DeviceInfo? directTarget,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final devices = ref
        .read(discoveryProvider)
        .sortedDevices
        .map((e) => e.info)
        .toList(growable: false);

    final result = await showSendTextDialog(
      context,
      availableDevices: directTarget == null ? devices : const [],
      directTarget: directTarget,
    );
    if (result == null || result.text.isEmpty || !context.mounted) return;

    if (result.sendDirectlyTo != null) {
      final item = SendQueueNotifier.buildTextItem(result.text);
      await ref.read(transferControllerProvider.notifier).sendTo(
            target: result.sendDirectlyTo!,
            items: [item],
            clearQueueOnSuccess: false,
          );
    } else {
      ref.read(sendQueueProvider.notifier).addText(result.text);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.addedToQueue)),
      );
    }
  }

  Future<void> _addFromClipboard(
    BuildContext context,
    WidgetRef ref, {
    DeviceInfo? directTarget,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final devices = ref
        .read(discoveryProvider)
        .sortedDevices
        .map((e) => e.info)
        .toList(growable: false);

    final result = await showClipboardPickerDialog(
      context,
      availableDevices: directTarget == null ? devices : const [],
      directTarget: directTarget,
    );
    if (result == null || result.items.isEmpty || !context.mounted) return;

    if (result.sendDirectlyTo != null) {
      await ref.read(transferControllerProvider.notifier).sendTo(
            target: result.sendDirectlyTo!,
            items: result.items,
            clearQueueOnSuccess: false,
          );
    } else {
      ref.read(sendQueueProvider.notifier).addItems(result.items);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.addedToQueue)),
      );
    }
  }

  Future<void> _onTapDevice(
    BuildContext context,
    WidgetRef ref,
    DeviceInfo target,
  ) async {
    final queue = ref.read(sendQueueProvider);
    if (queue.isNotEmpty) {
      await ref.read(transferControllerProvider.notifier).sendTo(
            target: target,
            items: List<PendingSendItem>.from(queue.items),
          );
      return;
    }

    final choice = await showQuickPickSourceSheet(context, target);
    if (choice == null || !context.mounted) return;

    if (choice == 'files') {
      final chosen = await ref.read(sendQueueProvider.notifier).pickFiles();
      if (chosen.isNotEmpty && context.mounted) {
        await ref.read(transferControllerProvider.notifier).sendTo(
              target: target,
              items: List<PendingSendItem>.from(
                ref.read(sendQueueProvider).items,
              ),
            );
      }
    } else if (choice == 'folder') {
      final chosen = await ref.read(sendQueueProvider.notifier).pickFolder();
      if (chosen.isEmpty && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context)!.folderEmpty)),
        );
      } else if (chosen.isNotEmpty && context.mounted) {
        await ref.read(transferControllerProvider.notifier).sendTo(
              target: target,
              items: List<PendingSendItem>.from(
                ref.read(sendQueueProvider).items,
              ),
            );
      }
    } else if (choice == 'text') {
      await _composeText(context, ref, directTarget: target);
    } else if (choice == 'clipboard') {
      await _addFromClipboard(context, ref, directTarget: target);
    }
  }

  Future<void> _showQueueSheet(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return Consumer(
          builder: (context, ref, _) {
            final queue = ref.watch(sendQueueProvider);
            if (queue.isEmpty) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (dialogContext.mounted) Navigator.of(dialogContext).pop();
              });
            }
            return AlertDialog(
              title: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${l10n.itemsCount(queue.items.length)} · ${PathSanitizer.formatBytes(queue.totalBytes)}',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      ref.read(sendQueueProvider.notifier).clear();
                      Navigator.of(dialogContext).pop();
                    },
                    child: Text(l10n.clear),
                  ),
                ],
              ),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420, maxHeight: 280),
                child: SizedBox(
                  width: double.maxFinite,
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: queue.items.length,
                    separatorBuilder: (_, _) => Divider(
                      height: 1,
                      color: AppColors.dividerOf(context),
                    ),
                    itemBuilder: (context, idx) {
                      final item = queue.items[idx];
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          item.isText
                              ? Icons.notes_rounded
                              : Icons.insert_drive_file_outlined,
                          color: AppColors.primaryOf(context),
                          size: 20,
                        ),
                        title: Text(
                          item.isText
                              ? (item.metadata.preview ?? item.metadata.fileName)
                              : item.metadata.relativePath,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          PathSanitizer.formatBytes(item.metadata.size),
                          style: Theme.of(context)
                              .textTheme
                              .labelSmall
                              ?.copyWith(color: AppColors.textMutedOf(context)),
                        ),
                        trailing: IconButton(
                          icon: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: AppColors.textMutedOf(context),
                          ),
                          onPressed: () => ref
                              .read(sendQueueProvider.notifier)
                              .removeItem(item.metadata.id),
                        ),
                      );
                    },
                  ),
                ),
              ),
              actions: [
                if (Platform.isMacOS &&
                    queue.items.any((e) => e.localPath != null))
                  TextButton.icon(
                    onPressed: () {
                      final paths = queue.items
                          .map((e) => e.localPath)
                          .whereType<String>()
                          .toList(growable: false);
                      Navigator.of(dialogContext).pop();
                      AndroidFileBridge.shareViaAirDrop(paths);
                    },
                    icon: const Icon(Icons.rss_feed_rounded, size: 18),
                    label: Text(l10n.shareAirDrop),
                  ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(l10n.close),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _showEnterIpDialog(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final info = await showDialog<DeviceInfo>(
      context: context,
      builder: (_) => const _EnterIpDialog(),
    );
    if (info != null) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.deviceAdded(info.alias))),
      );
    }
  }
}

class _TabletSendingPanel extends StatelessWidget {
  final SendQueueState queue;
  final TransferProgress? activeProgress;
  final VoidCallback onClearQueue;
  final ValueChanged<String> onRemoveItem;
  final VoidCallback onCancelTransfer;

  const _TabletSendingPanel({
    required this.queue,
    required this.activeProgress,
    required this.onClearQueue,
    required this.onRemoveItem,
    required this.onCancelTransfer,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final textColor = AppColors.textOf(context);
    final mutedColor = AppColors.textMutedOf(context);
    final primaryColor = AppColors.primaryOf(context);
    final iconBlueColor = AppColors.iconBlueOf(context);
    final primarySoftColor = AppColors.primarySoftOf(context);
    final inProgress = activeProgress != null && !activeProgress!.isFinished;
    final percent = ((activeProgress?.fraction ?? 0) * 100).round();

    return GlassContainer(
      radius: 24,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.sendingPanel,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    color: textColor,
                  ),
                ),
              ),
              if (inProgress)
                TextButton(
                  onPressed: onCancelTransfer,
                  child: Text(
                    l10n.cancel,
                    style: const TextStyle(color: AppColors.danger),
                  ),
                )
              else if (queue.isNotEmpty)
                TextButton(
                  onPressed: onClearQueue,
                  child: Text(l10n.clear),
                ),
            ],
          ),
          if (inProgress && activeProgress != null) ...[
            const SizedBox(height: 10),
            GlassContainer(
              radius: 16,
              fill: AppColors.primaryTintOf(context),
              borderColor: AppColors.dividerOf(context),
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.arrow_upward_rounded,
                        size: 15,
                        color: primaryColor,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          activeProgress!.peer.alias,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: textColor,
                          ),
                        ),
                      ),
                      Text(
                        '$percent%',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.progressTextOf(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: activeProgress!.fraction,
                      minHeight: 4,
                      backgroundColor: primarySoftColor,
                      color: primaryColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          Expanded(
            child: queue.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: primarySoftColor,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.upload_file_rounded,
                            size: 20,
                            color: iconBlueColor,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          l10n.dropFilesHint,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: mutedColor,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    itemCount: queue.items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final item = queue.items[index];
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceSoftOf(context),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppColors.dividerOf(context),
                            width: 0.6,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: primarySoftColor,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                item.isText
                                    ? Icons.notes_rounded
                                    : Icons.insert_drive_file_outlined,
                                size: 17,
                                color: iconBlueColor,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.isText
                                        ? (item.metadata.preview ??
                                            item.metadata.fileName)
                                        : item.metadata.fileName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: textColor,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${PathSanitizer.formatBytes(item.metadata.size)} · ${l10n.waitingStatus}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: mutedColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (!inProgress)
                              IconButton(
                                icon: Icon(
                                  Icons.close_rounded,
                                  size: 16,
                                  color: mutedColor,
                                ),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints.tightFor(
                                  width: 26,
                                  height: 26,
                                ),
                                onPressed: () =>
                                    onRemoveItem(item.metadata.id),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _SourcePill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool busy;
  final double height;
  final VoidCallback onTap;

  const _SourcePill({
    required this.icon,
    required this.label,
    required this.busy,
    this.height = 38,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.textOf(context);
    return SizedBox(
      height: height,
      child: GlassContainer(
        radius: height / 2,
        fill: AppColors.surfaceSoftOf(context),
        borderWidth: 0.6,
        padding: const EdgeInsets.symmetric(horizontal: 13),
        onTap: busy ? null : onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: AppColors.iconBlueOf(context)),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MobileActionCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool busy;
  final VoidCallback onTap;

  const _MobileActionCard({
    required this.icon,
    required this.label,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.textOf(context);
    return SizedBox(
      height: 66,
      child: GlassContainer(
        radius: 16,
        fill: AppColors.surfaceSoftOf(context),
        borderWidth: 0.6,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        onTap: busy ? null : onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: AppColors.iconBlueOf(context)),
            const SizedBox(height: 5),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EnterIpDialog extends ConsumerStatefulWidget {
  const _EnterIpDialog();

  @override
  ConsumerState<_EnterIpDialog> createState() => _EnterIpDialogState();
}

class _EnterIpDialogState extends ConsumerState<_EnterIpDialog> {
  late final TextEditingController _controller;
  String? _errorText;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _errorText = null;
      _loading = true;
    });
    try {
      final info = await ref
          .read(discoveryProvider.notifier)
          .addManual(_controller.text);
      if (mounted) {
        Navigator.of(context).pop(info);
      }
    } on FormatException {
      if (mounted) {
        setState(() {
          _errorText = l10n.invalidIp;
          _loading = false;
        });
      }
    } on FingerprintMismatchException {
      if (mounted) {
        setState(() {
          _errorText = l10n.fingerprintMismatch;
          _loading = false;
        });
      }
    } on DeviceUnreachableException {
      if (mounted) {
        setState(() {
          _errorText = l10n.deviceUnreachable;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorText = l10n.deviceUnreachable;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.enterIpTitle),
      content: TextField(
        controller: _controller,
        autofocus: true,
        enabled: !_loading,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          labelText: l10n.enterIpLabel,
          hintText: '192.168.1.10',
          errorText: _errorText,
        ),
        onChanged: (_) {
          if (_errorText != null) setState(() => _errorText = null);
        },
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _loading ? null : _submit,
          child: Text(_loading ? l10n.connecting : l10n.connect),
        ),
      ],
    );
  }
}

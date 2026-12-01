import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/path_sanitizer.dart';
import '../../l10n/app_localizations.dart';
import '../../models/device_type.dart';
import '../../models/transfer/transfer_history.dart';
import '../../models/transfer/transfer_models.dart';
import '../../providers/app_providers.dart';
import '../../providers/transfer_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_container.dart';
import '../widgets/glass_radar_hub.dart';
import '../widgets/transfer_sheets.dart';
import '../widgets/yunzy_header.dart';

/// Tab Nhận tối giản kiểu Apple AirDrop:
/// - Tiêu đề lớn + badge TLS & Lịch sử tinh gọn
/// - Hub radar đồng tâm nhẹ nhàng, trạng thái nhận & địa chỉ LAN một chạm
/// - Yêu cầu đến & tệp vừa nhận chỉ xuất hiện khi có dữ liệu.
class ReceiveTab extends ConsumerWidget {
  const ReceiveTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final textColor = AppColors.textOf(context);
    final identity = ref.watch(identityProvider).valueOrNull;
    final settings = ref.watch(settingsProvider).valueOrNull;
    if (identity == null || settings == null) {
      return const SizedBox.shrink();
    }
    final serverState = ref.watch(serverProvider);
    final localIpsAsync = ref.watch(localIpsProvider);
    final transferState = ref.watch(transferControllerProvider);
    final historyAsync = ref.watch(historyProvider);

    final isRunning = serverState.status == ServerStatus.running;
    final isStarting = serverState.status == ServerStatus.starting;
    final isError = serverState.status == ServerStatus.error;
    final isOn = isRunning || isStarting;

    final statusColor = isRunning
        ? AppColors.success
        : isError
            ? AppColors.danger
            : AppColors.textMutedOf(context);
    final statusText = isRunning
        ? l10n.readyToReceive
        : isStarting
            ? l10n.connecting
            : isError
                ? l10n.statusError
                : l10n.statusOff;

    final incoming = transferState.incomingRequest;
    final activeProgress = transferState.activeProgress;
    final activeReceive = activeProgress != null &&
            activeProgress.direction == TransferDirection.receive &&
            !activeProgress.isFinished
        ? activeProgress
        : null;

    final allHistory =
        historyAsync.valueOrNull ?? const <TransferHistoryEntry>[];
    final recentReceived = allHistory
        .where((e) => e.direction == TransferDirection.receive)
        .take(3)
        .toList(growable: false);

    void toggleServer() {
      if (isStarting) return;
      ref.read(serverProvider.notifier).toggle(!isOn);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final formFactor = resolveYunzyFormFactor(
          constraints.maxWidth,
          override: YunzyFormFactorScope.of(context),
        );
        final isMobile = formFactor == YunzyFormFactor.mobile;
        final isDesktop = formFactor == YunzyFormFactor.desktop;
        final hPad = isMobile ? 20.0 : 32.0;
        final radarSize = isMobile ? 164.0 : 188.0;

        return Column(
          children: [
            YunzyHeader(
              title: l10n.tabReceive,
              formFactor: formFactor,
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 110),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Column(
                      children: [
                        SizedBox(height: isMobile ? 18 : 28),
                        GlassRadarHub(
                          icon: Icons.arrow_downward_rounded,
                          active: isOn,
                          pulse: isRunning,
                          loading: isStarting,
                          size: radarSize,
                          tooltip: statusText,
                          onTap: isStarting ? null : toggleServer,
                        ),
                        const SizedBox(height: 18),
                        InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: isStarting ? null : toggleServer,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 5,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: statusColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  statusText,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: -0.2,
                                    color: textColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        localIpsAsync.when(
                          data: (ips) {
                            final endpoint = ips.isEmpty
                                ? l10n.noNetwork
                                : '${ips.first}:${serverState.port}';
                            return InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () {
                                if (ips.isNotEmpty) {
                                  _copyText(
                                    context,
                                    l10n,
                                    '${ips.first}:${serverState.port}',
                                  );
                                }
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 4,
                                ),
                                child: Text(
                                  '${settings.alias} · $endpoint',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    color: AppColors.textMutedOf(context),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            );
                          },
                          loading: () => const SizedBox(height: 18),
                          error: (_, _) => Text(
                            l10n.noNetwork,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: AppColors.textMutedOf(context),
                            ),
                          ),
                        ),
                        if (serverState.quickShareActive ||
                            serverState.webDropPort != null) ...[
                          const SizedBox(height: 14),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (serverState.quickShareActive)
                                GlassContainer(
                                  radius: 999,
                                  fill: AppColors.surfaceSoftOf(context),
                                  borderWidth: 0.6,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.bolt_rounded,
                                        size: 14,
                                        color: AppColors.success,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        l10n.quickShareLabel,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.textOf(context),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              if (serverState.webDropPort != null)
                                GlassContainer(
                                  radius: 999,
                                  fill: AppColors.primarySoftOf(context),
                                  borderColor: Colors.transparent,
                                  borderWidth: 0,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 13,
                                    vertical: 6,
                                  ),
                                  onTap: () {
                                    final ips = localIpsAsync.valueOrNull ??
                                        const <String>[];
                                    final host =
                                        ips.isNotEmpty ? ips.first : '127.0.0.1';
                                    final wdPort = serverState.webDropPort!;
                                    showWebDropQrDialog(
                                      context,
                                      url: 'http://$host:$wdPort',
                                      alias: settings.alias,
                                    );
                                  },
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.qr_code_2_rounded,
                                        size: 15,
                                        color: AppColors.primaryOf(context),
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        l10n.webDropLabel,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.primaryOf(context),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ],
                        if (isError) ...[
                          const SizedBox(height: 14),
                          GlassContainer(
                            radius: 14,
                            fill: const Color(0x14FF3B30),
                            borderColor: const Color(0x40FF3B30),
                            borderWidth: 0.8,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            child: Text(
                              l10n.serverPortHint(serverState.port),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.danger,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                        if (incoming != null) ...[
                          const SizedBox(height: 24),
                          _InlineIncomingCard(
                            request: incoming,
                            isMobile: isMobile,
                            onAccept: () => ref
                                .read(transferControllerProvider.notifier)
                                .respondIncoming(true),
                            onDecline: () => ref
                                .read(transferControllerProvider.notifier)
                                .respondIncoming(false),
                          ),
                        ],
                        if (activeReceive != null || recentReceived.isNotEmpty) ...[
                          const SizedBox(height: 24),
                          GlassContainer(
                            radius: 20,
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              children: [
                                if (activeReceive != null) ...[
                                  _ActiveReceiveRow(
                                    progress: activeReceive,
                                    onCancel: () => ref
                                        .read(
                                          transferControllerProvider.notifier,
                                        )
                                        .cancelActive(),
                                  ),
                                  if (recentReceived.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 10,
                                      ),
                                      child: Divider(
                                        height: 1,
                                        thickness: 0.6,
                                        color: AppColors.dividerOf(context),
                                      ),
                                    ),
                                ],
                                for (var i = 0; i < recentReceived.length; i++) ...[
                                  if (i > 0)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 6,
                                      ),
                                      child: Divider(
                                        height: 1,
                                        thickness: 0.5,
                                        indent: 54,
                                        color: AppColors.dividerOf(context),
                                      ),
                                    ),
                                  _ReceivedEntryRow(
                                    entry: recentReceived[i],
                                    isDesktop: isDesktop,
                                    onTap: () => _handleReceivedTap(
                                      context,
                                      ref,
                                      recentReceived[i],
                                    ),
                                    onQuickCopy: recentReceived[i].isText
                                        ? () => _copyText(
                                              context,
                                              l10n,
                                              recentReceived[i].textContent!,
                                            )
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

  Future<void> _handleReceivedTap(
    BuildContext context,
    WidgetRef ref,
    TransferHistoryEntry entry,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    if (entry.isText) {
      final text = entry.textContent ?? '';
      await showDialog<void>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: Text(entry.peerAlias),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420, maxHeight: 280),
              child: SingleChildScrollView(
                child: SelectableText(text),
              ),
            ),
            actions: [
              TextButton.icon(
                onPressed: () {
                  _copyText(context, l10n, text);
                  Navigator.of(dialogContext).pop();
                },
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: Text(l10n.copy),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(l10n.close),
              ),
            ],
          );
        },
      );
      return;
    }
    final firstPath =
        entry.savedPaths.isNotEmpty ? entry.savedPaths.first : null;
    try {
      await ref.read(fileTransferStorageProvider).openSavedFolder(path: firstPath);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${l10n.savedToDownloads}: $e')),
        );
      }
    }
  }

  Future<void> _copyText(
    BuildContext context,
    AppLocalizations l10n,
    String text,
  ) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.copied)),
      );
    }
  }
}

class _InlineIncomingCard extends StatelessWidget {
  final IncomingTransferRequest request;
  final bool isMobile;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  const _InlineIncomingCard({
    required this.request,
    required this.isMobile,
    required this.onAccept,
    required this.onDecline,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final textColor = AppColors.textOf(context);
    final mutedColor = AppColors.textMutedOf(context);
    final primaryColor = AppColors.primaryOf(context);
    final baseSubtitle = request.isTextOnly
        ? '${request.sender.alias} · ${request.items.first.preview ?? l10n.pickText}'
        : '${l10n.itemsCount(request.items.length)} · ${PathSanitizer.formatBytes(request.totalBytes)}';
    final pinTag = request.pinCode != null && request.pinCode!.isNotEmpty
        ? ' · ${l10n.pinCodeLabel} ${request.pinCode}'
        : '';
    final sourceTag = request.source == IncomingTransferSource.quickshare
        ? '${l10n.quickShareLabel}$pinTag · '
        : request.source == IncomingTransferSource.webdrop
            ? '${l10n.webDropLabel} · '
            : '';
    final subtitle = '$sourceTag$baseSubtitle';

    final peerBadge = Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: AppColors.primarySoftOf(context),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        _peerIcon(request.sender.deviceType),
        color: AppColors.iconBlueOf(context),
        size: 20,
      ),
    );

    final declineBtn = SizedBox(
      height: 40,
      width: isMobile ? double.infinity : null,
      child: TextButton(
        onPressed: onDecline,
        style: TextButton.styleFrom(
          foregroundColor: AppColors.textMutedOf(context),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Text(
          l10n.decline,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    );

    final acceptBtn = SizedBox(
      height: 40,
      width: isMobile ? double.infinity : null,
      child: FilledButton(
        onPressed: onAccept,
        style: FilledButton.styleFrom(
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Text(
          l10n.accept,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    );

    return GlassContainer(
      radius: 20,
      elevated: true,
      padding: const EdgeInsets.all(16),
      child: isMobile
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    peerBadge,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            request.sender.alias,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: textColor,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: mutedColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: declineBtn),
                    const SizedBox(width: 8),
                    Expanded(child: acceptBtn),
                  ],
                ),
              ],
            )
          : Row(
              children: [
                peerBadge,
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        request.sender.alias,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: mutedColor,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                declineBtn,
                const SizedBox(width: 8),
                acceptBtn,
              ],
            ),
    );
  }

  IconData _peerIcon(DeviceType type) {
    switch (type) {
      case DeviceType.mobile:
        return Icons.smartphone_rounded;
      case DeviceType.desktop:
        return Icons.laptop_mac_rounded;
      case DeviceType.unknown:
        return Icons.devices_rounded;
    }
  }
}

class _ActiveReceiveRow extends StatelessWidget {
  final TransferProgress progress;
  final VoidCallback onCancel;

  const _ActiveReceiveRow({
    required this.progress,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final textColor = AppColors.textOf(context);
    final primaryColor = AppColors.primaryOf(context);
    final primarySoftColor = AppColors.primarySoftOf(context);
    final percent = (progress.fraction * 100).round();
    final currentName = progress.currentFileName;
    final title = (currentName != null && currentName.isNotEmpty)
        ? currentName
        : '${l10n.receiving} · ${progress.peer.alias}';

    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: primarySoftColor,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(
            Icons.downloading_rounded,
            color: AppColors.iconBlueOf(context),
            size: 20,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: textColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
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
              const SizedBox(height: 7),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: progress.fraction,
                  minHeight: 4,
                  backgroundColor: primarySoftColor,
                  color: primaryColor,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        IconButton(
          icon: const Icon(Icons.close_rounded, color: AppColors.danger, size: 20),
          onPressed: onCancel,
        ),
      ],
    );
  }
}

class _ReceivedEntryRow extends StatelessWidget {
  final TransferHistoryEntry entry;
  final bool isDesktop;
  final VoidCallback onTap;
  final VoidCallback? onQuickCopy;

  const _ReceivedEntryRow({
    required this.entry,
    required this.isDesktop,
    required this.onTap,
    this.onQuickCopy,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final textColor = AppColors.textOf(context);
    final mutedColor = AppColors.textMutedOf(context);
    final primaryColor = AppColors.primaryOf(context);
    final primarySoftColor = AppColors.primarySoftOf(context);
    final title = entry.isText
        ? entry.textContent!
        : (entry.fileNames.isNotEmpty
            ? entry.fileNames.first
            : l10n.itemsCount(entry.itemCount));
    final extraCount =
        entry.fileNames.length > 1 ? ' (+${entry.fileNames.length - 1})' : '';
    final timeStr =
        '${entry.timestamp.hour.toString().padLeft(2, '0')}:${entry.timestamp.minute.toString().padLeft(2, '0')}';

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: primarySoftColor,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(
                _fileIcon(entry),
                color: AppColors.iconBlueOf(context),
                size: 19,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$title$extraCount',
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
                    '${PathSanitizer.formatBytes(entry.totalBytes)} · ${entry.peerAlias} · $timeStr',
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
                message: l10n.copy,
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: onQuickCopy,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: primarySoftColor,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.content_copy_rounded,
                      size: 16,
                      color: primaryColor,
                    ),
                  ),
                ),
              )
            else if (isDesktop)
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: primarySoftColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.folder_open_rounded,
                  size: 16,
                  color: primaryColor,
                ),
              )
            else
              Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: AppColors.chevronOf(context),
              ),
          ],
        ),
      ),
    );
  }

  IconData _fileIcon(TransferHistoryEntry entry) {
    if (entry.isText) return Icons.notes_rounded;
    final name =
        entry.fileNames.isNotEmpty ? entry.fileNames.first.toLowerCase() : '';
    if (name.endsWith('.jpg') ||
        name.endsWith('.jpeg') ||
        name.endsWith('.png') ||
        name.endsWith('.webp') ||
        name.endsWith('.heic')) {
      return Icons.image_outlined;
    }
    if (name.endsWith('.pdf')) return Icons.picture_as_pdf_outlined;
    if (name.endsWith('.zip') ||
        name.endsWith('.rar') ||
        name.endsWith('.7z') ||
        name.endsWith('.tar')) {
      return Icons.folder_zip_outlined;
    }
    return Icons.insert_drive_file_outlined;
  }
}

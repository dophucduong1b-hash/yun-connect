import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

import '../../core/path_sanitizer.dart';
import '../../l10n/app_localizations.dart';
import '../../models/device_info.dart';
import '../../models/device_type.dart';
import '../../models/transfer/transfer_models.dart';
import '../../providers/app_providers.dart';
import '../../providers/clipboard_provider.dart';
import '../../providers/transfer_providers.dart';
import '../../services/storage/android_file_bridge.dart';
import '../theme/app_theme.dart';
import 'glass_container.dart';

/// Kết quả trả về từ hộp thoại nhập văn bản hoặc liên kết.
class SendTextResult {
  final String text;
  final DeviceInfo? sendDirectlyTo;

  const SendTextResult({
    required this.text,
    this.sendDirectlyTo,
  });
}

/// Kết quả trả về từ hộp thoại chọn tự do nhiều mục trong Clipboard.
class ClipboardPickerResult {
  final List<PendingSendItem> items;
  final DeviceInfo? sendDirectlyTo;

  const ClipboardPickerResult({
    required this.items,
    this.sendDirectlyTo,
  });
}

/// Lớp phủ kính trắng xác nhận yêu cầu nhận file/text đến (hiển thị trên mọi tab).
class IncomingTransferOverlay extends StatelessWidget {
  final IncomingTransferRequest request;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  const IncomingTransferOverlay({
    super.key,
    required this.request,
    required this.onAccept,
    required this.onDecline,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final firstTextPreview =
        request.isTextOnly ? (request.items.first.preview ?? '') : null;

    final primaryColor = AppColors.primaryOf(context);
    final primarySoftColor = AppColors.primarySoftOf(context);
    final primaryTintColor = AppColors.primaryTintOf(context);
    final textColor = AppColors.textOf(context);
    final mutedColor = AppColors.textMutedOf(context);
    final borderColor = AppColors.borderOf(context);

    return _ModalBackdrop(
      child: GlassContainer(
        radius: 30,
        blur: true,
        sigma: 16,
        fill: AppColors.surfaceStrongOf(context),
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: primarySoftColor,
                shape: BoxShape.circle,
                border: Border.all(color: borderColor, width: 1.2),
              ),
              child: Icon(
                _deviceIcon(request.sender.deviceType),
                size: 28,
                color: primaryColor,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              request.sender.alias,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: textColor,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                if (request.source != IncomingTransferSource.yunzy)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: primarySoftColor,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      request.source == IncomingTransferSource.quickshare
                          ? l10n.quickShareLabel
                          : l10n.webDropLabel,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: primaryColor,
                      ),
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: primaryTintColor,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    request.pinCode != null && request.pinCode!.isNotEmpty
                        ? '${l10n.pinCodeLabel}: ${request.pinCode}'
                        : request.sender.shortCode,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w700,
                      letterSpacing: 2,
                      color: primaryColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (firstTextPreview != null)
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 120),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: primaryTintColor,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: borderColor),
                ),
                child: SingleChildScrollView(
                  child: Text(
                    firstTextPreview,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: textColor,
                    ),
                  ),
                ),
              )
            else
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 150),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: primaryTintColor,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          l10n.selectedCount(request.items.length),
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: textColor,
                          ),
                        ),
                        Text(
                          PathSanitizer.formatBytes(request.totalBytes),
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontFamily: 'monospace',
                            color: mutedColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: request.items.length > 5
                            ? 5
                            : request.items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 4),
                        itemBuilder: (context, idx) {
                          final item = request.items[idx];
                          return Row(
                            children: [
                              Icon(
                                item.isText
                                    ? Icons.notes_rounded
                                    : Icons.insert_drive_file_outlined,
                                size: 15,
                                color: primaryColor,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  item.relativePath,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: textColor,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                PathSanitizer.formatBytes(item.size),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: mutedColor,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                    if (request.items.length > 5) ...[
                      const SizedBox(height: 4),
                      Text(
                        '+${request.items.length - 5}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: mutedColor,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: OutlinedButton(
                      onPressed: onDecline,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: textColor,
                        side: BorderSide(color: borderColor),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(23),
                        ),
                      ),
                      child: Text(l10n.decline),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: FilledButton(
                      onPressed: onAccept,
                      style: FilledButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: AppColors.isDark(context)
                            ? const Color(0xFF071326)
                            : Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(23),
                        ),
                      ),
                      child: Text(l10n.accept),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Lớp phủ kính trắng theo dõi tiến độ gửi/nhận và hiển thị kết quả hoàn tất.
class TransferProgressOverlay extends StatelessWidget {
  final TransferProgress progress;
  final VoidCallback onCancel;
  final VoidCallback onDismiss;
  final VoidCallback? onOpenFolder;

  const TransferProgressOverlay({
    super.key,
    required this.progress,
    required this.onCancel,
    required this.onDismiss,
    this.onOpenFolder,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    final isSend = progress.direction == TransferDirection.send;
    final percent = (progress.fraction * 100).round();

    final primaryColor = AppColors.primaryOf(context);
    final primarySoftColor = AppColors.primarySoftOf(context);
    final primaryTintColor = AppColors.primaryTintOf(context);
    final textColor = AppColors.textOf(context);
    final mutedColor = AppColors.textMutedOf(context);
    final borderColor = AppColors.borderOf(context);

    final IconData statusIcon;
    final Color statusColor;
    final String statusTitle;

    switch (progress.status) {
      case TransferStatus.waitingApproval:
        statusIcon = Icons.hourglass_top_rounded;
        statusColor = primaryColor;
        statusTitle = l10n.waitingApproval;
      case TransferStatus.transferring:
        statusIcon = isSend ? Icons.upload_rounded : Icons.download_rounded;
        statusColor = primaryColor;
        statusTitle = isSend ? l10n.sending : l10n.receiving;
      case TransferStatus.completed:
        statusIcon = Icons.check_rounded;
        statusColor = AppColors.success;
        statusTitle = l10n.transferCompleted;
      case TransferStatus.declined:
        statusIcon = Icons.close_rounded;
        statusColor = AppColors.danger;
        statusTitle = l10n.transferDeclined;
      case TransferStatus.cancelled:
        statusIcon = Icons.stop_rounded;
        statusColor = mutedColor;
        statusTitle = l10n.transferCancelled;
      case TransferStatus.failed:
        statusIcon = Icons.error_outline_rounded;
        statusColor = AppColors.danger;
        statusTitle = l10n.transferFailed;
    }

    final receivedTextJoined = progress.receivedTexts.join('\n\n');

    return _ModalBackdrop(
      child: GlassContainer(
        radius: 30,
        blur: true,
        sigma: 16,
        fill: AppColors.surfaceStrongOf(context),
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(statusIcon, size: 28, color: statusColor),
            ),
            const SizedBox(height: 14),
            Text(
              statusTitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: textColor,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${progress.peer.alias} · ${progress.peer.shortCode}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: mutedColor,
              ),
            ),
            const SizedBox(height: 18),
            if (progress.status == TransferStatus.waitingApproval)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: LinearProgressIndicator(
                  minHeight: 6,
                  borderRadius: const BorderRadius.all(Radius.circular(3)),
                  color: primaryColor,
                  backgroundColor: primarySoftColor,
                ),
              )
            else if (progress.status == TransferStatus.transferring) ...[
              LinearProgressIndicator(
                value: progress.fraction,
                minHeight: 7,
                borderRadius: const BorderRadius.all(Radius.circular(4)),
                color: primaryColor,
                backgroundColor: primarySoftColor,
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      progress.currentFileName ??
                          '${progress.completedFiles}/${progress.totalFiles}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: textColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$percent%',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w700,
                      color: primaryColor,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${PathSanitizer.formatBytes(progress.transferredBytes)} / ${PathSanitizer.formatBytes(progress.totalBytes)}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontFamily: 'monospace',
                      color: mutedColor,
                    ),
                  ),
                  if (progress.bytesPerSecond > 0)
                    Text(
                      '${PathSanitizer.formatBytes(progress.bytesPerSecond.round())}/s',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontFamily: 'monospace',
                        color: mutedColor,
                      ),
                    ),
                ],
              ),
            ],
            if (progress.status == TransferStatus.completed &&
                receivedTextJoined.isNotEmpty) ...[
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 160),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: primaryTintColor,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: borderColor),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    receivedTextJoined,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: textColor,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: receivedTextJoined),
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(l10n.copied)),
                      );
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: primaryColor,
                    side: BorderSide(color: borderColor),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(22),
                    ),
                  ),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: Text(l10n.copy),
                ),
              ),
            ],
            if (progress.status == TransferStatus.completed &&
                progress.savedPaths.isNotEmpty) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: primaryTintColor,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: borderColor),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.folder_outlined,
                      size: 18,
                      color: primaryColor,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        l10n.savedToDownloads,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: textColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (onOpenFolder != null) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: OutlinedButton.icon(
                    onPressed: onOpenFolder,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: primaryColor,
                      side: BorderSide(color: borderColor),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(21),
                      ),
                    ),
                    icon: const Icon(Icons.folder_open_rounded, size: 18),
                    label: Text(l10n.openFolder),
                  ),
                ),
              ],
            ],
            if (progress.status == TransferStatus.failed &&
                progress.errorMessage != null) ...[
              Text(
                progress.errorMessage!,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.danger,
                ),
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: progress.isFinished
                  ? FilledButton(
                      onPressed: onDismiss,
                      style: FilledButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: AppColors.isDark(context)
                            ? const Color(0xFF071326)
                            : Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(23),
                        ),
                      ),
                      child: Text(l10n.done),
                    )
                  : OutlinedButton(
                      onPressed: onCancel,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.danger,
                        side: BorderSide(color: borderColor),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(23),
                        ),
                      ),
                      child: Text(l10n.cancel),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Hộp thoại thông tin thiết bị & bảo mật (thay thế bottom sheet cho nút vân tay ở Home).
Future<void> showDeviceInfoDialog(
  BuildContext context, {
  required String alias,
  required String shortCode,
  required String fingerprint,
  required List<String> localIps,
  required int port,
  required VoidCallback onRenameTap,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final l10n = AppLocalizations.of(dialogContext)!;
      final theme = Theme.of(dialogContext);
      final messenger = ScaffoldMessenger.of(context);

      Future<void> copy(String value) async {
        await Clipboard.setData(ClipboardData(text: value));
        messenger.showSnackBar(SnackBar(content: Text(l10n.copied)));
      }

      return AlertDialog(
        title: Row(
          children: [
            Icon(
              Icons.fingerprint_rounded,
              color: AppColors.primaryOf(dialogContext),
              size: 24,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(l10n.deviceInfoTitle)),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _InfoTile(
                  label: l10n.aliasSetting,
                  value: alias,
                  trailingIcon: Icons.edit_rounded,
                  onTrailingTap: () {
                    Navigator.of(dialogContext).pop();
                    onRenameTap();
                  },
                ),
                const SizedBox(height: 10),
                _InfoTile(
                  label: l10n.shortCode,
                  value: shortCode,
                  monospace: true,
                  trailingIcon: Icons.copy_rounded,
                  onTrailingTap: () => copy(shortCode),
                ),
                const SizedBox(height: 10),
                _InfoTile(
                  label: l10n.ipAddressLabel,
                  value: localIps.isEmpty
                      ? l10n.noNetwork
                      : localIps.map((ip) => '$ip:$port').join('\n'),
                  monospace: localIps.isNotEmpty,
                  trailingIcon: localIps.isEmpty ? null : Icons.copy_rounded,
                  onTrailingTap: localIps.isEmpty
                      ? null
                      : () => copy('${localIps.first}:$port'),
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.fingerprintLabel,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: AppColors.textMutedOf(dialogContext),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.primaryTintOf(dialogContext),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.borderOf(dialogContext),
                    ),
                  ),
                  child: SelectableText(
                    fingerprint,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: AppColors.textOf(dialogContext),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          OutlinedButton.icon(
            onPressed: () => copy(fingerprint),
            icon: const Icon(Icons.copy_rounded, size: 16),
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
}

class _InfoTile extends StatelessWidget {
  final String label;
  final String value;
  final bool monospace;
  final IconData? trailingIcon;
  final VoidCallback? onTrailingTap;

  const _InfoTile({
    required this.label,
    required this.value,
    this.monospace = false,
    this.trailingIcon,
    this.onTrailingTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.primaryTintOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderOf(context)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.textMutedOf(context),
                  ),
                ),
                const SizedBox(height: 2),
                SelectableText(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontFamily: monospace ? 'monospace' : null,
                    color: AppColors.textOf(context),
                  ),
                ),
              ],
            ),
          ),
          if (trailingIcon != null && onTrailingTap != null)
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: Icon(
                trailingIcon,
                size: 18,
                color: AppColors.primaryOf(context),
              ),
              onPressed: onTrailingTap,
            ),
        ],
      ),
    );
  }
}

/// Hộp thoại gửi văn bản / liên kết (hỗ trợ dán nhanh và gửi trực tiếp tới thiết bị đang thấy trong LAN).
Future<SendTextResult?> showSendTextDialog(
  BuildContext context, {
  List<DeviceInfo> availableDevices = const [],
  DeviceInfo? directTarget,
}) {
  return showDialog<SendTextResult>(
    context: context,
    builder: (_) => _ComposeTextDialog(
      isLink: false,
      availableDevices: availableDevices,
      directTarget: directTarget,
    ),
  );
}

/// Hộp thoại gửi liên kết (URL) riêng biệt, tự chuẩn hóa `https://` và cho phép gửi ngay.
Future<SendTextResult?> showSendLinkDialog(
  BuildContext context, {
  List<DeviceInfo> availableDevices = const [],
  DeviceInfo? directTarget,
}) {
  return showDialog<SendTextResult>(
    context: context,
    builder: (_) => _ComposeTextDialog(
      isLink: true,
      availableDevices: availableDevices,
      directTarget: directTarget,
    ),
  );
}

class _ComposeTextDialog extends StatefulWidget {
  final bool isLink;
  final List<DeviceInfo> availableDevices;
  final DeviceInfo? directTarget;

  const _ComposeTextDialog({
    required this.isLink,
    required this.availableDevices,
    this.directTarget,
  });

  @override
  State<_ComposeTextDialog> createState() => _ComposeTextDialogState();
}

class _ComposeTextDialogState extends State<_ComposeTextDialog> {
  late final TextEditingController _controller;
  DeviceInfo? _selectedTarget;
  String? _errorText;
  bool _canSubmit = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    _controller.addListener(_onControllerChanged);
    _selectedTarget = widget.directTarget ??
        (widget.availableDevices.isNotEmpty
            ? widget.availableDevices.first
            : null);
  }

  void _onControllerChanged() {
    final nextCanSubmit = _controller.text.trim().isNotEmpty;
    if ((_errorText != null && nextCanSubmit) || nextCanSubmit != _canSubmit) {
      setState(() {
        if (nextCanSubmit) _errorText = null;
        _canSubmit = nextCanSubmit;
      });
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pasteFromClipboard() async {
    String? clip;
    try {
      final hasScope = _hasProviderScope(context);
      if (hasScope) {
        final storage =
            ProviderScope.containerOf(context, listen: false)
                .read(fileTransferStorageProvider);
        final nativeClip = await storage.readNativeClipboard();
        if (nativeClip.text.trim().isNotEmpty) {
          clip = nativeClip.text.trim();
        }
      }
    } catch (_) {}

    if (clip == null || clip.isEmpty) {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      clip = data?.text?.trim();
    }

    if (clip != null && clip.isNotEmpty && mounted) {
      final prev = _controller.text;
      final sel = _controller.selection;
      if (prev.isEmpty || !sel.isValid || sel.start == 0 && sel.end == prev.length) {
        _controller.text = clip;
        _controller.selection =
            TextSelection.collapsed(offset: _controller.text.length);
      } else {
        final next = prev.replaceRange(sel.start, sel.end, clip);
        _controller.value = TextEditingValue(
          text: next,
          selection: TextSelection.collapsed(offset: sel.start + clip.length),
        );
      }
      setState(() {
        _errorText = null;
        _canSubmit = _controller.text.trim().isNotEmpty;
      });
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.clipboardEmpty)),
      );
    }
  }

  String? _validatedValue(AppLocalizations l10n) {
    var raw = _controller.text.trim();
    if (raw.isEmpty) return null;
    if (!widget.isLink) return raw;

    // Nếu người dùng dán kèm mô tả có khoảng trắng, cho phép gửi nguyên văn bản thay vì chặn sai.
    if (RegExp(r'\s').hasMatch(raw)) {
      return raw;
    }

    if (!raw.contains('://')) {
      raw = 'https://$raw';
    }
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      setState(() => _errorText = l10n.invalidLink);
      return null;
    }
    return uri.toString();
  }

  void _submit(List<DeviceInfo> devices, {required bool sendNow}) {
    final l10n = AppLocalizations.of(context)!;
    final val = _validatedValue(l10n);
    if (val == null) return;
    final resolvedTarget = sendNow
        ? (_selectedTarget ??
            widget.directTarget ??
            (devices.isNotEmpty ? devices.first : null))
        : null;
    Navigator.of(context).pop(
      SendTextResult(
        text: val,
        sendDirectlyTo: resolvedTarget,
      ),
    );
  }

  bool _hasProviderScope(BuildContext ctx) {
    try {
      ProviderScope.containerOf(ctx, listen: false);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_hasProviderScope(context) && widget.directTarget == null) {
      return Consumer(
        builder: (context, ref, _) {
          final liveDevices = ref.watch(discoveryProvider).sortedDevices;
          final merged = _mergeDevices(widget.availableDevices, liveDevices);
          return _buildDialog(context, merged);
        },
      );
    }
    return _buildDialog(context, widget.availableDevices);
  }

  Widget _buildDialog(BuildContext context, List<DeviceInfo> devices) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final direct = widget.directTarget;
    final selectedTarget = _selectedTarget ??
        direct ??
        (devices.isNotEmpty ? devices.first : null);
    final hasDevices = direct != null || devices.isNotEmpty;
    final canSubmit = _canSubmit || _controller.text.trim().isNotEmpty;
    final primaryColor = AppColors.primaryOf(context);
    final primaryTintColor = AppColors.primaryTintOf(context);
    final borderColor = AppColors.borderOf(context);
    final textColor = AppColors.textOf(context);
    final mutedColor = AppColors.textMutedOf(context);

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.enter, meta: true): () {
          if (canSubmit) _submit(devices, sendNow: hasDevices);
        },
        const SingleActivator(LogicalKeyboardKey.enter, control: true): () {
          if (canSubmit) _submit(devices, sendNow: hasDevices);
        },
      },
      child: AlertDialog(
      title: Row(
        children: [
          Icon(
            widget.isLink ? Icons.link_rounded : Icons.notes_rounded,
            size: 22,
            color: primaryColor,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              direct != null
                  ? l10n.sendTo(direct.alias)
                  : (widget.isLink ? l10n.sendLinkTitle : l10n.sendTextTitle),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            tooltip: l10n.paste,
            icon: Icon(
              Icons.content_paste_rounded,
              size: 20,
              color: primaryColor,
            ),
            onPressed: _pasteFromClipboard,
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _controller,
                  autofocus: true,
                  minLines: widget.isLink ? 1 : 3,
                  maxLines: widget.isLink ? 3 : 6,
                  keyboardType: widget.isLink
                      ? TextInputType.url
                      : TextInputType.multiline,
                  textInputAction: widget.isLink
                      ? TextInputAction.done
                      : TextInputAction.newline,
                  decoration: InputDecoration(
                    hintText:
                        widget.isLink ? l10n.sendLinkHint : l10n.sendTextHint,
                    errorText: _errorText,
                  ),
                  onSubmitted: widget.isLink
                      ? (_) => _submit(devices, sendNow: hasDevices)
                      : null,
                ),
                if (direct == null && devices.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final dev in devices)
                        ChoiceChip(
                          label: Text(
                            dev.alias,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          selected:
                              selectedTarget?.fingerprint == dev.fingerprint,
                          selectedColor: AppColors.primarySoftOf(context),
                          onSelected: (_) =>
                              setState(() => _selectedTarget = dev),
                        ),
                    ],
                  ),
                ] else if (direct != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: primaryTintColor,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: borderColor),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _deviceIcon(direct.deviceType),
                          size: 15,
                          color: primaryColor,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            '${direct.alias} · ${direct.shortCode}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: textColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 8),
                  Text(
                    l10n.addedToQueue,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: mutedColor,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        if (hasDevices && direct == null)
          TextButton(
            onPressed:
                canSubmit ? () => _submit(devices, sendNow: false) : null,
            child: Text(l10n.add),
          ),
        FilledButton(
          onPressed:
              canSubmit ? () => _submit(devices, sendNow: hasDevices) : null,
          child: Text(hasDevices ? l10n.sendNow : l10n.add),
        ),
      ],
    ),
    );
  }
}

List<DeviceInfo> _mergeDevices(
  List<DeviceInfo> initial,
  List<DiscoveredDevice> live,
) {
  final map = <String, DeviceInfo>{
    for (final d in initial) d.fingerprint: d,
  };
  for (final item in live) {
    map[item.info.fingerprint] = item.info;
  }
  return map.values.toList(growable: false);
}

/// Hộp thoại đổi tên thiết bị (dùng chung cho tab Cài đặt, tab Nhận và hộp thoại Thiết bị).
Future<String?> showRenameAliasDialog(
  BuildContext context, {
  required String currentAlias,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _RenameAliasDialog(currentAlias: currentAlias),
  );
}

class _RenameAliasDialog extends StatefulWidget {
  final String currentAlias;

  const _RenameAliasDialog({required this.currentAlias});

  @override
  State<_RenameAliasDialog> createState() => _RenameAliasDialogState();
}

class _RenameAliasDialogState extends State<_RenameAliasDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.currentAlias);
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.currentAlias.length,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = AppLocalizations.of(context)!;
    final value = _controller.text.trim();
    if (value.isEmpty || value.length > 64) {
      setState(() => _errorText = l10n.aliasValidation);
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.editAlias),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 64,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          labelText: l10n.aliasSetting,
          errorText: _errorText,
          suffixIcon: IconButton(
            icon: const Icon(Icons.close_rounded, size: 18),
            onPressed: () {
              _controller.clear();
              if (_errorText != null) setState(() => _errorText = null);
            },
          ),
        ),
        onChanged: (_) {
          if (_errorText != null) setState(() => _errorText = null);
        },
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

/// Hộp thoại chọn Clipboard tương tác:
/// - Tự động đồng bộ Clipboard hệ thống (kèm file/ảnh nếu có)
/// - Ô dán nhanh được focus sẵn (trên Android tự bật khay Clipboard bàn phím; trên Windows có nút mở Win+V)
/// - Cho phép chọn tự do 1 hoặc nhiều mục để Thêm vào hàng đợi hoặc Gửi ngay.
Future<ClipboardPickerResult?> showClipboardPickerDialog(
  BuildContext context, {
  List<DeviceInfo> availableDevices = const [],
  DeviceInfo? directTarget,
}) {
  return showDialog<ClipboardPickerResult>(
    context: context,
    builder: (_) => _ClipboardPickerDialog(
      availableDevices: availableDevices,
      directTarget: directTarget,
    ),
  );
}

class _ClipboardPickerDialog extends ConsumerStatefulWidget {
  final List<DeviceInfo> availableDevices;
  final DeviceInfo? directTarget;

  const _ClipboardPickerDialog({
    required this.availableDevices,
    this.directTarget,
  });

  @override
  ConsumerState<_ClipboardPickerDialog> createState() =>
      _ClipboardPickerDialogState();
}

class _ClipboardPickerDialogState
    extends ConsumerState<_ClipboardPickerDialog> with WidgetsBindingObserver {
  late final TextEditingController _pasteController;
  late final FocusNode _pasteFocusNode;
  final Set<String> _selectedIds = <String>{};
  DeviceInfo? _selectedTarget;
  bool _syncing = true;
  bool _sandboxBlockedFiles = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AndroidFileBridge.addWindowFocusListener(_onWindowFocused);
    _pasteController = TextEditingController();
    _pasteFocusNode = FocusNode();
    _pasteController.addListener(_onPasteTextChanged);
    _selectedTarget = widget.directTarget ??
        (widget.availableDevices.isNotEmpty
            ? widget.availableDevices.first
            : null);

    Future.microtask(_syncClipboard);
  }

  void _onWindowFocused() {
    if (mounted) {
      unawaited(_syncClipboard());
    }
  }

  void _onPasteTextChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(_syncClipboard());
    }
  }

  Future<void> _syncClipboard() async {
    var blocked = false;
    try {
      final storage = ref.read(fileTransferStorageProvider);
      blocked = await ref
          .read(clipboardHistoryProvider.notifier)
          .syncFromSystem(storage);
    } catch (_) {
      // Bỏ qua lỗi đọc clipboard nếu nền tảng hạn chế quyền nền.
    } finally {
      if (mounted) {
        final entries = ref.read(clipboardHistoryProvider);
        setState(() {
          _syncing = false;
          _sandboxBlockedFiles = blocked;
          if (_selectedIds.isEmpty && entries.isNotEmpty) {
            _selectedIds.add(entries.first.id);
          }
        });
      }
    }
  }

  @override
  void dispose() {
    AndroidFileBridge.removeWindowFocusListener(_onWindowFocused);
    WidgetsBinding.instance.removeObserver(this);
    _pasteController.removeListener(_onPasteTextChanged);
    _pasteController.dispose();
    _pasteFocusNode.dispose();
    super.dispose();
  }

  void _commitQuickPaste(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return;
    final entry =
        ref.read(clipboardHistoryProvider.notifier).addManualText(trimmed);
    if (entry != null) {
      setState(() {
        _selectedIds.add(entry.id);
        _pasteController.clear();
      });
    }
  }

  Future<void> _triggerSystemClipboard() async {
    final storage = ref.read(fileTransferStorageProvider);
    if (Platform.isWindows) {
      _pasteFocusNode.requestFocus();
      await Future<void>.delayed(const Duration(milliseconds: 80));
      await storage.triggerWindowsClipboardHistory();
      return;
    }
    await _syncClipboard();
    if (mounted) {
      final entries = ref.read(clipboardHistoryProvider);
      if (entries.isEmpty) {
        final clip = await Clipboard.getData(Clipboard.kTextPlain);
        final raw = clip?.text?.trim() ?? '';
        if (raw.isNotEmpty && mounted) {
          _commitQuickPaste(raw);
        } else if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocalizations.of(context)!.clipboardEmpty)),
          );
        }
      } else {
        setState(() {
          _selectedIds.add(entries.first.id);
        });
      }
    }
  }

  void _submit(List<DeviceInfo> devices, {required bool sendNow}) {
    final entries = ref.read(clipboardHistoryProvider);
    final chosen =
        entries.where((e) => _selectedIds.contains(e.id)).toList(growable: false);
    final items =
        ref.read(clipboardHistoryProvider.notifier).buildSendItems(chosen);

    // Nếu người dùng gõ/dán trực tiếp vào ô nhanh mà chưa bấm thêm, vẫn gửi luôn (tránh trùng lặp).
    final quick = _pasteController.text.trim();
    if (quick.isNotEmpty) {
      final alreadyIncluded = chosen.any(
        (e) => e.files.isEmpty && (e.text?.trim() == quick),
      );
      if (!alreadyIncluded) {
        items.add(SendQueueNotifier.buildTextItem(quick));
      }
    }

    if (items.isEmpty) return;
    final resolvedTarget = sendNow
        ? (_selectedTarget ??
            widget.directTarget ??
            (devices.isNotEmpty ? devices.first : null))
        : null;
    Navigator.of(context).pop(
      ClipboardPickerResult(
        items: items,
        sendDirectlyTo: resolvedTarget,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final entries = ref.watch(clipboardHistoryProvider);
    final liveDevices = ref.watch(discoveryProvider).sortedDevices;
    final devices = _mergeDevices(widget.availableDevices, liveDevices);
    final direct = widget.directTarget;
    final selectedTarget = _selectedTarget ??
        direct ??
        (devices.isNotEmpty ? devices.first : null);
    final hasDevices = direct != null || devices.isNotEmpty;
    final canSubmit =
        _selectedIds.isNotEmpty || _pasteController.text.trim().isNotEmpty;
    final primaryColor = AppColors.primaryOf(context);
    final mutedColor = AppColors.textMutedOf(context);

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyV, meta: true): () =>
            unawaited(_syncClipboard()),
        const SingleActivator(LogicalKeyboardKey.keyV, control: true): () =>
            unawaited(_syncClipboard()),
      },
      child: AlertDialog(
      title: Row(
        children: [
          Icon(
            Icons.content_paste_rounded,
            size: 22,
            color: primaryColor,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.clipboardPickerTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (Platform.isWindows)
            TextButton.icon(
              onPressed: _triggerSystemClipboard,
              icon: const Icon(Icons.history_rounded, size: 16),
              label: Text(l10n.openWinClipboard),
            )
          else
            IconButton(
              tooltip: l10n.paste,
              icon: Icon(
                Icons.refresh_rounded,
                size: 20,
                color: primaryColor,
              ),
              onPressed: _triggerSystemClipboard,
            ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440, maxHeight: 420),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _pasteController,
                  focusNode: _pasteFocusNode,
                  autofocus: true,
                  maxLines: 2,
                  minLines: 1,
                  decoration: InputDecoration(
                    hintText: l10n.clipboardPasteHint,
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: l10n.paste,
                          icon: Icon(
                            Icons.content_paste_go_rounded,
                            color: primaryColor,
                            size: 20,
                          ),
                          onPressed: _triggerSystemClipboard,
                        ),
                        IconButton(
                          tooltip: l10n.add,
                          icon: Icon(
                            Icons.add_circle_outline_rounded,
                            color: primaryColor,
                          ),
                          onPressed: () =>
                              _commitQuickPaste(_pasteController.text),
                        ),
                      ],
                    ),
                  ),
                  onChanged: (val) {
                    if (val.contains('\n') && val.trim().isNotEmpty) {
                      _commitQuickPaste(val);
                    }
                  },
                  onSubmitted: _commitQuickPaste,
                ),
                const SizedBox(height: 12),
                if (_syncing)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.2),
                      ),
                    ),
                  )
                else if (entries.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: Text(
                        _sandboxBlockedFiles
                            ? l10n.sandboxClipboardHint
                            : l10n.clipboardEmpty,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: _sandboxBlockedFiles
                              ? primaryColor
                              : mutedColor,
                        ),
                      ),
                    ),
                  )
                else ...[
                  if (_sandboxBlockedFiles) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        l10n.sandboxClipboardHint,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: primaryColor,
                        ),
                      ),
                    ),
                  ],
                  Text(
                    l10n.clipboardSelectPrompt,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: mutedColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final entry in entries) ...[
                    _ClipboardEntryTile(
                      entry: entry,
                      selected: _selectedIds.contains(entry.id),
                      currentTag: l10n.clipboardCurrentTag,
                      onToggle: () {
                        setState(() {
                          if (_selectedIds.contains(entry.id)) {
                            _selectedIds.remove(entry.id);
                          } else {
                            _selectedIds.add(entry.id);
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 6),
                  ],
                ],
                if (direct == null && devices.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final dev in devices)
                        ChoiceChip(
                          label: Text(
                            dev.alias,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          selected:
                              selectedTarget?.fingerprint == dev.fingerprint,
                          selectedColor: AppColors.primarySoftOf(context),
                          onSelected: (_) =>
                              setState(() => _selectedTarget = dev),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        if (hasDevices && direct == null)
          TextButton(
            onPressed:
                canSubmit ? () => _submit(devices, sendNow: false) : null,
            child: Text(l10n.add),
          ),
        FilledButton(
          onPressed:
              canSubmit ? () => _submit(devices, sendNow: hasDevices) : null,
          child: Text(hasDevices ? l10n.sendNow : l10n.add),
        ),
      ],
    ),
    );
  }
}

class _ClipboardEntryTile extends StatelessWidget {
  final ClipboardEntry entry;
  final bool selected;
  final String currentTag;
  final VoidCallback onToggle;

  const _ClipboardEntryTile({
    required this.entry,
    required this.selected,
    required this.currentTag,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = AppColors.primaryOf(context);
    final primarySoftColor = AppColors.primarySoftOf(context);
    final primaryTintColor = AppColors.primaryTintOf(context);
    final textColor = AppColors.textOf(context);
    final mutedColor = AppColors.textMutedOf(context);
    final borderColor = AppColors.borderOf(context);

    final IconData icon = entry.hasFiles
        ? Icons.insert_drive_file_outlined
        : entry.isLink
            ? Icons.link_rounded
            : Icons.notes_rounded;

    return InkWell(
      onTap: onToggle,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? primarySoftColor : primaryTintColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? primaryColor : borderColor,
            width: selected ? 1.4 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 20,
              color: selected ? primaryColor : mutedColor,
            ),
            const SizedBox(width: 10),
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: AppColors.surfaceOf(context),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                size: 17,
                color: AppColors.iconBlueOf(context),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.displayLabel,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    entry.hasFiles
                        ? PathSanitizer.formatBytes(entry.totalBytes)
                        : '${entry.totalBytes} chars',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: mutedColor,
                    ),
                  ),
                ],
              ),
            ),
            if (entry.isCurrentSystem) ...[
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.surfaceOf(context),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  currentTag,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: primaryColor,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Dialog chọn nhanh loại dữ liệu (File / Thư mục / Văn bản / Clipboard) khi bấm thẳng vào 1 thiết bị.
Future<String?> showQuickPickSourceSheet(
  BuildContext context,
  DeviceInfo target,
) async {
  final l10n = AppLocalizations.of(context)!;
  return showDialog<String>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: Text(
          l10n.sendTo(target.alias),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Row(
            children: [
              Expanded(
                child: _QuickSourceButton(
                  icon: Icons.insert_drive_file_outlined,
                  label: l10n.pickFiles,
                  onTap: () => Navigator.of(dialogContext).pop('files'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _QuickSourceButton(
                  icon: Icons.folder_outlined,
                  label: l10n.pickFolder,
                  onTap: () => Navigator.of(dialogContext).pop('folder'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _QuickSourceButton(
                  icon: Icons.text_fields_rounded,
                  label: l10n.pickText,
                  onTap: () => Navigator.of(dialogContext).pop('text'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _QuickSourceButton(
                  icon: Icons.content_paste_rounded,
                  label: l10n.pickClipboard,
                  onTap: () => Navigator.of(dialogContext).pop('clipboard'),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _QuickSourceButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickSourceButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      radius: 20,
      blur: false,
      elevated: false,
      fill: AppColors.primaryTintOf(context),
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 22, color: AppColors.primaryOf(context)),
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppColors.textOf(context),
                ),
          ),
        ],
      ),
    );
  }
}

class _ModalBackdrop extends StatelessWidget {
  final Widget child;

  const _ModalBackdrop({required this.child});

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: ColoredBox(
        color: const Color(0x471A2736),
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

IconData _deviceIcon(DeviceType type) {
  switch (type) {
    case DeviceType.mobile:
      return Icons.smartphone_rounded;
    case DeviceType.desktop:
      return Icons.laptop_mac_rounded;
    case DeviceType.unknown:
      return Icons.devices_rounded;
  }
}

/// Hộp thoại hiển thị mã QR Web Drop để iPhone / Mac quét mở trình duyệt gửi file không cần cài app.
Future<void> showWebDropQrDialog(
  BuildContext context, {
  required String url,
  required String alias,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final l10n = AppLocalizations.of(dialogContext)!;
      final messenger = ScaffoldMessenger.of(context);
      final qrCode = QrCode.fromData(
        data: url,
        errorCorrectLevel: QrErrorCorrectLevel.M,
      );
      final qrImage = QrImage(qrCode);

      return AlertDialog(
        title: Row(
          children: [
            Icon(
              Icons.qr_code_2_rounded,
              color: AppColors.primaryOf(dialogContext),
              size: 24,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(l10n.webDropTitle)),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.webDropSubtitle,
                textAlign: TextAlign.center,
                style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(
                      color: AppColors.textMutedOf(dialogContext),
                    ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: AppColors.borderOf(dialogContext),
                    width: 1.2,
                  ),
                ),
                child: SizedBox(
                  width: 196,
                  height: 196,
                  child: CustomPaint(
                    painter: _QrPainter(qrImage),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.primaryTintOf(dialogContext),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.borderOf(dialogContext)),
                ),
                child: Text(
                  url,
                  textAlign: TextAlign.center,
                  style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryOf(dialogContext),
                      ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: url));
              messenger.showSnackBar(SnackBar(content: Text(l10n.copied)));
            },
            icon: const Icon(Icons.copy_rounded, size: 17),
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
}

class _QrPainter extends CustomPainter {
  final QrImage qrImage;

  const _QrPainter(this.qrImage);

  @override
  void paint(Canvas canvas, Size size) {
    final count = qrImage.moduleCount;
    if (count <= 0) return;
    final moduleSize = size.width / count;
    final paint = Paint()..color = const Color(0xFF0B1B33);
    for (var y = 0; y < count; y++) {
      for (var x = 0; x < count; x++) {
        if (qrImage.isDark(y, x)) {
          canvas.drawRect(
            Rect.fromLTWH(
              x * moduleSize,
              y * moduleSize,
              moduleSize + 0.35,
              moduleSize + 0.35,
            ),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrPainter oldDelegate) {
    return oldDelegate.qrImage != qrImage;
  }
}

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/path_sanitizer.dart';
import '../../l10n/app_localizations.dart';
import '../../models/transfer/transfer_history.dart';
import '../../models/transfer/transfer_models.dart';
import '../../providers/transfer_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_container.dart';
import '../widgets/glass_icon_button.dart';
import '../widgets/glass_radar_hub.dart';

enum _HistoryFilter { all, received, sent }

/// Tab / Modal Lịch sử truyền cục bộ (tối giản trên nền kính, thích ứng mobile/tablet/desktop).
class HistoryTab extends ConsumerStatefulWidget {
  final bool embeddedModal;

  const HistoryTab({super.key, this.embeddedModal = false});

  @override
  ConsumerState<HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends ConsumerState<HistoryTab> {
  _HistoryFilter _filter = _HistoryFilter.all;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final historyAsync = ref.watch(historyProvider);
    final allItems = historyAsync.valueOrNull ?? const <TransferHistoryEntry>[];

    final filtered = allItems.where((entry) {
      switch (_filter) {
        case _HistoryFilter.all:
          return true;
        case _HistoryFilter.received:
          return entry.direction == TransferDirection.receive;
        case _HistoryFilter.sent:
          return entry.direction == TransferDirection.send;
      }
    }).toList(growable: false);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 700;
        final bottomPad = widget.embeddedModal ? 20.0 : 108.0;
        final hPad = isWide ? 32.0 : 20.0;
        final compact = constraints.maxHeight < 540;
        final minEmptyHeight =
            (constraints.maxHeight - 210).clamp(0.0, double.infinity);

        return Padding(
          padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 0),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Column(
                children: [
                  SizedBox(
                    height: 44,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n.tabHistory,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                            ),
                          ),
                        ),
                        if (allItems.isNotEmpty)
                          GlassIconButton(
                            icon: Icons.delete_outline_rounded,
                            tooltip: l10n.clearHistory,
                            onPressed: () => _confirmClear(context, l10n),
                          ),
                        if (widget.embeddedModal) ...[
                          const SizedBox(width: 8),
                          GlassIconButton(
                            icon: Icons.close_rounded,
                            tooltip: MaterialLocalizations.of(
                              context,
                            ).closeButtonTooltip,
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      _FilterChipPill(
                        label: l10n.filterAll,
                        selected: _filter == _HistoryFilter.all,
                        onTap: () =>
                            setState(() => _filter = _HistoryFilter.all),
                      ),
                      const SizedBox(width: 8),
                      _FilterChipPill(
                        label: l10n.filterReceived,
                        selected: _filter == _HistoryFilter.received,
                        onTap: () =>
                            setState(() => _filter = _HistoryFilter.received),
                      ),
                      const SizedBox(width: 8),
                      _FilterChipPill(
                        label: l10n.filterSent,
                        selected: _filter == _HistoryFilter.sent,
                        onTap: () =>
                            setState(() => _filter = _HistoryFilter.sent),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Expanded(
                    child: filtered.isEmpty
                        ? SingleChildScrollView(
                            padding: EdgeInsets.only(bottom: bottomPad),
                            child: ConstrainedBox(
                              constraints:
                                  BoxConstraints(minHeight: minEmptyHeight),
                              child: Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    GlassRadarHub(
                                      icon: Icons.history_rounded,
                                      active: true,
                                      pulse: false,
                                      solidCoreWhenActive: false,
                                      size: compact ? 156 : 196,
                                    ),
                                    const SizedBox(height: 20),
                                    Text(
                                      l10n.historyEmpty,
                                      style:
                                          theme.textTheme.titleMedium?.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textOf(context),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: EdgeInsets.only(bottom: bottomPad),
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final entry = filtered[index];
                              return _HistoryCard(
                                entry: entry,
                                timeLabel: _formatTime(l10n, entry.timestamp),
                                onTap: () =>
                                    _showDetailDialog(context, l10n, entry),
                                onCopyText: entry.isText
                                    ? () => _copyText(
                                          context,
                                          l10n,
                                          entry.textContent!,
                                        )
                                    : null,
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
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

  Future<void> _confirmClear(
    BuildContext context,
    AppLocalizations l10n,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.clearHistory),
        content: Text(l10n.clearHistoryConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(historyProvider.notifier).clear();
    }
  }

  Future<void> _showDetailDialog(
    BuildContext context,
    AppLocalizations l10n,
    TransferHistoryEntry entry,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        return AlertDialog(
          title: Row(
            children: [
              Expanded(
                child: Text(
                  entry.peerAlias,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                entry.peerShortCode,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontFamily: 'monospace',
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420, maxHeight: 300),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_statusText(l10n, entry.status)} · ${PathSanitizer.formatBytes(entry.totalBytes)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textMutedOf(context),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (entry.isText)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primaryTintOf(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.borderOf(context)),
                      ),
                      child: SelectableText(entry.textContent!),
                    )
                  else ...[
                    for (final name in entry.fileNames)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.insert_drive_file_outlined,
                              size: 16,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (entry.savedPaths.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        l10n.savedToDownloads,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              onPressed: () async {
                await ref.read(historyProvider.notifier).remove(entry.id);
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop();
                }
              },
              child: Text(l10n.delete),
            ),
            if (entry.isText)
              OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(text: entry.textContent!),
                  );
                  if (dialogContext.mounted) {
                    Navigator.of(dialogContext).pop();
                  }
                  messenger.showSnackBar(SnackBar(content: Text(l10n.copied)));
                },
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

  String _statusText(AppLocalizations l10n, TransferStatus status) {
    switch (status) {
      case TransferStatus.completed:
        return l10n.transferCompleted;
      case TransferStatus.declined:
        return l10n.transferDeclined;
      case TransferStatus.cancelled:
        return l10n.transferCancelled;
      case TransferStatus.failed:
        return l10n.transferFailed;
      case TransferStatus.waitingApproval:
        return l10n.waitingApproval;
      case TransferStatus.transferring:
        return l10n.sending;
    }
  }

  String _formatTime(AppLocalizations l10n, DateTime ts) {
    final diff = DateTime.now().difference(ts);
    if (diff.inMinutes < 1) return l10n.justNow;
    if (diff.inMinutes < 60) return l10n.minutesAgo(diff.inMinutes);
    if (diff.inHours < 24) return l10n.hoursAgo(diff.inHours);
    final hh = ts.hour.toString().padLeft(2, '0');
    final mm = ts.minute.toString().padLeft(2, '0');
    return '${ts.day}/${ts.month} $hh:$mm';
  }
}

class _FilterChipPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChipPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      radius: 18,
      blur: false,
      elevated: selected,
      fill: selected ? AppColors.primarySoftOf(context) : AppColors.surfaceOf(context),
      borderColor: selected ? AppColors.primaryOf(context) : AppColors.borderOf(context),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      onTap: onTap,
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: selected
                  ? AppColors.primaryOf(context)
                  : AppColors.textMutedOf(context),
            ),
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  final TransferHistoryEntry entry;
  final String timeLabel;
  final VoidCallback onTap;
  final VoidCallback? onCopyText;

  const _HistoryCard({
    required this.entry,
    required this.timeLabel,
    required this.onTap,
    this.onCopyText,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isReceive = entry.direction == TransferDirection.receive;
    final isOk = entry.status == TransferStatus.completed;

    final Color badgeColor;
    final IconData badgeIcon;
    if (!isOk) {
      badgeColor = AppColors.danger;
      badgeIcon = Icons.close_rounded;
    } else if (entry.isText) {
      badgeColor = AppColors.primary;
      badgeIcon = Icons.notes_rounded;
    } else if (isReceive) {
      badgeColor = AppColors.primary;
      badgeIcon = Icons.south_west_rounded;
    } else {
      badgeColor = AppColors.success;
      badgeIcon = Icons.north_east_rounded;
    }

    final title = entry.isText
        ? entry.textContent!.replaceAll('\n', ' ')
        : entry.fileNames.isEmpty
            ? '${entry.itemCount} items'
            : entry.itemCount > 1
                ? '${entry.fileNames.first} (+${entry.itemCount - 1})'
                : entry.fileNames.first;

    return GlassContainer(
      radius: 22,
      blur: false,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(badgeIcon, size: 20, color: badgeColor),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textOf(context),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${entry.peerAlias} · ${PathSanitizer.formatBytes(entry.totalBytes)} · $timeLabel',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.textMutedOf(context),
                  ),
                ),
              ],
            ),
          ),
          if (onCopyText != null) ...[
            const SizedBox(width: 8),
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: Icon(
                Icons.copy_rounded,
                size: 18,
                color: AppColors.primaryOf(context),
              ),
              onPressed: onCopyText,
            ),
          ],
        ],
      ),
    );
  }
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/persistence/receive_history_entry.dart';
import 'package:localsend_app/pages/receive_page.dart';
import 'package:localsend_app/provider/receive_history_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_app/util/file_type_ext.dart';
import 'package:localsend_app/util/native/directories.dart';
import 'package:localsend_app/util/native/open_file.dart';
import 'package:localsend_app/util/native/open_folder.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:localsend_app/widget/dialogs/file_info_dialog.dart';
import 'package:localsend_app/widget/dialogs/history_clear_dialog.dart';
import 'package:localsend_app/widget/yun/yun_colors.dart';
import 'package:localsend_app/widget/yun/yun_surface.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:localsend_isolates/model/session_status.dart';
import 'package:localsend_isolates/util/file_size_helper.dart';
import 'package:path/path.dart' as path;
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

enum _EntryOption {
  open,
  showInFolder,
  info,
  delete
  ;

  String get label {
    return switch (this) {
      _EntryOption.open => t.receiveHistoryPage.entryActions.open,
      _EntryOption.showInFolder => t.receiveHistoryPage.entryActions.showInFolder,
      _EntryOption.info => t.receiveHistoryPage.entryActions.info,
      _EntryOption.delete => t.receiveHistoryPage.entryActions.deleteFromHistory,
    };
  }
}

const _optionsAll = _EntryOption.values;
final _optionsWithoutOpen = [_EntryOption.info, _EntryOption.delete];

class ReceiveHistoryPage extends StatelessWidget {
  final bool embeddedModal;

  const ReceiveHistoryPage({
    this.embeddedModal = false,
    super.key,
  });

  Future<void> _openFile(
    BuildContext context,
    ReceiveHistoryEntry entry,
    Dispatcher<ReceiveHistoryService, List<ReceiveHistoryEntry>> dispatcher,
  ) async {
    if (entry.path != null) {
      await openFile(
        context,
        entry.fileType,
        entry.path!,
        onDeleteTap: () => dispatcher.dispatchAsync(RemoveHistoryEntryAction(entry.id)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = context.watch(receiveHistoryProvider);

    final content = Column(
      children: [
        if (embeddedModal)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    t.receiveHistoryPage.title,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                      color: YunColors.textOf(context),
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close_rounded, color: YunColors.textMutedOf(context)),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                YunSurface(
                  radius: 18,
                  elevated: false,
                  fill: YunColors.primarySoftOf(context),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  onTap: checkPlatform([TargetPlatform.iOS])
                      ? null
                      : () async {
                          // ignore: use_build_context_synchronously
                          final destination = context.read(settingsProvider).destination ?? await getDefaultDestinationDirectory();
                          await openFolder(folderPath: destination);
                        },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.folder_outlined, size: 18, color: YunColors.primaryOf(context)),
                      const SizedBox(width: 7),
                      Text(
                        t.receiveHistoryPage.openFolder,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: YunColors.primaryOf(context),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                YunSurface(
                  radius: 18,
                  elevated: false,
                  fill: YunColors.surfaceSoftOf(context),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  onTap: entries.isEmpty
                      ? null
                      : () async {
                          final result = await showDialog(
                            context: context,
                            builder: (_) => const HistoryClearDialog(),
                          );

                          if (context.mounted && result == true) {
                            await context.redux(receiveHistoryProvider).dispatchAsync(RemoveAllHistoryEntriesAction());
                          }
                        },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: entries.isEmpty ? YunColors.textMutedOf(context) : YunColors.danger,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        t.receiveHistoryPage.deleteHistory,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: entries.isEmpty ? YunColors.textMutedOf(context) : YunColors.danger,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: entries.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            color: YunColors.primarySoftOf(context),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.history_rounded,
                            size: 28,
                            color: YunColors.iconBlueOf(context),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          t.receiveHistoryPage.empty,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: YunColors.textMutedOf(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    return YunSurface(
                      radius: 22,
                      elevated: false,
                      fill: YunColors.surfaceSoftOf(context),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      onTap: entry.path != null || entry.isMessage
                          ? () async {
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
                                      fingerprint: 'fingerprint',
                                      alias: entry.senderAlias,
                                      deviceModel: 'deviceModel',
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
                                // ignore: unawaited_futures
                                context.push(() => ReceivePage(vm));
                                return;
                              }

                              await _openFile(context, entry, context.redux(receiveHistoryProvider));
                            }
                          : null,
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: YunColors.primarySoftOf(context),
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
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: YunColors.textOf(context),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${entry.timestampString(context)} · ${entry.fileSize.asReadableFileSize} · ${entry.senderAlias}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: YunColors.textMutedOf(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          PopupMenuButton<_EntryOption>(
                            icon: Icon(Icons.more_horiz_rounded, color: YunColors.textMutedOf(context)),
                            onSelected: (_EntryOption item) async {
                              switch (item) {
                                case _EntryOption.open:
                                  await _openFile(context, entry, context.redux(receiveHistoryProvider));
                                  break;
                                case _EntryOption.showInFolder:
                                  if (entry.path != null) {
                                    await openFolder(
                                      folderPath: File(entry.path!).parent.path,
                                      fileName: path.basename(entry.path!),
                                    );
                                  }
                                  break;
                                case _EntryOption.info:
                                  // ignore: use_build_context_synchronously
                                  await showDialog(
                                    context: context,
                                    builder: (_) => FileInfoDialog(entry: entry),
                                  );
                                  break;
                                case _EntryOption.delete:
                                  // ignore: use_build_context_synchronously
                                  await context.redux(receiveHistoryProvider).dispatchAsync(RemoveHistoryEntryAction(entry.id));
                                  break;
                              }
                            },
                            itemBuilder: (BuildContext context) {
                              return (entry.path != null ? _optionsAll : _optionsWithoutOpen).map((e) {
                                return PopupMenuItem<_EntryOption>(
                                  value: e,
                                  child: Text(e.label),
                                );
                              }).toList();
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );

    if (embeddedModal) {
      return Material(
        color: YunColors.surfaceOf(context),
        child: content,
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(t.receiveHistoryPage.title),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: content,
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:localsend_app/config/theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/send_mode.dart';
import 'package:localsend_app/pages/device_details_page.dart';
import 'package:localsend_app/pages/selected_files_page.dart';
import 'package:localsend_app/pages/tabs/send_tab_vm.dart';
import 'package:localsend_app/pages/troubleshoot_page.dart';
import 'package:localsend_app/provider/animation_provider.dart';
import 'package:localsend_app/provider/device_info_provider.dart';
import 'package:localsend_app/provider/file_transfer_provider.dart';
import 'package:localsend_app/provider/network/nearby_devices_provider.dart';
import 'package:localsend_app/provider/network/scan_facade.dart';
import 'package:localsend_app/provider/network/send_provider.dart';
import 'package:localsend_app/provider/selection/selected_sending_files_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_app/util/native/file_picker.dart';
import 'package:localsend_app/widget/dialogs/add_file_dialog.dart';
import 'package:localsend_app/widget/dialogs/send_mode_help_dialog.dart';
import 'package:localsend_app/widget/file_thumbnail.dart';
import 'package:localsend_app/widget/rotating_widget.dart';
import 'package:localsend_app/widget/yun/yun_colors.dart';
import 'package:localsend_app/widget/yun/yun_header.dart';
import 'package:localsend_app/widget/yun/yun_radar_orbit.dart';
import 'package:localsend_app/widget/yun/yun_surface.dart';
import 'package:localsend_isolates/util/file_size_helper.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

final pickerOptions = FilePickerOption.getOptionsForPlatform();

class SendTab extends StatelessWidget {
  const SendTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ViewModelBuilder(
      provider: (ref) => sendTabVmProvider,
      init: (context) async => context.global.dispatchAsync(SendTabInitAction(context)), // ignore: discarded_futures
      builder: (context, vm) {
        final ref = context.ref;
        final selfDeviceType = ref.watch(deviceInfoProvider.select((d) => d.deviceType));
        final (scanningFavorites, scanningIps) = ref.watch(
          nearbyDevicesProvider.select((s) => (s.runningFavoriteScan, s.runningIps)),
        );
        final sendSessions = ref.watch(sendProvider);
        final fileTransferNotifier = ref.watch(fileTransferProvider);
        final isScanning = scanningFavorites || scanningIps.isNotEmpty;

        return LayoutBuilder(
          builder: (context, constraints) {
            final formFactor = YunFormFactorScope.resolve(context, constraints.maxWidth);
            final isDesktop = formFactor == YunFormFactor.desktop;
            final isTablet = formFactor == YunFormFactor.tablet;
            final isMobile = formFactor == YunFormFactor.mobile;
            final double headerBtnSize = isMobile ? 38 : 42;

            final sourceOptions = _primarySourceOptions();

            final sourcePillsRow = SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < sourceOptions.length; i++) ...[
                    if (i > 0) SizedBox(width: isMobile ? 8 : 10),
                    _SourcePillButton(
                      option: sourceOptions[i],
                      compact: isMobile,
                      height: isDesktop ? 42 : (isMobile ? 40 : 42),
                      onTap: () async => ref.global.dispatchAsync(
                        PickFileAction(
                          option: sourceOptions[i],
                          context: context,
                        ),
                      ),
                    ),
                  ],
                  if (pickerOptions.length > sourceOptions.length) ...[
                    SizedBox(width: isMobile ? 8 : 10),
                    YunCircularHeaderButton(
                      size: isMobile ? 40 : 42,
                      icon: Icons.more_horiz_rounded,
                      tooltip: t.general.add,
                      onPressed: () => AddFileDialog.open(context: context, options: pickerOptions),
                    ),
                  ],
                ],
              ),
            );

            final headerActions = <Widget>[
              _ScanActionButton(ips: vm.localIps, size: headerBtnSize),
              YunCircularHeaderButton(
                size: headerBtnSize,
                icon: Icons.ads_click_rounded,
                tooltip: t.sendTab.manualSending,
                onPressed: () async => vm.onTapAddress(context),
              ),
              YunCircularHeaderButton(
                size: headerBtnSize,
                icon: Icons.favorite_outline_rounded,
                tooltip: t.dialogs.favoriteDialog.title,
                onPressed: () async => vm.onTapFavorite(context),
              ),
              _SendModeActionButton(
                size: headerBtnSize,
                onSelect: (mode) async => vm.onTapSendMode(context, mode),
              ),
            ];

            final radarOrbit = YunRadarOrbit(
              devices: vm.nearbyDevices.toList(growable: false),
              favoriteDevices: vm.favoriteDevices,
              sendSessions: sendSessions,
              fileTransferNotifier: fileTransferNotifier,
              selfDeviceType: selfDeviceType,
              isScanning: isScanning,
              selectedFiles: vm.selectedFiles,
              onRefresh: () async {
                ref.redux(nearbyDevicesProvider).dispatch(ClearFoundDevicesAction());
                await context.global.dispatchAsync(StartSmartScan());
              },
              onTapDevice: (device) async {
                if (vm.sendMode == SendMode.multiple) {
                  await vm.onTapDeviceMultiSend(context, device);
                } else {
                  await vm.onTapDevice(context, device);
                }
              },
              onLongPressDevice: (device) async {
                await context.push(() => DeviceDetailsPage(device: device));
              },
              onTapQueue: () async {
                await context.push(() => const SelectedFilesPage());
              },
              onClearQueue: () => ref.redux(selectedSendingFilesProvider).dispatch(ClearSelectionAction()),
              onEnterIp: () async => vm.onTapAddress(context),
            );

            return Column(
              children: [
                YunHeader(
                  title: t.sendTab.title,
                  formFactor: formFactor,
                  centerChild: isDesktop ? sourcePillsRow : null,
                  leadingActions: headerActions,
                  showStatusPill: isDesktop || isTablet,
                  showHistoryButton: false,
                ),
                if (!isDesktop) ...[
                  const SizedBox(height: 12),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: isMobile ? 16 : 28),
                    child: Center(child: sourcePillsRow),
                  ),
                ],
                Expanded(
                  child: isTablet
                      ? Padding(
                          padding: const EdgeInsets.fromLTRB(24, 10, 24, 98),
                          child: Row(
                            children: [
                              Expanded(flex: 6, child: radarOrbit),
                              const SizedBox(width: 18),
                              Expanded(
                                flex: 5,
                                child: _TabletSelectionPanel(vm: vm),
                              ),
                            ],
                          ),
                        )
                      : Padding(
                          padding: EdgeInsets.fromLTRB(
                            isMobile ? 12 : 24,
                            6,
                            isMobile ? 12 : 24,
                            isMobile ? 88 : 96,
                          ),
                          child: Column(
                            children: [
                              Expanded(child: radarOrbit),
                              if (vm.sendMode == SendMode.multiple)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Text(
                                    t.sendTab.sendModes.multiple,
                                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                      color: YunColors.primaryOf(context),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              TextButton(
                                onPressed: () async => await context.push(() => const TroubleshootPage()),
                                child: Text(
                                  t.troubleshootPage.title,
                                  style: TextStyle(color: YunColors.textMutedOf(context), fontSize: 12.5),
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  List<FilePickerOption> _primarySourceOptions() {
    const preferred = [
      FilePickerOption.file,
      FilePickerOption.folder,
      FilePickerOption.text,
      FilePickerOption.clipboard,
    ];
    final available = <FilePickerOption>[];
    for (final opt in preferred) {
      if (pickerOptions.contains(opt)) {
        available.add(opt);
      }
    }
    return available;
  }
}

class _SourcePillButton extends StatelessWidget {
  final FilePickerOption option;
  final bool compact;
  final double height;
  final VoidCallback onTap;

  const _SourcePillButton({
    required this.option,
    required this.compact,
    required this.height,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: YunSurface(
        radius: height / 2,
        padding: EdgeInsets.symmetric(horizontal: compact ? 13 : 16),
        onTap: onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              option.icon,
              size: compact ? 16 : 17,
              color: YunColors.primaryOf(context),
            ),
            SizedBox(width: compact ? 6 : 7),
            Text(
              option.label,
              style: TextStyle(
                fontSize: compact ? 13 : 14,
                fontWeight: FontWeight.w600,
                color: YunColors.textOf(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TabletSelectionPanel extends StatelessWidget {
  final SendTabVm vm;

  const _TabletSelectionPanel({required this.vm});

  @override
  Widget build(BuildContext context) {
    final ref = context.ref;
    final totalSize = vm.selectedFiles.fold<int>(0, (prev, curr) => prev + curr.size);

    return YunSurface(
      radius: 26,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                t.sendTab.selection.title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: YunColors.textOf(context),
                ),
              ),
              const Spacer(),
              if (vm.selectedFiles.isNotEmpty)
                IconButton(
                  onPressed: () => ref.redux(selectedSendingFilesProvider).dispatch(ClearSelectionAction()),
                  icon: Icon(Icons.close_rounded, color: YunColors.textMutedOf(context)),
                  tooltip: t.general.close,
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            vm.selectedFiles.isEmpty
                ? t.sendTab.placeItems
                : '${t.sendTab.selection.files(files: vm.selectedFiles.length)} · ${totalSize.asReadableFileSize}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: YunColors.textMutedOf(context)),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: vm.selectedFiles.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.upload_file_outlined,
                          size: 46,
                          color: YunColors.iconBlueOf(context).withValues(alpha: 0.6),
                        ),
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          onPressed: () => AddFileDialog.open(context: context, options: pickerOptions),
                          icon: const Icon(Icons.add),
                          label: Text(t.general.add),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    itemCount: vm.selectedFiles.length,
                    separatorBuilder: (_, _) => Divider(height: 12, color: YunColors.dividerOf(context)),
                    itemBuilder: (context, index) {
                      final file = vm.selectedFiles[index];
                      return Row(
                        children: [
                          SizedBox(
                            width: 44,
                            height: 44,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: SmartFileThumbnail.fromCrossFile(file),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  file.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: YunColors.textOf(context),
                                  ),
                                ),
                                Text(
                                  file.size.asReadableFileSize,
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: YunColors.textMutedOf(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
          if (vm.selectedFiles.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async => await context.push(() => const SelectedFilesPage()),
                    child: Text(t.general.edit),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => AddFileDialog.open(context: context, options: pickerOptions),
                    icon: const Icon(Icons.add, size: 18),
                    label: Text(t.general.add),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ScanActionButton extends StatelessWidget {
  final List<String> ips;
  final double size;

  const _ScanActionButton({required this.ips, required this.size});

  @override
  Widget build(BuildContext context) {
    final (scanningFavorites, scanningIps) = context.ref.watch(
      nearbyDevicesProvider.select((s) => (s.runningFavoriteScan, s.runningIps)),
    );
    final animations = context.ref.watch(animationProvider);
    final spinning = (scanningFavorites || scanningIps.isNotEmpty) && animations;
    final iconColor = !animations && scanningIps.isNotEmpty ? Theme.of(context).colorScheme.warning : YunColors.primaryOf(context);

    if (ips.length <= StartSmartScan.maxInterfaces) {
      return Tooltip(
        message: t.sendTab.scan,
        child: SizedBox(
          width: size,
          height: size,
          child: YunSurface(
            radius: size / 2,
            padding: EdgeInsets.zero,
            onTap: () async {
              context.redux(nearbyDevicesProvider).dispatch(ClearFoundDevicesAction());
              await context.global.dispatchAsync(StartSmartScan());
            },
            child: Center(
              child: RotatingWidget(
                duration: const Duration(seconds: 2),
                spinning: spinning,
                reverse: true,
                child: Icon(Icons.sync_rounded, size: size * 0.48, color: iconColor),
              ),
            ),
          ),
        ),
      );
    }

    return SizedBox(
      width: size,
      height: size,
      child: YunSurface(
        radius: size / 2,
        padding: EdgeInsets.zero,
        child: PopupMenuButton<String>(
          tooltip: t.sendTab.scan,
          offset: const Offset(0, 42),
          onSelected: (ip) async {
            context.redux(nearbyDevicesProvider).dispatch(ClearFoundDevicesAction());
            await context.global.dispatchAsync(StartLegacySubnetScan(subnets: [ip]));
          },
          itemBuilder: (_) => [
            for (final ip in ips)
              PopupMenuItem(
                value: ip,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _RotatingSyncIcon(ip),
                    const SizedBox(width: 10),
                    Text(ip),
                  ],
                ),
              ),
          ],
          child: Center(
            child: RotatingWidget(
              duration: const Duration(seconds: 2),
              spinning: spinning,
              reverse: true,
              child: Icon(Icons.sync_rounded, size: size * 0.48, color: iconColor),
            ),
          ),
        ),
      ),
    );
  }
}

class _RotatingSyncIcon extends StatelessWidget {
  final String ip;

  const _RotatingSyncIcon(this.ip);

  @override
  Widget build(BuildContext context) {
    final scanningIps = context.ref.watch(nearbyDevicesProvider.select((s) => s.runningIps));
    return RotatingWidget(
      duration: const Duration(seconds: 2),
      spinning: scanningIps.contains(ip),
      reverse: true,
      child: const Icon(Icons.sync_rounded),
    );
  }
}

class _SendModeActionButton extends StatelessWidget {
  final double size;
  final void Function(SendMode mode) onSelect;

  const _SendModeActionButton({required this.size, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: YunSurface(
        radius: size / 2,
        padding: EdgeInsets.zero,
        child: PopupMenuButton<int>(
          tooltip: t.sendTab.sendMode,
          offset: const Offset(0, 42),
          onSelected: (mode) async {
            switch (mode) {
              case 0:
                onSelect(SendMode.single);
                break;
              case 1:
                onSelect(SendMode.multiple);
                break;
              case 2:
                onSelect(SendMode.link);
                break;
              case -1:
                await showDialog(context: context, builder: (_) => const SendModeHelpDialog());
                break;
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(
              value: 0,
              child: _ModeMenuRow(mode: SendMode.single, label: t.sendTab.sendModes.single),
            ),
            PopupMenuItem(
              value: 1,
              child: _ModeMenuRow(mode: SendMode.multiple, label: t.sendTab.sendModes.multiple),
            ),
            PopupMenuItem(
              value: 2,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(width: 24),
                  const SizedBox(width: 10),
                  Text(t.sendTab.sendModes.link),
                ],
              ),
            ),
            const PopupMenuDivider(),
            PopupMenuItem(
              value: -1,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.help_outline_rounded),
                  const SizedBox(width: 10),
                  Text(t.sendTab.sendModeHelp),
                ],
              ),
            ),
          ],
          child: Center(
            child: Icon(Icons.more_vert_rounded, size: size * 0.48, color: YunColors.primaryOf(context)),
          ),
        ),
      ),
    );
  }
}

class _ModeMenuRow extends StatelessWidget {
  final SendMode mode;
  final String label;

  const _ModeMenuRow({required this.mode, required this.label});

  @override
  Widget build(BuildContext context) {
    final sendMode = context.ref.watch(settingsProvider.select((s) => s.sendMode));
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.check_circle_rounded,
          color: sendMode == mode ? YunColors.primaryOf(context) : Colors.transparent,
        ),
        const SizedBox(width: 10),
        Text(label),
      ],
    );
  }
}

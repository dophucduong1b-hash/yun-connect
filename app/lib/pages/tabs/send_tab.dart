import 'package:flutter/material.dart';
import 'package:localsend_app/config/theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/send_mode.dart';
import 'package:localsend_app/pages/device_details_page.dart';
import 'package:localsend_app/pages/selected_files_page.dart';
import 'package:localsend_app/pages/tabs/send_tab_vm.dart';
import 'package:localsend_app/pages/troubleshoot_page.dart';
import 'package:localsend_app/pages/web_share_page.dart';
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
            final double headerBtnSize = isMobile ? 36 : 42;

            final sourceOptions = _primarySourceOptions();
            final extraOptions = pickerOptions.where((opt) => !sourceOptions.contains(opt)).toList(growable: false);

            Widget buildSourcePillsRow(double height) {
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < sourceOptions.length; i++) ...[
                      if (i > 0) SizedBox(width: isDesktop ? 8 : 10),
                      _SourcePillButton(
                        option: sourceOptions[i],
                        icon: _sourceIcon(sourceOptions[i]),
                        height: height,
                        onTap: () async => ref.global.dispatchAsync(
                          PickFileAction(
                            option: sourceOptions[i],
                            context: context,
                          ),
                        ),
                      ),
                    ],
                    if (extraOptions.isNotEmpty) ...[
                      SizedBox(width: isDesktop ? 8 : 10),
                      YunCircularHeaderButton(
                        size: height,
                        icon: Icons.add_rounded,
                        tooltip: t.general.add,
                        onPressed: () => AddFileDialog.open(context: context, options: pickerOptions),
                      ),
                    ],
                  ],
                ),
              );
            }

            final headerActions = <Widget>[
              _ScanActionButton(ips: vm.localIps, size: headerBtnSize),
              YunCircularHeaderButton(
                size: headerBtnSize,
                icon: Icons.add_link_rounded,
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
                  centerChild: isDesktop ? buildSourcePillsRow(50) : null,
                  leadingActions: headerActions,
                  showStatusPill: isDesktop || isTablet,
                  showHistoryButton: isDesktop || isTablet,
                ),
                Expanded(
                  child: isTablet
                      ? Padding(
                          padding: const EdgeInsets.fromLTRB(32, 12, 32, 104),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  children: [
                                    Expanded(child: radarOrbit),
                                    const SizedBox(height: 14),
                                    buildSourcePillsRow(52),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 24),
                              SizedBox(
                                width: 310,
                                child: _TabletSendingPanel(vm: vm),
                              ),
                            ],
                          ),
                        )
                      : isMobile
                          ? Column(
                              children: [
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 12),
                                    child: radarOrbit,
                                  ),
                                ),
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
                                Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    16,
                                    4,
                                    16,
                                    MediaQuery.paddingOf(context).bottom + 96,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (extraOptions.isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(bottom: 8),
                                          child: Row(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              for (var i = 0; i < extraOptions.length; i++) ...[
                                                if (i > 0) const SizedBox(width: 8),
                                                YunSurface(
                                                  radius: 18,
                                                  elevated: false,
                                                  fill: YunColors.primaryTintOf(context),
                                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                                  onTap: () async => ref.global.dispatchAsync(
                                                    PickFileAction(option: extraOptions[i], context: context),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        extraOptions[i].icon,
                                                        size: 15,
                                                        color: YunColors.iconBlueOf(context),
                                                      ),
                                                      const SizedBox(width: 5),
                                                      Text(
                                                        extraOptions[i].label,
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
                                            ],
                                          ),
                                        ),
                                      Row(
                                        children: [
                                          for (var i = 0; i < sourceOptions.length; i++) ...[
                                            if (i > 0) const SizedBox(width: 10),
                                            Expanded(
                                              child: _MobileActionCard(
                                                icon: _sourceIcon(sourceOptions[i]),
                                                label: sourceOptions[i].label,
                                                onTap: () async => ref.global.dispatchAsync(
                                                  PickFileAction(
                                                    option: sourceOptions[i],
                                                    context: context,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            )
                          : Padding(
                              padding: const EdgeInsets.fromLTRB(32, 8, 32, 108),
                              child: Column(
                                children: [
                                  Expanded(child: Center(child: radarOrbit)),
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

  IconData _sourceIcon(FilePickerOption option) {
    return switch (option) {
      FilePickerOption.file => Icons.insert_drive_file_outlined,
      FilePickerOption.folder => Icons.folder_outlined,
      FilePickerOption.text => Icons.text_fields_rounded,
      FilePickerOption.clipboard => Icons.content_paste_rounded,
      _ => option.icon,
    };
  }
}

class _SourcePillButton extends StatelessWidget {
  final FilePickerOption option;
  final IconData icon;
  final double height;
  final VoidCallback onTap;

  const _SourcePillButton({
    required this.option,
    required this.icon,
    required this.height,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: YunSurface(
        radius: 26,
        borderWidth: 1.4,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        onTap: onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 18,
              color: YunColors.iconBlueOf(context),
            ),
            const SizedBox(width: 7),
            Text(
              option.label,
              style: TextStyle(
                fontSize: 14,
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

class _MobileActionCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _MobileActionCard({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return YunSurface(
      radius: 24,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: YunColors.primarySoftOf(context),
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: 19,
              color: YunColors.iconBlueOf(context),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: YunColors.textOf(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabletSendingPanel extends StatelessWidget {
  final SendTabVm vm;

  const _TabletSendingPanel({required this.vm});

  @override
  Widget build(BuildContext context) {
    final ref = context.ref;
    final totalSize = vm.selectedFiles.fold<int>(0, (prev, curr) => prev + curr.size);
    final textColor = YunColors.textOf(context);
    final mutedColor = YunColors.textMutedOf(context);
    final primarySoftColor = YunColors.primarySoftOf(context);

    return YunSurface(
      radius: 32,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  t.sendTab.selection.title,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
              ),
              if (vm.selectedFiles.isNotEmpty)
                TextButton(
                  onPressed: () => ref.redux(selectedSendingFilesProvider).dispatch(ClearSelectionAction()),
                  child: Text(t.general.close),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  vm.selectedFiles.isEmpty
                      ? t.sendTab.placeItems
                      : '${t.sendTab.selection.files(files: vm.selectedFiles.length)} · ${totalSize.asReadableFileSize}',
                  style: TextStyle(fontSize: 12.5, color: mutedColor, fontWeight: FontWeight.w500),
                ),
              ),
              if (vm.sendMode == SendMode.multiple)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: primarySoftColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    t.sendTab.sendModes.multiple,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: YunColors.primaryOf(context),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: vm.selectedFiles.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: primarySoftColor,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.upload_file_rounded,
                            color: YunColors.iconBlueOf(context),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          t.sendTab.placeItems,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: mutedColor,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: () => AddFileDialog.open(context: context, options: pickerOptions),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: Text(t.general.add),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    itemCount: vm.selectedFiles.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final file = vm.selectedFiles[index];
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: YunColors.surfaceSoftOf(context),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: YunColors.dividerOf(context)),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 36,
                              height: 36,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(11),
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
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: textColor,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    file.size.asReadableFileSize,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 12, color: mutedColor),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: Icon(Icons.close_rounded, size: 16, color: mutedColor),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints.tightFor(width: 28, height: 28),
                              onPressed: () => ref.redux(selectedSendingFilesProvider).dispatch(RemoveSelectedFileAction(index)),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          if (vm.selectedFiles.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async => context.push(() => WebSharePage(files: vm.selectedFiles)),
                    icon: const Icon(Icons.qr_code_2_rounded, size: 17),
                    label: Text(
                      t.sendTab.sendModes.link,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: t.general.edit,
                  onPressed: () async => context.push(() => const SelectedFilesPage()),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                ),
                const SizedBox(width: 4),
                IconButton.filled(
                  tooltip: t.general.add,
                  onPressed: () => AddFileDialog.open(context: context, options: pickerOptions),
                  icon: const Icon(Icons.add_rounded, size: 18),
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
                child: Icon(Icons.refresh_rounded, size: size * 0.48, color: iconColor),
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
              child: Icon(Icons.refresh_rounded, size: size * 0.48, color: iconColor),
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
      child: const Icon(Icons.refresh_rounded),
    );
  }
}

class _SendModeActionButton extends StatelessWidget {
  final double size;
  final void Function(SendMode mode) onSelect;

  const _SendModeActionButton({required this.size, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final sendMode = context.ref.watch(settingsProvider.select((s) => s.sendMode));
    final isHighlight = sendMode != SendMode.single;
    return SizedBox(
      width: size,
      height: size,
      child: YunSurface(
        radius: size / 2,
        fill: isHighlight ? YunColors.primarySoftOf(context) : null,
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
            child: Icon(
              Icons.layers_outlined,
              size: size * 0.48,
              color: YunColors.primaryOf(context),
            ),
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

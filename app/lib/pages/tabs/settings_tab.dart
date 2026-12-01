import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:localsend_app/config/theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/persistence/color_mode.dart';
import 'package:localsend_app/pages/about/about_page.dart';
import 'package:localsend_app/pages/changelog_page.dart';
import 'package:localsend_app/pages/settings/network_interfaces_page.dart';
import 'package:localsend_app/pages/tabs/settings_tab_controller.dart';
import 'package:localsend_app/pages/tabs/settings_tab_vm.dart';
import 'package:localsend_app/pages/troubleshoot_page.dart';
import 'package:localsend_app/provider/local_ip_provider.dart';
import 'package:localsend_app/provider/network/server/server_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_app/provider/version_provider.dart';
import 'package:localsend_app/util/alias_generator.dart';
import 'package:localsend_app/util/device_type_ext.dart';
import 'package:localsend_app/util/i18n.dart';
import 'package:localsend_app/util/ip_helper.dart';
import 'package:localsend_app/util/native/device_info_helper.dart';
import 'package:localsend_app/util/native/directories.dart';
import 'package:localsend_app/util/native/macos_channel.dart';
import 'package:localsend_app/util/native/open_folder.dart';
import 'package:localsend_app/util/native/pick_directory_path.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:localsend_app/widget/dialogs/encryption_disabled_notice.dart';
import 'package:localsend_app/widget/dialogs/pin_dialog.dart';
import 'package:localsend_app/widget/dialogs/quick_save_from_favorites_notice.dart';
import 'package:localsend_app/widget/dialogs/quick_save_notice.dart';
import 'package:localsend_app/widget/yun/yun_colors.dart';
import 'package:localsend_app/widget/yun/yun_header.dart';
import 'package:localsend_app/widget/yun/yun_radar_hub.dart';
import 'package:localsend_app/widget/yun/yun_surface.dart';
import 'package:localsend_app/widget/yun/yun_switch.dart';
import 'package:localsend_isolates/constants.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ViewModelBuilder(
      provider: (ref) => settingsTabControllerProvider,
      builder: (context, vm) {
        final ref = context.ref;
        final localIps = ref.watch(localIpProvider.select((s) => s.localIps));
        final versionAsync = ref.watch(versionProvider);
        final versionLabel = versionAsync.maybeWhen(
          data: (v) => 'v${v.version}',
          orElse: () => 'v3.0.0',
        );
        final shortIds = localIps.map((ip) => '#${ip.visualId}').toSet().join(' ');
        final protocolLabel = vm.settings.https ? 'HTTPS' : 'HTTP';
        final identitySubtitle = shortIds.isNotEmpty ? '$protocolLabel · $shortIds' : protocolLabel;

        return LayoutBuilder(
          builder: (context, constraints) {
            final formFactor = YunFormFactorScope.resolve(context, constraints.maxWidth);
            final isTablet = formFactor == YunFormFactor.tablet;
            final isDesktop = formFactor == YunFormFactor.desktop;
            final isMobile = formFactor == YunFormFactor.mobile;
            final hPad = isMobile ? 16.0 : 32.0;

            final deviceIdentityPanel = Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                YunRadarHub(
                  icon: vm.deviceInfo.deviceType.icon,
                  active: vm.serverState != null,
                  pulse: false,
                  size: isTablet ? 136 : 112,
                  tooltip: t.settingsTab.network.alias,
                  onTap: () => _showAliasDialog(context, vm),
                ),
                const SizedBox(height: 12),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _showAliasDialog(context, vm),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            vm.serverState?.alias ?? vm.settings.alias,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: YunColors.textOf(context),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.edit_rounded,
                          size: 16,
                          color: YunColors.primaryOf(context),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  identitySubtitle,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: YunColors.textMutedOf(context),
                  ),
                ),
              ],
            );

            final settingsSections = <Widget>[
              _YunzySettingsCard(
                title: t.settingsTab.general.title,
                rows: [
                  _YunzySettingsRow(
                    icon: Icons.palette_outlined,
                    label: t.settingsTab.general.brightness,
                    value: vm.settings.theme.humanName,
                    showChevron: true,
                    onTap: () => _showThemeDialog(context, vm),
                  ),
                  _YunzySettingsRow(
                    icon: Icons.translate_rounded,
                    label: t.settingsTab.general.language,
                    value: vm.settings.locale?.getLocaleName() ?? t.settingsTab.general.languageOptions.system,
                    showChevron: true,
                    onTap: () => vm.onTapLanguage(context),
                  ),
                  _YunzySettingsRow(
                    icon: Icons.animation_rounded,
                    label: t.settingsTab.general.animations,
                    trailing: YunSwitch(
                      value: vm.settings.enableAnimations,
                      onChanged: (b) async {
                        await ref.notifier(settingsProvider).setEnableAnimations(b);
                      },
                    ),
                    onTap: () async {
                      await ref.notifier(settingsProvider).setEnableAnimations(!vm.settings.enableAnimations);
                    },
                  ),
                  if (vm.advanced)
                    _YunzySettingsRow(
                      icon: Icons.color_lens_outlined,
                      label: t.settingsTab.general.color,
                      value: vm.settings.colorMode.humanName,
                      showChevron: true,
                      onTap: () => _showColorModeDialog(context, vm),
                    ),
                  if (checkPlatformIsDesktop()) ...[
                    _YunzySettingsRow(
                      icon: Icons.push_pin_outlined,
                      label: t.settingsTab.general.alwaysOnTop,
                      subtitle: checkPlatformIsNotWaylandDesktop() ? null : t.settingsTab.general.alwaysOnTopUnavailable,
                      trailing: YunSwitch(
                        value: checkPlatformIsNotWaylandDesktop() && vm.settings.alwaysOnTop,
                        onChanged: checkPlatformIsNotWaylandDesktop()
                            ? (b) async {
                                await ref.notifier(settingsProvider).setAlwaysOnTop(b);
                              }
                            : null,
                      ),
                      onTap: checkPlatformIsNotWaylandDesktop()
                          ? () async {
                              await ref.notifier(settingsProvider).setAlwaysOnTop(!vm.settings.alwaysOnTop);
                            }
                          : null,
                    ),
                    if (vm.advanced && checkPlatformIsNotWaylandDesktop())
                      _YunzySettingsRow(
                        icon: Icons.crop_square_rounded,
                        label: defaultTargetPlatform == TargetPlatform.windows
                            ? t.settingsTab.general.saveWindowPlacementWindows
                            : t.settingsTab.general.saveWindowPlacement,
                        trailing: YunSwitch(
                          value: vm.settings.saveWindowPlacement,
                          onChanged: (b) async {
                            await ref.notifier(settingsProvider).setSaveWindowPlacement(b);
                          },
                        ),
                        onTap: () async {
                          await ref.notifier(settingsProvider).setSaveWindowPlacement(!vm.settings.saveWindowPlacement);
                        },
                      ),
                    if (checkPlatformHasTray())
                      _YunzySettingsRow(
                        icon: Icons.minimize_rounded,
                        label: t.settingsTab.general.minimizeToTray,
                        trailing: YunSwitch(
                          value: vm.settings.minimizeToTray,
                          onChanged: (b) async {
                            await ref.notifier(settingsProvider).setMinimizeToTray(b);
                          },
                        ),
                        onTap: () async {
                          await ref.notifier(settingsProvider).setMinimizeToTray(!vm.settings.minimizeToTray);
                        },
                      ),
                    _YunzySettingsRow(
                      icon: Icons.rocket_launch_outlined,
                      label: t.settingsTab.general.launchAtStartup,
                      trailing: YunSwitch(
                        value: vm.autoStart,
                        onChanged: (_) => vm.onToggleAutoStart(context),
                      ),
                      onTap: () => vm.onToggleAutoStart(context),
                    ),
                    if (vm.autoStart)
                      _YunzySettingsRow(
                        icon: Icons.visibility_off_outlined,
                        label: t.settingsTab.general.launchMinimized,
                        trailing: YunSwitch(
                          value: vm.autoStartLaunchHidden,
                          onChanged: (_) => vm.onToggleAutoStartLaunchHidden(context),
                        ),
                        onTap: () => vm.onToggleAutoStartLaunchHidden(context),
                      ),
                    if (vm.advanced && checkPlatform([TargetPlatform.windows]))
                      _YunzySettingsRow(
                        icon: Icons.menu_open_rounded,
                        label: t.settingsTab.general.showInContextMenu,
                        trailing: YunSwitch(
                          value: vm.showInContextMenu,
                          onChanged: (_) => vm.onToggleShowInContextMenu(context),
                        ),
                        onTap: () => vm.onToggleShowInContextMenu(context),
                      ),
                    if (vm.advanced && checkPlatform([TargetPlatform.linux]))
                      _YunzySettingsRow(
                        icon: Icons.display_settings_outlined,
                        label: t.settingsTab.general.softwareRendering,
                        subtitle: t.settingsTab.general.softwareRenderingDescription,
                        trailing: YunSwitch(
                          value: vm.softwareRendering,
                          onChanged: (_) => vm.onToggleSoftwareRendering(context),
                        ),
                        onTap: () => vm.onToggleSoftwareRendering(context),
                      ),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              _YunzySettingsCard(
                title: t.settingsTab.receive.title,
                rows: [
                  _YunzySettingsRow(
                    icon: Icons.bolt_rounded,
                    label: t.settingsTab.receive.quickSave,
                    trailing: YunSwitch(
                      value: vm.settings.quickSave,
                      onChanged: (b) async {
                        final old = vm.settings.quickSave;
                        await ref.notifier(settingsProvider).setQuickSave(b);
                        if (b) {
                          await ref.notifier(settingsProvider).setQuickSaveFromFavorites(false);
                        }
                        if (!old && b && context.mounted) {
                          await QuickSaveNotice.open(context);
                        }
                      },
                    ),
                    onTap: () async {
                      final next = !vm.settings.quickSave;
                      await ref.notifier(settingsProvider).setQuickSave(next);
                      if (next) {
                        await ref.notifier(settingsProvider).setQuickSaveFromFavorites(false);
                        if (context.mounted) {
                          await QuickSaveNotice.open(context);
                        }
                      }
                    },
                  ),
                  _YunzySettingsRow(
                    icon: Icons.favorite_outline_rounded,
                    label: t.settingsTab.receive.quickSaveFromFavorites,
                    trailing: YunSwitch(
                      value: vm.settings.quickSaveFromFavorites,
                      onChanged: (b) async {
                        final old = vm.settings.quickSaveFromFavorites;
                        await ref.notifier(settingsProvider).setQuickSaveFromFavorites(b);
                        if (b) {
                          await ref.notifier(settingsProvider).setQuickSave(false);
                        }
                        if (!old && b && context.mounted) {
                          await QuickSaveFromFavoritesNotice.open(context);
                        }
                      },
                    ),
                    onTap: () async {
                      final next = !vm.settings.quickSaveFromFavorites;
                      await ref.notifier(settingsProvider).setQuickSaveFromFavorites(next);
                      if (next) {
                        await ref.notifier(settingsProvider).setQuickSave(false);
                        if (context.mounted) {
                          await QuickSaveFromFavoritesNotice.open(context);
                        }
                      }
                    },
                  ),
                  _YunzySettingsRow(
                    icon: Icons.pin_outlined,
                    label: t.settingsTab.receive.requirePin,
                    trailing: YunSwitch(
                      value: vm.settings.receivePin != null,
                      onChanged: (_) => _togglePin(context, ref, vm),
                    ),
                    onTap: () => _togglePin(context, ref, vm),
                  ),
                  if (checkPlatformWithFileSystem())
                    _YunzySettingsRow(
                      icon: Icons.folder_outlined,
                      label: t.settingsTab.receive.destination,
                      value: _formatDestination(vm.settings.destination),
                      showChevron: true,
                      onTap: () => _showSaveFolderDialog(context, ref, vm),
                    ),
                  if (checkPlatformWithGallery())
                    _YunzySettingsRow(
                      icon: Icons.photo_library_outlined,
                      label: t.settingsTab.receive.saveToGallery,
                      trailing: YunSwitch(
                        value: vm.settings.saveToGallery,
                        onChanged: (b) async {
                          await ref.notifier(settingsProvider).setSaveToGallery(b);
                        },
                      ),
                      onTap: () async {
                        await ref.notifier(settingsProvider).setSaveToGallery(!vm.settings.saveToGallery);
                      },
                    ),
                  _YunzySettingsRow(
                    icon: Icons.download_done_rounded,
                    label: t.settingsTab.receive.autoFinish,
                    trailing: YunSwitch(
                      value: vm.settings.autoFinish,
                      onChanged: (b) async {
                        await ref.notifier(settingsProvider).setAutoFinish(b);
                      },
                    ),
                    onTap: () async {
                      await ref.notifier(settingsProvider).setAutoFinish(!vm.settings.autoFinish);
                    },
                  ),
                  _YunzySettingsRow(
                    icon: Icons.history_rounded,
                    label: t.settingsTab.receive.saveToHistory,
                    trailing: YunSwitch(
                      value: vm.settings.saveToHistory,
                      onChanged: (b) async {
                        await ref.notifier(settingsProvider).setSaveToHistory(b);
                      },
                    ),
                    onTap: () async {
                      await ref.notifier(settingsProvider).setSaveToHistory(!vm.settings.saveToHistory);
                    },
                  ),
                  if (vm.advanced)
                    _YunzySettingsRow(
                      icon: Icons.verified_outlined,
                      label: t.settingsTab.receive.verifyChecksums,
                      trailing: YunSwitch(
                        value: vm.settings.verifyChecksums,
                        onChanged: (b) async {
                          await ref.notifier(settingsProvider).setVerifyChecksums(b);
                          if (ref.read(serverProvider) != null) {
                            await ref.notifier(serverProvider).restartServerFromSettings();
                          }
                        },
                      ),
                      onTap: () async {
                        await ref.notifier(settingsProvider).setVerifyChecksums(!vm.settings.verifyChecksums);
                        if (ref.read(serverProvider) != null) {
                          await ref.notifier(serverProvider).restartServerFromSettings();
                        }
                      },
                    ),
                ],
              ),
              if (vm.advanced) ...[
                const SizedBox(height: 16),
                _YunzySettingsCard(
                  title: t.settingsTab.send.title,
                  rows: [
                    _YunzySettingsRow(
                      icon: Icons.link_rounded,
                      label: t.settingsTab.send.shareViaLinkAutoAccept,
                      trailing: YunSwitch(
                        value: vm.settings.shareViaLinkAutoAccept,
                        onChanged: (b) async {
                          await ref.notifier(settingsProvider).setShareViaLinkAutoAccept(b);
                        },
                      ),
                      onTap: () async {
                        await ref.notifier(settingsProvider).setShareViaLinkAutoAccept(!vm.settings.shareViaLinkAutoAccept);
                      },
                    ),
                    _YunzySettingsRow(
                      icon: Icons.fingerprint_rounded,
                      label: t.settingsTab.send.createChecksums,
                      trailing: YunSwitch(
                        value: vm.settings.createChecksums,
                        onChanged: (b) async {
                          await ref.notifier(settingsProvider).setCreateChecksums(b);
                        },
                      ),
                      onTap: () async {
                        await ref.notifier(settingsProvider).setCreateChecksums(!vm.settings.createChecksums);
                      },
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              _YunzySettingsCard(
                title: t.settingsTab.network.title,
                headerBanner: (vm.serverState != null &&
                        (vm.serverState!.alias != vm.settings.alias ||
                            vm.serverState!.port != vm.settings.port ||
                            vm.serverState!.https != vm.settings.https))
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 4),
                        child: Text(
                          t.settingsTab.network.needRestart,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Theme.of(context).colorScheme.warning,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                    : null,
                footerBanner: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (vm.settings.port != defaultPort)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 6, 18, 10),
                        child: Text(
                          t.settingsTab.network.portWarning(defaultPort: defaultPort),
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: YunColors.textMutedOf(context)),
                        ),
                      ),
                    if (vm.settings.multicastGroup != defaultMulticastGroup)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                        child: Text(
                          t.settingsTab.network.multicastGroupWarning(defaultMulticast: defaultMulticastGroup),
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: YunColors.textMutedOf(context)),
                        ),
                      ),
                  ],
                ),
                rows: [
                  _YunzySettingsRow(
                    icon: Icons.dns_outlined,
                    label: '${t.settingsTab.network.server}${vm.serverState == null ? ' (${t.general.offline})' : ''}',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (vm.serverState == null)
                          _CircleActionIcon(
                            icon: Icons.play_arrow_rounded,
                            tooltip: t.general.start,
                            onTap: () => vm.onTapStartServer(context),
                          )
                        else
                          _CircleActionIcon(
                            icon: Icons.refresh_rounded,
                            tooltip: t.general.restart,
                            onTap: () => vm.onTapRestartServer(context),
                          ),
                        const SizedBox(width: 8),
                        _CircleActionIcon(
                          icon: Icons.stop_rounded,
                          tooltip: t.general.stop,
                          enabled: vm.serverState != null,
                          onTap: vm.serverState == null ? null : vm.onTapStopServer,
                        ),
                      ],
                    ),
                  ),
                  _YunzySettingsRow(
                    icon: Icons.shield_outlined,
                    label: t.settingsTab.network.encryption,
                    trailing: YunSwitch(
                      value: vm.settings.https,
                      onChanged: (b) async {
                        final old = vm.settings.https;
                        await ref.notifier(settingsProvider).setHttps(b);
                        if (old && !b && context.mounted) {
                          await EncryptionDisabledNotice.open(context);
                        }
                      },
                    ),
                    onTap: () async {
                      final old = vm.settings.https;
                      await ref.notifier(settingsProvider).setHttps(!old);
                      if (old && context.mounted) {
                        await EncryptionDisabledNotice.open(context);
                      }
                    },
                  ),
                  _YunzySettingsRow(
                    icon: Icons.badge_outlined,
                    label: t.settingsTab.network.alias,
                    value: vm.settings.alias,
                    showChevron: true,
                    onTap: () => _showAliasDialog(context, vm),
                  ),
                  _YunzySettingsRow(
                    icon: Icons.lan_outlined,
                    label: t.settingsTab.network.port,
                    value: '${vm.settings.port}',
                    monospaceValue: true,
                    showChevron: vm.advanced,
                    onTap: vm.advanced ? () => _showPortDialog(context, vm) : null,
                  ),
                  if (vm.advanced) ...[
                    _YunzySettingsRow(
                      icon: Icons.wifi_tethering_rounded,
                      label: t.settingsTab.network.network,
                      value: (vm.settings.networkWhitelist != null || vm.settings.networkBlacklist != null)
                          ? t.settingsTab.network.networkOptions.filtered
                          : t.settingsTab.network.networkOptions.all,
                      showChevron: true,
                      onTap: () async => await context.push(() => const NetworkInterfacesPage()),
                    ),
                    _YunzySettingsRow(
                      icon: vm.deviceInfo.deviceType.icon,
                      label: t.settingsTab.network.deviceType,
                      value: vm.deviceInfo.deviceType.name,
                      showChevron: true,
                      onTap: () => _showDeviceTypeDialog(context, ref, vm.deviceInfo.deviceType),
                    ),
                    _YunzySettingsRow(
                      icon: Icons.devices_other_rounded,
                      label: t.settingsTab.network.deviceModel,
                      value: vm.deviceInfo.deviceModel ?? '-',
                      showChevron: true,
                      onTap: () => _showTextSettingDialog(
                        context,
                        title: t.settingsTab.network.deviceModel,
                        initialValue: vm.deviceModelController.text,
                        onSave: (s) async {
                          vm.deviceModelController.text = s;
                          await ref.notifier(settingsProvider).setDeviceModel(s);
                        },
                      ),
                    ),
                    _YunzySettingsRow(
                      icon: Icons.timer_outlined,
                      label: t.settingsTab.network.discoveryTimeout,
                      value: '${vm.settings.discoveryTimeout}',
                      monospaceValue: true,
                      showChevron: true,
                      onTap: () => _showTextSettingDialog(
                        context,
                        title: t.settingsTab.network.discoveryTimeout,
                        initialValue: vm.timeoutController.text,
                        keyboardType: TextInputType.number,
                        onSave: (s) async {
                          final timeout = int.tryParse(s);
                          if (timeout != null) {
                            vm.timeoutController.text = s;
                            await ref.notifier(settingsProvider).setDiscoveryTimeout(timeout);
                          }
                        },
                      ),
                    ),
                    _YunzySettingsRow(
                      icon: Icons.hub_outlined,
                      label: t.settingsTab.network.multicastGroup,
                      value: vm.settings.multicastGroup,
                      monospaceValue: true,
                      showChevron: true,
                      onTap: () => _showTextSettingDialog(
                        context,
                        title: t.settingsTab.network.multicastGroup,
                        initialValue: vm.multicastController.text,
                        onSave: (s) async {
                          vm.multicastController.text = s;
                          await ref.notifier(settingsProvider).setMulticastGroup(s);
                        },
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              _YunzySettingsCard(
                title: t.settingsTab.other.title,
                rows: [
                  _YunzySettingsRow(
                    icon: Icons.tune_rounded,
                    label: t.settingsTab.advancedSettings,
                    trailing: YunSwitch(
                      value: vm.advanced,
                      onChanged: (b) async {
                        vm.onTapAdvanced(b);
                        await ref.notifier(settingsProvider).setAdvancedSettingsEnabled(b);
                      },
                    ),
                    onTap: () async {
                      final next = !vm.advanced;
                      vm.onTapAdvanced(next);
                      await ref.notifier(settingsProvider).setAdvancedSettingsEnabled(next);
                    },
                  ),
                  _YunzySettingsRow(
                    icon: Icons.build_circle_outlined,
                    label: t.troubleshootPage.title,
                    showChevron: true,
                    onTap: () async => await context.push(() => const TroubleshootPage()),
                  ),
                  _YunzySettingsRow(
                    icon: Icons.history_edu_rounded,
                    label: t.changelogPage.title,
                    showChevron: true,
                    onTap: () async => await context.push(() => const ChangelogPage()),
                  ),
                  _YunzySettingsRow(
                    icon: Icons.info_outline_rounded,
                    label: t.aboutPage.title,
                    showChevron: true,
                    onTap: () async => await context.push(() => const AboutPage()),
                  ),
                ],
              ),
            ];

            final footerLabel = Text(
              'YunConnect $versionLabel · by Yunzy',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: YunColors.textMutedOf(context),
              ),
            );

            return Column(
              children: [
                YunHeader(
                  title: t.settingsTab.title,
                  formFactor: formFactor,
                ),
                Expanded(
                  child: isTablet
                      ? Padding(
                          padding: const EdgeInsets.fromLTRB(32, 12, 32, 108),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 940),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 300,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        deviceIdentityPanel,
                                        const SizedBox(height: 16),
                                        footerLabel,
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 28),
                                  Expanded(
                                    child: SingleChildScrollView(
                                      padding: const EdgeInsets.symmetric(vertical: 4),
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(maxWidth: 600),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.stretch,
                                          children: settingsSections,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                      : SingleChildScrollView(
                          padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 112),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(maxWidth: isDesktop ? 560 : 460),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  deviceIdentityPanel,
                                  const SizedBox(height: 20),
                                  ...settingsSections,
                                  const SizedBox(height: 18),
                                  footerLabel,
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
      },
    );
  }

  String _formatDestination(String? customDir) {
    if (customDir == null || customDir.trim().isEmpty) {
      return t.settingsTab.receive.downloads;
    }
    final normalized = customDir.replaceAll('\\', '/');
    final parts = normalized.split('/').where((e) => e.isNotEmpty).toList();
    if (parts.length <= 2) return customDir;
    return '.../${parts[parts.length - 2]}/${parts.last}';
  }

  Future<void> _togglePin(BuildContext context, Ref ref, SettingsTabVm vm) async {
    final currentPIN = vm.settings.receivePin;
    if (currentPIN != null) {
      await ref.notifier(settingsProvider).setReceivePin(null);
    } else {
      final String? newPin = await showDialog<String>(
        context: context,
        builder: (_) => const PinDialog(
          obscureText: false,
          generateRandom: false,
        ),
      );
      if (newPin != null && newPin.isNotEmpty) {
        await ref.notifier(settingsProvider).setReceivePin(newPin);
      }
    }
    if (ref.read(serverProvider) != null) {
      await ref.notifier(serverProvider).restartServerFromSettings();
    }
  }

  Future<void> _showAliasDialog(BuildContext context, SettingsTabVm vm) async {
    final controller = TextEditingController(text: vm.settings.alias);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t.settingsTab.network.alias),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: controller,
              autofocus: true,
              onSubmitted: (val) => Navigator.of(dialogContext).pop(val.trim()),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: () {
                    controller.text = generateRandomAlias();
                  },
                  icon: const Icon(Icons.casino_rounded, size: 18),
                  label: Text(t.settingsTab.network.generateRandomAlias),
                ),
                TextButton.icon(
                  onPressed: () async {
                    final systemName = await getDeviceName();
                    if (systemName != null && dialogContext.mounted) {
                      controller.text = systemName;
                    }
                  },
                  icon: const Icon(Icons.desktop_windows_rounded, size: 18),
                  label: Text(t.settingsTab.network.useSystemName),
                ),
              ],
            ),
          ],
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
    if (result != null && result.isNotEmpty && context.mounted) {
      vm.aliasController.text = result;
      await context.ref.notifier(settingsProvider).setAlias(result);
    }
  }

  Future<void> _showSaveFolderDialog(BuildContext context, Ref ref, SettingsTabVm vm) async {
    final currentDir = vm.settings.destination;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t.settingsTab.receive.destination),
        content: Text(currentDir ?? t.settingsTab.receive.downloads),
        actions: [
          if (currentDir != null && currentDir.isNotEmpty)
            TextButton(
              onPressed: () async {
                await ref.notifier(settingsProvider).setDestination(null);
                if (defaultTargetPlatform == TargetPlatform.macOS) {
                  await removeExistingDestinationAccess();
                }
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop();
                }
              },
              child: Text(t.general.reset),
            ),
          if (!checkPlatform([TargetPlatform.iOS]))
            TextButton(
              onPressed: () async {
                final dir = currentDir ?? await getDefaultDestinationDirectory();
                if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                await openFolder(folderPath: dir);
              },
              child: Text(t.receiveHistoryPage.openFolder),
            ),
          FilledButton(
            onPressed: () async {
              final directory = await pickDirectoryPath();
              if (directory != null) {
                if (defaultTargetPlatform == TargetPlatform.macOS) {
                  await persistDestinationFolderAccess(directory);
                }
                await ref.notifier(settingsProvider).setDestination(directory);
              }
              if (dialogContext.mounted) Navigator.of(dialogContext).pop();
            },
            child: Text(t.general.edit),
          ),
        ],
      ),
    );
  }

  Future<void> _showThemeDialog(BuildContext context, SettingsTabVm vm) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Consumer(
        builder: (context, ref) {
          final currentTheme = ref.watch(settingsProvider.select((s) => s.theme));
          return AlertDialog(
            title: Text(t.settingsTab.general.brightness),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final mode in vm.themeModes)
                  ListTile(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    leading: Icon(
                      mode == ThemeMode.system
                          ? Icons.brightness_auto_rounded
                          : (mode == ThemeMode.light ? Icons.light_mode_rounded : Icons.dark_mode_rounded),
                      color: currentTheme == mode ? YunColors.primaryOf(context) : YunColors.textMutedOf(context),
                    ),
                    title: Text(mode.humanName),
                    trailing: currentTheme == mode ? Icon(Icons.check_rounded, color: YunColors.primaryOf(context)) : null,
                    onTap: () {
                      vm.onChangeTheme(context, mode);
                      Navigator.of(dialogContext).pop();
                    },
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showColorModeDialog(BuildContext context, SettingsTabVm vm) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t.settingsTab.general.color),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final mode in vm.colorModes)
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                title: Text(mode.humanName),
                trailing: vm.settings.colorMode == mode ? Icon(Icons.check_rounded, color: YunColors.primaryOf(context)) : null,
                onTap: () {
                  Navigator.of(dialogContext).pop();
                  vm.onChangeColorMode(context, mode);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _showDeviceTypeDialog(BuildContext context, Ref ref, DeviceType current) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t.settingsTab.network.deviceType),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final type in DeviceType.values)
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                leading: Icon(type.icon),
                title: Text(type.name),
                trailing: current == type ? Icon(Icons.check_rounded, color: YunColors.primaryOf(context)) : null,
                onTap: () async {
                  await ref.notifier(settingsProvider).setDeviceType(type);
                  if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _showPortDialog(BuildContext context, SettingsTabVm vm) async {
    await _showTextSettingDialog(
      context,
      title: t.settingsTab.network.port,
      initialValue: vm.portController.text,
      keyboardType: TextInputType.number,
      onSave: (s) async {
        final port = int.tryParse(s);
        if (port != null) {
          vm.portController.text = s;
          await context.ref.notifier(settingsProvider).setPort(port);
        }
      },
    );
  }

  Future<void> _showTextSettingDialog(
    BuildContext context, {
    required String title,
    required String initialValue,
    TextInputType? keyboardType,
    required Future<void> Function(String value) onSave,
  }) async {
    final controller = TextEditingController(text: initialValue);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: keyboardType,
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
    if (result != null && result.isNotEmpty) {
      await onSave(result);
    }
  }
}

class _YunzySettingsCard extends StatelessWidget {
  final String title;
  final List<Widget> rows;
  final Widget? headerBanner;
  final Widget? footerBanner;

  const _YunzySettingsCard({
    required this.title,
    required this.rows,
    this.headerBanner,
    this.footerBanner,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 12, bottom: 8),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
              color: YunColors.textMutedOf(context),
            ),
          ),
        ),
        YunSurface(
          radius: 28,
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ?headerBanner,
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) const _YunzySettingsDivider(),
                rows[i],
              ],
              ?footerBanner,
            ],
          ),
        ),
      ],
    );
  }
}

class _YunzySettingsDivider extends StatelessWidget {
  const _YunzySettingsDivider();

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      thickness: 1,
      indent: 68,
      endIndent: 18,
      color: YunColors.dividerOf(context),
    );
  }
}

class _YunzySettingsRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? subtitle;
  final String? value;
  final Widget? trailing;
  final bool showChevron;
  final bool monospaceValue;
  final VoidCallback? onTap;

  const _YunzySettingsRow({
    required this.icon,
    required this.label,
    this.subtitle,
    this.value,
    this.trailing,
    this.showChevron = false,
    this.monospaceValue = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = YunColors.textOf(context);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: YunColors.primarySoftOf(context),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  icon,
                  size: 19,
                  color: YunColors.iconBlueOf(context),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: textColor,
                      ),
                    ),
                    if (subtitle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          subtitle!,
                          style: TextStyle(
                            fontSize: 12,
                            color: YunColors.textMutedOf(context),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (trailing != null)
                trailing!
              else ...[
                if (value != null)
                  Flexible(
                    child: Text(
                      value!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontFamily: monospaceValue ? 'monospace' : null,
                        fontWeight: FontWeight.w500,
                        color: YunColors.textMutedOf(context),
                      ),
                    ),
                  ),
                if (showChevron) ...[
                  const SizedBox(width: 6),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 19,
                    color: YunColors.chevronOf(context),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CircleActionIcon extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback? onTap;

  const _CircleActionIcon({
    required this.icon,
    required this.tooltip,
    this.enabled = true,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.4,
        child: SizedBox(
          width: 36,
          height: 36,
          child: YunSurface(
            radius: 18,
            elevated: false,
            fill: YunColors.primarySoftOf(context),
            padding: EdgeInsets.zero,
            onTap: enabled ? onTap : null,
            child: Icon(icon, size: 19, color: YunColors.primaryOf(context)),
          ),
        ),
      ),
    );
  }
}

extension on ThemeMode {
  String get humanName {
    switch (this) {
      case ThemeMode.system:
        return t.settingsTab.general.brightnessOptions.system;
      case ThemeMode.light:
        return t.settingsTab.general.brightnessOptions.light;
      case ThemeMode.dark:
        return t.settingsTab.general.brightnessOptions.dark;
    }
  }
}

extension on ColorMode {
  String get humanName {
    return switch (this) {
      ColorMode.system => t.settingsTab.general.colorOptions.system,
      ColorMode.localsend => t.appName,
      ColorMode.oled => t.settingsTab.general.colorOptions.oled,
      ColorMode.yaru => 'Yaru',
      ColorMode.custom => t.settingsTab.general.colorOptions.custom,
    };
  }
}

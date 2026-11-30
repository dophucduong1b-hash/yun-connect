import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:localsend_app/config/theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/persistence/color_mode.dart';
import 'package:localsend_app/pages/about/about_page.dart';
import 'package:localsend_app/pages/changelog_page.dart';
import 'package:localsend_app/pages/donation/donation_page.dart';
import 'package:localsend_app/pages/settings/network_interfaces_page.dart';
import 'package:localsend_app/pages/tabs/settings_tab_controller.dart';
import 'package:localsend_app/pages/tabs/settings_tab_vm.dart';
import 'package:localsend_app/provider/network/server/server_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_app/provider/version_provider.dart';
import 'package:localsend_app/util/alias_generator.dart';
import 'package:localsend_app/util/device_type_ext.dart';
import 'package:localsend_app/util/i18n.dart';
import 'package:localsend_app/util/native/device_info_helper.dart';
import 'package:localsend_app/util/native/macos_channel.dart';
import 'package:localsend_app/util/native/pick_directory_path.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:localsend_app/widget/custom_dropdown_button.dart';
import 'package:localsend_app/widget/dialogs/encryption_disabled_notice.dart';
import 'package:localsend_app/widget/dialogs/pin_dialog.dart';
import 'package:localsend_app/widget/dialogs/quick_save_from_favorites_notice.dart';
import 'package:localsend_app/widget/dialogs/quick_save_notice.dart';
import 'package:localsend_app/widget/dialogs/text_field_tv.dart';
import 'package:localsend_app/widget/dialogs/text_field_with_actions.dart';
import 'package:localsend_app/widget/local_send_logo.dart';
import 'package:localsend_app/widget/yun/yun_colors.dart';
import 'package:localsend_app/widget/yun/yun_header.dart';
import 'package:localsend_app/widget/yun/yun_surface.dart';
import 'package:localsend_app/widget/yun/yun_switch.dart';
import 'package:localsend_isolates/constants.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ViewModelBuilder(
      provider: (ref) => settingsTabControllerProvider,
      builder: (context, vm) {
        final ref = context.ref;
        return LayoutBuilder(
          builder: (context, constraints) {
            final formFactor = YunFormFactorScope.resolve(context, constraints.maxWidth);
            final isMobile = formFactor == YunFormFactor.mobile;

            return Column(
              children: [
                YunHeader(
                  title: t.settingsTab.title,
                  formFactor: formFactor,
                ),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      isMobile ? 16 : 28,
                      16,
                      isMobile ? 16 : 28,
                      116,
                    ),
                    children: [
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 680),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _DeviceIdentityCard(vm: vm),
                              const SizedBox(height: 16),
                              _SettingsCard(
                                title: t.settingsTab.general.title,
                                children: [
                                  _YunEntryRow(
                                    label: t.settingsTab.general.brightness,
                                    child: _PickerPillButton(
                                      label: vm.settings.theme.humanName,
                                      onTap: () => _showThemeDialog(context, vm),
                                    ),
                                  ),
                                  _YunEntryRow(
                                    label: t.settingsTab.general.language,
                                    child: _PickerPillButton(
                                      label: vm.settings.locale?.getLocaleName() ?? t.settingsTab.general.languageOptions.system,
                                      onTap: () => vm.onTapLanguage(context),
                                    ),
                                  ),
                                  _YunToggleRow(
                                    label: t.settingsTab.general.animations,
                                    value: vm.settings.enableAnimations,
                                    onChanged: (b) async {
                                      await ref.notifier(settingsProvider).setEnableAnimations(b);
                                    },
                                  ),
                                  if (vm.advanced)
                                    _YunEntryRow(
                                      label: t.settingsTab.general.color,
                                      child: SizedBox(
                                        width: 150,
                                        child: CustomDropdownButton<ColorMode>(
                                          value: vm.settings.colorMode,
                                          items: vm.colorModes.map((colorMode) {
                                            return DropdownMenuItem(
                                              value: colorMode,
                                              alignment: Alignment.center,
                                              child: Text(colorMode.humanName, overflow: TextOverflow.ellipsis),
                                            );
                                          }).toList(),
                                          onChanged: (colorMode) => vm.onChangeColorMode(context, colorMode),
                                        ),
                                      ),
                                    ),
                                  if (checkPlatformIsDesktop()) ...[
                                    _YunToggleRow(
                                      label: t.settingsTab.general.alwaysOnTop,
                                      value: checkPlatformIsNotWaylandDesktop() && vm.settings.alwaysOnTop,
                                      description: checkPlatformIsNotWaylandDesktop() ? null : t.settingsTab.general.alwaysOnTopUnavailable,
                                      onChanged: checkPlatformIsNotWaylandDesktop()
                                          ? (b) async {
                                              await ref.notifier(settingsProvider).setAlwaysOnTop(b);
                                            }
                                          : null,
                                    ),
                                    if (vm.advanced && checkPlatformIsNotWaylandDesktop())
                                      _YunToggleRow(
                                        label: defaultTargetPlatform == TargetPlatform.windows
                                            ? t.settingsTab.general.saveWindowPlacementWindows
                                            : t.settingsTab.general.saveWindowPlacement,
                                        value: vm.settings.saveWindowPlacement,
                                        onChanged: (b) async {
                                          await ref.notifier(settingsProvider).setSaveWindowPlacement(b);
                                        },
                                      ),
                                    if (checkPlatformHasTray())
                                      _YunToggleRow(
                                        label: t.settingsTab.general.minimizeToTray,
                                        value: vm.settings.minimizeToTray,
                                        onChanged: (b) async {
                                          await ref.notifier(settingsProvider).setMinimizeToTray(b);
                                        },
                                      ),
                                    _YunToggleRow(
                                      label: t.settingsTab.general.launchAtStartup,
                                      value: vm.autoStart,
                                      onChanged: (_) => vm.onToggleAutoStart(context),
                                    ),
                                    if (vm.autoStart)
                                      _YunToggleRow(
                                        label: t.settingsTab.general.launchMinimized,
                                        value: vm.autoStartLaunchHidden,
                                        onChanged: (_) => vm.onToggleAutoStartLaunchHidden(context),
                                      ),
                                    if (vm.advanced && checkPlatform([TargetPlatform.windows]))
                                      _YunToggleRow(
                                        label: t.settingsTab.general.showInContextMenu,
                                        value: vm.showInContextMenu,
                                        onChanged: (_) => vm.onToggleShowInContextMenu(context),
                                      ),
                                    if (vm.advanced && checkPlatform([TargetPlatform.linux]))
                                      _YunToggleRow(
                                        label: t.settingsTab.general.softwareRendering,
                                        description: t.settingsTab.general.softwareRenderingDescription,
                                        value: vm.softwareRendering,
                                        onChanged: (_) => vm.onToggleSoftwareRendering(context),
                                      ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 16),
                              _SettingsCard(
                                title: t.settingsTab.receive.title,
                                children: [
                                  _YunToggleRow(
                                    label: t.settingsTab.receive.quickSave,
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
                                  _YunToggleRow(
                                    label: t.settingsTab.receive.quickSaveFromFavorites,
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
                                  _YunToggleRow(
                                    label: t.settingsTab.receive.requirePin,
                                    value: vm.settings.receivePin != null,
                                    onChanged: (b) async {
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
                                    },
                                  ),
                                  if (checkPlatformWithFileSystem())
                                    _YunEntryRow(
                                      label: t.settingsTab.receive.destination,
                                      child: _PickerPillButton(
                                        label: vm.settings.destination ?? t.settingsTab.receive.downloads,
                                        onTap: () async {
                                          if (vm.settings.destination != null) {
                                            await ref.notifier(settingsProvider).setDestination(null);
                                            if (defaultTargetPlatform == TargetPlatform.macOS) {
                                              await removeExistingDestinationAccess();
                                            }
                                            return;
                                          }
                                          final directory = await pickDirectoryPath();
                                          if (directory != null) {
                                            if (defaultTargetPlatform == TargetPlatform.macOS) {
                                              await persistDestinationFolderAccess(directory);
                                            }
                                            await ref.notifier(settingsProvider).setDestination(directory);
                                          }
                                        },
                                      ),
                                    ),
                                  if (checkPlatformWithGallery())
                                    _YunToggleRow(
                                      label: t.settingsTab.receive.saveToGallery,
                                      value: vm.settings.saveToGallery,
                                      onChanged: (b) async {
                                        await ref.notifier(settingsProvider).setSaveToGallery(b);
                                      },
                                    ),
                                  _YunToggleRow(
                                    label: t.settingsTab.receive.autoFinish,
                                    value: vm.settings.autoFinish,
                                    onChanged: (b) async {
                                      await ref.notifier(settingsProvider).setAutoFinish(b);
                                    },
                                  ),
                                  _YunToggleRow(
                                    label: t.settingsTab.receive.saveToHistory,
                                    value: vm.settings.saveToHistory,
                                    onChanged: (b) async {
                                      await ref.notifier(settingsProvider).setSaveToHistory(b);
                                    },
                                  ),
                                  if (vm.advanced)
                                    _YunToggleRow(
                                      label: t.settingsTab.receive.verifyChecksums,
                                      value: vm.settings.verifyChecksums,
                                      onChanged: (b) async {
                                        await ref.notifier(settingsProvider).setVerifyChecksums(b);
                                        if (ref.read(serverProvider) != null) {
                                          await ref.notifier(serverProvider).restartServerFromSettings();
                                        }
                                      },
                                    ),
                                ],
                              ),
                              if (vm.advanced) ...[
                                const SizedBox(height: 16),
                                _SettingsCard(
                                  title: t.settingsTab.send.title,
                                  children: [
                                    _YunToggleRow(
                                      label: t.settingsTab.send.shareViaLinkAutoAccept,
                                      value: vm.settings.shareViaLinkAutoAccept,
                                      onChanged: (b) async {
                                        await ref.notifier(settingsProvider).setShareViaLinkAutoAccept(b);
                                      },
                                    ),
                                    _YunToggleRow(
                                      label: t.settingsTab.send.createChecksums,
                                      value: vm.settings.createChecksums,
                                      onChanged: (b) async {
                                        await ref.notifier(settingsProvider).setCreateChecksums(b);
                                      },
                                    ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: 16),
                              _SettingsCard(
                                title: t.settingsTab.network.title,
                                children: [
                                  if (vm.serverState != null &&
                                      (vm.serverState!.alias != vm.settings.alias ||
                                          vm.serverState!.port != vm.settings.port ||
                                          vm.serverState!.https != vm.settings.https))
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 10),
                                      child: Text(
                                        t.settingsTab.network.needRestart,
                                        style: TextStyle(color: Theme.of(context).colorScheme.warning, fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                  _YunEntryRow(
                                    label: '${t.settingsTab.network.server}${vm.serverState == null ? ' (${t.general.offline})' : ''}',
                                    child: Row(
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
                                  _YunToggleRow(
                                    label: t.settingsTab.network.encryption,
                                    value: vm.settings.https,
                                    onChanged: (b) async {
                                      final old = vm.settings.https;
                                      await ref.notifier(settingsProvider).setHttps(b);
                                      if (old && !b && context.mounted) {
                                        await EncryptionDisabledNotice.open(context);
                                      }
                                    },
                                  ),
                                  if (vm.advanced) ...[
                                    _YunEntryRow(
                                      label: t.settingsTab.network.deviceType,
                                      child: SizedBox(
                                        width: 140,
                                        child: CustomDropdownButton<DeviceType>(
                                          value: vm.deviceInfo.deviceType,
                                          items: DeviceType.values.map((type) {
                                            return DropdownMenuItem(
                                              value: type,
                                              alignment: Alignment.center,
                                              child: Icon(type.icon),
                                            );
                                          }).toList(),
                                          onChanged: (type) async {
                                            await ref.notifier(settingsProvider).setDeviceType(type);
                                          },
                                        ),
                                      ),
                                    ),
                                    _YunEntryRow(
                                      label: t.settingsTab.network.deviceModel,
                                      child: SizedBox(
                                        width: 150,
                                        child: TextFieldTv(
                                          name: t.settingsTab.network.deviceModel,
                                          controller: vm.deviceModelController,
                                          onChanged: (s) async {
                                            await ref.notifier(settingsProvider).setDeviceModel(s);
                                          },
                                        ),
                                      ),
                                    ),
                                    _YunEntryRow(
                                      label: t.settingsTab.network.port,
                                      child: SizedBox(
                                        width: 120,
                                        child: TextFieldTv(
                                          name: t.settingsTab.network.port,
                                          controller: vm.portController,
                                          onChanged: (s) async {
                                            final port = int.tryParse(s);
                                            if (port != null) {
                                              await ref.notifier(settingsProvider).setPort(port);
                                            }
                                          },
                                        ),
                                      ),
                                    ),
                                    _YunEntryRow(
                                      label: t.settingsTab.network.network,
                                      child: _PickerPillButton(
                                        label: (vm.settings.networkWhitelist != null || vm.settings.networkBlacklist != null)
                                            ? t.settingsTab.network.networkOptions.filtered
                                            : t.settingsTab.network.networkOptions.all,
                                        onTap: () async => await context.push(() => const NetworkInterfacesPage()),
                                      ),
                                    ),
                                    _YunEntryRow(
                                      label: t.settingsTab.network.discoveryTimeout,
                                      child: SizedBox(
                                        width: 120,
                                        child: TextFieldTv(
                                          name: t.settingsTab.network.discoveryTimeout,
                                          controller: vm.timeoutController,
                                          onChanged: (s) async {
                                            final timeout = int.tryParse(s);
                                            if (timeout != null) {
                                              await ref.notifier(settingsProvider).setDiscoveryTimeout(timeout);
                                            }
                                          },
                                        ),
                                      ),
                                    ),
                                    _YunEntryRow(
                                      label: t.settingsTab.network.multicastGroup,
                                      child: SizedBox(
                                        width: 150,
                                        child: TextFieldTv(
                                          name: t.settingsTab.network.multicastGroup,
                                          controller: vm.multicastController,
                                          onChanged: (s) async {
                                            await ref.notifier(settingsProvider).setMulticastGroup(s);
                                          },
                                        ),
                                      ),
                                    ),
                                  ],
                                  if (vm.settings.port != defaultPort)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(
                                        t.settingsTab.network.portWarning(defaultPort: defaultPort),
                                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: YunColors.textMutedOf(context)),
                                      ),
                                    ),
                                  if (vm.settings.multicastGroup != defaultMulticastGroup)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(
                                        t.settingsTab.network.multicastGroupWarning(defaultMulticast: defaultMulticastGroup),
                                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: YunColors.textMutedOf(context)),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              _SettingsCard(
                                title: t.settingsTab.other.title,
                                children: [
                                  _YunToggleRow(
                                    label: t.settingsTab.advancedSettings,
                                    value: vm.advanced,
                                    onChanged: (b) async {
                                      vm.onTapAdvanced(b);
                                      await ref.notifier(settingsProvider).setAdvancedSettingsEnabled(b);
                                    },
                                  ),
                                  _YunEntryRow(
                                    label: t.aboutPage.title,
                                    child: _PickerPillButton(
                                      label: t.general.open,
                                      onTap: () async => await context.push(() => const AboutPage()),
                                    ),
                                  ),
                                  _YunEntryRow(
                                    label: t.settingsTab.other.support,
                                    child: _PickerPillButton(
                                      label: t.settingsTab.other.donate,
                                      onTap: () async => await context.push(() => const DonationPage()),
                                    ),
                                  ),
                                  _YunEntryRow(
                                    label: t.settingsTab.other.privacyPolicy,
                                    child: _PickerPillButton(
                                      label: t.general.open,
                                      onTap: () async {
                                        await launchUrl(
                                          Uri.parse('https://localsend.org/privacy'),
                                          mode: LaunchMode.externalApplication,
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 24),
                              const Center(child: LocalSendLogo(withText: true)),
                              const SizedBox(height: 6),
                              ref.watch(versionProvider).maybeWhen(
                                    data: (version) => Text(
                                      'YunConnect v${version.version} · LocalSend Protocol v2.1',
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: YunColors.textMutedOf(context)),
                                    ),
                                    orElse: () => const SizedBox.shrink(),
                                  ),
                              const SizedBox(height: 4),
                              Center(
                                child: TextButton.icon(
                                  onPressed: () async => await context.push(() => const ChangelogPage()),
                                  icon: const Icon(Icons.history_rounded, size: 18),
                                  label: Text(t.changelogPage.title),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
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
}

class _DeviceIdentityCard extends StatelessWidget {
  final SettingsTabVm vm;

  const _DeviceIdentityCard({required this.vm});

  @override
  Widget build(BuildContext context) {
    final ref = context.ref;
    final isOnline = vm.serverState != null;
    return YunSurface(
      radius: 26,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: YunColors.primarySoftOf(context),
                ),
                child: Icon(
                  vm.deviceInfo.deviceType.icon,
                  size: 24,
                  color: YunColors.primaryOf(context),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      vm.serverState?.alias ?? vm.settings.alias,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: YunColors.textOf(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isOnline ? YunColors.success : YunColors.textMutedOf(context),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          isOnline ? '${t.general.online} · :${vm.serverState!.port}' : t.general.offline,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: YunColors.textMutedOf(context),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextFieldWithActions(
            name: t.settingsTab.network.alias,
            controller: vm.aliasController,
            allowEmpty: false,
            onSubmitted: (confirmedAlias) async {
              final alias = confirmedAlias.trim();
              vm.aliasController.text = alias;
              await ref.notifier(settingsProvider).setAlias(alias);
            },
            actions: [
              Tooltip(
                message: t.settingsTab.network.generateRandomAlias,
                child: IconButton(
                  onPressed: () {
                    final randomAlias = generateRandomAlias();
                    vm.aliasController.text = randomAlias;
                  },
                  icon: const Icon(Icons.casino_rounded),
                ),
              ),
              Builder(
                builder: (dialogContext) => Tooltip(
                  message: t.settingsTab.network.useSystemName,
                  child: IconButton(
                    onPressed: () async {
                      final systemName = await getDeviceName();
                      if (systemName == null || !dialogContext.mounted) {
                        return;
                      }
                      final isDialogOpen = ModalRoute.of(dialogContext)?.isCurrent ?? false;
                      if (!isDialogOpen) {
                        return;
                      }
                      vm.aliasController.text = systemName;
                    },
                    icon: const Icon(Icons.desktop_windows_rounded),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _SettingsCard({
    required this.title,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return YunSurface(
      radius: 24,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: YunColors.textOf(context),
            ),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, color: YunColors.dividerOf(context)),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _YunEntryRow extends StatelessWidget {
  final String label;
  final Widget child;

  const _YunEntryRow({
    required this.label,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
                color: YunColors.textOf(context),
              ),
            ),
          ),
          const SizedBox(width: 12),
          child,
        ],
      ),
    );
  }
}

class _YunToggleRow extends StatelessWidget {
  final String label;
  final String? description;
  final bool value;
  final ValueChanged<bool>? onChanged;

  const _YunToggleRow({
    required this.label,
    required this.value,
    required this.onChanged,
    this.description,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                    color: YunColors.textOf(context),
                  ),
                ),
                if (description != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      description!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: YunColors.textMutedOf(context)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          YunSwitch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _PickerPillButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _PickerPillButton({
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 180),
      child: YunSurface(
        radius: 14,
        elevated: false,
        fill: YunColors.primaryTintOf(context),
        borderColor: YunColors.borderOf(context),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        onTap: onTap,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: YunColors.primaryOf(context),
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
          width: 38,
          height: 38,
          child: YunSurface(
            radius: 19,
            elevated: false,
            fill: YunColors.primaryTintOf(context),
            padding: EdgeInsets.zero,
            onTap: enabled ? onTap : null,
            child: Icon(icon, size: 20, color: YunColors.primaryOf(context)),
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

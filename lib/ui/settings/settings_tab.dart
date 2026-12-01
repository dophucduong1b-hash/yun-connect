import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants.dart';
import '../../l10n/app_localizations.dart';
import '../../models/device_type.dart';
import '../../providers/app_providers.dart';
import '../../providers/transfer_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_container.dart';
import '../widgets/transfer_sheets.dart';
import '../widgets/yunzy_header.dart';

/// Tab Cài đặt tối giản chuẩn Apple Settings (iOS / macOS):
/// - Nền grouped tinh sạch, các thẻ bo góc inset viền mảnh 0.7px, không đổ bóng thừa
/// - Banner định danh thiết bị 1 hàng gọn + Điều khiển giao diện 1 chạm (Hệ thống · Sáng · Tối)
/// - Nhóm Chia sẻ & Nhận tệp và Kết nối rõ ràng.
class SettingsTab extends ConsumerWidget {
  const SettingsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final textColor = AppColors.textOf(context);
    final mutedColor = AppColors.textMutedOf(context);
    final identity = ref.watch(identityProvider).valueOrNull;
    final settings = ref.watch(settingsProvider).valueOrNull;
    if (identity == null || settings == null) {
      return const SizedBox.shrink();
    }
    final serverState = ref.watch(serverProvider);
    final localIps =
        ref.watch(localIpsProvider).valueOrNull ?? const <String>[];

    return LayoutBuilder(
      builder: (context, constraints) {
        final formFactor = resolveYunzyFormFactor(
          constraints.maxWidth,
          override: YunzyFormFactorScope.of(context),
        );
        final isMobile = formFactor == YunzyFormFactor.mobile;
        final hPad = isMobile ? 20.0 : 32.0;

        Future<void> renameAlias() async {
          final messenger = ScaffoldMessenger.of(context);
          final newName = await showRenameAliasDialog(
            context,
            currentAlias: settings.alias,
          );
          if (newName == null || newName == settings.alias) return;
          await ref.read(settingsProvider.notifier).updateAlias(newName);
          messenger.showSnackBar(SnackBar(content: Text(l10n.aliasSaved)));
        }

        void openDeviceInfo() {
          showDeviceInfoDialog(
            context,
            alias: settings.alias,
            shortCode: identity.shortCode,
            fingerprint: identity.fingerprint,
            localIps: localIps,
            port: serverState.port,
            onRenameTap: renameAlias,
          );
        }

        Future<void> handleSaveFolder() async {
          if (Platform.isAndroid) {
            await ref.read(fileTransferStorageProvider).openSavedFolder();
            return;
          }
          await _showSaveFolderDialog(
            context,
            ref,
            l10n,
            settings.saveDirectory,
          );
        }

        return ColoredBox(
          color: AppColors.groupedBgOf(context),
          child: Column(
            children: [
              YunzyHeader(
                title: l10n.tabSettings,
                formFactor: formFactor,
                showHttpsBadge: false,
                showHistoryButton: false,
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 114),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: isMobile ? 460 : 580,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 1. Thẻ định danh thiết bị kiểu Apple Account banner
                          GlassContainer(
                            radius: 20,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            onTap: renameAlias,
                            child: Row(
                              children: [
                                Container(
                                  width: 46,
                                  height: 46,
                                  decoration: BoxDecoration(
                                    color: AppColors.primarySoftOf(context),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    _selfDeviceIcon(),
                                    size: 22,
                                    color: AppColors.primaryOf(context),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        settings.alias,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: -0.3,
                                          color: textColor,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${l10n.securityValue} · ${identity.shortCode}',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: mutedColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 20,
                                  color: AppColors.chevronOf(context),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),

                          // 2. Nhóm Giao diện: Segmented control 1 chạm kiểu Apple
                          _SectionLabel(label: l10n.appearance),
                          GlassContainer(
                            radius: 18,
                            padding: const EdgeInsets.all(6),
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceSoftOf(context),
                                borderRadius: BorderRadius.circular(13),
                              ),
                              child: Row(
                                children: [
                                  _ThemeSegment(
                                    label: l10n.themeAuto,
                                    selected:
                                        settings.themePreference == 'system',
                                    onTap: () => ref
                                        .read(settingsProvider.notifier)
                                        .setThemePreference('system'),
                                  ),
                                  _ThemeSegment(
                                    label: l10n.themeLight,
                                    selected:
                                        settings.themePreference == 'light',
                                    onTap: () => ref
                                        .read(settingsProvider.notifier)
                                        .setThemePreference('light'),
                                  ),
                                  _ThemeSegment(
                                    label: l10n.themeDark,
                                    selected:
                                        settings.themePreference == 'dark',
                                    onTap: () => ref
                                        .read(settingsProvider.notifier)
                                        .setThemePreference('dark'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),

                          // 3. Nhóm Chia sẻ & Nhận tệp
                          GlassContainer(
                            radius: 20,
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Column(
                              children: [
                                _SettingsRow(
                                  icon: Icons.download_done_rounded,
                                  label: l10n.autoAccept,
                                  trailing: _AppleSwitch(
                                    value: settings.autoAccept,
                                    onChanged: (v) => ref
                                        .read(settingsProvider.notifier)
                                        .setAutoAccept(v),
                                  ),
                                  onTap: () => ref
                                      .read(settingsProvider.notifier)
                                      .setAutoAccept(!settings.autoAccept),
                                ),
                                const _SettingsDivider(),
                                _SettingsRow(
                                  icon: Icons.wifi_tethering_rounded,
                                  label: l10n.visibleOnNetwork,
                                  trailing: _AppleSwitch(
                                    value: settings.visibleOnNetwork,
                                    onChanged: (v) => ref
                                        .read(settingsProvider.notifier)
                                        .setVisibleOnNetwork(v),
                                  ),
                                  onTap: () => ref
                                      .read(settingsProvider.notifier)
                                      .setVisibleOnNetwork(
                                        !settings.visibleOnNetwork,
                                      ),
                                ),
                                const _SettingsDivider(),
                                _SettingsRow(
                                  icon: Icons.bolt_rounded,
                                  label: l10n.quickShareLabel,
                                  trailing: _AppleSwitch(
                                    value: settings.quickShareEnabled,
                                    onChanged: (v) => ref
                                        .read(settingsProvider.notifier)
                                        .setQuickShareEnabled(v),
                                  ),
                                  onTap: () => ref
                                      .read(settingsProvider.notifier)
                                      .setQuickShareEnabled(
                                        !settings.quickShareEnabled,
                                      ),
                                ),
                                const _SettingsDivider(),
                                _SettingsRow(
                                  icon: Icons.qr_code_2_rounded,
                                  label: l10n.webDropLabel,
                                  trailing: _AppleSwitch(
                                    value: settings.webDropEnabled,
                                    onChanged: (v) => ref
                                        .read(settingsProvider.notifier)
                                        .setWebDropEnabled(v),
                                  ),
                                  onTap: () => ref
                                      .read(settingsProvider.notifier)
                                      .setWebDropEnabled(
                                        !settings.webDropEnabled,
                                      ),
                                ),
                                const _SettingsDivider(),
                                _SettingsRow(
                                  icon: Icons.folder_outlined,
                                  label: l10n.saveFolder,
                                  value: _formatSaveFolder(
                                    settings.saveDirectory,
                                  ),
                                  showChevron: true,
                                  onTap: handleSaveFolder,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          // 4. Nhóm Kết nối & Bảo mật
                          GlassContainer(
                            radius: 20,
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Column(
                              children: [
                                _SettingsRow(
                                  icon: Icons.shield_outlined,
                                  label: l10n.securityLabel,
                                  value: l10n.securityValue,
                                  showChevron: true,
                                  onTap: openDeviceInfo,
                                ),
                                const _SettingsDivider(),
                                _SettingsRow(
                                  icon: Icons.lan_outlined,
                                  label: l10n.portLabel,
                                  value: '${settings.port}',
                                  monospaceValue: true,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            'YunConnect v${AppConstants.appVersion} · ${serverState.usingRustCore ? l10n.rustEngineActive : l10n.dartEngineActive}',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: mutedColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _formatSaveFolder(String? customDir) {
    if (customDir == null || customDir.trim().isEmpty) {
      return 'Downloads/YunConnect';
    }
    final normalized = customDir.replaceAll('\\', '/');
    final parts = normalized.split('/').where((e) => e.isNotEmpty).toList();
    if (parts.length <= 2) return customDir;
    return '.../${parts[parts.length - 2]}/${parts.last}';
  }

  Future<void> _showSaveFolderDialog(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    String? currentDir,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return Consumer(
          builder: (context, dialogRef, _) => AlertDialog(
            title: Text(l10n.saveFolder),
            content: Text(currentDir ?? 'Downloads/YunConnect'),
            actions: [
              if (currentDir != null && currentDir.isNotEmpty)
                TextButton(
                  onPressed: () async {
                    await dialogRef
                        .read(settingsProvider.notifier)
                        .updateSaveDirectory(null);
                    if (dialogContext.mounted) {
                      Navigator.of(dialogContext).pop();
                    }
                  },
                  child: Text(l10n.resetDefaultFolder),
                ),
              TextButton(
                onPressed: () async {
                  final storage = dialogRef.read(fileTransferStorageProvider);
                  Navigator.of(dialogContext).pop();
                  await storage.openSavedFolder(path: currentDir);
                },
                child: Text(l10n.openFolder),
              ),
              FilledButton(
                onPressed: () async {
                  final storage = dialogRef.read(fileTransferStorageProvider);
                  final picked = await storage.pickSaveDirectory();
                  if (picked != null && picked.isNotEmpty) {
                    await dialogRef
                        .read(settingsProvider.notifier)
                        .updateSaveDirectory(picked);
                  }
                  if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                },
                child: Text(l10n.pickCustomFolder),
              ),
            ],
          ),
        );
      },
    );
  }

  IconData _selfDeviceIcon() {
    switch (currentDeviceType()) {
      case DeviceType.mobile:
        return Icons.smartphone_rounded;
      case DeviceType.desktop:
        return Icons.laptop_mac_rounded;
      case DeviceType.unknown:
        return Icons.devices_rounded;
    }
  }
}

class _SectionLabel extends StatelessWidget {
  final String label;

  const _SectionLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 14, bottom: 7),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.1,
          color: AppColors.textMutedOf(context),
        ),
      ),
    );
  }
}

class _ThemeSegment extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeSegment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          decoration: BoxDecoration(
            color: selected ? AppColors.navPillOf(context) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: isDark
                          ? const Color(0x30000000)
                          : const Color(0x14000000),
                      blurRadius: 6,
                      offset: const Offset(0, 1.5),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected
                  ? AppColors.textOf(context)
                  : AppColors.textMutedOf(context),
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsDivider extends StatelessWidget {
  const _SettingsDivider();

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      thickness: 0.6,
      indent: 58,
      endIndent: 16,
      color: AppColors.dividerOf(context),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? value;
  final Widget? trailing;
  final bool showChevron;
  final bool monospaceValue;
  final VoidCallback? onTap;

  const _SettingsRow({
    required this.icon,
    required this.label,
    this.value,
    this.trailing,
    this.showChevron = false,
    this.monospaceValue = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.textOf(context);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppColors.primarySoftOf(context),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  icon,
                  size: 17,
                  color: AppColors.iconBlueOf(context),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: textColor,
                  ),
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
                        color: AppColors.textMutedOf(context),
                      ),
                    ),
                  ),
                if (showChevron) ...[
                  const SizedBox(width: 6),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 19,
                    color: AppColors.chevronOf(context),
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

/// Nút gạt chuẩn Apple iOS (#34C759 khi bật).
class _AppleSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const _AppleSwitch({
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        width: 46,
        height: 28,
        padding: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(
          color: value ? AppColors.success : AppColors.toggleOff,
          borderRadius: BorderRadius.circular(14),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 23,
            height: 23,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.14),
                  blurRadius: 3,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

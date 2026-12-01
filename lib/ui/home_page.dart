import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../models/transfer/transfer_models.dart';
import '../providers/app_providers.dart';
import '../providers/clipboard_provider.dart';
import '../providers/transfer_providers.dart';
import '../services/storage/android_file_bridge.dart';
import 'receive/receive_tab.dart';
import 'send/send_tab.dart';
import 'settings/settings_tab.dart';
import 'theme/app_theme.dart';
import 'widgets/animated_tab_stack.dart';
import 'widgets/glass_background.dart';
import 'widgets/glass_container.dart';
import 'widgets/glass_nav_bar.dart';
import 'widgets/transfer_sheets.dart';
import 'widgets/yunzy_header.dart';

/// Màn hình chính YunConnect theo thiết kế chuẩn 3 tab (Nhận · Gửi · Cài đặt)
/// với thanh dock nổi ở đáy, hỗ trợ kéo-thả trực tiếp file/thư mục/văn bản và đồng bộ Clipboard.
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage>
    with WidgetsBindingObserver {
  int _selectedIndex = 0;
  bool _isDragging = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AndroidFileBridge.registerDropCallbacks(
      onDragEnter: () {
        if (mounted && !_isDragging) {
          setState(() => _isDragging = true);
        }
      },
      onDragExit: () {
        if (mounted && _isDragging) {
          setState(() => _isDragging = false);
        }
      },
      onFilesDropped: _handleFilesDropped,
      onTextDropped: _handleTextDropped,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AndroidFileBridge.clearDropCallbacks();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref
          .read(clipboardHistoryProvider.notifier)
          .syncFromSystem(ref.read(fileTransferStorageProvider));
    }
  }

  Future<void> _handleFilesDropped(List<Object?> paths) async {
    if (mounted) {
      setState(() => _isDragging = false);
    }
    if (paths.isEmpty) return;
    final count =
        await ref.read(sendQueueProvider.notifier).addDroppedPaths(paths);
    if (!mounted || count <= 0) return;

    setState(() => _selectedIndex = 1);
    final l10n = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.droppedAdded(count))),
    );
  }

  void _handleTextDropped(String rawText) {
    if (mounted) {
      setState(() => _isDragging = false);
    }
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return;

    ref.read(sendQueueProvider.notifier).addText(trimmed);
    if (!mounted) return;
    setState(() => _selectedIndex = 1);
    final l10n = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.addedToQueue)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final identityAsync = ref.watch(identityProvider);
    final settingsAsync = ref.watch(settingsProvider);
    final serverState = ref.watch(serverProvider);
    final transferState = ref.watch(transferControllerProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Kích hoạt discovery ngay khi app mở.
    ref.watch(discoveryProvider);

    if (identityAsync.hasError || settingsAsync.hasError) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          children: [
            const GlassBackground(),
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: GlassContainer(
                  radius: 28,
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        size: 44,
                        color: AppColors.danger,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l10n.identityError,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: () {
                          ref.invalidate(identityProvider);
                          ref.invalidate(settingsProvider);
                        },
                        icon: const Icon(Icons.refresh_rounded),
                        label: Text(l10n.retry),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (!identityAsync.hasValue || !settingsAsync.hasValue) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          children: [
            const GlassBackground(),
            Center(
              child: GlassContainer(
                radius: 28,
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 24,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    Text(l10n.loadingIdentity),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    const tabs = <Widget>[
      ReceiveTab(),
      SendTab(),
      SettingsTab(),
    ];

    final navItems = <GlassNavItem>[
      GlassNavItem(
        icon: Icons.download_rounded,
        selectedIcon: Icons.download_rounded,
        label: l10n.tabReceive,
      ),
      GlassNavItem(
        icon: Icons.send_rounded,
        selectedIcon: Icons.send_rounded,
        label: l10n.tabSend,
      ),
      GlassNavItem(
        icon: Icons.tune_rounded,
        selectedIcon: Icons.tune_rounded,
        label: l10n.tabSettings,
      ),
    ];

    final formFactor = resolveYunzyFormFactor(
      MediaQuery.sizeOf(context).width,
      override: YunzyFormFactorScope.of(context),
    );
    final isRunning = serverState.status == ServerStatus.running;
    final incoming = transferState.incomingRequest;
    final activeProgress = transferState.activeProgress;
    final showInlineOrbitProgress = activeProgress != null &&
        activeProgress.direction == TransferDirection.send &&
        activeProgress.status == TransferStatus.transferring &&
        _selectedIndex == 1;
    final showInlineReceiveProgress = activeProgress != null &&
        activeProgress.direction == TransferDirection.receive &&
        !activeProgress.isFinished &&
        _selectedIndex == 0;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor:
            isDark ? AppColors.backgroundDark : AppColors.background,
        systemNavigationBarIconBrightness:
            isDark ? Brightness.light : Brightness.dark,
      ),
      child: Scaffold(
      backgroundColor: Colors.transparent,
      extendBody: true,
      body: Stack(
        children: [
          const GlassBackground(),
          SafeArea(
            bottom: false,
            child: AnimatedTabStack(
              index: _selectedIndex,
              children: tabs,
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (showInlineOrbitProgress) ...[
                      _InlineTransferBanner(
                        progress: activeProgress,
                        onCancel: () => ref
                            .read(transferControllerProvider.notifier)
                            .cancelActive(),
                      ),
                      const SizedBox(height: 10),
                    ],
                    GlassNavBar(
                      selectedIndex: _selectedIndex,
                      onChanged: (index) =>
                          setState(() => _selectedIndex = index),
                      items: navItems,
                      formFactor: formFactor,
                      statusDotIndex:
                          (incoming != null || (isRunning && _selectedIndex != 0))
                              ? 0
                              : null,
                      statusDotColor: incoming != null
                          ? AppColors.success
                          : AppColors.primaryOf(context),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_isDragging)
            Positioned.fill(
              child: IgnorePointer(
                child: Container(
                  color: isDark
                      ? const Color(0xD90E1525)
                      : const Color(0xEBF0F6FF),
                  padding: const EdgeInsets.all(28),
                  child: Center(
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 460),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 32,
                        vertical: 36,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceOf(context),
                        borderRadius: BorderRadius.circular(32),
                        border: Border.all(
                          color: AppColors.primaryOf(context),
                          width: 2,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 68,
                            height: 68,
                            decoration: BoxDecoration(
                              color: AppColors.primarySoftOf(context),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.file_upload_outlined,
                              size: 34,
                              color: AppColors.primaryOf(context),
                            ),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            l10n.dropFilesHint,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (incoming != null && _selectedIndex != 0)
            IncomingTransferOverlay(
              request: incoming,
              onAccept: () => ref
                  .read(transferControllerProvider.notifier)
                  .respondIncoming(true),
              onDecline: () => ref
                  .read(transferControllerProvider.notifier)
                  .respondIncoming(false),
            )
          else if (activeProgress != null &&
              !showInlineOrbitProgress &&
              !showInlineReceiveProgress)
            TransferProgressOverlay(
              progress: activeProgress,
              onCancel: () =>
                  ref.read(transferControllerProvider.notifier).cancelActive(),
              onDismiss: () => ref
                  .read(transferControllerProvider.notifier)
                  .dismissProgress(),
              onOpenFolder: activeProgress.savedPaths.isNotEmpty
                  ? () => ref.read(fileTransferStorageProvider).openSavedFolder(
                        path: activeProgress.savedPaths.first,
                      )
                  : null,
            ),
        ],
      ),
    ),
    );
  }
}

class _InlineTransferBanner extends StatelessWidget {
  final TransferProgress progress;
  final VoidCallback onCancel;

  const _InlineTransferBanner({
    required this.progress,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final percent = (progress.fraction * 100).round();

    return GlassContainer(
      radius: 22,
      blur: true,
      sigma: 14,
      fill: AppColors.surfaceStrongOf(context),
      padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.primaryOf(context),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${l10n.sending} · $percent%',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textOf(context),
                ),
          ),
          const SizedBox(width: 6),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: AppColors.danger,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: onCancel,
            child: Text(l10n.cancel),
          ),
        ],
      ),
    );
  }
}

import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:localsend_app/config/init.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/pages/home_page_controller.dart';
import 'package:localsend_app/pages/tabs/receive_tab.dart';
import 'package:localsend_app/pages/tabs/send_tab.dart';
import 'package:localsend_app/pages/tabs/settings_tab.dart';
import 'package:localsend_app/provider/network/server/server_provider.dart';
import 'package:localsend_app/provider/selection/selected_sending_files_provider.dart';
import 'package:localsend_app/util/native/cross_file_converters.dart';
import 'package:localsend_app/widget/yun/yun_animated_tab_stack.dart';
import 'package:localsend_app/widget/yun/yun_colors.dart';
import 'package:localsend_app/widget/yun/yun_header.dart';
import 'package:localsend_app/widget/yun/yun_nav_bar.dart';
import 'package:localsend_app/widget/yun/yun_surface.dart';
import 'package:refena_flutter/refena_flutter.dart';

enum HomeTab {
  receive(Icons.download_rounded, Icons.download_rounded),
  send(Icons.send_rounded, Icons.send_rounded),
  settings(Icons.tune_rounded, Icons.tune_rounded)
  ;

  const HomeTab(this.icon, this.selectedIcon);

  final IconData icon;
  final IconData selectedIcon;

  String get label {
    switch (this) {
      case HomeTab.receive:
        return t.receiveTab.title;
      case HomeTab.send:
        return t.sendTab.title;
      case HomeTab.settings:
        return t.settingsTab.title;
    }
  }
}

class HomePage extends StatefulWidget {
  final HomeTab initialTab;

  /// It is important for the initializing step
  /// because the first init clears the cache
  final bool appStart;

  const HomePage({
    required this.initialTab,
    required this.appStart,
    super.key,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with Refena {
  bool _dragAndDropIndicator = false;

  @override
  void initState() {
    super.initState();

    ensureRef((ref) async {
      ref.redux(homePageControllerProvider).dispatch(ChangeTabAction(widget.initialTab));
      await postInit(context, ref, widget.appStart);
    });
  }

  @override
  Widget build(BuildContext context) {
    Translations.of(context); // rebuild on locale change
    final vm = context.watch(homePageControllerProvider);
    final serverRunning = context.watch(serverProvider.select((s) => s != null));

    return DropTarget(
      onDragEntered: (_) {
        setState(() {
          _dragAndDropIndicator = true;
        });
      },
      onDragExited: (_) {
        setState(() {
          _dragAndDropIndicator = false;
        });
      },
      onDragDone: (event) async {
        setState(() {
          _dragAndDropIndicator = false;
        });

        final droppedDirectories = event.files.where((file) => Directory(file.path).existsSync()).toList();
        final droppedFiles = event.files.where((file) => !Directory(file.path).existsSync()).toList();

        for (final directory in droppedDirectories) {
          await ref.redux(selectedSendingFilesProvider).dispatchAsync(AddDirectoryAction(directory.path));
        }

        if (droppedFiles.isNotEmpty) {
          await ref
              .redux(selectedSendingFilesProvider)
              .dispatchAsync(
                AddFilesAction(
                  files: droppedFiles,
                  converter: CrossFileConverters.convertXFile,
                ),
              );
        }
        vm.changeTab(HomeTab.send);
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final formFactor = YunFormFactorScope.resolve(context, constraints.maxWidth);
          final isMobile = formFactor == YunFormFactor.mobile;
          final isDark = YunColors.isDark(context);

          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
              statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
              systemNavigationBarColor: isDark ? YunColors.backgroundDark : YunColors.background,
              systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
            ),
            child: Scaffold(
              backgroundColor: Theme.of(context).scaffoldBackgroundColor,
              body: Stack(
                fit: StackFit.expand,
                children: [
                  SafeArea(
                    bottom: false,
                    child: YunAnimatedTabStack(
                      index: vm.currentTab.index,
                      children: const [
                        ReceiveTab(),
                        SendTab(),
                        SettingsTab(),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(16, 0, 16, isMobile ? 14 : 18),
                        child: Center(
                          child: YunNavBar(
                            formFactor: formFactor,
                            selectedIndex: vm.currentTab.index,
                            statusDotIndex: serverRunning ? HomeTab.receive.index : null,
                            statusDotColor: YunColors.success,
                            onChanged: (index) => vm.changeTab(HomeTab.values[index]),
                            items: [
                              for (final tab in HomeTab.values)
                                YunNavItem(
                                  icon: tab.icon,
                                  selectedIcon: tab.selectedIcon,
                                  label: tab.label,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_dragAndDropIndicator)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Container(
                          color: isDark ? const Color(0xD90E1525) : const Color(0xEBF0F6FF),
                          padding: const EdgeInsets.all(28),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 460),
                              child: YunSurface(
                                radius: 32,
                                fill: YunColors.surfaceOf(context),
                                borderColor: YunColors.primaryOf(context),
                                borderWidth: 2,
                                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 36),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 68,
                                      height: 68,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: YunColors.primarySoftOf(context),
                                      ),
                                      child: Icon(
                                        Icons.file_upload_outlined,
                                        size: 34,
                                        color: YunColors.primaryOf(context),
                                      ),
                                    ),
                                    const SizedBox(height: 18),
                                    Text(
                                      t.sendTab.placeItems,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700,
                                        color: YunColors.textOf(context),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n/app_localizations.dart';
import 'providers/app_providers.dart';
import 'services/storage/android_file_bridge.dart';
import 'ui/home_page.dart';
import 'ui/theme/app_theme.dart';

/// Root widget cấu hình giao diện YunConnect sáng/tối và đa ngôn ngữ vi/en.
class YunConnectApp extends ConsumerWidget {
  const YunConnectApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themePref = ref.watch(
      settingsProvider.select(
        (s) => s.valueOrNull?.themePreference ?? 'system',
      ),
    );

    final ThemeMode mode;
    switch (themePref) {
      case 'dark':
        mode = ThemeMode.dark;
      case 'light':
        mode = ThemeMode.light;
      default:
        mode = ThemeMode.system;
    }

    AndroidFileBridge.syncWindowTheme(themePref);

    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      themeMode: mode,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: const HomePage(),
    );
  }
}

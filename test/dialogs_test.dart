import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yun_connect/app.dart';
import 'package:yun_connect/core/constants.dart';
import 'package:yun_connect/l10n/app_localizations.dart';
import 'package:yun_connect/models/device_info.dart';
import 'package:yun_connect/models/device_type.dart';
import 'package:yun_connect/models/transfer/transfer_history.dart';
import 'package:yun_connect/models/transfer/transfer_models.dart';
import 'package:yun_connect/providers/app_providers.dart';
import 'package:yun_connect/providers/transfer_providers.dart';
import 'package:yun_connect/services/client/transfer_sender.dart';
import 'package:yun_connect/services/crypto/cert_service.dart';
import 'package:yun_connect/services/server/https_server.dart';
import 'package:yun_connect/services/server/transfer_receiver.dart';
import 'package:yun_connect/services/storage/android_file_bridge.dart';
import 'package:yun_connect/services/storage/history_repo.dart';
import 'package:yun_connect/services/storage/key_value_store.dart';
import 'package:yun_connect/services/storage/settings_repo.dart';
import 'package:yun_connect/ui/history/history_tab.dart';
import 'package:yun_connect/ui/receive/receive_tab.dart';
import 'package:yun_connect/ui/send/send_tab.dart';
import 'package:yun_connect/ui/settings/settings_tab.dart';
import 'package:yun_connect/ui/theme/app_theme.dart';
import 'package:yun_connect/ui/widgets/glass_background.dart';
import 'package:yun_connect/ui/widgets/glass_nav_bar.dart';
import 'package:yun_connect/ui/widgets/transfer_sheets.dart';
import 'package:yun_connect/ui/widgets/yunzy_header.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemStore implements KeyValueStore {
  final Map<String, String> _m = {};
  @override
  Future<String?> read(String key) async => _m[key];
  @override
  Future<void> write(String key, String value) async => _m[key] = value;
  @override
  Future<void> delete(String key) async => _m.remove(key);
}

void main() {
  testWidgets('showSendTextDialog gửi văn bản trực tiếp và không lỗi dispose',
      (tester) async {
    SendTextResult? result;
    const peer = DeviceInfo(
      alias: 'MacBook',
      deviceType: DeviceType.desktop,
      fingerprint: 'abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789',
      port: 53318,
      protocolVersion: '1',
      ip: '192.168.1.5',
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                result = await showSendTextDialog(
                  context,
                  availableDevices: const [peer],
                );
              },
              child: const Text('OpenText'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('OpenText'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Hello YunConnect');
    await tester.pump();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();

    expect(result?.text, equals('Hello YunConnect'));
    expect(result?.sendDirectlyTo?.alias, equals('MacBook'));
  });

  testWidgets('showSendLinkDialog tự chuẩn hóa https:// cho liên kết',
      (tester) async {
    SendTextResult? result;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                result = await showSendLinkDialog(context);
              },
              child: const Text('OpenLink'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('OpenLink'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'example.com/share');
    await tester.pump();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(result?.text, equals('https://example.com/share'));
  });

  testWidgets('showDeviceInfoDialog hiển thị đủ thông tin và gọi onRenameTap',
      (tester) async {
    var renamedClicked = false;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                showDeviceInfoDialog(
                  context,
                  alias: 'YunzyPhone',
                  shortCode: 'AB12-CD34',
                  fingerprint: 'deadbeef' * 8,
                  localIps: const ['192.168.1.9'],
                  port: 53318,
                  onRenameTap: () => renamedClicked = true,
                );
              },
              child: const Text('OpenInfo'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('OpenInfo'));
    await tester.pumpAndSettle();

    expect(find.text('YunzyPhone'), findsOneWidget);
    expect(find.text('AB12-CD34'), findsOneWidget);
    expect(find.text('192.168.1.9:53318'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.edit_rounded));
    await tester.pumpAndSettle();

    expect(renamedClicked, isTrue);
  });

  testWidgets('showRenameAliasDialog đổi tên thiết bị và đóng mượt không lỗi',
      (tester) async {
    String? renamed;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                renamed = await showRenameAliasDialog(
                  context,
                  currentAlias: 'OldDevice',
                );
              },
              child: const Text('OpenRename'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('OpenRename'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'MyYunzy');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(renamed, equals('MyYunzy'));
  });

  test('HistoryRepo lưu, đọc, xóa mục và xóa toàn bộ lịch sử', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = await HistoryRepo.create();

    final e1 = TransferHistoryEntry(
      id: 'h1',
      timestamp: DateTime(2026, 11, 29, 10, 0),
      direction: TransferDirection.receive,
      peerAlias: 'Pixel',
      peerShortCode: 'AA11-BB22',
      status: TransferStatus.completed,
      itemCount: 1,
      totalBytes: 2048,
      fileNames: const ['photo.jpg'],
    );
    final e2 = TransferHistoryEntry(
      id: 'h2',
      timestamp: DateTime(2026, 11, 29, 10, 5),
      direction: TransferDirection.send,
      peerAlias: 'MacBook',
      peerShortCode: 'CC33-DD44',
      status: TransferStatus.completed,
      itemCount: 1,
      totalBytes: 12,
      textContent: 'https://yunconnect.local',
    );

    await repo.add(e1);
    await repo.add(e2);
    final loaded = repo.load();
    expect(loaded.length, equals(2));
    expect(loaded.first.id, equals('h2'));
    expect(loaded.first.textContent, equals('https://yunconnect.local'));

    await repo.remove('h2');
    expect(repo.load().map((e) => e.id), equals(['h1']));

    await repo.clear();
    expect(repo.load(), isEmpty);
  });

  testWidgets(
      'HomePage dùng GlassNavBar gọn trên cả mobile lẫn laptop và bỏ nút vân tay ở Home',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'settings_alias': 'YunTest',
      'settings_port': 53318,
    });
    final identity = await const CertService().loadOrCreate(_MemStore());

    // Mobile portrait: 400x840
    tester.view.physicalSize = const Size(400, 840);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [identityProvider.overrideWith((ref) async => identity)],
        child: const YunConnectApp(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(GlassNavBar), findsOneWidget);
    expect(find.byIcon(Icons.fingerprint_rounded), findsNothing);

    // Laptop landscape: 1120x720
    tester.view.physicalSize = const Size(1120, 720);
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(GlassNavBar), findsOneWidget);
    expect(find.byIcon(Icons.fingerprint_rounded), findsNothing);
  });

  testWidgets('showSendTextDialog không bị tràn trên màn hình nhỏ 360x640',
      (tester) async {
    SendTextResult? result;
    const peer = DeviceInfo(
      alias: 'Galaxy Tab S9',
      deviceType: DeviceType.mobile,
      fingerprint: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
      port: 53318,
      protocolVersion: '1',
      ip: '192.168.1.99',
    );

    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                result = await showSendTextDialog(
                  context,
                  directTarget: peer,
                );
              },
              child: const Text('OpenDirect'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('OpenDirect'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField),
      'https://yunconnect.local/watch?v=123',
    );
    await tester.pump();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();

    expect(result?.text, equals('https://yunconnect.local/watch?v=123'));
    expect(result?.sendDirectlyTo?.alias, equals('Galaxy Tab S9'));
  });

  test('parseIpAndPort chấp nhận cả IP, IP:port và URL https://IP:port', () {
    expect(
      DiscoveryNotifier.parseIpAndPort('192.168.1.20'),
      equals((ip: '192.168.1.20', port: 53318)),
    );
    expect(
      DiscoveryNotifier.parseIpAndPort('https://192.168.1.20:54000/'),
      equals((ip: '192.168.1.20', port: 54000)),
    );
  });

  testWidgets(
      'showClipboardPickerDialog đọc clipboard hệ thống, cho chọn nhiều mục và thêm thủ công',
      (tester) async {
    ClipboardPickerResult? result;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') {
        return <String, dynamic>{'text': 'Mục clipboard 1'};
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: AppTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await showClipboardPickerDialog(context);
                },
                child: const Text('OpenClip'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('OpenClip'));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Mục clipboard 1'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'https://yunconnect.local');
    await tester.tap(find.byIcon(Icons.add_circle_outline_rounded));
    await tester.pump();

    expect(find.text('https://yunconnect.local'), findsOneWidget);

    await tester.tap(find.text('Add'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(result?.items.length, equals(2));
    expect(
      result?.items.map((e) => e.textContent).toList(),
      containsAll(['Mục clipboard 1', 'https://yunconnect.local']),
    );
  });

  test('SendQueueNotifier.addDroppedPaths nhận cả 1 file, nhiều file và thư mục đệ quy',
      () async {
    final tmpDir = await Directory.systemTemp.createTemp('yunzy_drop_');
    addTearDown(() async {
      if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
    });

    final fileA = File('${tmpDir.path}/alpha.txt');
    await fileA.writeAsString('alpha content');
    final subDir = await Directory('${tmpDir.path}/nested').create();
    final fileB = File('${subDir.path}/beta.bin');
    await fileB.writeAsBytes([1, 2, 3, 4]);
    final folderB = await Directory('${tmpDir.path}/album').create();
    await Directory('${folderB.path}/day1').create();
    await File('${folderB.path}/day1/pic.png').writeAsBytes([9, 8, 7]);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    final added = await container.read(sendQueueProvider.notifier).addDroppedPaths([
      fileA.path,
      fileB.path,
      folderB.path,
    ]);

    expect(added, equals(3));
    final items = container.read(sendQueueProvider).items;
    expect(items.length, equals(3));
    expect(
      items.map((e) => e.metadata.relativePath).toList(),
      equals(['alpha.txt', 'beta.bin', 'album/day1/pic.png']),
    );
  });

  test('SettingsRepo lưu đủ các tuỳ chọn mới và TransferReceiver tự nhận khi bật autoAccept',
      () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final repo = SettingsRepo(prefs);

    await repo.saveSaveDirectory('/tmp/YunzyCustom');
    await repo.saveAutoAccept(true);
    await repo.saveVisibleOnNetwork(false);
    await repo.saveThemePreference('dark');

    final loaded = await repo.load();
    expect(loaded.saveDirectory, equals('/tmp/YunzyCustom'));
    expect(loaded.autoAccept, isTrue);
    expect(loaded.visibleOnNetwork, isFalse);
    expect(loaded.themePreference, equals('dark'));

    await repo.saveSaveDirectory(null);
    expect((await repo.load()).saveDirectory, isNull);

    final prevOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = prevOverrides);

    const certService = CertService();
    final idA = await certService.loadOrCreate(_MemStore());
    final idB = await certService.loadOrCreate(_MemStore());
    final tmpRoot = await Directory.systemTemp.createTemp('yunzy_auto_');
    addTearDown(() async {
      if (await tmpRoot.exists()) await tmpRoot.delete(recursive: true);
    });
    final outDir = await Directory('${tmpRoot.path}/out').create();
    final tmpDir = await Directory('${tmpRoot.path}/tmp').create();

    var promptCalled = false;
    final receiver = TransferReceiver(
      storage: DirectoryFileStorage(outputDir: outDir, tempRootDir: tmpDir),
      shouldAutoAccept: () => true,
      onIncomingRequest: (_) {
        promptCalled = true;
      },
      onProgress: (_) {},
    );

    final server = LanHttpsServer();
    final port = await server.start(
      idB,
      0,
      () => DeviceInfo(
        alias: 'AutoReceiver',
        deviceType: DeviceType.desktop,
        fingerprint: idB.fingerprint,
        port: 0,
        protocolVersion: AppConstants.protocolVersion,
      ),
      configureExtraRoutes: receiver.registerRoutes,
    );
    addTearDown(() async => server.stop());

    final sender = TransferSender();
    final result = await sender.send(
      selfInfo: DeviceInfo(
        alias: 'Sender',
        deviceType: DeviceType.mobile,
        fingerprint: idA.fingerprint,
        port: 53318,
        protocolVersion: AppConstants.protocolVersion,
      ),
      target: DeviceInfo(
        alias: 'AutoReceiver',
        deviceType: DeviceType.desktop,
        fingerprint: idB.fingerprint,
        port: port,
        protocolVersion: AppConstants.protocolVersion,
        ip: '127.0.0.1',
      ),
      items: [SendQueueNotifier.buildTextItem('Tự động nhận OK!')],
      onProgress: (_) {},
    );

    expect(result.status, equals(TransferStatus.completed));
    expect(promptCalled, isFalse);
  });

  testWidgets(
      'ReceiveTab, SendTab, SettingsTab và HistoryTab không bị tràn bố cục trên Mobile, Tablet và Desktop',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'settings_alias': 'YunzyResponsive',
      'settings_port': 53318,
    });
    final identity = await const CertService().loadOrCreate(_MemStore());
    final prefs = await SharedPreferences.getInstance();
    final settings = await SettingsRepo(prefs).load();

    final viewports = <(String, Size, YunzyFormFactor)>[
      ('Mobile', const Size(390, 844), YunzyFormFactor.mobile),
      ('Tablet', const Size(1194, 834), YunzyFormFactor.tablet),
      ('Desktop', const Size(1100, 880), YunzyFormFactor.desktop),
    ];
    addTearDown(tester.view.resetPhysicalSize);

    for (final (_, size, factor) in viewports) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      for (final screen in const <Widget>[
        ReceiveTab(),
        SendTab(),
        SettingsTab(),
        HistoryTab(embeddedModal: true),
      ]) {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              identityProvider.overrideWith((ref) async => identity),
              settingsRepoProvider.overrideWith((ref) async => SettingsRepo(prefs)),
              localIpsProvider.overrideWith((ref) async => const ['192.168.1.9']),
            ],
            child: YunzyFormFactorScope(
              overrideFactor: factor,
              child: MaterialApp(
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                theme: AppTheme.light(),
                home: Scaffold(body: screen),
              ),
            ),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 250));
        expect(settings.alias, equals('YunzyResponsive'));
      }
    }
    tester.view.resetPhysicalSize();
  });

  testWidgets(
      'Dark Mode: chuyển Appearance sang Dark áp dụng Theme sáng/tối đồng bộ trên toàn bộ tab',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'settings_alias': 'DarkDevice',
      'settings_port': 53318,
      'settings_theme': 'light',
    });
    final identity = await const CertService().loadOrCreate(_MemStore());

    tester.view.physicalSize = const Size(420, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [identityProvider.overrideWith((ref) async => identity)],
        child: const YunConnectApp(),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.byTooltip('Settings'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Appearance'), findsOneWidget);
    await tester.ensureVisible(find.text('Appearance'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Appearance'));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Dark'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      equals(ThemeMode.dark),
    );

    final bgColoredBox = tester.widget<ColoredBox>(
      find.descendant(
        of: find.byType(GlassBackground),
        matching: find.byType(ColoredBox),
      ),
    );
    expect(bgColoredBox.color, equals(AppColors.backgroundDark));

    final navContainer = tester.widget<Container>(
      find.descendant(
        of: find.byType(GlassNavBar),
        matching: find.byType(Container),
      ).first,
    );
    final navDec = navContainer.decoration! as BoxDecoration;
    expect(navDec.color, equals(AppColors.navGlassFillDark));
    expect(
      Theme.of(tester.element(find.byType(SettingsTab))).brightness,
      equals(Brightness.dark),
    );
  });

  test('buildTextItem cắt preview theo Unicode runes an toàn không vỡ surrogate emoji',
      () {
    final longEmojiText = '🚀' * 210;
    final item = SendQueueNotifier.buildTextItem(longEmojiText);
    expect(item.textContent, equals(longEmojiText));
    expect(item.metadata.preview, isNotNull);
    expect(item.metadata.preview!.endsWith('…'), isTrue);
    expect(item.metadata.preview!.runes.length, equals(201));
  });

  testWidgets(
      'readNativeClipboard fallback đọc text từ Flutter Clipboard khi kênh native trả text rỗng',
      (tester) async {
    const bridge = AndroidFileBridge();
    const filesChannel = MethodChannel('yun_connect/files');

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(filesChannel, (call) async {
      if (call.method == 'readClipboard') {
        return <String, Object?>{'text': '', 'files': <String>[]};
      }
      return null;
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') {
        return <String, dynamic>{'text': 'Fallback clipboard text'};
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(filesChannel, null);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    final data = await bridge.readNativeClipboard();
    expect(data.text, equals('Fallback clipboard text'));
    expect(data.files, isEmpty);
  });

  testWidgets(
      'showSendTextDialog kích hoạt nút Send ngay khi bấm nút Paste trong tiêu đề',
      (tester) async {
    SendTextResult? result;
    const peer = DeviceInfo(
      alias: 'MacLive',
      deviceType: DeviceType.desktop,
      fingerprint:
          'abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789',
      port: 53318,
      protocolVersion: '1',
      ip: '192.168.1.5',
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') {
        return <String, dynamic>{'text': 'Pasted text payload'};
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.dark(),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                result = await showSendTextDialog(
                  context,
                  availableDevices: const [peer],
                );
              },
              child: const Text('OpenPasteText'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('OpenPasteText'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Paste'));
    await tester.pump();

    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();

    expect(result?.text, equals('Pasted text payload'));
    expect(result?.sendDirectlyTo?.alias, equals('MacLive'));
  });

  test('SettingsRepo mặc định themePreference là system và lưu Quick Share / Web Drop',
      () async {
    SharedPreferences.setMockInitialValues({});
    final repo = await SettingsRepo.create();
    final initial = await repo.load();
    expect(initial.themePreference, equals('system'));
    expect(initial.quickShareEnabled, isTrue);
    expect(initial.webDropEnabled, isTrue);

    await repo.saveQuickShareEnabled(false);
    await repo.saveWebDropEnabled(false);
    final updated = await repo.load();
    expect(updated.quickShareEnabled, isFalse);
    expect(updated.webDropEnabled, isFalse);
  });

  testWidgets('showWebDropQrDialog vẽ mã QR và hiển thị địa chỉ Web Drop',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                showWebDropQrDialog(
                  context,
                  url: 'http://192.168.1.50:53319',
                  alias: 'YunMac',
                );
              },
              child: const Text('OpenQR'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('OpenQR'));
    await tester.pumpAndSettle();

    expect(find.text('http://192.168.1.50:53319'), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
  });

  testWidgets(
      'IncomingTransferOverlay hiển thị nhãn Android Quick Share và mã PIN 4 số',
      (tester) async {
    bool? accepted;
    const sender = DeviceInfo(
      alias: 'Pixel 9',
      deviceType: DeviceType.mobile,
      fingerprint:
          '111122223333444455556666777788889999aaaabbbbccccddddeeeeffff0000',
      port: 0,
      protocolVersion: 'qs1',
    );
    const meta = TransferItemMetadata(
      id: 'qs1',
      fileName: 'vacation.jpg',
      relativePath: 'vacation.jpg',
      size: 204800,
      mimeType: 'image/jpeg',
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.dark(),
        home: Scaffold(
          body: Stack(
            children: [
              IncomingTransferOverlay(
                request: IncomingTransferRequest(
                  requestId: 'req-qs',
                  sender: sender,
                  items: const [meta],
                  totalBytes: 204800,
                  source: IncomingTransferSource.quickshare,
                  pinCode: '4829',
                  respond: (v) => accepted = v,
                ),
                onAccept: () => accepted = true,
                onDecline: () => accepted = false,
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Android Quick Share'), findsOneWidget);
    expect(find.text('PIN: 4829'), findsOneWidget);
    await tester.tap(find.text('Accept'));
    expect(accepted, isTrue);
  });

  testWidgets(
      'readNativeClipboard không rò rỉ tên file Finder khi macOS sandbox chặn tệp',
      (tester) async {
    const bridge = AndroidFileBridge();
    const filesChannel = MethodChannel('yun_connect/files');

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(filesChannel, (call) async {
      if (call.method == 'readClipboard') {
        return <String, Object?>{
          'text': '',
          'files': <String>[],
          'sandboxBlockedFiles': true,
        };
      }
      return null;
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') {
        return <String, dynamic>{'text': 'leaked_filename.png'};
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(filesChannel, null);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    final data = await bridge.readNativeClipboard();
    expect(data.sandboxBlockedFiles, isTrue);
    expect(data.text, isEmpty);
  });
}

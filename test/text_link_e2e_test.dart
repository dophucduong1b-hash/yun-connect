import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yun_connect/core/constants.dart';
import 'package:yun_connect/l10n/app_localizations.dart';
import 'package:yun_connect/models/device_info.dart';
import 'package:yun_connect/models/device_type.dart';
import 'package:yun_connect/models/transfer/transfer_models.dart';
import 'package:yun_connect/providers/app_providers.dart';
import 'package:yun_connect/providers/transfer_providers.dart';
import 'package:yun_connect/services/crypto/cert_service.dart';
import 'package:yun_connect/services/server/https_server.dart';
import 'package:yun_connect/services/server/transfer_receiver.dart';
import 'package:yun_connect/services/storage/android_file_bridge.dart';
import 'package:yun_connect/services/storage/key_value_store.dart';
import 'package:yun_connect/ui/send/send_tab.dart';
import 'package:yun_connect/ui/theme/app_theme.dart';
import 'package:yun_connect/ui/widgets/radar_device_orbit.dart';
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

class _FakeDiscoveryNotifier extends DiscoveryNotifier {
  final List<DeviceInfo> _seeded;
  _FakeDiscoveryNotifier(this._seeded);

  @override
  DiscoveryState build() {
    return DiscoveryState(
      devices: {
        for (final info in _seeded)
          info.fingerprint: DiscoveredDevice(
            info: info,
            source: DiscoverySource.manual,
            lastSeen: DateTime(2026, 11, 29, 12, 0),
          ),
      },
      isScanning: false,
    );
  }
}

void main() {
  testWidgets(
      'E2E UI + HTTPS: gửi văn bản và link qua nút Text & Clipboard nhận chuẩn UTF-8',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'settings_alias': 'SenderPhone',
      'settings_port': 53318,
    });

    final prevOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = prevOverrides);

    late DeviceIdentity senderIdentity;
    late DeviceIdentity receiverIdentity;
    late Directory tmpRoot;
    late LanHttpsServer server;
    late int boundPort;
    final receivedTexts = <String>[];

    await tester.runAsync(() async {
      const certService = CertService();
      senderIdentity = await certService.loadOrCreate(_MemStore());
      receiverIdentity = await certService.loadOrCreate(_MemStore());

      tmpRoot = await Directory.systemTemp.createTemp('yunzy_txt_ui_');
      final outDir = await Directory('${tmpRoot.path}/out').create();
      final tmpDir = await Directory('${tmpRoot.path}/tmp').create();

      final receiver = TransferReceiver(
        storage: DirectoryFileStorage(outputDir: outDir, tempRootDir: tmpDir),
        onIncomingRequest: (req) => req.respond(true),
        onProgress: (p) {
          if (p.status == TransferStatus.completed) {
            receivedTexts.addAll(p.receivedTexts);
          }
        },
      );

      server = LanHttpsServer();
      boundPort = await server.start(
        receiverIdentity,
        0,
        () => DeviceInfo(
          alias: 'MacReceiver',
          deviceType: DeviceType.desktop,
          fingerprint: receiverIdentity.fingerprint,
          port: boundPort,
          protocolVersion: AppConstants.protocolVersion,
        ),
        configureExtraRoutes: receiver.registerRoutes,
      );
    });

    addTearDown(() async {
      await tester.runAsync(() async {
        await server.stop();
        if (await tmpRoot.exists()) {
          await tmpRoot.delete(recursive: true);
        }
      });
    });

    final peer = DeviceInfo(
      alias: 'MacReceiver',
      deviceType: DeviceType.desktop,
      fingerprint: receiverIdentity.fingerprint,
      port: boundPort,
      protocolVersion: AppConstants.protocolVersion,
      ip: '127.0.0.1',
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') {
        return <String, dynamic>{'text': 'https://yunconnect.local/demo?a=1'};
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    tester.view.physicalSize = const Size(1120, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          identityProvider.overrideWith((ref) async => senderIdentity),
          discoveryProvider.overrideWith(() => _FakeDiscoveryNotifier([peer])),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: AppTheme.light(),
          home: const Scaffold(body: SendTab()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    // 1. Gửi văn bản trực tiếp qua nút Text
    await tester.tap(find.text('Text'));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.enterText(
      find.byType(TextField),
      'Chào bạn từ YunConnect!',
    );
    await tester.pump();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Send'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final container = ProviderScope.containerOf(
      tester.element(find.byType(SendTab)),
    );
    for (var i = 0; i < 60; i++) {
      final done = receivedTexts.isNotEmpty &&
          container.read(transferControllerProvider).activeProgress?.status ==
              TransferStatus.completed;
      if (done) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(receivedTexts, equals(['Chào bạn từ YunConnect!']));

    // 2. Bấm Clipboard -> mở hộp thoại Clipboard tương tác (tự nhận link từ clipboard) -> Add -> gửi
    await tester.tap(find.text('Clipboard'));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.textContaining('yunconnect.local/demo'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Add'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('1 item'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(RadarDeviceOrbit),
        matching: find.text('MacReceiver'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    for (var i = 0; i < 60; i++) {
      final done = receivedTexts.length >= 2 &&
          container.read(sendQueueProvider).isEmpty;
      if (done) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump(const Duration(milliseconds: 200));

    expect(
      receivedTexts,
      equals(['Chào bạn từ YunConnect!', 'https://yunconnect.local/demo?a=1']),
    );
    expect(find.textContaining('1 item'), findsNothing);
  });

  testWidgets(
      'RadarDeviceOrbit hiển thị 4 thiết bị xung quanh và tiến độ 64% trên cả mobile lẫn laptop',
      (tester) async {
    final now = DateTime(2026, 11, 29, 12, 0);
    final peers = [
      const DeviceInfo(
        alias: 'iPhone của Mai',
        deviceType: DeviceType.mobile,
        fingerprint:
            '1111111111111111111111111111111111111111111111111111111111111111',
        port: 53318,
        protocolVersion: '1',
        ip: '192.168.1.10',
      ),
      const DeviceInfo(
        alias: 'Galaxy Tab S9',
        deviceType: DeviceType.mobile,
        fingerprint:
            '2222222222222222222222222222222222222222222222222222222222222222',
        port: 53318,
        protocolVersion: '1',
        ip: '192.168.1.11',
      ),
      const DeviceInfo(
        alias: 'PC làm việc',
        deviceType: DeviceType.desktop,
        fingerprint:
            '3333333333333333333333333333333333333333333333333333333333333333',
        port: 53318,
        protocolVersion: '1',
        ip: '192.168.1.12',
      ),
      const DeviceInfo(
        alias: 'Ubuntu Laptop',
        deviceType: DeviceType.desktop,
        fingerprint:
            '4444444444444444444444444444444444444444444444444444444444444444',
        port: 53318,
        protocolVersion: '1',
        ip: '192.168.1.13',
      ),
    ];

    final discovered = [
      for (final p in peers)
        DiscoveredDevice(
          info: p,
          source: DiscoverySource.multicast,
          lastSeen: now,
        ),
    ];

    final activeProgress = TransferProgress(
      sessionId: 's1',
      direction: TransferDirection.send,
      peer: peers.first,
      status: TransferStatus.transferring,
      items: const [],
      totalFiles: 3,
      transferredBytes: 64,
      totalBytes: 100,
    );

    final widget = MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AppTheme.light(),
      home: Scaffold(
        body: RadarDeviceOrbit(
          devices: discovered,
          selfDeviceType: DeviceType.desktop,
          isScanning: false,
          queue: SendQueueState(
            items: [SendQueueNotifier.buildTextItem('demo.zip', isLink: false)],
          ),
          activeSendProgress: activeProgress,
          onRefresh: () {},
          onTapDevice: (_) {},
          onTapQueue: () {},
          onClearQueue: () {},
          onEnterIp: () {},
        ),
      ),
    );

    // Kiểm tra Laptop 1120x720
    tester.view.physicalSize = const Size(1120, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(widget);
    await tester.pump();

    expect(find.text('iPhone của Mai'), findsOneWidget);
    expect(find.text('Galaxy Tab S9'), findsOneWidget);
    expect(find.text('PC làm việc'), findsOneWidget);
    expect(find.text('Ubuntu Laptop'), findsOneWidget);
    expect(find.text('64%'), findsOneWidget);

    // Kiểm tra Mobile 360x640 (không tràn)
    tester.view.physicalSize = const Size(360, 640);
    await tester.pumpWidget(widget);
    await tester.pump();

    expect(find.text('iPhone của Mai'), findsOneWidget);
    expect(find.text('64%'), findsOneWidget);
  });
}

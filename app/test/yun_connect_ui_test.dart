import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_app/config/theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/persistence/color_mode.dart';
import 'package:localsend_app/pages/about/about_page.dart';
import 'package:localsend_app/provider/file_transfer_provider.dart';
import 'package:localsend_app/provider/version_provider.dart';
import 'package:localsend_app/widget/yun/yun_animated_tab_stack.dart';
import 'package:localsend_app/widget/yun/yun_colors.dart';
import 'package:localsend_app/widget/yun/yun_header.dart';
import 'package:localsend_app/widget/yun/yun_nav_bar.dart';
import 'package:localsend_app/widget/yun/yun_radar_orbit.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:refena_flutter/refena_flutter.dart';

void main() {
  testWidgets('YunNavBar and YunAnimatedTabStack switch tabs cleanly', (tester) async {
    var selected = 0;
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          theme: getTheme(ColorMode.localsend, Colors.blue, Brightness.light, null),
          home: StatefulBuilder(
            builder: (context, setState) {
              return Scaffold(
                body: Stack(
                  children: [
                    YunAnimatedTabStack(
                      index: selected,
                      children: const [
                        Center(child: Text('Tab Receive')),
                        Center(child: Text('Tab Send')),
                        Center(child: Text('Tab Settings')),
                      ],
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 12,
                      child: Center(
                        child: YunNavBar(
                          selectedIndex: selected,
                          statusDotIndex: 0,
                          onChanged: (idx) => setState(() => selected = idx),
                          items: const [
                            YunNavItem(icon: Icons.download_rounded, selectedIcon: Icons.download_rounded, label: 'Receive'),
                            YunNavItem(icon: Icons.send_rounded, selectedIcon: Icons.send_rounded, label: 'Send'),
                            YunNavItem(icon: Icons.tune_rounded, selectedIcon: Icons.tune_rounded, label: 'Settings'),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );

    expect(find.text('Tab Receive'), findsOneWidget);
    expect(find.byTooltip('Send'), findsOneWidget);
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(find.text('Tab Send'), findsOneWidget);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Tab Settings'), findsOneWidget);
  });

  testWidgets('YunColors and getTheme render crisp Light and Dark backgrounds', (tester) async {
    final lightTheme = getTheme(ColorMode.localsend, Colors.blue, Brightness.light, null);
    final darkTheme = getTheme(ColorMode.localsend, Colors.blue, Brightness.dark, null);

    expect(lightTheme.scaffoldBackgroundColor, YunColors.background);
    expect(darkTheme.scaffoldBackgroundColor, YunColors.backgroundDark);

    await tester.pumpWidget(
      MaterialApp(
        theme: darkTheme,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: Text(
                'DarkCheck',
                style: TextStyle(color: YunColors.textOf(context)),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('DarkCheck'), findsOneWidget);
  });

  testWidgets('AboutPage renders YunConnect & Yunzy without LocalSend author or Donate links', (tester) async {
    await tester.pumpWidget(
      RefenaScope(
        overrides: [
          versionProvider.overrideWithFuture(
            (_) async => VersionData(version: '3.0.0', buildNumber: '3'),
          ),
        ],
        child: TranslationProvider(
          child: MaterialApp(
            theme: getTheme(ColorMode.localsend, Colors.blue, Brightness.light, null),
            home: const AboutPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('YunConnect'), findsOneWidget);
    expect(find.text('Yunzy'), findsOneWidget);
    expect(find.text('by Yunzy'), findsOneWidget);
    expect(find.text('v3.0.0'), findsOneWidget);

    expect(find.textContaining('Tien Do Nam'), findsNothing);
    expect(find.textContaining('Tienisto'), findsNothing);
    expect(find.textContaining('localsend.org'), findsNothing);
    expect(find.textContaining('Donate'), findsNothing);
  });

  testWidgets('YunRadarOrbit renders 0 peers and multiple orbiting peers across form factors', (tester) async {
    final transferNotifier = FileTransferNotifier();
    const peer = Device(
      signalingId: null,
      ip: '192.168.1.42',
      version: '2.1',
      port: 53317,
      https: true,
      fingerprint: 'fp-1',
      alias: 'Galaxy Tab',
      deviceModel: 'SM-X910',
      deviceType: DeviceType.mobile,
      download: false,
      channels: [],
    );

    for (final (width, height, factor) in [
      (390.0, 720.0, YunFormFactor.mobile),
      (840.0, 760.0, YunFormFactor.tablet),
      (1200.0, 800.0, YunFormFactor.desktop),
    ]) {
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            theme: getTheme(ColorMode.localsend, Colors.blue, Brightness.light, null),
            home: Scaffold(
              body: SizedBox(
                width: width,
                height: height,
                child: Column(
                  children: [
                    YunHeader(
                      title: 'Send',
                      formFactor: factor,
                      showStatusPill: false,
                      showHistoryButton: false,
                      centerChild: factor == YunFormFactor.desktop ? const Text('CenterPills') : null,
                    ),
                    Expanded(
                      child: YunRadarOrbit(
                        devices: const [],
                        favoriteDevices: const [],
                        sendSessions: const {},
                        fileTransferNotifier: transferNotifier,
                        selfDeviceType: DeviceType.desktop,
                        isScanning: false,
                        selectedFiles: const [],
                        onRefresh: () {},
                        onTapDevice: (_) {},
                        onTapQueue: () {},
                        onClearQueue: () {},
                        onEnterIp: () {},
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text(t.sendTab.manualSending), findsOneWidget);
      if (factor == YunFormFactor.desktop) {
        expect(find.text('CenterPills'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    }

    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          theme: getTheme(ColorMode.localsend, Colors.blue, Brightness.light, null),
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 600,
              child: YunRadarOrbit(
                devices: [peer],
                favoriteDevices: const [],
                sendSessions: const {},
                fileTransferNotifier: transferNotifier,
                selfDeviceType: DeviceType.desktop,
                isScanning: false,
                selectedFiles: const [],
                onRefresh: () {},
                onTapDevice: (_) {},
                onTapQueue: () {},
                onClearQueue: () {},
                onEnterIp: () {},
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Galaxy Tab'), findsOneWidget);
  });

  test('resolveYunFormFactor distinguishes mobile vs tablet/desktop', () {
    expect(resolveYunFormFactor(400), YunFormFactor.mobile);
    expect(resolveYunFormFactor(900, override: YunFormFactor.tablet), YunFormFactor.tablet);
    expect(resolveYunFormFactor(900, override: YunFormFactor.desktop), YunFormFactor.desktop);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localsend_app/config/theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/persistence/color_mode.dart';
import 'package:localsend_app/provider/file_transfer_provider.dart';
import 'package:localsend_app/widget/yun/yun_animated_tab_stack.dart';
import 'package:localsend_app/widget/yun/yun_colors.dart';
import 'package:localsend_app/widget/yun/yun_header.dart';
import 'package:localsend_app/widget/yun/yun_nav_bar.dart';
import 'package:localsend_app/widget/yun/yun_radar_orbit.dart';
import 'package:localsend_isolates/model/device.dart';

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
                            YunNavItem(icon: Icons.download_outlined, selectedIcon: Icons.download_rounded, label: 'Receive'),
                            YunNavItem(icon: Icons.send_outlined, selectedIcon: Icons.send_rounded, label: 'Send'),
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

  testWidgets('YunRadarOrbit renders 0 peers and multiple orbiting peers', (tester) async {
    final transferNotifier = FileTransferNotifier();
    final peer = const Device(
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

    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          theme: getTheme(ColorMode.localsend, Colors.blue, Brightness.light, null),
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 600,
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
          ),
        ),
      ),
    );

    expect(find.text(t.sendTab.manualSending), findsOneWidget);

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

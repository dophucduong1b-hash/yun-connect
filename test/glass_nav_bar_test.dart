import 'package:flutter_test/flutter_test.dart';
import 'package:yun_connect/ui/widgets/glass_nav_bar.dart';
import 'package:yun_connect/ui/widgets/yunzy_header.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
      'GlassNavBar 3 tab chuẩn YunConnect: pill trắng active có chữ, tab ẩn chỉ hiện icon + tooltip, có chấm thông báo',
      (tester) async {
    int? tappedIndex;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: GlassNavBar(
              selectedIndex: 0,
              statusDotIndex: 0,
              statusDotColor: const Color(0xFF1F6FEB),
              formFactor: YunzyFormFactor.desktop,
              onChanged: (index) => tappedIndex = index,
              items: const [
                GlassNavItem(
                  icon: Icons.download_rounded,
                  selectedIcon: Icons.download_rounded,
                  label: 'Nhận',
                ),
                GlassNavItem(
                  icon: Icons.send_rounded,
                  selectedIcon: Icons.send_rounded,
                  label: 'Gửi',
                ),
                GlassNavItem(
                  icon: Icons.tune_rounded,
                  selectedIcon: Icons.tune_rounded,
                  label: 'Cài đặt',
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // Tab đang chọn ("Nhận") hiển thị chữ bên trong viên thuốc trắng; 2 tab còn lại chỉ icon + tooltip
    expect(find.text('Nhận'), findsOneWidget);
    expect(find.text('Gửi'), findsNothing);
    expect(find.text('Cài đặt'), findsNothing);
    expect(find.byTooltip('Gửi'), findsOneWidget);
    expect(find.byTooltip('Cài đặt'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();

    expect(tappedIndex, equals(1));
  });
}

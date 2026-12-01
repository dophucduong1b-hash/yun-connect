import 'package:flutter_test/flutter_test.dart';
import 'package:yun_connect/ui/widgets/glass_radar_hub.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('GlassRadarHub hiển thị icon và phản hồi sự kiện tap',
      (tester) async {
    var tapped = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: GlassRadarHub(
              icon: Icons.smartphone_rounded,
              active: true,
              pulse: true,
              onTap: () => tapped = true,
            ),
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.smartphone_rounded), findsOneWidget);

    await tester.tap(find.byIcon(Icons.smartphone_rounded));
    await tester.pump(const Duration(milliseconds: 100));

    expect(tapped, isTrue);
  });

  testWidgets('GlassRadarHub hiển thị CircularProgressIndicator khi loading',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: GlassRadarHub(
              icon: Icons.smartphone_rounded,
              active: true,
              loading: true,
            ),
          ),
        ),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byIcon(Icons.smartphone_rounded), findsNothing);
  });
}

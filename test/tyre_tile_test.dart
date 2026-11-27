import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/dashboard/tyre_tile.dart';

void main() {
  Future<void> pumpTile(WidgetTester tester, Size size) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox.fromSize(
              size: size,
              child: const TyreTile(
                temp: 87.4,
                coldMax: 65,
                optimalMax: 80,
                hotMax: 90,
                viewMode: DashboardViewMode.smartphone,
              ),
            ),
          ),
        ),
      ),
    );
  }

  double borderOf(WidgetTester tester) {
    final container = tester.widget<Container>(find.byType(Container).first);
    final border = (container.decoration! as BoxDecoration).border! as Border;
    return border.top.width;
  }

  testWidgets('keeps the 8 dp border on normal-size tiles', (tester) async {
    await pumpTile(tester, const Size(180, 120));
    expect(borderOf(tester), 8);
  });

  testWidgets('thins the border on short tiles so the value shows', (
    tester,
  ) async {
    // Tablet mode on a phone in landscape: tiles about 30 dp high.
    const size = Size(90, 30);
    await pumpTile(tester, size);

    final border = borderOf(tester);
    expect(border, lessThan(8));
    expect(tester.takeException(), isNull);

    // The value sits entirely inside the border.
    final text = tester.getRect(find.byType(Text));
    expect(text.top, greaterThanOrEqualTo(border - 0.5));
    expect(text.bottom, lessThanOrEqualTo(size.height - border + 0.5));
  });
}

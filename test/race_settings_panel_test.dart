import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/settings/race_settings_panel.dart';

void main() {
  test('fuel reserve defaults to half a lap and is clamped when loaded', () {
    expect(const AppConfig.defaults().fuelReservePercent, 50);
    expect(AppConfig.fromJson({'fuelReservePercent': 25}).fuelReservePercent,
        25);
    expect(AppConfig.fromJson({'fuelReservePercent': 500}).fuelReservePercent,
        100);
    expect(AppConfig.fromJson({'fuelReservePercent': 2}).fuelReservePercent,
        50);
    expect(AppConfig.fromJson({}).fuelReservePercent, 50);
  });

  testWidgets('race settings show and save the fuel reserve', (tester) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    AppConfig? saved;
    final key = GlobalKey<RaceSettingsPanelState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RaceSettingsPanel(
              key: key,
              initialConfig: const AppConfig.defaults().copyWith(
                fuelReservePercent: 40,
              ),
              onSave: (config) async => saved = config,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Reserve\n40%'), findsOneWidget);

    await key.currentState!.save();
    await tester.pump();
    expect(saved?.fuelReservePercent, 40);
  });

  Future<void> pumpPanel(WidgetTester tester, double width) async {
    tester.view.physicalSize = Size(width, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RaceSettingsPanel(
              initialConfig: const AppConfig.defaults(),
              onSave: (_) async {},
            ),
          ),
        ),
      ),
    );
  }

  double middle(WidgetTester tester, String text) =>
      tester.getCenter(find.text(text).first).dy;

  testWidgets('wide screens pack fields and sliders into shared rows', (
    tester,
  ) async {
    await pumpPanel(tester, 900);

    expect(middle(tester, 'Race type'), closeTo(middle(tester, 'Track'), 2));
    expect(middle(tester, 'Pit lane seconds'), middle(tester, 'Total laps'));
    expect(middle(tester, 'Reserve\n50%'), closeTo(middle(tester, 'Shift\n85%'), 1));
    // Each slider has its explanation underneath, in its own half.
    final shiftHelp = find.text(
      'Percentage of max RPM to use to reduce fuel consumption',
    );
    final reserveHelp = find.textContaining('Fuel reserve: 50%');
    expect(tester.getTopLeft(shiftHelp).dx, lessThan(450));
    expect(tester.getTopLeft(reserveHelp).dx, greaterThan(450));
    expect(
      tester.getTopLeft(shiftHelp).dy,
      greaterThan(middle(tester, 'Shift\n85%')),
    );
    expect(
      tester.getTopLeft(reserveHelp).dy,
      greaterThan(middle(tester, 'Reserve\n50%')),
    );
    expect(
      middle(tester, 'Overheat\n90°'),
      closeTo(middle(tester, 'Optimal\n65–80°'), 1),
    );
  });

  testWidgets('narrow screens stack the tyre sliders', (tester) async {
    await pumpPanel(tester, 400);

    expect(middle(tester, 'Race type'), closeTo(middle(tester, 'Track'), 2));
    expect(
      middle(tester, 'Overheat\n90°'),
      greaterThan(middle(tester, 'Optimal\n65–80°') + 40),
    );
  });

  testWidgets('one slider sets the optimal tyre window', (tester) async {
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AppConfig? saved;
    final key = GlobalKey<RaceSettingsPanelState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RaceSettingsPanel(
              key: key,
              initialConfig: const AppConfig.defaults(),
              onSave: (config) async => saved = config,
            ),
          ),
        ),
      ),
    );

    RangeSlider slider() =>
        tester.widget<RangeSlider>(find.byType(RangeSlider));
    expect(slider().values, const RangeValues(65, 80));

    // Widening past the overheat threshold pushes it up.
    slider().onChanged!(const RangeValues(60, 95));
    await tester.pump();
    expect(find.text('Optimal\n60–95°'), findsOneWidget);
    expect(find.text('Overheat\n100°'), findsOneWidget);

    // The window never shrinks below 5 degrees.
    slider().onChanged!(const RangeValues(60, 61));
    await tester.pump();
    expect(slider().values, const RangeValues(60, 65));

    await key.currentState!.save();
    await tester.pump();
    expect(saved?.tyreColdMax, 60);
    expect(saved?.tyreOptimalMax, 65);
    expect(saved?.tyreHotMax, 100);
  });
}

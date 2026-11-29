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
}

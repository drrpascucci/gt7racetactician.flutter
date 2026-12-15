import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/settings/race_settings_panel.dart';

void main() {
  testWidgets('mandatory stops are set in Settings and saved', (tester) async {
    tester.view.physicalSize = const Size(914, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey<RaceSettingsPanelState>();
    AppConfig? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RaceSettingsPanel(
              key: key,
              initialConfig: AppConfig.defaults(),
              onSave: (config) async => saved = config,
            ),
          ),
        ),
      ),
    );
    final field = find.byKey(const Key('mandatory-stops'));
    expect(field, findsOneWidget);
    expect(find.text('Mandatory stops'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.enterText(field, '2');
    await key.currentState!.save();
    expect(saved!.mandatoryStops, 2);

    await tester.enterText(field, '-1');
    await key.currentState!.save();
    expect(saved!.mandatoryStops, 0);
  });

  test('mandatory stops survive a save', () {
    final config = AppConfig.defaults().copyWith(mandatoryStops: 3);
    expect(AppConfig.fromJson(config.toJson()).mandatoryStops, 3);
    expect(AppConfig.fromJson(const {}).mandatoryStops, 0);
    expect(
      AppConfig.fromJson(const {'mandatoryStops': 99}).mandatoryStops,
      AppConfig.maxMandatoryStops,
    );
  });
}

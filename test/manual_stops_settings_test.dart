import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/settings/race_settings_panel.dart';

void main() {
  for (final width in [914.0, 411.0]) {
    testWidgets('stop laps are picked in Settings, $width wide', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1600);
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
                initialConfig: const AppConfig.defaults(),
                onSave: (config) async => saved = config,
              ),
            ),
          ),
        ),
      );
      final field = find.byKey(const Key('stop-laps'));
      TextField mandatory() =>
          tester.widget(find.byKey(const Key('mandatory-stops')));
      expect(field, findsNothing);
      expect(mandatory().enabled, isTrue);

      await tester.tap(find.text('MY LAPS'));
      await tester.pump();
      expect(field, findsOneWidget);
      expect(mandatory().enabled, isFalse);
      await tester.enterText(field, '12 5');
      await tester.pump();
      expect(find.textContaining('end of lap 5, 12'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await key.currentState!.save();
      expect(saved!.pitStrategy, PitStrategy.manual);
      expect(saved!.activeStopLaps, [5, 12]);

      await tester.tap(find.text('AUTOMATIC'));
      await tester.pump();
      await key.currentState!.save();
      expect(saved!.activeStopLaps, isEmpty);
      // Not lost, for the next time.
      expect(saved!.manualStopLaps, [5, 12]);
    });
  }

  test('any separator, sorted, no repeats', () {
    expect(AppConfig.parseStopLaps('12,5.5-0 ; 20'), [5, 12, 20]);
    expect(AppConfig.parseStopLaps(''), isEmpty);
  });

  test('the strategy survives a save', () {
    final config = const AppConfig.defaults().copyWith(
      pitStrategy: PitStrategy.manual,
      manualStopLaps: [5, 12],
    );
    final loaded = AppConfig.fromJson(config.toJson());
    expect(loaded.activeStopLaps, [5, 12]);
    expect(AppConfig.fromJson(const {}).pitStrategy, PitStrategy.automatic);
  });
}

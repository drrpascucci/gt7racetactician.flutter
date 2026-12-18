import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_domain/gt7_domain.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/runtime/race_setup.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/dashboard/race_minutes_dialog.dart';

void main() {
  const config = AppConfig.defaults();

  group('detector', () {
    test('lap race from the grid: the type, nothing asked', () {
      final d = RaceSetupDetector();
      final u = d.onPacket(
        totalLaps: 20,
        currentLap: 0,
        carCode: 7,
        config: config.copyWith(raceType: RaceType.timeRace),
      );
      expect(u.config!.raceType, RaceType.lapRace);
      expect(u.askMinutes, isFalse);
      expect(u.newCar, 7);
    });

    test('timed race: asked once per session, again after a restart', () {
      final d = RaceSetupDetector();
      RaceSetupUpdate at(int lap) =>
          d.onPacket(totalLaps: 0, currentLap: lap, carCode: 7, config: config);
      final first = at(0);
      expect(first.config!.raceType, RaceType.timeRace);
      expect(first.askMinutes, isTrue);
      expect(at(0).askMinutes, isFalse);
      expect(at(1).askMinutes, isFalse);
      expect(at(0).askMinutes, isTrue, reason: 'new session');
    });

    test('nothing in the menus, nothing asked in a replay', () {
      final d = RaceSetupDetector();
      final menu = d.onPacket(
        totalLaps: 0,
        currentLap: -1,
        carCode: 7,
        config: config,
      );
      expect(menu.config, isNull);
      expect(menu.askMinutes, isFalse);
      final replay = RaceSetupDetector().onPacket(
        totalLaps: 0,
        currentLap: 0,
        carCode: 7,
        config: config,
        replay: true,
      );
      expect(replay.askMinutes, isFalse);
      expect(replay.config!.raceType, RaceType.timeRace);
    });

    test('the car is reported only when it changes', () {
      final d = RaceSetupDetector();
      RaceSetupUpdate car(int code) => d.onPacket(
        totalLaps: 5,
        currentLap: 1,
        carCode: code,
        config: config,
      );
      expect(car(7).newCar, 7);
      expect(car(7).newCar, isNull);
      expect(car(9).newCar, 9);
      expect(car(0).newCar, isNull);
    });
  });

  testWidgets('minutes: one tap, the last length highlighted', (tester) async {
    tester.view.physicalSize = const Size(914, 411);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    int? picked = -1;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => picked = await RaceMinutesDialog.show(
                context,
                lastMinutes: 25,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('race-minutes-question')), findsOneWidget);
    expect(find.text("25'"), findsOneWidget, reason: 'last value offered');
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('race-minutes-30')));
    await tester.pumpAndSettle();
    expect(picked, 30);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('race-minutes-other')), '75');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(picked, 75);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_domain/gt7_domain.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/runtime/race_setup.dart';
import 'package:gt7_race_tactitian/app/runtime/widgets/dashboard/race_minutes_dialog.dart';

void main() {
  const config = AppConfig.defaults();

  group('detector', () {
    RaceSetupUpdate send(
      RaceSetupDetector d, {
      required int laps,
      required int lap,
      int car = 7,
      int cars = 16,
      double kph = 80,
      bool replay = false,
      RaceType saved = RaceType.lapRace,
    }) => d.onPacket(
      totalLaps: laps,
      currentLap: lap,
      carCode: car,
      totalCars: cars,
      speedKph: kph,
      config: config.copyWith(raceType: saved),
      replay: replay,
    );

    test('lap race from the grid: the type, nothing asked', () {
      final d = RaceSetupDetector();
      final u = send(d, laps: 20, lap: 0, saved: RaceType.timeRace);
      expect(d.sessionType, RaceType.lapRace);
      expect(u.askMinutes, isFalse);
      expect(u.newCar, 7);
    });

    test('timed race: asked once per session, again after a restart', () {
      final d = RaceSetupDetector();
      expect(send(d, laps: 0, lap: 0).askMinutes, isTrue);
      expect(d.sessionType, RaceType.timeRace);
      expect(send(d, laps: 0, lap: 0).askMinutes, isFalse);
      expect(send(d, laps: 0, lap: 1).askMinutes, isFalse);
      expect(
        send(d, laps: 0, lap: 0).askMinutes,
        isTrue,
        reason: 'new session',
      );
    });

    test('standing on the grid: laps may still come, up to 30 s', () {
      final d = RaceSetupDetector();
      for (var i = 0; i < 1800; i++) {
        expect(send(d, laps: 0, lap: 0, kph: 0).askMinutes, isFalse);
      }
      expect(send(d, laps: 0, lap: 0, kph: 0).askMinutes, isTrue);
      // Set to timed in Settings: no reason to wait.
      expect(
        send(
          RaceSetupDetector(),
          laps: 0,
          lap: 0,
          kph: 0,
          saved: RaceType.timeRace,
        ).askMinutes,
        isTrue,
      );
    });

    test('no session, alone on track or a replay: nothing asked', () {
      final d = RaceSetupDetector();
      expect(send(d, laps: 0, lap: -1).askMinutes, isFalse);
      expect(send(d, laps: 0, lap: 1, cars: 1).askMinutes, isFalse);
      expect(d.sessionType, isNull);
      expect(send(d, laps: 0, lap: 1, replay: true).askMinutes, isFalse);
      expect(d.sessionType, RaceType.timeRace);
    });

    test('the car is reported only when it changes', () {
      final d = RaceSetupDetector();
      RaceSetupUpdate car(int code) => send(d, laps: 5, lap: 1, car: code);
      expect(car(7).newCar, 7);
      expect(car(7).newCar, isNull);
      expect(car(9).newCar, 9);
      expect(car(0).newCar, isNull);
    });
  });

  testWidgets('the question goes away when the laps come', (tester) async {
    final needed = ValueNotifier(true);
    addTearDown(needed.dispose);
    int? picked = -1;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => picked = await RaceMinutesDialog.show(
              context,
              lastMinutes: 25,
              needed: needed,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(RaceMinutesDialog), findsOneWidget);
    needed.value = false;
    await tester.pumpAndSettle();
    expect(find.byType(RaceMinutesDialog), findsNothing);
    expect(picked, isNull);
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

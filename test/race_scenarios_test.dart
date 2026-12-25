import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_domain/gt7_domain.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/config/app_config_service.dart';

import 'support/simulated_race.dart';

/// Whole races through the real controller, the way a driver uses the app:
/// settings, START, menus, restarts, STOP and START again, relaunch.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MemoryAppConfigStore store;
  late SimulatedPhone phone;

  /// 24 laps, stops on 12 and 18, two mandatory; Red Bull Ring
  /// from the track list, so the strategy is there from lap 1.
  Future<void> setUpPhone({
    List<int> stops = const [12, 18],
    bool knownTrack = true,
    RaceType type = RaceType.lapRace,
  }) async {
    store = MemoryAppConfigStore();
    phone = await SimulatedPhone.launch(store);
    await phone.config.save(
      phone.config.config.copyWith(
        raceType: type,
        targetLaps: 24,
        mandatoryStops: 2,
        pitStrategy: PitStrategy.manual,
        manualStopLaps: stops,
        trackId: knownTrack ? 470 : null,
      ),
    );
    addTearDown(() => phone.close());
  }

  group('race type', () {
    test('a lap race set in Settings is still one after a relaunch', () async {
      await setUpPhone();
      await phone.start();
      final game = SimulatedRace(phone, totalLaps: 24, litresPerLap: 6);
      game.menus();
      game.newRace();
      game.driveTo(2);
      game.menus();
      phone.close();

      phone = await SimulatedPhone.launch(store);
      expect(phone.config.config.raceType, RaceType.lapRace);
      expect(phone.config.config.targetLaps, 24);
    });
  });

  group('next stop, 24 laps with stops on 12 and 18', () {
    test('lap 1: the launch burns more, the stop stays on 12', () async {
      await setUpPhone();
      await phone.start();
      final game = SimulatedRace(phone, totalLaps: 24, litresPerLap: 6);
      game.newRace();
      for (final m in [200.0, 400.0, 1000.0, 3000.0, 4900.0]) {
        game.driveTo(1, m);
        expect((await phone.screen).nextPitLap, 12, reason: '$m m');
      }
    });

    test('STOP, race restarted, START: again 12', () async {
      await setUpPhone();
      await phone.start();
      final game = SimulatedRace(phone, totalLaps: 24, litresPerLap: 6);
      game.newRace();
      game.driveTo(1, 3000);
      await phone.stop();
      game.menus();
      game.newRace();
      game.driveTo(1, 600);
      await phone.start();
      for (final m in [700.0, 2000.0, 4000.0]) {
        game.driveTo(1, m);
        final screen = await phone.screen;
        expect(screen.nextPitLap, 12, reason: '$m m');
        expect(screen.isInPitLane, isFalse);
      }
      game.driveTo(3);
      expect((await phone.screen).nextPitLap, 12);
    });

    test('STOP and START in the middle of the race: still 12', () async {
      await setUpPhone();
      await phone.start();
      final game = SimulatedRace(phone, totalLaps: 24, litresPerLap: 6);
      game.newRace();
      game.driveTo(3, 1000);
      await phone.stop();
      game.driveTo(5, 2000);
      await phone.start();
      for (final lap in [5, 6, 7]) {
        game.driveTo(lap, 3000);
        final screen = await phone.screen;
        expect(screen.nextPitLap, 12, reason: 'lap $lap');
        expect(screen.averageConsumptionPerLap, closeTo(6, 0.4));
        expect(screen.trackLength, closeTo(4300, 60));
      }
    });

    // Every way of leaving one attempt and picking up the next.
    for (final stopped in [1, 3, 7, 11]) {
      for (final joined in [1, 2, 5, 11]) {
        test('STOP on lap $stopped, new race, START on lap $joined', () async {
          await setUpPhone();
          await phone.start();
          final game = SimulatedRace(phone, totalLaps: 24, litresPerLap: 6);
          game.newRace();
          game.driveTo(stopped, 2500);
          await phone.stop();
          game.menus();
          game.newRace();
          game.driveTo(joined, 1000);
          await phone.start();
          for (final m in [1100.0, 1500.0, 3000.0, 4200.0]) {
            game.driveTo(joined, m);
            final screen = await phone.screen;
            expect(screen.nextPitLap, 12, reason: '$m m');
            expect(screen.consumptionTooHigh, isFalse, reason: '$m m');
            expect(screen.isInPitLane, isFalse);
          }
        });
      }
    }

    test('restarted from the pause menu, telemetry running', () async {
      await setUpPhone();
      await phone.start();
      final game = SimulatedRace(phone, totalLaps: 24, litresPerLap: 6);
      game.newRace();
      game.driveTo(1, 2000);
      game.pause();
      game.newRace();
      game.driveTo(1, 500);
      final screen = await phone.screen;
      expect(screen.nextPitLap, 12);
      expect(screen.isInPitLane, isFalse);
    });

    test('a pause is not a pit stop', () async {
      await setUpPhone();
      await phone.start();
      final game = SimulatedRace(phone, totalLaps: 24, litresPerLap: 6);
      game.newRace();
      game.driveTo(7, 2000);
      game.pause();
      final paused = await phone.screen;
      expect(paused.isInPitLane, isFalse);
      game.driveTo(8);
      final screen = await phone.screen;
      expect(screen.nextPitLap, 12);
      expect(screen.remainingStops, 2);
      // The ten seconds of pause are not in the lap time.
      expect(screen.lastCompletedLap!.lapTimeMs, closeTo(71667, 400));
    });
  });

  group('whole race', () {
    for (final known in [true, false]) {
      test('24 laps, track ${known ? 'known' : 'unknown'}', () async {
        await setUpPhone(knownTrack: known);
        await phone.start();
        final game = SimulatedRace(phone, totalLaps: 24, litresPerLap: 6);
        game.menus();
        game.newRace();
        for (var lap = 1; lap <= 24; lap++) {
          if (lap == 12 || lap == 18) {
            // Checked on the way, before the stop.
            game.driveTo(lap, 2000);
            expect((await phone.screen).nextPitLap, lap);
            // Six laps and half a one in reserve.
            await game.pitAtEndOf(lap);
            expect(game.fuel, closeTo(39, 4));
            game.driveTo(lap + 1, 1500);
            continue;
          }
          for (final m in [100.0, 2000.0, 4200.0]) {
            if (game.lap == lap && game.lapMeters > m) continue;
            game.driveTo(lap, m);
            final screen = await phone.screen;
            final why = 'lap $lap, $m m';
            expect(screen.isInPitLane, isFalse, reason: why);
            expect(screen.consumptionTooHigh, isFalse, reason: why);
            if (lap < 12) {
              expect(screen.nextPitLap, 12, reason: why);
              expect(screen.remainingStops, 2, reason: why);
            } else if (lap < 18) {
              expect(screen.nextPitLap, 18, reason: why);
              expect(screen.remainingStops, 1, reason: why);
            } else {
              expect(screen.finishesWithoutStopping, isTrue, reason: why);
            }
          }
        }
        game.driveTo(25);
        await phone.screen;
        final report = phone.controller.finishedReport.value;
        expect(report, isNotNull);
        // Back in the menus the race stays on screen as it ended.
        game.menus();
        expect((await phone.screen).currentLapNumber, 25);
        expect(phone.controller.finishedReport.value, same(report));

        // And another one, straight after.
        game.newRace();
        game.driveTo(1, 800);
        final again = await phone.screen;
        expect(again.currentLapNumber, 1);
        expect(again.nextPitLap, 12);
        expect(phone.controller.finishedReport.value, isNull);
      });
    }
  });

  group('consumption too high for the stop on 12', () {
    test('shown from the first full lap, cleared once fuel is saved', () async {
      await setUpPhone();
      await phone.start();
      // 100 l: 9.5 laps, nine with the reserve.
      final game = SimulatedRace(phone, totalLaps: 24, litresPerLap: 10);
      game.newRace();
      game.driveTo(1, 3000);
      expect((await phone.screen).consumptionTooHigh, isFalse);
      game.driveTo(2, 100);
      var screen = await phone.screen;
      expect(screen.consumptionTooHigh, isTrue);
      expect(screen.plannedPitLap, 12);
      expect(screen.nextPitLap, inInclusiveRange(8, 9));

      // Lifting and coasting: the lap moves later, live, and then goes.
      game.litresPerLap = 5.5;
      final seen = <int>[];
      while (game.lap < 9) {
        game.driveTo(game.lap + 1, 1000);
        screen = await phone.screen;
        expect(screen.plannedPitLap, 12);
        seen.add(screen.nextPitLap);
      }
      expect(seen.last, 12, reason: '$seen');
      expect(screen.consumptionTooHigh, isFalse);
      expect([...seen]..sort(), seen, reason: 'only ever later');
    });

    test('and back when the car gets thirstier', () async {
      await setUpPhone();
      await phone.start();
      final game = SimulatedRace(phone, totalLaps: 24, litresPerLap: 7);
      game.newRace();
      game.driveTo(5);
      expect((await phone.screen).consumptionTooHigh, isFalse);
      game.litresPerLap = 12;
      game.driveTo(8);
      final screen = await phone.screen;
      expect(screen.consumptionTooHigh, isTrue);
      expect(screen.plannedPitLap, 12);
      // The lap shown does get there with fuel in the tank.
      game.driveTo(screen.nextPitLap + 1, 10);
      expect(game.fuel, greaterThan(0));
    });

    test('stopping on the lap of the fuel: then the stop on 18', () async {
      await setUpPhone();
      await phone.start();
      final game = SimulatedRace(phone, totalLaps: 24, litresPerLap: 10);
      game.newRace();
      game.driveTo(4);
      final lap = (await phone.screen).nextPitLap;
      expect(lap, 9);
      game.driveTo(lap, 1000);
      expect((await phone.screen).nextPitLap, lap);
      await game.pitAtEndOf(lap, litres: 100);
      expect(game.fuel, greaterThan(90));
      game.driveTo(lap + 2);
      final after = await phone.screen;
      expect(after.plannedPitLap, 18);
    });
  });

  group('what the game sends before the race', () {
    test('online grid: laps come late, never a timed race', () async {
      await setUpPhone();
      await phone.start();
      final game = SimulatedRace(phone, totalLaps: 24, litresPerLap: 6);
      game.menus();
      game.onlineGridWithoutLaps();
      expect(phone.controller.raceMinutesNeeded.value, isFalse);
      expect(phone.controller.raceType, RaceType.lapRace);
      game.newRace();
      expect((await phone.screen).raceType, RaceType.lapRace);
    });

    test('timed race: asked and run as such, settings untouched', () async {
      await setUpPhone();
      await phone.start();
      final game = SimulatedRace(phone, totalLaps: 0, litresPerLap: 6);
      game.menus();
      expect(phone.controller.raceMinutesNeeded.value, isFalse);
      game.newRace();
      expect(phone.controller.raceMinutesNeeded.value, isTrue);
      await phone.controller.setRaceMinutes(20);
      game.driveTo(2);
      final screen = await phone.screen;
      expect(screen.raceType, RaceType.timeRace);
      expect(screen.config.targetRaceTime.inMinutes, 20);
      phone.close();
      phone = await SimulatedPhone.launch(store);
      expect(phone.config.config.raceType, RaceType.lapRace);
    });

    test('timed race in Settings, laps from the game: laps win', () async {
      await setUpPhone(type: RaceType.timeRace);
      await phone.start();
      final game = SimulatedRace(phone, totalLaps: 24, litresPerLap: 6);
      game.newRace();
      final screen = await phone.screen;
      expect(screen.raceType, RaceType.lapRace);
      expect(screen.nextPitLap, 12);
    });

    test('alone in practice: the race of Settings, nothing asked', () async {
      await setUpPhone();
      await phone.start();
      final game = SimulatedRace(
        phone,
        totalLaps: 0,
        litresPerLap: 6,
        totalCars: 1,
      );
      game.newRace();
      game.driveTo(2);
      expect(phone.controller.raceMinutesNeeded.value, isFalse);
      expect((await phone.screen).nextPitLap, 12);
    });
  });
}

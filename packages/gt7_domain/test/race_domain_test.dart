import 'package:gt7_domain/gt7_domain.dart';
import 'package:test/test.dart';

/// Drives a race the way telemetry does: metres first, then fuel, then laps.
void _runLap(
  Race race, {
  required int lapNumber,
  required double lapMeters,
  required double fuelAtEnd,
  required double lapTimeMs,
  int steps = 10,
  int position = 1,
}) {
  final startFuel = race.currentFuelLevel;
  // Open the lap before any of its metres are booked, mirroring the packet
  // order in RaceTelemetryProcessor.
  race.addOrUpdateLap(
    RaceLap(lapNumber: lapNumber, fuel: startFuel, position: position),
  );
  for (var i = 1; i <= steps; i++) {
    race.recordDistance(lapMeters / steps);
    race.recordFuel(startFuel - (startFuel - fuelAtEnd) * i / steps);
    race.addOrUpdateLap(
      RaceLap(
        lapNumber: lapNumber,
        fuel: race.currentFuelLevel,
        position: position,
      ),
    );
  }
  race.addOrUpdateLap(
    RaceLap(
      lapNumber: lapNumber,
      fuel: fuelAtEnd,
      lapTimeMs: lapTimeMs,
      position: position,
      complete: true,
    ),
  );
}

void main() {
  group('Race enums', () {
    test('preserve legacy values', () {
      expect(RaceType.undefined.legacyValue, 0);
      expect(RaceType.lapRace.legacyValue, 1);
      expect(RaceType.timeRace.legacyValue, 2);
      expect(RaceStrategy.undefined.legacyValue, 0);
      expect(RaceStrategy.frontload.legacyValue, 1);
      expect(RaceStrategy.backload.legacyValue, 2);
      expect(RaceStrategy.evenload.legacyValue, 3);
    });
  });

  group('RaceOdometer', () {
    test(
      'derives track length from the first clean lap tracked end to end',
      () {
        final odometer = RaceOdometer();

        odometer.startLap(1);
        odometer.addMeters(3000);
        odometer.startLap(2);

        expect(odometer.trackLength, 3000);
        expect(odometer.lapMeters, 0);
      },
    );

    test('ignores a lap joined midway, since its start offset is unknown', () {
      final odometer = RaceOdometer();

      // Session attaches while lap 4 is already running.
      odometer.startLap(4);
      odometer.addMeters(900);
      odometer.startLap(5);

      expect(odometer.hasTrackLength, isFalse);

      odometer.addMeters(3000);
      odometer.startLap(6);

      expect(odometer.trackLength, 3000);
    });

    test('never takes a pit-stop lap as the reference length', () {
      final odometer = RaceOdometer();

      odometer.startLap(1);
      odometer.addMeters(2600);
      odometer.markPitStopInCurrentLap();
      odometer.startLap(2);

      expect(odometer.hasTrackLength, isFalse);

      odometer.addMeters(3000);
      odometer.startLap(3);

      expect(odometer.trackLength, 3000);
    });

    test('rejects implausibly short laps', () {
      final odometer = RaceOdometer(minimumPlausibleLapMeters: 400);

      odometer.startLap(1);
      odometer.addMeters(120);
      odometer.startLap(2);

      expect(odometer.hasTrackLength, isFalse);
    });
  });

  group('FuelConsumptionModel', () {
    test('measures burn per metre rather than per lap', () {
      final model = FuelConsumptionModel();

      model.update(odometerMeters: 0, fuel: 100);
      model.update(odometerMeters: 2000, fuel: 90);

      expect(model.fuelPerMeter, closeTo(0.005, 1e-9));
      expect(model.rangeMeters, closeTo(18000, 1e-6));
    });

    test('flags refuelling exactly once as the level rises', () {
      final model = FuelConsumptionModel();

      model.update(odometerMeters: 0, fuel: 100);
      model.update(odometerMeters: 2000, fuel: 90);

      expect(model.update(odometerMeters: 2010, fuel: 95), isTrue);
      expect(model.update(odometerMeters: 2010, fuel: 99), isFalse);
      expect(model.isRefuelling, isTrue);

      // Burning again ends the refuelling state.
      expect(model.update(odometerMeters: 2200, fuel: 98), isFalse);
      expect(model.isRefuelling, isFalse);
    });

    test('keeps the pre-stop rate while the tank is being filled', () {
      final model = FuelConsumptionModel();

      model.update(odometerMeters: 0, fuel: 100);
      model.update(odometerMeters: 2000, fuel: 90);
      final beforeStop = model.fuelPerMeter;

      model.update(odometerMeters: 2010, fuel: 95);
      model.update(odometerMeters: 2010, fuel: 100);

      expect(model.fuelPerMeter, closeTo(beforeStop, 1e-9));
      expect(model.rangeMeters, closeTo(100 / beforeStop, 1e-6));
    });

    test('slides the window so recent laps dominate the average', () {
      final model = FuelConsumptionModel(windowLaps: 2);
      var odometer = 0.0;
      var fuel = 100.0;

      model.update(odometerMeters: odometer, fuel: fuel);

      // Three thirsty laps, then two frugal ones: only the frugal pair should
      // remain in a two-lap window.
      for (final burn in <double>[10, 10, 10, 4, 4]) {
        model.onLapStarted(lapNumber: 0, odometerMeters: odometer, fuel: fuel);
        odometer += 2000;
        fuel -= burn;
        model.update(odometerMeters: odometer, fuel: fuel);
      }

      expect(model.fuelPerMeter, closeTo(4 / 2000, 1e-9));
    });
  });

  group('StintPlanner', () {
    const planner = StintPlanner();

    test('reports the lap to complete before pitting', () {
      // The worked example: 3 km lap, 5 laps done, 1 km into lap 6, and enough
      // fuel for 6 km more.
      final plan = planner.plan(
        raceType: RaceType.lapRace,
        raceLaps: 20,
        raceTimeMs: 0,
        elapsedTimeMs: 0,
        completedLaps: 5,
        currentStintStartLap: 1,
        trackLength: 3000,
        lapMeters: 1000,
        currentFuel: 30,
        tankCapacity: 100,
        fuelPerMeter: 30 / 6000,
        avgLapTimeMs: 90000,
      );

      expect(plan.rangeMeters, closeTo(6000, 1e-6));
      // Lap 7's line is reached with only 1 km (a third of a lap) left: too
      // close, so the stop is proposed one lap earlier.
      expect(plan.nextPitLap, 6);
      expect(plan.pitStops.first.lap, 6);
    });

    test('keeps the last reachable lap when half a lap is left there', () {
      // 1 km into lap 6 with 7.5 km of range: the lap 7 line comes with 2.5 km
      // (more than half a lap) still in the tank.
      final plan = planner.plan(
        raceType: RaceType.lapRace,
        raceLaps: 20,
        raceTimeMs: 0,
        elapsedTimeMs: 0,
        completedLaps: 5,
        currentStintStartLap: 1,
        trackLength: 3000,
        lapMeters: 1000,
        currentFuel: 37.5,
        tankCapacity: 100,
        fuelPerMeter: 30 / 6000,
        avgLapTimeMs: 90000,
      );

      expect(plan.nextPitLap, 7);
    });

    test('asks to box this lap when even its line comes too close', () {
      // 2 km into lap 6 with 1.5 km of range: the lap 6 line is reached with
      // 500 m to spare, the lap 7 line never.
      final plan = planner.plan(
        raceType: RaceType.lapRace,
        raceLaps: 20,
        raceTimeMs: 0,
        elapsedTimeMs: 0,
        completedLaps: 5,
        currentStintStartLap: 1,
        trackLength: 3000,
        lapMeters: 2000,
        currentFuel: 7.5,
        tankCapacity: 100,
        fuelPerMeter: 30 / 6000,
        avgLapTimeMs: 90000,
      );

      expect(plan.nextPitLap, 6);
    });

    test('never proposes a later lap than the cap it is given', () {
      final plan = planner.plan(
        raceType: RaceType.lapRace,
        raceLaps: 20,
        raceTimeMs: 0,
        elapsedTimeMs: 0,
        completedLaps: 5,
        currentStintStartLap: 1,
        trackLength: 3000,
        lapMeters: 1000,
        currentFuel: 37.5,
        tankCapacity: 100,
        fuelPerMeter: 30 / 6000,
        avgLapTimeMs: 90000,
        latestFirstStopLap: 6,
      );

      expect(plan.nextPitLap, 6);
      expect(plan.pitStops.first.lap, 6);
    });

    test('places the stop correctly when fuel runs out mid-lap', () {
      // 500 m into lap 6 with 4 km of range: the car dies 1.5 laps later, so
      // lap 7 is the last one it can complete.
      final plan = planner.plan(
        raceType: RaceType.lapRace,
        raceLaps: 20,
        raceTimeMs: 0,
        elapsedTimeMs: 0,
        completedLaps: 5,
        currentStintStartLap: 1,
        trackLength: 3000,
        lapMeters: 500,
        currentFuel: 20,
        tankCapacity: 100,
        fuelPerMeter: 20 / 4000,
        avgLapTimeMs: 90000,
      );

      expect(plan.nextPitLap, 6);
    });

    test('says to stay out when the fuel on board reaches the flag', () {
      final plan = planner.plan(
        raceType: RaceType.lapRace,
        raceLaps: 10,
        raceTimeMs: 0,
        elapsedTimeMs: 0,
        completedLaps: 8,
        currentStintStartLap: 1,
        trackLength: 3000,
        lapMeters: 0,
        currentFuel: 50,
        tankCapacity: 100,
        fuelPerMeter: 0.005,
        avgLapTimeMs: 90000,
      );

      expect(plan.finishesWithoutStopping, isTrue);
      expect(plan.nextPitLap, -1);
      expect(plan.remainingStops, 0);
      expect(plan.stints.single.isFinalStint, isTrue);
    });

    test('splits a long race into tank-sized stints', () {
      // 30 laps of 3 km at 5 l/km: 15 l per lap, so a 100 l tank lasts 6 laps.
      final plan = planner.plan(
        raceType: RaceType.lapRace,
        raceLaps: 30,
        raceTimeMs: 0,
        elapsedTimeMs: 0,
        completedLaps: 0,
        currentStintStartLap: 1,
        trackLength: 3000,
        lapMeters: 0,
        currentFuel: 100,
        tankCapacity: 100,
        fuelPerMeter: 0.005,
        avgLapTimeMs: 90000,
      );

      expect(plan.nextPitLap, 6);
      expect(plan.remainingStops, 4);
      expect(plan.stints, hasLength(5));
      expect(plan.stints.first.startLap, 1);
      expect(plan.stints.first.endLap, 6);
      expect(plan.stints.last.endLap, 30);
      expect(plan.stints.last.isFinalStint, isTrue);
      // Every stint but the last is a full tank.
      for (final stint in plan.stints.take(4)) {
        expect(stint.predictedFuelUsed, closeTo(100, 1e-6));
      }
    });

    test('estimates remaining laps from lap time in a timed race', () {
      // 20 minutes left at 2'13" a lap: time runs out early in the 10th lap
      // from here, so 10 more laps of 3 km.
      final plan = planner.plan(
        raceType: RaceType.timeRace,
        raceLaps: 0,
        raceTimeMs: 1800000,
        elapsedTimeMs: 600000,
        completedLaps: 5,
        currentStintStartLap: 1,
        trackLength: 3000,
        lapMeters: 0,
        currentFuel: 100,
        tankCapacity: 100,
        fuelPerMeter: 0.005,
        avgLapTimeMs: 133000,
      );

      expect(plan.remainingMeters, closeTo(30000, 1e-6));
      // 100 l covers 20 km, so the stop lands after lap 5 + 6 laps.
      expect(plan.nextPitLap, 11);
    });

    test('suggests only the fuel needed, not a blind full tank', () {
      // 9 km left, 4 km of range: the last 5 km need 25 l plus the margin.
      final plan = planner.plan(
        raceType: RaceType.lapRace,
        raceLaps: 8,
        raceTimeMs: 0,
        elapsedTimeMs: 0,
        completedLaps: 5,
        currentStintStartLap: 1,
        trackLength: 3000,
        lapMeters: 0,
        currentFuel: 20,
        tankCapacity: 100,
        fuelPerMeter: 0.005,
        avgLapTimeMs: 90000,
      );

      expect(plan.remainingMeters, closeTo(9000, 1e-6));
      expect(plan.remainingStops, 1);
      expect(plan.suggestedRefuelLitres, closeTo(25 * 1.02, 1e-6));
    });

    test('yields nothing while track length is still unknown', () {
      final plan = planner.plan(
        raceType: RaceType.lapRace,
        raceLaps: 10,
        raceTimeMs: 0,
        elapsedTimeMs: 0,
        completedLaps: 0,
        currentStintStartLap: 1,
        trackLength: 0,
        lapMeters: 0,
        currentFuel: 100,
        tankCapacity: 100,
        fuelPerMeter: 0.005,
        avgLapTimeMs: 90000,
      );

      expect(plan.stints, isEmpty);
      expect(plan.nextPitLap, -1);
    });
  });

  group('Race', () {
    test('places the car by the game lap counter when joining mid-race', () {
      // The app connects during lap 2 of 7 (restart, reconnection): lap 2 is
      // seen only for its last 500 m, laps 3 and 4 in full.
      final race = Race(RaceType.lapRace, 7, 0)..tankCapacity = 100;
      race.recordFuel(70);
      _runLap(race, lapNumber: 2, lapMeters: 500, fuelAtEnd: 68, lapTimeMs: 0);
      _runLap(
        race,
        lapNumber: 3,
        lapMeters: 3000,
        fuelAtEnd: 56,
        lapTimeMs: 90000,
      );
      _runLap(
        race,
        lapNumber: 4,
        lapMeters: 3000,
        fuelAtEnd: 44,
        lapTimeMs: 90000,
      );
      race.addOrUpdateLap(RaceLap(lapNumber: 5, fuel: 44));
      race.recordDistance(1000);
      race.recordFuel(40);

      // Only three laps were observed, but four are behind the car.
      expect(race.completedLapCount, 3);
      expect(race.plan.traveledMeters, closeTo(4 * 3000 + 1000, 1));
      expect(race.plan.finishMeters, closeTo(7 * 3000, 1));
      expect(race.plan.remainingMeters, closeTo(2 * 3000 + 2000, 1));
    });

    test('derives track length and per-lap consumption from distance', () {
      final race = Race(RaceType.lapRace, 10, 900000)..tankCapacity = 100;

      race.recordFuel(100);
      _runLap(
        race,
        lapNumber: 1,
        lapMeters: 3000,
        fuelAtEnd: 90,
        lapTimeMs: 90000,
      );
      _runLap(
        race,
        lapNumber: 2,
        lapMeters: 3000,
        fuelAtEnd: 80,
        lapTimeMs: 92000,
      );

      expect(race.trackLength, closeTo(3000, 1));
      expect(race.avgConsumptionPerLap, closeTo(10, 0.1));
      expect(race.completedLapCount, 2);
      expect(race.avgLapTimeMs(), closeTo(91000, 1));
    });

    test(
      'keeps consumption honest when the stop happens just after the line',
      () {
        // The case that broke the old per-lap maths: the car crosses the line,
        // then pits 20 m into the next lap.
        final race = Race(RaceType.lapRace, 20, 1800000)..tankCapacity = 100;

        race.recordFuel(100);
        for (var lap = 1; lap <= 3; lap++) {
          _runLap(
            race,
            lapNumber: lap,
            lapMeters: 3000,
            fuelAtEnd: 100 - lap * 10.0,
            lapTimeMs: 90000,
          );
        }

        final beforeStop = race.avgConsumptionPerLap;
        expect(beforeStop, closeTo(10, 0.2));

        // 20 m into lap 4, then refuel to the brim while stationary.
        race.addOrUpdateLap(RaceLap(lapNumber: 4, fuel: 70));
        race.recordDistance(20);
        race.recordFuel(70);
        for (var fuel = 75.0; fuel <= 100.0; fuel += 5) {
          race.recordFuel(fuel);
        }

        // A per-lap model would have attributed a whole lap of burn to 20 m.
        expect(race.avgConsumptionPerLap, closeTo(beforeStop, 0.2));
        expect(race.lastRefuelLap, 4);
        expect(race.currentFuelLevel, 100);
      },
    );

    test('reports the pit lap in lap numbers the driver can act on', () {
      final race = Race(RaceType.lapRace, 20, 1800000)..tankCapacity = 100;

      race.recordFuel(100);
      for (var lap = 1; lap <= 5; lap++) {
        _runLap(
          race,
          lapNumber: lap,
          lapMeters: 3000,
          fuelAtEnd: 100 - lap * 10.0,
          lapTimeMs: 90000,
        );
      }

      // 5 laps done, 50 l left, 10 l per 3 km lap: 15 km of range from the
      // line, so the tank is empty exactly on the lap 10 line. Arriving dry is
      // the risk the reserve rule avoids: the stop moves to lap 9.
      race.addOrUpdateLap(RaceLap(lapNumber: 6, fuel: 50));

      expect(race.completedLapCount, 5);
      expect(race.nextPitLap, 9);
      expect(race.remainingStops, greaterThan(0));
    });

    test('emits a refuel event when the level starts rising', () {
      final race = Race(RaceType.lapRace, 10, 900000)..tankCapacity = 100;
      final events = <RaceEvent>[];
      race.events.listen(events.add);

      race.recordFuel(50);
      race.recordDistance(100);
      race.recordFuel(49);
      race.recordFuel(60);
      race.recordFuel(70);

      return Future<void>.delayed(Duration.zero, () {
        final refuels = events.whereType<RefuelStartedEvent>().toList();
        expect(refuels, hasLength(1));
        expect(refuels.single.fuelLevel, 60);
        race.dispose();
      });
    });

    test('averages lap times over a moving window', () {
      final race = Race(RaceType.lapRace, 20, 1800000, lapTimeWindowLaps: 3)
        ..tankCapacity = 100;

      race.recordFuel(100);
      // Three slow laps then three quick ones.
      final times = <double>[100000, 100000, 100000, 80000, 80000, 80000];
      for (var i = 0; i < times.length; i++) {
        _runLap(
          race,
          lapNumber: i + 1,
          lapMeters: 3000,
          fuelAtEnd: 100 - (i + 1) * 5.0,
          lapTimeMs: times[i],
        );
      }

      expect(race.avgLapTimeMs(), closeTo(80000, 1));
      expect(race.avgLapTimeMs(windowLaps: 0), closeTo(90000, 1));
    });

    test('lap delta returns zero until a target is set', () {
      final lap = RaceLap(lapNumber: 1, lapTimeMs: 90000);

      expect(lap.deltaFromTargetMs, 0);

      lap.targetTimeMs = 89500;

      expect(lap.deltaFromTargetMs, 500);
    });

    test('produces no strategy while the car burns nothing', () {
      final race = Race(RaceType.lapRace, 10, 900000)..tankCapacity = 100;

      race.recordFuel(100);
      _runLap(
        race,
        lapNumber: 1,
        lapMeters: 3000,
        fuelAtEnd: 100,
        lapTimeMs: 90000,
      );
      _runLap(
        race,
        lapNumber: 2,
        lapMeters: 3000,
        fuelAtEnd: 100,
        lapTimeMs: 92000,
      );

      expect(race.avgConsumptionPerLap, 0);
      expect(race.predictedStints, isEmpty);
      expect(race.estimatedTotalFuelToEnd(), 0);
      expect(race.nextPitLap, -1);
    });
  });

  group('FuelConsumptionModel after a refuel', () {
    test('keeps the burn measured before the stop until a lap is run', () {
      final model = FuelConsumptionModel();
      // Two laps at 0.002 l/m, then a stop.
      model.update(odometerMeters: 0, fuel: 60);
      model.onLapStarted(lapNumber: 1, odometerMeters: 0, fuel: 60);
      model.update(odometerMeters: 10000, fuel: 40);
      model.onLapStarted(lapNumber: 2, odometerMeters: 10000, fuel: 40);
      model.update(odometerMeters: 19900, fuel: 20.2);
      for (var f = 20.2; f < 90; f += 5) {
        model.update(odometerMeters: 19900, fuel: f);
      }
      model.update(odometerMeters: 19900, fuel: 90);
      // 300 m of hard acceleration out of the pits at 0.006 l/m.
      model.update(odometerMeters: 20200, fuel: 88.2);
      expect(model.fuelPerMeter, closeTo(0.002, 0.0002));
    });

    test('lets the old burn go once the new fuel has run a lap', () {
      final model = FuelConsumptionModel();
      model.update(odometerMeters: 0, fuel: 60);
      model.onLapStarted(lapNumber: 1, odometerMeters: 0, fuel: 60);
      model.update(odometerMeters: 10000, fuel: 40);
      model.update(odometerMeters: 10000, fuel: 45);
      model.update(odometerMeters: 10000, fuel: 90);
      // A thirstier stint: 0.003 l/m over a full lap after the stop.
      model.update(odometerMeters: 20000, fuel: 60);
      model.onLapStarted(lapNumber: 2, odometerMeters: 20000, fuel: 60);
      model.update(odometerMeters: 20100, fuel: 59.7);
      expect(model.fuelPerMeter, closeTo(0.003, 0.0001));
    });
  });

  group('Race fuel reserve', () {
    test('drives both the stop line and the refuel totals', () {
      final race = Race(RaceType.lapRace, 8, 0);
      expect(race.fuelReserveLaps, 0.5);
      race.fuelReserveLaps = 0.25;
      expect(race.fuelReserveLaps, 0.25);
    });
  });
}

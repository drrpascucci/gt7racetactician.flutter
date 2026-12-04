import 'package:gt7_domain/gt7_domain.dart';
import 'package:test/test.dart';

const _lapMeters = 4000.0;

/// Runs one lap the way telemetry feeds it: the lap opens, metres and fuel
/// arrive, then the lap closes with its official time.
void _lap(
  Race race,
  int lapNumber, {
  required double timeMs,
  double fuelUsed = 3,
  List<double> shiftRpms = const [],
  double shiftThrottle = 1,
}) {
  final startFuel = race.currentFuelLevel;
  race.addOrUpdateLap(RaceLap(lapNumber: lapNumber, fuel: startFuel));
  for (var i = 1; i <= 10; i++) {
    race.recordDistance(_lapMeters / 10);
    race.recordFuel(startFuel - fuelUsed * i / 10);
  }
  for (final rpm in shiftRpms) {
    race.recordUpshift(
      ShiftSample(
        fromGear: 3,
        rpm: rpm,
        revWarningRpm: 8000,
        revLimiterRpm: 9000,
        throttle: shiftThrottle,
      ),
    );
  }
  race.addOrUpdateLap(
    RaceLap(
      lapNumber: lapNumber,
      fuel: race.currentFuelLevel,
      lapTimeMs: timeMs,
      distanceMeters: _lapMeters,
      complete: true,
    ),
  );
}

Race _race({int laps = 10}) {
  final race = Race(RaceType.lapRace, laps, 0);
  race.recordFuel(60);
  return race;
}

void main() {
  group('ShiftPoint', () {
    test('100% is the game shift light, short shift scales it', () {
      expect(
        ShiftPoint.targetRpm(
          revWarningRpm: 8000,
          revLimiterRpm: 9000,
          shiftPercentage: 100,
        ),
        8000,
      );
      expect(
        ShiftPoint.targetRpm(
          revWarningRpm: 8000,
          revLimiterRpm: 9000,
          shiftPercentage: 90,
        ),
        7200,
      );
    });

    test('falls back to the limiter, then to a default', () {
      expect(
        ShiftPoint.targetRpm(
          revWarningRpm: 0,
          revLimiterRpm: 9000,
          shiftPercentage: 100,
        ),
        9000,
      );
      expect(
        ShiftPoint.targetRpm(revWarningRpm: 0, shiftPercentage: 100),
        ShiftPoint.fallbackRpm,
      );
    });
  });

  group('wet race', () {
    test('marks every lap touched while wet, starting dry', () {
      final race = _race();
      expect(race.isWet, isFalse);
      _lap(race, 1, timeMs: 100000);
      _lap(race, 2, timeMs: 100000);
      race.addOrUpdateLap(RaceLap(lapNumber: 3, fuel: race.currentFuelLevel));
      race.isWet = true; // rain arrives mid-lap 3
      _lap(race, 3, timeMs: 120000);
      _lap(race, 4, timeMs: 130000);
      race.addOrUpdateLap(RaceLap(lapNumber: 5, fuel: race.currentFuelLevel));
      race.isWet = false; // drying mid-lap 5: still a wet lap
      _lap(race, 5, timeMs: 115000);
      _lap(race, 6, timeMs: 101000);
      expect(race.wetLaps, {3, 4, 5});
    });

    test('lap targets grow by 30% in the wet', () {
      final race = _race();
      race.isWet = true;
      _lap(race, 1, timeMs: 130000);
      // 1'00" in the dry becomes 1'18" in the wet.
      expect(race.targetForLap(1, 60000), closeTo(78000, 0.001));
      expect(race.targetForLap(2, 60000), 60000);
    });

    test('the average window reports its share of wet laps', () {
      final race = _race();
      for (var lap = 1; lap <= 3; lap++) {
        _lap(race, lap, timeMs: 100000);
      }
      race.isWet = true;
      for (var lap = 4; lap <= 5; lap++) {
        _lap(race, lap, timeMs: 130000);
      }
      expect(race.wetShareOfLapTimeWindow, closeTo(2 / 5, 1e-9));
    });

    test('a restart keeps the call but forgets the laps', () {
      final race = _race();
      race.isWet = true;
      _lap(race, 1, timeMs: 100000);
      race.reset();
      expect(race.isWet, isTrue);
      expect(race.wetLaps, isEmpty);
    });
  });

  group('race end', () {
    test('a lap race ends when the counter passes the race length', () {
      final race = _race(laps: 3);
      for (var lap = 1; lap <= 3; lap++) {
        _lap(race, lap, timeMs: 100000);
      }
      expect(race.isFinished, isFalse);
      race.addOrUpdateLap(RaceLap(lapNumber: 4, fuel: race.currentFuelLevel));
      expect(race.isFinished, isTrue);
    });

    test('a time race ends at the first line after the clock runs out', () {
      final race = Race(RaceType.timeRace, 0, 250000)..recordFuel(60);
      _lap(race, 1, timeMs: 100000);
      _lap(race, 2, timeMs: 100000);
      race.addOrUpdateLap(RaceLap(lapNumber: 3, fuel: race.currentFuelLevel));
      expect(race.isFinished, isFalse); // 200 s of 250 s
      _lap(race, 3, timeMs: 100000);
      race.addOrUpdateLap(RaceLap(lapNumber: 4, fuel: race.currentFuelLevel));
      expect(race.isFinished, isTrue);
    });
  });

  group('RaceReport', () {
    test('rates only clean laps: start, pit and off-pace laps are out', () {
      final race = _race();
      _lap(race, 1, timeMs: 110000); // standing start
      for (var lap = 2; lap <= 4; lap++) {
        _lap(race, lap, timeMs: 100000 + lap * 100.0);
      }
      _lap(race, 5, timeMs: 108000); // spin
      // A stop at 20 m into lap 6: lap 5 ran into the lane... but lap 5 is
      // already off pace, so take lap 7 instead.
      _lap(race, 6, timeMs: 100300);
      race.addOrUpdateLap(RaceLap(lapNumber: 7, fuel: race.currentFuelLevel));
      race.recordDistance(20);
      race.notifyPitLane(7, race.currentFuelLevel, true);
      race.recordFuel(race.currentFuelLevel + 20); // refuel
      race.notifyPitLane(7, race.currentFuelLevel, false);
      _lap(race, 7, timeMs: 130000);
      _lap(race, 8, timeMs: 100250);

      final report = RaceReport.fromRace(race, shiftPercentage: 100);
      final kinds = {for (final l in report.laps) l.lapNumber: l.kind};
      expect(kinds[1], ReportLapKind.start);
      expect(kinds[5], ReportLapKind.offPace);
      expect(kinds[6], ReportLapKind.inLap);
      expect(kinds[7], ReportLapKind.pit);
      expect(kinds[8], ReportLapKind.clean);
      expect(report.dry.lapTimes.count, 4); // laps 2, 3, 4, 8
      expect(report.dry.lapTimes.rating, ConsistencyRating.excellent);
      expect(
        report.laps.firstWhere((l) => l.lapNumber == 7).fuelUsedLitres,
        isNull,
      );
    });

    test('dry and wet laps are judged apart', () {
      final race = _race();
      _lap(race, 1, timeMs: 110000);
      _lap(race, 2, timeMs: 100000);
      _lap(race, 3, timeMs: 100200);
      race.isWet = true;
      race.addOrUpdateLap(RaceLap(lapNumber: 4, fuel: race.currentFuelLevel));
      _lap(race, 4, timeMs: 128000);
      _lap(race, 5, timeMs: 128300);

      final report = RaceReport.fromRace(race, shiftPercentage: 100);
      expect(report.hasWetLaps, isTrue);
      expect(report.dry.lapTimes.count, 2);
      expect(report.wet.lapTimes.count, 2);
      // Mixed together the 28 s gap would look like dreadful consistency.
      expect(report.dry.lapTimes.rating, ConsistencyRating.excellent);
      expect(report.wet.lapTimes.rating, ConsistencyRating.excellent);
    });

    test('fuel consistency follows the litres per lap', () {
      final race = _race();
      _lap(race, 1, timeMs: 110000, fuelUsed: 3.5);
      _lap(race, 2, timeMs: 100000, fuelUsed: 3.0);
      _lap(race, 3, timeMs: 100000, fuelUsed: 3.6);
      _lap(race, 4, timeMs: 100000, fuelUsed: 2.6);
      final report = RaceReport.fromRace(race, shiftPercentage: 100);
      expect(report.dry.fuel.count, 3);
      expect(report.dry.fuel.mean, closeTo(3.067, 0.01));
      expect(report.dry.fuel.rating, ConsistencyRating.poor);
    });

    test('shift points: target, band, lifted throttle left out', () {
      final race = _race();
      _lap(race, 1, timeMs: 110000, shiftRpms: [6000, 6000]);
      _lap(race, 2, timeMs: 100000, shiftRpms: [7200, 7250, 7150, 6800]);
      _lap(race, 3, timeMs: 100000, shiftRpms: [7600, 7210]);
      // Lifted throttle (traffic): not a shift-point decision.
      _lap(race, 4, timeMs: 100000, shiftRpms: [5000], shiftThrottle: 0.3);

      final report = RaceReport.fromRace(race, shiftPercentage: 90);
      final shifts = report.shifts;
      expect(shifts.targetRpm, 7200);
      expect(shifts.count, 6);
      expect(shifts.ignored, 3); // lap 1 (start) twice and the lifted one
      expect(shifts.withinTolerance, 4); // 7200, 7250, 7150, 7210
      expect(shifts.early, 1); // 6800
      expect(shifts.late, 1); // 7600
      expect(shifts.rating, ConsistencyRating.good);
    });

    test('a lap seen only in part is not rated', () {
      final race = _race();
      _lap(race, 1, timeMs: 110000);
      _lap(race, 2, timeMs: 100000);
      // Packets lost for half of lap 3: its fuel and shifts are incomplete.
      final startFuel = race.currentFuelLevel;
      race.addOrUpdateLap(RaceLap(lapNumber: 3, fuel: startFuel));
      race.recordDistance(_lapMeters / 2);
      race.recordFuel(startFuel - 1.5);
      race.addOrUpdateLap(
        RaceLap(
          lapNumber: 3,
          fuel: race.currentFuelLevel,
          lapTimeMs: 100100,
          distanceMeters: _lapMeters / 2,
          complete: true,
        ),
      );
      final report = RaceReport.fromRace(race, shiftPercentage: 100);
      final lap3 = report.laps.firstWhere((l) => l.lapNumber == 3);
      expect(lap3.kind, ReportLapKind.partial);
      expect(lap3.fuelUsedLitres, isNull);
    });

    test('two slow laps cannot shield each other from the off-pace cut', () {
      final race = _race();
      _lap(race, 1, timeMs: 225000);
      _lap(race, 2, timeMs: 233700); // traffic after the start
      _lap(race, 3, timeMs: 243500); // incident
      _lap(race, 4, timeMs: 219800);
      _lap(race, 5, timeMs: 221500);
      final report = RaceReport.fromRace(race, shiftPercentage: 100);
      final kinds = {for (final l in report.laps) l.lapNumber: l.kind};
      expect(kinds[2], ReportLapKind.offPace);
      expect(kinds[3], ReportLapKind.offPace);
      expect(report.dry.lapTimes.count, 2);
    });

    test('a race with no laps yields no data, not an error', () {
      final report = RaceReport.fromRace(_race(), shiftPercentage: 100);
      expect(report.laps, isEmpty);
      expect(report.dry.lapTimes.rating, ConsistencyRating.noData);
      expect(report.shifts.rating, ConsistencyRating.noData);
    });
  });
}

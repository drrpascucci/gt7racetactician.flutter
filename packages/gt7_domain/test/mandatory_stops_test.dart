import 'package:gt7_domain/gt7_domain.dart';
import 'package:test/test.dart';

void main() {
  const planner = StintPlanner();
  const track = 3000.0;
  // 15 l a lap, 100 l tank.
  const perMeter = 15 / track;

  StintPlan plan({
    int raceLaps = 30,
    int completedLaps = 0,
    double lapMeters = 0,
    double fuel = 100,
    int mandatory = 0,
    double lastStop = 0,
    bool boxNow = false,
    int? latestFirstStopLap,
  }) => planner.plan(
    raceType: RaceType.lapRace,
    raceLaps: raceLaps,
    raceTimeMs: 0,
    elapsedTimeMs: 0,
    completedLaps: completedLaps,
    currentStintStartLap: 1,
    trackLength: track,
    lapMeters: lapMeters,
    currentFuel: fuel,
    tankCapacity: 100,
    fuelPerMeter: perMeter,
    avgLapTimeMs: 90000,
    mandatoryStops: mandatory,
    lastStopMeters: lastStop,
    boxNow: boxNow,
    latestFirstStopLap: latestFirstStopLap,
  );

  test('no fuel stop needed: one mandatory stop halves the race', () {
    final p = plan(raceLaps: 6, mandatory: 1);
    expect(plan(raceLaps: 6).finishesWithoutStopping, isTrue);
    expect(p.finishesWithoutStopping, isFalse);
    expect(p.pitStops.map((s) => s.lap), [3]);
    expect(p.nextPitLap, 3);
    expect(p.remainingStops, 1);
    // Fuel for the last three laps plus half a lap of reserve.
    expect(p.pitStops.single.fuelAfterRefuelLitres, closeTo(52.5, 1e-6));
  });

  test('two mandatory stops make three equal stints', () {
    final p = plan(raceLaps: 6, mandatory: 2);
    expect(p.pitStops.map((s) => s.lap), [2, 4]);
    expect(p.stints, hasLength(3));
  });

  test('the stop lap holds still as the car runs', () {
    for (var lap = 0; lap < 3; lap++) {
      for (final meters in [0.0, 1500.0, 2900.0]) {
        final p = plan(
          raceLaps: 6,
          completedLaps: lap,
          lapMeters: meters,
          fuel: 100 - (lap * track + meters) * perMeter,
          mandatory: 1,
        );
        expect(p.nextPitLap, 3, reason: 'lap $lap at $meters m');
      }
    }
  });

  test('the fuel needing as many stops keeps the fuel plan', () {
    // 30 laps of 15 l on a 100 l tank: the fuel already needs stops.
    final free = plan();
    final ruled = plan(mandatory: free.pitStops.length);
    expect(ruled.pitStops.map((s) => s.lap), free.pitStops.map((s) => s.lap));
  });

  test('more mandatory stops than the fuel needs: equal parts', () {
    // 12 laps: the fuel needs one stop, the rules three.
    final p = plan(raceLaps: 12, mandatory: 3);
    expect(p.pitStops.map((s) => s.lap), [3, 6, 9]);
    for (final stop in p.pitStops) {
      expect(stop.fuelAfterRefuelLitres, lessThanOrEqualTo(100));
    }
  });

  test('never later than the fuel allows', () {
    // 20 l on board: two laps at most, with the reserve one.
    final p = plan(raceLaps: 6, fuel: 20, mandatory: 1);
    expect(p.nextPitLap, 1);
  });

  test('after a stop, the rest of the race is split from there', () {
    // Laps 4 to 10, with fuel to the flag: the stop goes half way.
    final p = plan(
      raceLaps: 10,
      completedLaps: 4,
      lapMeters: 500,
      fuel: 90,
      mandatory: 1,
      lastStop: 4 * track,
    );
    expect(p.nextPitLap, 7);
  });

  test('in the lane the stop under way is one of them', () {
    final p = plan(
      raceLaps: 6,
      completedLaps: 3,
      lapMeters: 30,
      fuel: 50,
      mandatory: 1,
      boxNow: true,
    );
    expect(p.pitStops, hasLength(1));
    expect(p.pitStops.single.lap, 3);
    // To the flag, plus the reserve.
    expect(
      p.refuelTargetLitres,
      closeTo((3 * track - 30) * perMeter + 7.5, 1e-6),
    );
  });

  test('stopping now leaves the fuel for the next stint only', () {
    final p = plan(raceLaps: 12, mandatory: 2);
    // Two stops in 12 laps: after one now, six laps to the next.
    expect(p.refuelTargetLitres, closeTo(6 * 15 + 7.5, 1e-6));
  });

  test('a stop on the last lap is never planned', () {
    final p = plan(raceLaps: 2, completedLaps: 1, lapMeters: 100, mandatory: 3);
    expect(p.pitStops, isEmpty);
    expect(p.finishesWithoutStopping, isTrue);
  });

  test('a time race charges the mandatory stop', () {
    StintPlan timed(int mandatory) => planner.plan(
      raceType: RaceType.timeRace,
      raceLaps: 0,
      raceTimeMs: 10 * 90000,
      elapsedTimeMs: 0,
      completedLaps: 0,
      currentStintStartLap: 1,
      trackLength: track,
      lapMeters: 0,
      currentFuel: 100,
      tankCapacity: 100,
      fuelPerMeter: 1 / track,
      avgLapTimeMs: 90000,
      pitStopTimeMs: 2 * 90000,
      mandatoryStops: mandatory,
    );
    expect(timed(0).finishMeters, greaterThan(timed(1).finishMeters));
    expect(timed(1).pitStops, hasLength(1));
  });

  group('Race counts the stops made', () {
    test('a stop made leaves one less to plan', () {
      final race = Race(RaceType.lapRace, 10, 0)..mandatoryStops = 2;
      expect(race.mandatoryStopsLeft, 2);
      race.notifyPitLane(3, 40, true);
      // The stop under way is still to be planned.
      expect(race.mandatoryStopsLeft, 2);
      race.notifyPitLane(4, 60, false);
      expect(race.pitStopsMade, 1);
      expect(race.mandatoryStopsLeft, 1);
    });

    test('no stop counted before the start', () {
      final race = Race(RaceType.lapRace, 10, 0)..mandatoryStops = 1;
      race.notifyPitLane(0, 40, true);
      race.notifyPitLane(0, 40, false);
      expect(race.mandatoryStopsLeft, 1);
    });
  });
}

import 'package:gt7_domain/gt7_domain.dart';
import 'package:test/test.dart';

void main() {
  const planner = StintPlanner();
  const track = 3000.0;

  /// 5 l a lap by default: a 100 l tank covers 19 laps with the reserve.
  StintPlan plan(
    List<int> laps, {
    int raceLaps = 20,
    int completedLaps = 0,
    double lapMeters = 0,
    double fuel = 100,
    double perLap = 5,
    double lastStop = 0,
    bool boxNow = false,
    double trackLength = track,
    int mandatory = 0,
  }) => planner.plan(
    raceType: RaceType.lapRace,
    raceLaps: raceLaps,
    raceTimeMs: 0,
    elapsedTimeMs: 0,
    completedLaps: completedLaps,
    currentStintStartLap: 1,
    trackLength: trackLength,
    lapMeters: lapMeters,
    currentFuel: fuel,
    tankCapacity: 100,
    fuelPerMeter: perLap / track,
    avgLapTimeMs: 90000,
    mandatoryStops: mandatory,
    lastStopMeters: lastStop,
    boxNow: boxNow,
    manualStopLaps: laps,
  );

  List<int> lapsOf(StintPlan p) => p.pitStops.map((s) => s.lap).toList();

  test('the stops fall on the laps picked, fuelled up to the next one', () {
    final p = plan([5, 12]);
    expect(lapsOf(p), [5, 12]);
    expect(p.nextPitLap, 5);
    expect(p.earliestPitLap, 5);
    expect(p.remainingStops, 2);
    // Seven laps and half a lap in reserve, then eight and a half.
    expect(p.pitStops[0].fuelAfterRefuelLitres, closeTo(37.5, 1e-6));
    expect(p.pitStops[1].fuelAfterRefuelLitres, closeTo(42.5, 1e-6));
    expect(p.stints, hasLength(3));
  });

  test('they replace the mandatory stops', () {
    expect(lapsOf(plan([5], mandatory: 3)), [5]);
  });

  test('laps from the last one on are ignored', () {
    expect(lapsOf(plan([5, 20, 31])), [5]);
    // None usable: the automatic strategy.
    expect(plan([20], perLap: 4).finishesWithoutStopping, isTrue);
  });

  test('the pit lap stays the next stop until its line', () {
    final p = plan([5, 12], completedLaps: 4, lapMeters: 2900, fuel: 75);
    expect(p.nextPitLap, 5);
    final after = plan([5, 12], completedLaps: 5, lapMeters: 10, fuel: 75);
    expect(after.nextPitLap, 12);
  });

  test('fuel that does not last brings the stop forward', () {
    // 40 l: eight laps, seven with the reserve.
    final p = plan([10, 15], fuel: 40);
    expect(lapsOf(p), [7, 15]);
    expect(p.pitStops[0].fuelAfterRefuelLitres, closeTo(42.5, 1e-6));
    // The stop made on lap 7 was the one of lap 10.
    final after = plan(
      [10, 15],
      completedLaps: 7,
      lapMeters: 400,
      fuel: 42,
      lastStop: 7 * track,
    );
    expect(lapsOf(after), [15]);
  });

  test('far too little fuel adds a stop, the planned one stays', () {
    // 20 l: three laps with the reserve, less than half way to lap 10.
    final p = plan([10], fuel: 20);
    expect(lapsOf(p), [3, 10]);
    final after = plan(
      [10],
      completedLaps: 3,
      lapMeters: 400,
      fuel: 40,
      lastStop: 3 * track,
    );
    expect(lapsOf(after), [10]);
  });

  test('fuel stops are added when the flag is out of reach', () {
    // 15 l a lap: six laps a tank.
    final p = plan([2], perLap: 15);
    expect(lapsOf(p).first, 2);
    expect(p.pitStops.length, greaterThan(2));
    var from = 0.0;
    var fuel = 100.0;
    for (final stop in p.pitStops) {
      expect((stop.raceMeters - from) / track * 15, lessThanOrEqualTo(fuel));
      from = stop.raceMeters;
      fuel = stop.fuelAfterRefuelLitres;
    }
    expect((20 * track - from) / track * 15, lessThanOrEqualTo(fuel));
  });

  test('in the lane: the litres go to the next planned stop', () {
    for (final meters in [2950.0, 3021.0]) {
      final p = plan(
        [5, 12],
        completedLaps: 4,
        lapMeters: meters,
        fuel: 70,
        boxNow: true,
      );
      expect(p.pitStops, hasLength(2));
      expect(p.pitStops.last.lap, 12);
      final left = 12 * track - (4 * track + meters);
      expect(p.refuelTargetLitres, closeTo(left / track * 5 + 2.5, 1e-6));
    }
  });

  test('no fuel burned: the stops stand, without litres', () {
    final p = plan([5, 12], perLap: 0);
    expect(lapsOf(p), [5, 12]);
    expect(p.pitStops.first.fuelAfterRefuelLitres, 0);
    expect(p.nextPitLap, 5);
  });

  test('lap 1 on an unknown track: the lap is known all the same', () {
    final p = plan([1, 9], trackLength: 0, perLap: 0);
    expect(p.nextPitLap, 1);
    expect(p.remainingStops, 2);
    expect(p.pitStops, isEmpty);
    expect(plan([], trackLength: 0).nextPitLap, -1);
  });

  test('a time race pays for the stops picked', () {
    StintPlan timed(List<int> laps) => planner.plan(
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
      manualStopLaps: laps,
    );
    expect(lapsOf(timed([4])), [4]);
    expect(timed([4]).finishMeters, lessThan(timed([]).finishMeters));
  });

  test('Race sorts the laps, and going back to automatic clears them', () {
    final race = Race(RaceType.lapRace, 10, 0)..manualStopLaps = [7, 3, 7, 0];
    expect(race.manualStopLaps, [3, 7]);
    race.manualStopLaps = const [];
    expect(race.manualStopLaps, isEmpty);
  });
}

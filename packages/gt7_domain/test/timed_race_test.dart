import 'package:gt7_domain/gt7_domain.dart';
import 'package:test/test.dart';

/// Time races end at the first line crossed after the clock runs out. See
/// `docs/timed_race_test_plan.md` for the case numbers.
void main() {
  const planner = StintPlanner();
  const trackLength = 3000.0;

  StintPlan plan({
    double raceTimeMs = 30 * 60 * 1000,
    double elapsedTimeMs = 0,
    int completedLaps = 0,
    double lapMeters = 0,
    double avgLapTimeMs = 97000,
    double currentFuel = 100,
    double pitStopTimeMs = 0,
    RaceType raceType = RaceType.timeRace,
    int raceLaps = 0,
  }) {
    return planner.plan(
      raceType: raceType,
      raceLaps: raceLaps,
      raceTimeMs: raceTimeMs,
      elapsedTimeMs: elapsedTimeMs,
      completedLaps: completedLaps,
      currentStintStartLap: 1,
      trackLength: trackLength,
      lapMeters: lapMeters,
      currentFuel: currentFuel,
      tankCapacity: 100,
      fuelPerMeter: 0.005,
      avgLapTimeMs: avgLapTimeMs,
      pitStopTimeMs: pitStopTimeMs,
    );
  }

  group('finish line of a time race', () {
    test('D1: 30 minutes at 97 s a lap runs out on lap 19', () {
      // 1800 / 97 = 18.6 laps when the clock stops.
      expect(plan().finishMeters, closeTo(19 * trackLength, 1e-6));
    });

    test('D2: counts the lap in progress from the line, not the car', () {
      // Half way round lap 13 with 420 s left at 100 s a lap: time runs out
      // 4.2 laps from here, during lap 17, so the flag is its line.
      final p = plan(
        elapsedTimeMs: 1380000,
        completedLaps: 12,
        lapMeters: 1500,
        avgLapTimeMs: 100000,
      );
      expect(p.finishMeters, closeTo(17 * trackLength, 1e-6));
      expect(p.remainingMeters, closeTo(17 * trackLength - 37500, 1e-6));
    });

    test('D3: stays on the same line while the car runs at pace', () {
      // At a steady 97 s lap the clock and the car advance together, so the
      // projected flag must not drift through the lap.
      const lapMs = 97000.0;
      final finishes = <double>{};
      for (var m = 0.0; m < trackLength; m += 250) {
        final elapsed = 5 * lapMs + lapMs * m / trackLength;
        finishes.add(
          plan(
            elapsedTimeMs: elapsed,
            completedLaps: 5,
            lapMeters: m,
          ).finishMeters,
        );
      }
      expect(finishes, {19 * trackLength});
    });

    test('a clock running out exactly on a line adds the lap', () {
      // 30 min at 100 s is 18.0 laps: plan the fuel for the 19th.
      expect(
        plan(avgLapTimeMs: 100000).finishMeters,
        closeTo(19 * trackLength, 1e-6),
      );
    });

    test('D4: time running out just before a line counts one more lap', () {
      // 30 min at 100.2 s is 17.97 laps: the clock stops 3 s before the lap 18
      // line. A slightly quicker lap gets there in time, so plan for lap 19.
      expect(
        plan(avgLapTimeMs: 100170).finishMeters,
        closeTo(19 * trackLength, 1e-6),
      );
      // 30 min at 104 s is 17.3 laps: well inside lap 18.
      expect(
        plan(avgLapTimeMs: 104000).finishMeters,
        closeTo(18 * trackLength, 1e-6),
      );
    });

    test('D10: within a lap the flag can only move later', () {
      final p = planner.plan(
        raceType: RaceType.timeRace,
        raceLaps: 0,
        raceTimeMs: 30 * 60 * 1000,
        elapsedTimeMs: 0,
        completedLaps: 0,
        currentStintStartLap: 1,
        trackLength: trackLength,
        lapMeters: 0,
        currentFuel: 100,
        tankCapacity: 100,
        fuelPerMeter: 0.005,
        avgLapTimeMs: 104000,
        minFinalLap: 19,
      );
      expect(p.finishMeters, closeTo(19 * trackLength, 1e-6));
    });

    test('D10: on a new lap the flag moves earlier only past the band', () {
      StintPlan next(double avg) => planner.plan(
        raceType: RaceType.timeRace,
        raceLaps: 0,
        raceTimeMs: 30 * 60 * 1000,
        elapsedTimeMs: 0,
        completedLaps: 0,
        currentStintStartLap: 1,
        trackLength: trackLength,
        lapMeters: 0,
        currentFuel: 100,
        tankCapacity: 100,
        fuelPerMeter: 0.005,
        avgLapTimeMs: avg,
        minFinalLap: 19,
        minFinalLapHolds: false,
      );
      // 17.92 laps: inside twice the margin of the lap 18 line, keep 19.
      expect(next(100450).finishMeters, closeTo(19 * trackLength, 1e-6));
      // 17.3 laps: clearly inside lap 18.
      expect(next(104000).finishMeters, closeTo(18 * trackLength, 1e-6));
    });

    test('the lap in progress is placed by time when it is known', () {
      // 3 km lap, 100 s average: 30 s in but only 600 m round (a slow first
      // sector). By time the car is 0.3 laps round, by metres 0.2.
      StintPlan at({double? lapTimeMs}) => planner.plan(
        raceType: RaceType.timeRace,
        raceLaps: 0,
        raceTimeMs: 30 * 60 * 1000,
        elapsedTimeMs: 1530000,
        completedLaps: 15,
        currentStintStartLap: 1,
        trackLength: trackLength,
        lapMeters: 600,
        currentFuel: 100,
        tankCapacity: 100,
        fuelPerMeter: 0.005,
        avgLapTimeMs: 100000,
        currentLapTimeMs: lapTimeMs,
      );
      // 270 s left: 0.3 + 2.7 = 3.0 laps -> lap 19; 0.2 + 2.7 -> lap 18.
      expect(
        at(lapTimeMs: 30000).finishMeters,
        closeTo(19 * trackLength, 1e-6),
      );
      expect(at().finishMeters, closeTo(18 * trackLength, 1e-6));
    });

    test('D10: the latch does not outlive the clock', () {
      final p = planner.plan(
        raceType: RaceType.timeRace,
        raceLaps: 0,
        raceTimeMs: 30 * 60 * 1000,
        elapsedTimeMs: 1805000,
        completedLaps: 17,
        currentStintStartLap: 1,
        trackLength: trackLength,
        lapMeters: 2000,
        currentFuel: 100,
        tankCapacity: 100,
        fuelPerMeter: 0.005,
        avgLapTimeMs: 104000,
        minFinalLap: 19,
      );
      expect(p.finishMeters, closeTo(18 * trackLength, 1e-6));
    });

    test('D8: once time is up the lap in progress is the last', () {
      final p = plan(elapsedTimeMs: 1810000, completedLaps: 18, lapMeters: 900);
      expect(p.finishMeters, closeTo(19 * trackLength, 1e-6));
      expect(p.finishesWithoutStopping, isTrue);
    });

    test('D9: time up and not enough fuel for the last lap: box now', () {
      // 2100 m to the flag, 3 l = 600 m on board.
      final p = plan(
        elapsedTimeMs: 1810000,
        completedLaps: 18,
        lapMeters: 900,
        currentFuel: 3,
      );
      expect(p.finishMeters, closeTo(19 * trackLength, 1e-6));
      expect(p.finishesWithoutStopping, isFalse);
      expect(p.nextPitLap, 19);
    });

    StintPlan afterLine({required double lapTimeMs}) => planner.plan(
      raceType: RaceType.timeRace,
      raceLaps: 0,
      raceTimeMs: 30 * 60 * 1000,
      elapsedTimeMs: 1830000,
      completedLaps: 19,
      currentStintStartLap: 1,
      trackLength: trackLength,
      lapMeters: 600,
      currentFuel: 3,
      tankCapacity: 100,
      fuelPerMeter: 0.005,
      avgLapTimeMs: 97000,
      currentLapTimeMs: lapTimeMs,
    );

    test('a lap started with the clock run out is the cool-down lap', () {
      // Lap 20 began at 1810 s, after the 30 minutes: the flag was the lap
      // 19 line, nothing is left to plan.
      final p = afterLine(lapTimeMs: 20000);
      expect(p.remainingMeters, 0);
      expect(p.finishMeters, closeTo(19 * trackLength, 1e-6));
      expect(p.nextPitLap, -1);
      expect(p.stints, isEmpty);
    });

    test('a lap started a second before time is up is still raced', () {
      final p = afterLine(lapTimeMs: 31000);
      expect(p.finishMeters, closeTo(20 * trackLength, 1e-6));
      expect(p.remainingMeters, closeTo(trackLength - 600, 1e-6));
    });

    test('D11: no lap time yet means no finish estimate', () {
      final p = plan(avgLapTimeMs: 0);
      expect(p.finishMeters, 0);
      expect(p.nextPitLap, -1);
    });
  });

  group('pit stops in a time race', () {
    // 15 l a lap, 100 l tank: a full tank lasts 6.7 laps.

    test('D5: the time spent in the pits shortens the race', () {
      // 30 min at 103 s is 17.5 laps, so 18 without stops. Two stops of a
      // minute leave 28 min: 16.3 laps, so the flag comes a lap earlier.
      expect(
        plan(avgLapTimeMs: 103000).finishMeters,
        closeTo(18 * trackLength, 1e-6),
      );
      final p = plan(avgLapTimeMs: 103000, pitStopTimeMs: 60000);
      expect(p.finishMeters, closeTo(17 * trackLength, 1e-6));
      expect(p.remainingStops, 2);
    });

    test('D6: charges no more stops than the shorter race needs', () {
      // Three stops would cut the race to where two are enough: the plan
      // settles on the fewest stops that still cover their own time.
      final p = plan(
        raceTimeMs: 50 * 60 * 1000,
        avgLapTimeMs: 100500,
        pitStopTimeMs: 60000,
      );
      final stopsCharged = p.remainingStops;
      final expectedLaps =
          ((50 * 60 * 1000 - stopsCharged * 60000) / 100500 + 0.15).floor() + 1;
      expect(p.finishMeters, closeTo(expectedLaps * trackLength, 1e-6));
      final needed = ((p.remainingMeters - 20000) / 20000).ceil().clamp(0, 99);
      expect(needed, lessThanOrEqualTo(stopsCharged));
    });

    test('of a stop under way only the part still ahead is charged', () {
      // 1000 s left at the lap 9 line with 2 l on board: two more tanks are
      // needed. On track both stops are charged (880 s, 8.8 laps: 9 more).
      // In the lane the first stop is running on the clock: just in, it is
      // still all ahead; once its minute has gone by only the second is
      // charged (940 s, 9.4 laps: 10 more).
      StintPlan inLane(double underWayMs) => planner.plan(
        raceType: RaceType.timeRace,
        raceLaps: 0,
        raceTimeMs: 30 * 60 * 1000,
        elapsedTimeMs: 800000,
        completedLaps: 8,
        currentStintStartLap: 1,
        trackLength: trackLength,
        lapMeters: 0,
        currentFuel: 2,
        tankCapacity: 100,
        fuelPerMeter: 0.005,
        avgLapTimeMs: 100500,
        pitStopTimeMs: 60000,
        stopUnderWayMs: underWayMs,
        boxNow: true,
      );
      final onTrack = plan(
        elapsedTimeMs: 800000,
        completedLaps: 8,
        currentFuel: 2,
        avgLapTimeMs: 100500,
        pitStopTimeMs: 60000,
      );

      expect(onTrack.finishMeters, closeTo(17 * trackLength, 1e-6));
      expect(inLane(0).finishMeters, closeTo(17 * trackLength, 1e-6));
      expect(inLane(60000).finishMeters, closeTo(18 * trackLength, 1e-6));
    });

    test('lap races ignore the pit time', () {
      final p = plan(
        raceType: RaceType.lapRace,
        raceLaps: 18,
        pitStopTimeMs: 60000,
      );
      expect(p.finishMeters, closeTo(18 * trackLength, 1e-6));
    });
  });

  group('lap average and pit loss', () {
    Race raceWithStopOnLap3() {
      final race = Race(RaceType.timeRace, 0, 30 * 60 * 1000);
      const times = [100000.0, 101000.0, 163000.0, 99000.0];
      for (var i = 0; i < times.length; i++) {
        final lapNumber = i + 1;
        race.addOrUpdateLap(RaceLap(lapNumber: lapNumber, fuel: 50));
        if (lapNumber == 3) {
          race.notifyPitLane(3, 50, true);
          race.notifyPitLane(3, 90, false);
        }
        race.addOrUpdateLap(
          RaceLap(
            lapNumber: lapNumber,
            fuel: 50,
            lapTimeMs: times[i],
            complete: true,
          ),
        );
      }
      race.addOrUpdateLap(RaceLap(lapNumber: 5, fuel: 85, lapTimeMs: 20000));
      return race;
    }

    test('D7: laps with a stop stay out of the average', () {
      expect(raceWithStopOnLap3().avgLapTimeMs(), closeTo(100000, 1e-6));
    });

    test('the pit loss is measured on the last stop', () {
      final race = raceWithStopOnLap3()..pitLaneTimeMs = 30000;
      expect(race.pitStopTimeMs, closeTo(63000, 1e-6));
    });

    test('before any stop the configured pit time is used', () {
      final race = Race(RaceType.timeRace, 0, 30 * 60 * 1000)
        ..pitLaneTimeMs = 30000;
      race.addOrUpdateLap(
        RaceLap(lapNumber: 1, lapTimeMs: 100000, complete: true),
      );
      expect(race.pitStopTimeMs, 30000);
    });

    test('a stop crossing the line marks both laps', () {
      final race = Race(RaceType.timeRace, 0, 30 * 60 * 1000);
      race.addOrUpdateLap(RaceLap(lapNumber: 4, fuel: 5));
      race.notifyPitLane(4, 5, true);
      race.addOrUpdateLap(RaceLap(lapNumber: 5, fuel: 5));
      expect(race.pitLaps, {4, 5});
    });
  });

  group('race clock', () {
    test('includes the lap in progress and skips the run to the line', () {
      final race = Race(RaceType.timeRace, 0, 30 * 60 * 1000);
      race.addOrUpdateLap(RaceLap(lapNumber: 0, fuel: 100, lapTimeMs: 20000));
      race.addOrUpdateLap(
        RaceLap(lapNumber: 1, fuel: 95, lapTimeMs: 96000, complete: true),
      );
      race.addOrUpdateLap(RaceLap(lapNumber: 2, fuel: 92, lapTimeMs: 41000));

      expect(race.raceClockMs, closeTo(137000, 1e-6));
      // The completed-laps total keeps its old meaning.
      expect(race.elapsedTimeMs(), closeTo(96000, 1e-6));
    });
  });
}

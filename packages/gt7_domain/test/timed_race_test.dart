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
    double avgLapTimeMs = 95000,
    double currentFuel = 100,
  }) {
    return planner.plan(
      raceType: RaceType.timeRace,
      raceLaps: 0,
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
    );
  }

  group('finish line of a time race', () {
    test('D1: 30 minutes at 95 s a lap runs out on lap 19', () {
      // 1800 / 95 = 18.95 laps when the clock stops.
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
      // At a steady 95 s lap the clock and the car advance together, so the
      // projected flag must not drift through the lap.
      const lapMs = 95000.0;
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

    test('D8: once time is up the lap in progress is the last', () {
      final p = plan(elapsedTimeMs: 1810000, completedLaps: 18, lapMeters: 900);
      expect(p.finishMeters, closeTo(19 * trackLength, 1e-6));
      expect(p.finishesWithoutStopping, isTrue);
    });

    test('D11: no lap time yet means no finish estimate', () {
      final p = plan(avgLapTimeMs: 0);
      expect(p.finishMeters, 0);
      expect(p.nextPitLap, -1);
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

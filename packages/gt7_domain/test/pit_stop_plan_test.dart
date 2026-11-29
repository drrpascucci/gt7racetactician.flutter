import 'package:gt7_domain/gt7_domain.dart';
import 'package:test/test.dart';

void main() {
  const planner = StintPlanner();

  StintPlan lapRace({
    required int raceLaps,
    required int completedLaps,
    double lapMeters = 0,
    double trackLength = 3000,
    required double currentFuel,
    double tankCapacity = 100,
    double fuelPerMeter = 0.005,
  }) {
    return planner.plan(
      raceType: RaceType.lapRace,
      raceLaps: raceLaps,
      raceTimeMs: 0,
      elapsedTimeMs: 0,
      completedLaps: completedLaps,
      currentStintStartLap: 1,
      trackLength: trackLength,
      lapMeters: lapMeters,
      currentFuel: currentFuel,
      tankCapacity: tankCapacity,
      fuelPerMeter: fuelPerMeter,
      avgLapTimeMs: 90000,
    );
  }

  group('Le Mans 30 minute race (29/11), from the lap 2 line', () {
    // 8 laps of 13.4 km at 23.4 l a lap, 76.4 l on board, 100 l tank.
    StintPlan leMans(StintPlanner planner) => planner.plan(
      raceType: RaceType.lapRace,
      raceLaps: 8,
      raceTimeMs: 0,
      elapsedTimeMs: 0,
      completedLaps: 1,
      currentStintStartLap: 1,
      trackLength: 13400,
      lapMeters: 0,
      currentFuel: 76.4,
      tankCapacity: 100,
      fuelPerMeter: 23.4 / 13400,
      avgLapTimeMs: 225000,
    );

    test('counts the stops the race bar shows', () {
      // Half a lap of reserve: the stop moves to lap 3 and a second one is
      // needed. STOPS REMAINING read 1 while the bar showed both.
      final plan = leMans(planner);
      expect(plan.pitStops.map((s) => s.lap), [3, 5]);
      expect(plan.remainingStops, 2);
    });

    test('a quarter-lap reserve does it in one stop', () {
      final plan = leMans(
        const StintPlanner(refuelReserveLaps: 0.25, pitLineReserveLaps: 0.25),
      );
      expect(plan.nextPitLap, 4);
      expect(plan.pitStops, hasLength(1));
      expect(plan.remainingStops, 1);
      expect(plan.pitStops.single.fuelAfterRefuelLitres, closeTo(99.45, 0.1));
    });
  });

  group('race distance', () {
    test('measures car and flag from the lap 1 start line', () {
      final plan = lapRace(
        raceLaps: 10,
        completedLaps: 3,
        lapMeters: 1200,
        currentFuel: 100,
      );

      expect(plan.traveledMeters, closeTo(3 * 3000 + 1200, 1e-6));
      expect(plan.finishMeters, closeTo(10 * 3000, 1e-6));
    });

    test('keeps the distances when no stop is needed', () {
      final plan = lapRace(raceLaps: 4, completedLaps: 1, currentFuel: 100);

      expect(plan.finishesWithoutStopping, isTrue);
      expect(plan.pitStops, isEmpty);
      expect(plan.traveledMeters, closeTo(3000, 1e-6));
      expect(plan.finishMeters, closeTo(12000, 1e-6));
    });

    test('is known before the consumption is', () {
      final plan = lapRace(
        raceLaps: 10,
        completedLaps: 1,
        currentFuel: 100,
        fuelPerMeter: 0,
      );

      expect(plan.nextPitLap, -1);
      expect(plan.pitStops, isEmpty);
      expect(plan.finishMeters, closeTo(30000, 1e-6));
    });

    test('is empty while the track length is unknown', () {
      final plan = lapRace(
        raceLaps: 10,
        completedLaps: 0,
        trackLength: 0,
        currentFuel: 100,
      );

      expect(plan.pitStops, isEmpty);
      expect(plan.finishMeters, 0);
    });
  });

  group('pit stops', () {
    test('a single stop lands on the last reachable lap line', () {
      // 20 l give 4 km from 15 km: dry at 19 km, so the stop is at the 18 km
      // line. The last 6 km need 30 l plus half a lap (7.5 l) in reserve.
      final plan = lapRace(raceLaps: 8, completedLaps: 5, currentFuel: 20);

      expect(plan.pitStops, hasLength(1));
      final stop = plan.pitStops.single;
      expect(stop.stopNumber, 1);
      expect(stop.lap, 6);
      expect(stop.lap, plan.nextPitLap);
      expect(stop.raceMeters, closeTo(18000, 1e-6));
      expect(stop.fuelAfterRefuelLitres, closeTo(30 + 7.5, 1e-6));
    });

    test('a long race chains stops that are each reachable', () {
      const trackLength = 5000.0;
      const fuelPerMeter = 0.005;
      const tank = 100.0;
      final plan = lapRace(
        raceLaps: 30,
        completedLaps: 0,
        trackLength: trackLength,
        currentFuel: tank,
        tankCapacity: tank,
        fuelPerMeter: fuelPerMeter,
      );

      final stops = plan.pitStops;
      expect(stops.length, greaterThanOrEqualTo(plan.remainingStops));
      expect(stops.first.lap, plan.nextPitLap);

      var position = plan.traveledMeters;
      var fuel = tank;
      for (final stop in stops) {
        expect(stop.raceMeters, greaterThan(position));
        expect(stop.raceMeters % trackLength, closeTo(0, 1e-6));
        expect(stop.lap * trackLength, closeTo(stop.raceMeters, 1e-6));
        // The fuel on board reaches this stop.
        expect(
          position + fuel / fuelPerMeter,
          greaterThanOrEqualTo(stop.raceMeters),
        );
        expect(stop.fuelAfterRefuelLitres, lessThanOrEqualTo(tank));
        position = stop.raceMeters;
        fuel = stop.fuelAfterRefuelLitres;
      }
      // The last load reaches the flag.
      expect(
        position + fuel / fuelPerMeter,
        greaterThanOrEqualTo(plan.finishMeters),
      );
      expect(
        stops.map((s) => s.stopNumber),
        List<int>.generate(stops.length, (i) => i + 1),
      );
    });

    test('boxes right away when the next lap line is out of reach', () {
      // 0.25 l is 50 m of range, but the line is 100 m away.
      final plan = lapRace(
        raceLaps: 8,
        completedLaps: 4,
        lapMeters: 2900,
        currentFuel: 0.25,
      );

      final first = plan.pitStops.first;
      expect(first.raceMeters, closeTo(plan.traveledMeters, 1e-6));
      expect(first.lap, 4);
      // The driver is on lap 5: NEXT STOP must read BOX, not a lap already
      // behind the car.
      expect(plan.nextPitLap, 5);
    });

    test('time races estimate the flag from the average lap', () {
      final plan = planner.plan(
        raceType: RaceType.timeRace,
        raceLaps: 0,
        raceTimeMs: 60 * 60 * 1000,
        elapsedTimeMs: 0,
        completedLaps: 0,
        currentStintStartLap: 1,
        trackLength: 3000,
        lapMeters: 0,
        currentFuel: 50,
        tankCapacity: 100,
        fuelPerMeter: 0.005,
        avgLapTimeMs: 90500,
      );

      // 60 min / 90.5 s = 39.8 laps: the clock runs out on lap 40, which is
      // the last one.
      expect(plan.finishMeters, closeTo(40 * 3000, 1e-6));
      expect(plan.pitStops, isNotEmpty);
      expect(plan.pitStops.last.raceMeters, lessThan(plan.finishMeters));
    });
  });

  group('refuel total for a stop made now', () {
    test('covers the rest of the race from where the car is', () {
      // Lap 5 of 7 just started, 3 laps of 3 km left at 5 l/km: 45 l plus
      // half a lap (7.5 l) still in the tank at the flag.
      final plan = lapRace(raceLaps: 7, completedLaps: 4, currentFuel: 20);

      expect(plan.refuelTargetLitres, closeTo(45 + 7.5, 1e-6));
    });

    test('does not depend on the fuel already on board', () {
      final dry = lapRace(raceLaps: 7, completedLaps: 4, currentFuel: 5);
      final halfway = lapRace(raceLaps: 7, completedLaps: 4, currentFuel: 30);

      expect(dry.refuelTargetLitres, closeTo(halfway.refuelTargetLitres, 1e-9));
    });

    test('splits the distance evenly when more tanks are needed', () {
      // 18 laps of 3 km = 270 l: three stints of 90 l (+7.5 l reserve each),
      // not 100 + 100 + 70.
      final plan = lapRace(raceLaps: 20, completedLaps: 2, currentFuel: 10);

      expect(plan.refuelTargetLitres, closeTo(90 + 7.5, 1e-6));
    });

    test('is unknown before the consumption is', () {
      final plan = lapRace(
        raceLaps: 7,
        completedLaps: 1,
        currentFuel: 100,
        fuelPerMeter: 0,
      );

      expect(plan.refuelTargetLitres, 0);
    });
  });

  group('in the pit lane', () {
    test('the first stop is the one under way, loaded with the box total', () {
      // Lap 5 of 7 just started in the pit lane with 20 l: on track the plan
      // would stop at a later line, but the car is stopping now.
      final plan = planner.plan(
        raceType: RaceType.lapRace,
        raceLaps: 7,
        raceTimeMs: 0,
        elapsedTimeMs: 0,
        completedLaps: 4,
        currentStintStartLap: 1,
        trackLength: 3000,
        lapMeters: 40,
        currentFuel: 20,
        tankCapacity: 100,
        fuelPerMeter: 0.005,
        avgLapTimeMs: 90000,
        boxNow: true,
      );

      expect(plan.pitStops, hasLength(1));
      final stop = plan.pitStops.single;
      expect(stop.raceMeters, closeTo(4 * 3000 + 40, 1e-6));
      expect(
        stop.fuelAfterRefuelLitres,
        closeTo(plan.refuelTargetLitres, 1e-9),
      );
    });
  });
}

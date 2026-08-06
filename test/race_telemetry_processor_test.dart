import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_domain/gt7_domain.dart';
import 'package:gt7_race_tactitian/app/telemetry/race_telemetry_processor.dart';
import 'package:gt7_telemetry/gt7_telemetry.dart';

/// Exercises pit-lane inference against situations the recorded captures do not
/// contain: a tyres-only stop, a rolling start, a grid start, and a long
/// constant-speed straight.
///
/// GT7 never reports pit presence, so these thresholds are the only thing
/// standing between a correct strategy and one that resets its fuel window in
/// the middle of a flat-out lap.
void main() {
  group('pit-lane inference', () {
    test('a refuel is detected immediately, wherever it happens', () {
      final sim = _Simulator()
        ..driveLap(lapNumber: 1, meters: 3000)
        ..startLap(2)
        // Stopped 20 m past the line, the case the old model got wrong.
        ..drive(meters: 20, speedKph: 60)
        ..stand(seconds: 1.0);

      expect(sim.processor.isInPitLane, isFalse, reason: 'not yet conclusive');

      sim.refuel(from: 40, to: 90, seconds: 5);

      expect(sim.processor.isInPitLane, isTrue);
      // Rising fuel is conclusive on its own, so the stop is attributed to the
      // lap actually being run rather than the one just finished.
      expect(sim.race.lastRefuelLap, 2);
    });

    test('a tyres-only stop is detected from the car standing still', () {
      // No fuel is taken on, so the only signal is that the car stops.
      final sim = _Simulator()
        ..driveLap(lapNumber: 1, meters: 3000)
        ..startLap(2)
        ..drive(meters: 200, speedKph: 150);

      expect(sim.processor.isInPitLane, isFalse);

      sim.stand(seconds: 3);

      expect(sim.processor.isInPitLane, isTrue);
      expect(sim.race.lastRefuelLap, 0, reason: 'no fuel was added');
    });

    test('the pit limiter is detected from a long low constant speed', () {
      final sim = _Simulator()
        ..driveLap(lapNumber: 1, meters: 3000)
        ..startLap(2)
        ..drive(meters: 400, speedKph: 180);

      expect(sim.processor.isInPitLane, isFalse);

      // Pit lane limiter: 50 km/h held for four seconds.
      sim.drive(seconds: 4, speedKph: 50);

      expect(sim.processor.isInPitLane, isTrue);
    });

    test('a rolling start is not mistaken for a pit lane', () {
      // Before the line GT7 reports lap 0 and holds the car at a constant
      // speed under game control; the captures show 70-150 m of this.
      final sim = _Simulator()
        ..drive(seconds: 4, speedKph: 60, lapNumber: 0)
        ..startLap(1)
        ..drive(seconds: 4, speedKph: 60);

      expect(sim.processor.isInPitLane, isFalse);
    });

    test('a grid start is not mistaken for a pit stop', () {
      // Standing on the grid, engine running, before the lights go out.
      final sim = _Simulator()..stand(seconds: 10, lapNumber: 0);

      expect(sim.processor.isInPitLane, isFalse);

      sim.startLap(1);
      sim.stand(seconds: 3);

      expect(
        sim.processor.isInPitLane,
        isFalse,
        reason: 'still within the opening metres of lap 1',
      );
    });

    test('a fast constant-speed straight is not a pit lane', () {
      // High Speed Ring is flat out for long stretches; speed alone must not
      // trigger the limiter heuristic.
      final sim = _Simulator()
        ..driveLap(lapNumber: 1, meters: 3000)
        ..startLap(2)
        ..drive(meters: 500, speedKph: 300)
        ..drive(seconds: 10, speedKph: 300);

      expect(sim.processor.isInPitLane, isFalse);
    });

    test('leaving the pits needs sustained motion, not one stray packet', () {
      final sim = _Simulator()
        ..driveLap(lapNumber: 1, meters: 3000)
        ..startLap(2)
        ..drive(meters: 200, speedKph: 150)
        ..stand(seconds: 3);

      expect(sim.processor.isInPitLane, isTrue);

      // A couple of packets of creeping forward must not flip the state.
      sim.drive(seconds: 0.2, speedKph: 30);
      expect(sim.processor.isInPitLane, isTrue);

      // Sustained acceleration does.
      sim.drive(seconds: 3, speedKph: 120);
      expect(sim.processor.isInPitLane, isFalse);
    });

    test('a pit stop lap is never used as the track-length reference', () {
      final sim = _Simulator()
        // Lap 1 is interrupted by a stop, so it measures short.
        ..startLap(1)
        ..drive(meters: 1200, speedKph: 100)
        ..stand(seconds: 3)
        ..refuel(from: 50, to: 100, seconds: 5)
        ..drive(meters: 1300, speedKph: 100)
        ..startLap(2)
        // Lap 2 runs clean.
        ..drive(meters: 3000, speedKph: 100)
        ..startLap(3);

      expect(sim.race.trackLength, closeTo(3000, 60));
    });
  });

  group('strategy refresh rate', () {
    test('rebuilds roughly once per 40 m instead of once per packet', () {
      final sim = _Simulator()..driveLap(lapNumber: 1, meters: 3000);
      sim.startLap(2);

      final before = sim.race.planComputations;
      final packetsBefore = sim.packetCount;

      // One lap at racing speed: 3000 m, about 4300 packets at 60 Hz.
      sim.drive(meters: 3000, speedKph: 150);
      // The dashboard reads the plan on its own timer; simulate that.
      for (var i = 0; i < 100; i++) {
        sim.race.plan;
      }

      final rebuilds = sim.race.planComputations - before;
      final packets = sim.packetCount - packetsBefore;

      expect(packets, greaterThan(4000), reason: 'sanity: a full lap of packets');
      // 3000 m / 40 m = 75 rebuilds, plus the lap boundary.
      expect(rebuilds, lessThan(90));
      expect(rebuilds, greaterThan(60), reason: 'must still track the car');
    });

    test('a new lap rebuilds immediately, without waiting for the threshold', () {
      final sim = _Simulator()
        ..driveLap(lapNumber: 1, meters: 3000)
        ..startLap(2)
        ..drive(meters: 3000, speedKph: 150)
        ..startLap(3);

      // Read once so any pending rebuild is settled.
      sim.race.plan;
      final before = sim.race.planComputations;

      // Crossing the line must invalidate even though only a few metres have
      // passed since the last rebuild.
      sim.startLap(4);
      sim.race.plan;

      expect(sim.race.planComputations, before + 1);
    });

    test('the plan holds steady while the tank is being filled', () {
      final sim = _Simulator()
        ..driveLap(lapNumber: 1, meters: 3000)
        ..startLap(2)
        ..drive(meters: 500, speedKph: 150)
        ..stand(seconds: 1);

      sim.race.plan;
      final before = sim.race.planComputations;

      // The car is stationary, so no distance accrues and the suggested fuel
      // figure must not move while the driver watches it.
      sim.refuel(from: 40, to: 90, seconds: 5);
      sim.race.plan;

      // Exactly one rebuild: the transition into refuelling.
      expect(sim.race.planComputations, before + 1);
    });
  });

  group('partial sessions', () {
    test('attaching mid-race does not invent a short track length', () {
      final sim = _Simulator()
        // Telemetry attaches while lap 4 is already half done.
        ..startLap(4)
        ..drive(meters: 900, speedKph: 100)
        ..startLap(5);

      expect(
        sim.race.trackLength,
        0,
        reason: 'lap 4 was joined midway, its length is unknown',
      );

      sim
        ..drive(meters: 3000, speedKph: 100)
        ..startLap(6);

      expect(sim.race.trackLength, closeTo(3000, 60));
    });

    test('a clean lap corrects a reference taken from a truncated lap', () {
      final sim = _Simulator()
        ..startLap(1)
        // Lap 1 is only partly observed because packets were lost early on.
        ..drive(meters: 1800, speedKph: 100)
        ..startLap(2);

      final truncated = sim.race.trackLength;
      expect(truncated, closeTo(1800, 40));

      sim
        ..drive(meters: 3000, speedKph: 100)
        ..startLap(3);

      // A partial lap always measures short, never long, so the longer clean
      // lap replaces it.
      expect(sim.race.trackLength, closeTo(3000, 60));
    });

    test('restarting the race clears the previous session', () {
      final sim = _Simulator()
        ..driveLap(lapNumber: 1, meters: 3000)
        ..startLap(2)
        ..driveLap(lapNumber: 2, meters: 3000);

      expect(sim.race.trackLength, greaterThan(0));

      // Going back to lap 1 means the session restarted.
      sim.startLap(1);

      expect(sim.race.completedLapCount, 0);
      expect(sim.race.odometer.totalMeters, 0);
      expect(sim.race.nextPitLap, -1);
    });
  });
}

/// Builds a stream of synthetic packets that behave like a car on track.
///
/// Position advances along one axis at the requested speed, at the fixed 60 Hz
/// tick the game uses, so the processor sees realistic displacement.
class _Simulator {
  _Simulator({double fuel = 100}) : _fuel = fuel {
    race = Race(RaceType.lapRace, 20, 0);
    processor = RaceTelemetryProcessor(race: race);
  }

  late final Race race;
  late final RaceTelemetryProcessor processor;

  /// Packets emitted so far, to compare against plan rebuilds.
  int packetCount = 0;

  static const double _tickSeconds = 1 / 60;
  static const double _burnPerMeter = 0.003;

  int _packetId = 0;
  double _x = 0;
  double _fuel;
  int _lapNumber = 1;

  /// Emits packets for a stretch of driving.
  ///
  /// Give either [meters] or [seconds]; speed decides how long the other takes.
  void drive({
    double? meters,
    double? seconds,
    required double speedKph,
    int? lapNumber,
  }) {
    if (lapNumber != null) {
      _lapNumber = lapNumber;
    }
    final speedMps = speedKph / 3.6;
    final durationSeconds =
        seconds ?? (speedMps <= 0 ? 0 : (meters ?? 0) / speedMps);
    final ticks = (durationSeconds / _tickSeconds).round();

    for (var i = 0; i < ticks; i++) {
      final step = speedMps * _tickSeconds;
      _x += step;
      _fuel = (_fuel - step * _burnPerMeter).clamp(0, 100);
      _emit(speedMps: speedMps);
    }
  }

  /// Emits packets with the car stationary.
  void stand({required double seconds, int? lapNumber}) {
    if (lapNumber != null) {
      _lapNumber = lapNumber;
    }
    final ticks = (seconds / _tickSeconds).round();
    for (var i = 0; i < ticks; i++) {
      _emit(speedMps: 0);
    }
  }

  /// Emits packets with the fuel level rising, the car stationary.
  void refuel({
    required double from,
    required double to,
    required double seconds,
  }) {
    _fuel = from;
    final ticks = (seconds / _tickSeconds).round();
    final step = (to - from) / ticks;
    for (var i = 0; i < ticks; i++) {
      _fuel += step;
      _emit(speedMps: 0);
    }
  }

  /// Drives a whole lap at a plausible racing speed.
  void driveLap({required int lapNumber, required double meters}) {
    startLap(lapNumber);
    drive(meters: meters, speedKph: 150);
  }

  /// Moves the reported lap counter, as crossing the line does.
  void startLap(int lapNumber) {
    _lapNumber = lapNumber;
    _emit(speedMps: 150 / 3.6, lastLapTimeMs: 90000);
  }

  void _emit({required double speedMps, int lastLapTimeMs = 0}) {
    _packetId++;
    packetCount++;
    processor.handlePacket(
      _packet(
        packetId: _packetId,
        currentLap: _lapNumber,
        x: _x,
        fuelLevel: _fuel,
        speedMps: speedMps,
        lastLapTimeMs: lastLapTimeMs,
      ),
    );
  }
}

Gt7TelemetryPacket _packet({
  required int packetId,
  required int currentLap,
  required double x,
  required double fuelLevel,
  required double speedMps,
  int lastLapTimeMs = 0,
}) {
  const zeroVector = Gt7Vector3(x: 0, y: 0, z: 0);
  const zeroWheels = Gt7WheelValues(
    frontLeft: 0,
    frontRight: 0,
    rearLeft: 0,
    rearRight: 0,
  );

  return Gt7TelemetryPacket(
    packetId: packetId,
    position: Gt7Vector3(x: x, y: 0, z: 0),
    velocity: Gt7Vector3(x: speedMps, y: 0, z: 0),
    rotation: zeroVector,
    angularVelocity: zeroVector,
    orientation: 0,
    rideHeightMeters: 0,
    engineRpm: 7200,
    fuelLevel: fuelLevel,
    fuelCapacity: 100,
    speedMps: speedMps,
    boost: 1,
    oilPressure: 0,
    waterTemperature: 0,
    oilTemperature: 0,
    tireTemperatures: zeroWheels,
    currentLap: currentLap,
    totalLaps: 20,
    bestLapTimeMs: lastLapTimeMs,
    lastLapTimeMs: lastLapTimeMs,
    timeOfDayMs: 0,
    racePosition: 3,
    totalCars: 16,
    minAlertRpm: 6500,
    maxAlertRpm: 7800,
    estimatedTopSpeed: 280,
    flags: 0,
    statusFlags: 0,
    motionFlags: 0,
    currentGear: 4,
    suggestedGear: 5,
    throttle: 0.8,
    brake: 0,
    roadPlane: zeroVector,
    roadPlaneDistance: 0,
    wheelRps: zeroWheels,
    tireRadiusMeters: zeroWheels,
    suspensionTravelMeters: zeroWheels,
    clutchPedal: 0,
    clutchEngagement: 0,
    transmissionRpm: 3500,
    transmissionTopSpeed: 310,
    gearRatios: const [3.1, 2.2, 1.7, 1.35, 1.1, 0.95],
    carCode: 123456,
  );
}

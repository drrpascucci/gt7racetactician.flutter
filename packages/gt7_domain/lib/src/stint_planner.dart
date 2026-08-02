import 'dart:math';

import 'package:gt7_domain/src/race_enums.dart';
import 'package:gt7_domain/src/race_stint.dart';

/// Outcome of a strategy computation.
///
/// Everything is reasoned about in metres — the only quantity that survives a
/// pit stop landing anywhere on the lap — and converted back to lap numbers at
/// the very end, because that is what the driver reads on the dashboard.
class StintPlan {
  const StintPlan({
    required this.stints,
    required this.nextPitLap,
    required this.earliestPitLap,
    required this.remainingStops,
    required this.remainingMeters,
    required this.rangeMeters,
    required this.suggestedRefuelLitres,
    required this.finishesWithoutStopping,
  });

  const StintPlan.empty()
    : stints = const <RaceStint>[],
      nextPitLap = -1,
      earliestPitLap = -1,
      remainingStops = 0,
      remainingMeters = 0,
      rangeMeters = 0,
      suggestedRefuelLitres = 0,
      finishesWithoutStopping = false;

  final List<RaceStint> stints;

  /// Lap at the end of which the driver must enter the pits, or -1 when it
  /// cannot be computed yet.
  ///
  /// This is the *latest* lap that still avoids running dry.
  final int nextPitLap;

  /// Earliest lap the driver can pit and still reach the flag on the stops
  /// that remain, or -1 when there is no usable window.
  ///
  /// Together with [nextPitLap] this forms the pit window.
  final int earliestPitLap;

  final int remainingStops;

  /// Metres left before the chequered flag.
  final double remainingMeters;

  /// Metres the car can still cover on the fuel on board.
  final double rangeMeters;

  /// Litres to take on at the next stop to reach either the flag or the stop
  /// after it.
  final double suggestedRefuelLitres;

  /// True when the current fuel load already covers the rest of the race.
  final bool finishesWithoutStopping;

  @override
  String toString() {
    return 'StintPlan('
        'nextPitLap=$nextPitLap,'
        'stops=$remainingStops,'
        'remaining=${remainingMeters.toStringAsFixed(0)}m,'
        'range=${rangeMeters.toStringAsFixed(0)}m,'
        'refuel=${suggestedRefuelLitres.toStringAsFixed(1)}l'
        ')';
  }
}

/// Builds the pit strategy from distance-based fuel figures.
class StintPlanner {
  const StintPlanner({this.safetyMarginRatio = 0.02});

  /// Fraction of extra fuel added to every refuel suggestion to absorb
  /// consumption spikes (traffic, a wetter track, a defensive lap).
  final double safetyMarginRatio;

  StintPlan plan({
    required RaceType raceType,
    required int raceLaps,
    required double raceTimeMs,
    required double elapsedTimeMs,
    required int completedLaps,
    required int currentStintStartLap,
    required double trackLength,
    required double lapMeters,
    required double currentFuel,
    required double tankCapacity,
    required double fuelPerMeter,
    required double avgLapTimeMs,
  }) {
    if (trackLength <= 0 || fuelPerMeter <= 0 || tankCapacity <= 0) {
      return const StintPlan.empty();
    }

    final remainingMeters = _remainingMeters(
      raceType: raceType,
      raceLaps: raceLaps,
      raceTimeMs: raceTimeMs,
      elapsedTimeMs: elapsedTimeMs,
      completedLaps: completedLaps,
      trackLength: trackLength,
      lapMeters: lapMeters,
      avgLapTimeMs: avgLapTimeMs,
    );

    if (remainingMeters <= 0) {
      return const StintPlan.empty();
    }

    final rangeMeters = currentFuel / fuelPerMeter;
    final metersPerTank = tankCapacity / fuelPerMeter;

    // Absolute odometer position measured from the start line of lap 1, so a
    // boundary can be turned into a lap number by a single division.
    final traveledMeters = completedLaps * trackLength + lapMeters;
    final finishMeters = traveledMeters + remainingMeters;

    if (rangeMeters >= remainingMeters) {
      final finalLap = _lapAt(finishMeters, trackLength);
      return StintPlan(
        stints: <RaceStint>[
          _buildStint(
            stintNumber: 1,
            startLap: currentStintStartLap,
            endLap: max(finalLap, currentStintStartLap),
            distanceMeters: remainingMeters,
            fuelPerMeter: fuelPerMeter,
            tankCapacity: tankCapacity,
            avgLapTimeMs: avgLapTimeMs,
            isFinalStint: true,
          ),
        ],
        nextPitLap: -1,
        earliestPitLap: -1,
        remainingStops: 0,
        remainingMeters: remainingMeters,
        rangeMeters: rangeMeters,
        suggestedRefuelLitres: 0,
        finishesWithoutStopping: true,
      );
    }

    // The car cannot reach the flag: work out where each tank runs dry.
    final metersAfterFirstStop = remainingMeters - rangeMeters;
    final remainingStops = (metersAfterFirstStop / metersPerTank).ceil();

    final stints = <RaceStint>[];
    var boundaryMeters = traveledMeters + rangeMeters;
    var stintStartLap = currentStintStartLap;
    var stintStartMeters = traveledMeters - lapMeters;

    // First stop: the lap the driver must complete before pitting.
    final nextPitLap = _lapAt(boundaryMeters, trackLength);

    for (var i = 0; i <= remainingStops; i++) {
      final isFinal = i == remainingStops;
      final endMeters = isFinal ? finishMeters : boundaryMeters;
      final endLap = _lapAt(endMeters, trackLength);

      stints.add(
        _buildStint(
          stintNumber: i + 1,
          startLap: stintStartLap,
          endLap: max(endLap, stintStartLap),
          distanceMeters: max(0, endMeters - stintStartMeters),
          fuelPerMeter: fuelPerMeter,
          tankCapacity: tankCapacity,
          avgLapTimeMs: avgLapTimeMs,
          isFinalStint: isFinal,
        ),
      );

      if (isFinal) {
        break;
      }

      stintStartLap = endLap + 1;
      stintStartMeters = endMeters;
      boundaryMeters = min(boundaryMeters + metersPerTank, finishMeters);
    }

    // Pitting earlier than this leaves more distance after the last stop than
    // the remaining tanks can cover.
    final earliestMeters = finishMeters - remainingStops * metersPerTank;
    final earliestPitLap = earliestMeters <= 0
        ? -1
        : min(nextPitLap, (earliestMeters / trackLength).ceil());

    return StintPlan(
      stints: List<RaceStint>.unmodifiable(stints),
      nextPitLap: nextPitLap,
      earliestPitLap: earliestPitLap < completedLaps ? -1 : earliestPitLap,
      remainingStops: remainingStops,
      remainingMeters: remainingMeters,
      rangeMeters: rangeMeters,
      suggestedRefuelLitres: _suggestedRefuel(
        metersAfterFirstStop: metersAfterFirstStop,
        remainingStops: remainingStops,
        metersPerTank: metersPerTank,
        fuelPerMeter: fuelPerMeter,
        tankCapacity: tankCapacity,
      ),
      finishesWithoutStopping: false,
    );
  }

  /// Metres still to run before the flag.
  double _remainingMeters({
    required RaceType raceType,
    required int raceLaps,
    required double raceTimeMs,
    required double elapsedTimeMs,
    required int completedLaps,
    required double trackLength,
    required double lapMeters,
    required double avgLapTimeMs,
  }) {
    if (raceType == RaceType.timeRace) {
      if (avgLapTimeMs <= 0 || raceTimeMs <= 0) {
        return 0;
      }
      final remainingTimeMs = raceTimeMs - elapsedTimeMs;
      if (remainingTimeMs <= 0) {
        return 0;
      }
      // A time race ends on the lap in progress when the clock runs out, so the
      // remaining laps are rounded up to a whole lap.
      final remainingLaps = (remainingTimeMs / avgLapTimeMs).ceil();
      return remainingLaps * trackLength;
    }

    if (raceLaps <= 0) {
      return 0;
    }
    return (raceLaps - completedLaps) * trackLength - lapMeters;
  }

  /// Litres to load at the next stop.
  ///
  /// When more than one stop is left the load is split evenly, which keeps the
  /// car light rather than carrying fuel it will not use before the next visit.
  double _suggestedRefuel({
    required double metersAfterFirstStop,
    required int remainingStops,
    required double metersPerTank,
    required double fuelPerMeter,
    required double tankCapacity,
  }) {
    if (remainingStops <= 0) {
      return 0;
    }
    final metersPerRemainingStint = metersAfterFirstStop / remainingStops;
    final litres = metersPerRemainingStint * fuelPerMeter;
    return min(tankCapacity, litres * (1 + safetyMarginRatio));
  }

  RaceStint _buildStint({
    required int stintNumber,
    required int startLap,
    required int endLap,
    required double distanceMeters,
    required double fuelPerMeter,
    required double tankCapacity,
    required double avgLapTimeMs,
    required bool isFinalStint,
  }) {
    final startTimeMs = avgLapTimeMs * (startLap - 1);
    return RaceStint(
      stintNumber: stintNumber,
      startLap: startLap,
      endLap: endLap,
      startTimeMs: startTimeMs,
      endTimeMs: startTimeMs + avgLapTimeMs * (endLap - startLap + 1),
      predictedFuelUsed: min(tankCapacity, distanceMeters * fuelPerMeter),
      distanceMeters: distanceMeters,
      isFinalStint: isFinalStint,
    );
  }

  /// Lap number that contains [meters] measured from the lap 1 start line.
  ///
  /// Lap 1 spans [0, trackLength), so the lap being run at that point is the
  /// floor plus one; the lap the driver must *complete* first is the floor.
  int _lapAt(double meters, double trackLength) {
    return (meters / trackLength).floor();
  }
}

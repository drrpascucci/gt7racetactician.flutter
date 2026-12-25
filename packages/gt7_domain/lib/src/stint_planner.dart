import 'dart:math';

import 'package:gt7_domain/src/race_enums.dart';
import 'package:gt7_domain/src/race_stint.dart';

/// One planned visit to the pits, placed where the driver will actually stop.
class PlannedPitStop {
  const PlannedPitStop({
    required this.stopNumber,
    required this.lap,
    required this.raceMeters,
    required this.fuelAfterRefuelLitres,
  });

  /// 1-based index among the stops still to come.
  final int stopNumber;

  /// Lap at the end of which the driver pits.
  final int lap;

  /// Position of the stop measured from the lap 1 start line.
  ///
  /// Stops happen on the start/finish line, so this is a whole number of laps,
  /// except when the car cannot reach the next line and must box right away.
  final double raceMeters;

  /// Litres the tank should hold when the car leaves the pits: enough for the
  /// stint that follows, plus the safety margin.
  final double fuelAfterRefuelLitres;

  @override
  String toString() =>
      'PlannedPitStop(#$stopNumber lap=$lap '
      'at=${raceMeters.toStringAsFixed(0)}m '
      'fuel=${fuelAfterRefuelLitres.toStringAsFixed(1)}l)';
}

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
    this.pitStops = const <PlannedPitStop>[],
    this.traveledMeters = 0,
    this.finishMeters = 0,
    this.refuelTargetLitres = 0,
    this.plannedPitLap = -1,
  });

  const StintPlan.empty()
    : stints = const <RaceStint>[],
      nextPitLap = -1,
      earliestPitLap = -1,
      remainingStops = 0,
      remainingMeters = 0,
      rangeMeters = 0,
      suggestedRefuelLitres = 0,
      finishesWithoutStopping = false,
      pitStops = const <PlannedPitStop>[],
      traveledMeters = 0,
      finishMeters = 0,
      refuelTargetLitres = 0,
      plannedPitLap = -1;

  final List<RaceStint> stints;

  /// Every stop still to come, in race order, aligned to the lap line where the
  /// driver will actually enter the pits.
  final List<PlannedPitStop> pitStops;

  /// Car position measured from the lap 1 start line.
  ///
  /// Unlike the raw odometer it excludes the run-up before the start line, so
  /// it lines up with [finishMeters] and [PlannedPitStop.raceMeters].
  final double traveledMeters;

  /// Total race distance measured from the lap 1 start line. For a time race
  /// this is an estimate that moves with the average lap time.
  final double finishMeters;

  /// Lap at the end of which the driver must enter the pits, or -1 when it
  /// cannot be computed yet.
  ///
  /// This is the *latest* lap that still avoids running dry.
  final int nextPitLap;

  /// The next stop as the driver placed it, or -1 without stops of theirs.
  ///
  /// Later than [nextPitLap] when the fuel does not get there: that one is
  /// then the last lap before running dry.
  final int plannedPitLap;

  /// Whether the car burns too much to reach the driver's next stop.
  bool get consumptionTooHigh => nextPitLap > 0 && plannedPitLap > nextPitLap;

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

  /// Litres the tank should hold when refuelling ends, for a stop made at the
  /// car's current position; 0 while unknown.
  ///
  /// A total, not an amount to add: it stays put while fuel flows in, and it
  /// holds whichever lap the driver actually stops on (tyre wear, damage).
  /// With more tanks still needed the distance is split evenly, as for the
  /// planned stops.
  final double refuelTargetLitres;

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
  const StintPlanner({
    this.safetyMarginRatio = 0.02,
    this.refuelReserveLaps = 0.5,
    this.pitLineReserveLaps = 0.5,
    this.flagMarginLaps = 0.05,
  });

  /// Fraction of extra fuel added to [StintPlan.suggestedRefuelLitres] to
  /// absorb consumption spikes (traffic, a wetter track, a defensive lap).
  final double safetyMarginRatio;

  /// Laps of fuel left in the tank, at the flag or at the next stop, on top of
  /// the expected consumption whenever a refuel total is proposed.
  ///
  /// A fixed share of the stint was too thin: at Le Mans 2% meant arriving with
  /// 0.2 l, and with a consumption estimate built on fewer laps the car ran
  /// dry before the flag. Half a lap absorbs that without loading a full lap
  /// of extra weight.
  final double refuelReserveLaps;

  /// Laps of fuel the car must still have when it reaches the line of the lap
  /// proposed for the stop; with less, the stop is moved one lap earlier.
  ///
  /// Arriving nearly dry is a risk (one slower, thirstier lap and the car
  /// stops on track), and it is also where the proposal flickers between two
  /// laps, because the fuel reading wobbles around the boundary.
  final double pitLineReserveLaps;

  /// In a time race, laps before a line within which the clock running out
  /// still counts the lap after it.
  ///
  /// The projection rests on an average lap: when time is due to expire just
  /// before a line, a slightly quicker lap crosses it in time and the race
  /// runs one lap more. Planning the fuel for that lap is the safe side, and
  /// it keeps the estimate from flipping between two laps all race long.
  final double flagMarginLaps;

  /// [mandatoryStops] are the stops the rules still require (in the lane the
  /// one under way counts); [lastStopMeters] is where the last stop was made,
  /// from the lap 1 line, so mandatory stops split the race from there.
  ///
  /// [manualStopLaps] are the laps, in order, at the end of which the driver
  /// decided to stop (tyres, compounds); they replace the mandatory stops.
  /// See [_manualPitStops] for how the fuel can still change them; while
  /// [fuelMeasured] is false the consumption is not reliable enough to.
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
    double pitStopTimeMs = 0,
    double stopUnderWayMs = 0,
    double? currentLapTimeMs,
    int? minFinalLap,
    bool minFinalLapHolds = true,
    int? latestFirstStopLap,
    bool boxNow = false,
    int mandatoryStops = 0,
    double lastStopMeters = 0,
    List<int> manualStopLaps = const <int>[],
    bool fuelMeasured = true,
  }) {
    if (trackLength <= 0) {
      // Lap 1 on an unknown track: no distances yet, but the laps the driver
      // picked need none.
      final laps = manualStopLaps.where(
        (lap) =>
            lap > completedLaps &&
            (raceType != RaceType.lapRace || lap < raceLaps),
      );
      return laps.isEmpty
          ? const StintPlan.empty()
          : StintPlan(
              stints: const <RaceStint>[],
              nextPitLap: laps.first,
              plannedPitLap: laps.first,
              earliestPitLap: laps.first,
              remainingStops: laps.length,
              remainingMeters: 0,
              rangeMeters: 0,
              suggestedRefuelLitres: 0,
              finishesWithoutStopping: false,
            );
    }

    double remainingFor(double pitTimeMs) => _remainingMeters(
      raceType: raceType,
      raceLaps: raceLaps,
      raceTimeMs: raceTimeMs - pitTimeMs,
      elapsedTimeMs: elapsedTimeMs,
      completedLaps: completedLaps,
      trackLength: trackLength,
      lapMeters: lapMeters,
      avgLapTimeMs: avgLapTimeMs,
      currentLapTimeMs: currentLapTimeMs,
      minFinalLap: minFinalLap,
      minFinalLapHolds: minFinalLapHolds,
    );

    // A time race is over once a lap starts with the clock already run out:
    // the car crossed the flag and is on its cool-down lap.
    final lapStartedAtMs =
        elapsedTimeMs -
        (currentLapTimeMs ??
            min(lapMeters / trackLength, 1.0) * max(0.0, avgLapTimeMs));
    final timeRaceOver =
        raceType == RaceType.timeRace &&
        raceTimeMs > 0 &&
        avgLapTimeMs > 0 &&
        lapStartedAtMs >= raceTimeMs;

    var remainingMeters = timeRaceOver ? 0.0 : remainingFor(0);
    if (raceType == RaceType.timeRace &&
        !timeRaceOver &&
        pitStopTimeMs > 0 &&
        fuelPerMeter > 0 &&
        tankCapacity > 0) {
      // In a time race every stop shortens the distance, and a shorter race
      // may need fewer stops. Take the fewest stops that still cover the
      // distance left once their own time is paid. Of a stop already under
      // way (in the lane) only the part still ahead is charged: the clock is
      // paying for the rest.
      // Stops are counted the way the plan lays them out (reserves
      // included), so the time charged matches the stops the driver makes.
      final traveled = completedLaps * trackLength + lapMeters;
      final rangeMeters = currentFuel / fuelPerMeter;
      for (var stops = 0; stops <= 20; stops++) {
        final charged = boxNow && stops > 0
            ? (stops - 1) * pitStopTimeMs +
                  max(0.0, pitStopTimeMs - stopUnderWayMs)
            : stops * pitStopTimeMs;
        final meters = remainingFor(charged);
        final needed = manualStopLaps.isNotEmpty
            ? _manualPitStops(
                stopLaps: manualStopLaps,
                traveledMeters: traveled,
                finishMeters: traveled + meters,
                lastStopMeters: lastStopMeters,
                trackLength: trackLength,
                currentFuel: currentFuel,
                fuelPerMeter: fuelPerMeter,
                tankCapacity: tankCapacity,
                fuelMeasured: fuelMeasured,
                boxNow: boxNow,
              ).length
            : !boxNow && meters <= rangeMeters
            ? 0
            : _planPitStops(
                traveledMeters: traveled,
                finishMeters: traveled + meters,
                trackLength: trackLength,
                currentFuel: currentFuel,
                fuelPerMeter: fuelPerMeter,
                tankCapacity: tankCapacity,
                firstStopLap: _stopLap(
                  position: traveled,
                  rangeMeters: rangeMeters,
                  currentLap: completedLaps + 1,
                  trackLength: trackLength,
                ),
                boxNow: boxNow,
              ).length;
        remainingMeters = meters;
        if (max(needed, mandatoryStops) <= stops) {
          break;
        }
      }
    }

    // Absolute odometer position measured from the start line of lap 1, so a
    // boundary can be turned into a lap number by a single division.
    final traveledMeters = completedLaps * trackLength + lapMeters;
    final finishKnown = raceType == RaceType.lapRace
        ? raceLaps > 0
        : raceTimeMs > 0 && avgLapTimeMs > 0;
    // After a time race flag the finish stays on the line just crossed.
    final finishMeters = !finishKnown
        ? 0.0
        : timeRaceOver
        ? completedLaps * trackLength
        : traveledMeters + max(0.0, remainingMeters);

    if (manualStopLaps.isNotEmpty && remainingMeters > 0) {
      // Before the fuel check: a stop for tyres stands even when no fuel is
      // burned (fuel use off) or its consumption is not measured yet.
      final stops = _manualPitStops(
        stopLaps: manualStopLaps,
        traveledMeters: traveledMeters,
        finishMeters: finishMeters,
        lastStopMeters: lastStopMeters,
        trackLength: trackLength,
        currentFuel: currentFuel,
        fuelPerMeter: fuelPerMeter,
        tankCapacity: tankCapacity,
        latestFirstStopLap: latestFirstStopLap,
        fuelMeasured: fuelMeasured,
        boxNow: boxNow,
      );
      if (stops.isNotEmpty) {
        final planned = _manualStopsLeft(
          manualStopLaps,
          position: traveledMeters,
          lastStop: boxNow ? traveledMeters : lastStopMeters,
          finishMeters: finishMeters,
          trackLength: trackLength,
        );
        final hasFuel = fuelPerMeter > 0 && tankCapacity > 0;
        // Fuel for a stop made right here: up to the next one of the plan.
        final next = _manualStopsLeft(
          manualStopLaps,
          position: traveledMeters,
          lastStop: traveledMeters,
          finishMeters: finishMeters,
          trackLength: trackLength,
        );
        final target = next.isEmpty
            ? finishMeters
            : next.first.lap * trackLength;
        return _planFromStops(
          pitStops: stops,
          plannedPitLap: boxNow || planned.isEmpty ? -1 : planned.first.lap,
          earliestPitLap: stops.first.lap,
          refuelTargetLitres: boxNow
              ? stops.first.fuelAfterRefuelLitres
              : hasFuel
              ? _fuelAfterStop(
                  metersAfter: target - traveledMeters,
                  fuelPerMeter: fuelPerMeter,
                  tankCapacity: tankCapacity,
                  trackLength: trackLength,
                )
              : 0,
          traveledMeters: traveledMeters,
          finishMeters: finishMeters,
          remainingMeters: remainingMeters,
          rangeMeters: hasFuel ? currentFuel / fuelPerMeter : 0,
          currentStintStartLap: currentStintStartLap,
          trackLength: trackLength,
          fuelPerMeter: fuelPerMeter,
          tankCapacity: tankCapacity,
          avgLapTimeMs: avgLapTimeMs,
        );
      }
    }

    if (remainingMeters <= 0 || fuelPerMeter <= 0 || tankCapacity <= 0) {
      // The last metres of the final lap can read past the measured track
      // length: nothing left to cover, but the race is still on and the
      // driver must keep reading STAY OUT, not UPDATING.
      final atTheFlag =
          remainingMeters <= 0 &&
          finishKnown &&
          fuelPerMeter > 0 &&
          (raceType == RaceType.timeRace
              ? !timeRaceOver
              : completedLaps < raceLaps);
      // No fuel strategy yet (or any more), but the race length is known and
      // still worth showing.
      return StintPlan(
        stints: const <RaceStint>[],
        nextPitLap: -1,
        earliestPitLap: -1,
        remainingStops: 0,
        remainingMeters: max(0.0, remainingMeters),
        rangeMeters: 0,
        suggestedRefuelLitres: 0,
        finishesWithoutStopping: atTheFlag,
        traveledMeters: traveledMeters,
        finishMeters: finishMeters,
      );
    }

    final rangeMeters = currentFuel / fuelPerMeter;
    final metersPerTank = tankCapacity / fuelPerMeter;
    final refuelTargetLitres = _fuelAfterStop(
      metersAfter: remainingMeters,
      fuelPerMeter: fuelPerMeter,
      tankCapacity: tankCapacity,
      trackLength: trackLength,
    );

    if (mandatoryStops > 0 && manualStopLaps.isEmpty) {
      // Stops the rules require beyond those the fuel forces: with no tyre
      // data, the race is split into equal parts.
      final fuelStops = _planPitStops(
        traveledMeters: traveledMeters,
        finishMeters: finishMeters,
        trackLength: trackLength,
        currentFuel: currentFuel,
        fuelPerMeter: fuelPerMeter,
        tankCapacity: tankCapacity,
        firstStopLap: _stopLap(
          position: traveledMeters,
          rangeMeters: rangeMeters,
          currentLap: completedLaps + 1,
          trackLength: trackLength,
          latestLap: latestFirstStopLap,
        ),
        boxNow: boxNow,
      );
      if (fuelStops.length < mandatoryStops) {
        final mandatory = _mandatoryPlan(
          stopsLeft: mandatoryStops,
          traveledMeters: traveledMeters,
          finishMeters: finishMeters,
          stintStartMeters: lastStopMeters,
          remainingMeters: remainingMeters,
          rangeMeters: rangeMeters,
          completedLaps: completedLaps,
          currentStintStartLap: currentStintStartLap,
          trackLength: trackLength,
          fuelPerMeter: fuelPerMeter,
          tankCapacity: tankCapacity,
          avgLapTimeMs: avgLapTimeMs,
          latestFirstStopLap: latestFirstStopLap,
          boxNow: boxNow,
        );
        if (mandatory != null) {
          return mandatory;
        }
      }
    }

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
        traveledMeters: traveledMeters,
        finishMeters: finishMeters,
        refuelTargetLitres: refuelTargetLitres,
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
    final nextPitLap = _stopLap(
      position: traveledMeters,
      rangeMeters: rangeMeters,
      currentLap: completedLaps + 1,
      trackLength: trackLength,
      latestLap: latestFirstStopLap,
    );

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

    final pitStops = _planPitStops(
      traveledMeters: traveledMeters,
      finishMeters: finishMeters,
      trackLength: trackLength,
      currentFuel: currentFuel,
      fuelPerMeter: fuelPerMeter,
      tankCapacity: tankCapacity,
      firstStopLap: nextPitLap,
      boxNow: boxNow,
    );

    return StintPlan(
      stints: List<RaceStint>.unmodifiable(stints),
      nextPitLap: nextPitLap,
      earliestPitLap: earliestPitLap < completedLaps ? -1 : earliestPitLap,
      // The stops the driver will actually make, as drawn on the race bar:
      // with the fuel reserves a full tank covers less than its capacity, so
      // a count based on capacity alone came out one short.
      remainingStops: pitStops.isNotEmpty ? pitStops.length : remainingStops,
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
      pitStops: pitStops,
      traveledMeters: traveledMeters,
      finishMeters: finishMeters,
      refuelTargetLitres: refuelTargetLitres,
    );
  }

  /// Plan for a race with more mandatory stops than the fuel needs.
  ///
  /// The distance from the start of the current stint to the flag is split
  /// into equal parts, one per stint, each stop on the nearest lap line. The
  /// first stop never comes later than the fuel allows. Measuring from the
  /// stint start, not from the car, keeps the stop lap still as the car runs.
  /// Null when no lap is left to place a stop on.
  StintPlan? _mandatoryPlan({
    required int stopsLeft,
    required double traveledMeters,
    required double finishMeters,
    required double stintStartMeters,
    required double remainingMeters,
    required double rangeMeters,
    required int completedLaps,
    required int currentStintStartLap,
    required double trackLength,
    required double fuelPerMeter,
    required double tankCapacity,
    required double avgLapTimeMs,
    int? latestFirstStopLap,
    bool boxNow = false,
  }) {
    final finalLap = (finishMeters / trackLength).round();
    final currentLap = completedLaps + 1;
    final stopMeters = <double>[];
    final stopLaps = <int>[];
    var anchor = min(stintStartMeters, traveledMeters);
    var left = stopsLeft;
    var minLap = currentLap;
    if (boxNow) {
      // The stop under way is one of them.
      stopMeters.add(traveledMeters);
      stopLaps.add((traveledMeters / trackLength).floor());
      anchor = traveledMeters;
      minLap = stopLaps.last + 1;
      left--;
    }
    while (left > 0) {
      // At least one lap after every stop.
      final maxLap = finalLap - left;
      if (maxLap < minLap) {
        break;
      }
      final target = anchor + (finishMeters - anchor) / (left + 1);
      var lap = (target / trackLength).round().clamp(minLap, maxLap);
      if (stopLaps.isEmpty) {
        lap = min(
          lap,
          _stopLap(
            position: traveledMeters,
            rangeMeters: rangeMeters,
            currentLap: currentLap,
            trackLength: trackLength,
            latestLap: latestFirstStopLap,
          ),
        );
      }
      stopLaps.add(lap);
      stopMeters.add(lap * trackLength);
      anchor = lap * trackLength;
      minLap = lap + 1;
      left--;
    }
    if (stopLaps.isEmpty) {
      return null;
    }

    final reserveMeters = refuelReserveLaps * trackLength;
    double litresFor(double meters) =>
        min(tankCapacity, (meters + reserveMeters) * fuelPerMeter);

    final pitStops = <PlannedPitStop>[
      for (var i = 0; i < stopLaps.length; i++)
        PlannedPitStop(
          stopNumber: i + 1,
          lap: stopLaps[i],
          raceMeters: stopMeters[i],
          fuelAfterRefuelLitres: litresFor(
            (i + 1 < stopMeters.length ? stopMeters[i + 1] : finishMeters) -
                stopMeters[i],
          ),
        ),
    ];

    // A stop made right here: the next mandatory one, or the flag, after it.
    final double refuelTarget;
    if (boxNow) {
      refuelTarget = pitStops.first.fuelAfterRefuelLitres;
    } else {
      final after = stopsLeft - 1;
      final next = after > 0
          ? traveledMeters + (finishMeters - traveledMeters) / (after + 1)
          : finishMeters;
      refuelTarget = litresFor(next - traveledMeters);
    }

    final metersPerTank = tankCapacity / fuelPerMeter;
    final earliestMeters = finishMeters - pitStops.length * metersPerTank;
    return _planFromStops(
      pitStops: pitStops,
      earliestPitLap: earliestMeters <= 0
          ? -1
          : max(
              completedLaps,
              min(pitStops.first.lap, (earliestMeters / trackLength).ceil()),
            ),
      refuelTargetLitres: refuelTarget,
      traveledMeters: traveledMeters,
      finishMeters: finishMeters,
      remainingMeters: remainingMeters,
      rangeMeters: rangeMeters,
      currentStintStartLap: currentStintStartLap,
      trackLength: trackLength,
      fuelPerMeter: fuelPerMeter,
      tankCapacity: tankCapacity,
      avgLapTimeMs: avgLapTimeMs,
    );
  }

  /// The plan made of [pitStops] already placed: one stint before each and
  /// one to the flag.
  StintPlan _planFromStops({
    required List<PlannedPitStop> pitStops,
    required int earliestPitLap,
    required double refuelTargetLitres,
    required double traveledMeters,
    required double finishMeters,
    required double remainingMeters,
    required double rangeMeters,
    required int currentStintStartLap,
    required double trackLength,
    required double fuelPerMeter,
    required double tankCapacity,
    required double avgLapTimeMs,
    int plannedPitLap = -1,
  }) {
    final finalLap = (finishMeters / trackLength).round();
    final stints = <RaceStint>[];
    var stintStartLap = currentStintStartLap;
    var stintStart = traveledMeters - (traveledMeters % trackLength);
    for (var i = 0; i <= pitStops.length; i++) {
      final isFinal = i == pitStops.length;
      final end = isFinal ? finishMeters : pitStops[i].raceMeters;
      final endLap = isFinal ? finalLap : pitStops[i].lap;
      stints.add(
        _buildStint(
          stintNumber: i + 1,
          startLap: stintStartLap,
          endLap: max(endLap, stintStartLap),
          distanceMeters: max(0, end - stintStart),
          fuelPerMeter: fuelPerMeter,
          tankCapacity: tankCapacity,
          avgLapTimeMs: avgLapTimeMs,
          isFinalStint: isFinal,
        ),
      );
      stintStartLap = endLap + 1;
      stintStart = end;
    }

    final firstStint =
        (pitStops.length > 1 ? pitStops[1].raceMeters : finishMeters) -
        pitStops.first.raceMeters;
    return StintPlan(
      stints: List<RaceStint>.unmodifiable(stints),
      nextPitLap: pitStops.first.lap,
      plannedPitLap: plannedPitLap,
      earliestPitLap: earliestPitLap,
      remainingStops: pitStops.length,
      remainingMeters: remainingMeters,
      rangeMeters: rangeMeters,
      suggestedRefuelLitres: min(
        tankCapacity,
        firstStint * fuelPerMeter * (1 + safetyMarginRatio),
      ),
      finishesWithoutStopping: false,
      pitStops: List<PlannedPitStop>.unmodifiable(pitStops),
      traveledMeters: traveledMeters,
      finishMeters: finishMeters,
      refuelTargetLitres: refuelTargetLitres,
    );
  }

  /// The driver's stops still to make for a car at [position].
  ///
  /// A stop is behind the car once its lap line is crossed. One made early
  /// (fuel, damage, a free lap in the pits) also counts for the next planned
  /// stop when it came past half way from the one before it; earlier than
  /// that it was an extra stop. [lastStop] is 0 when none was made.
  /// `takenFrom` is that half-way point, in metres.
  List<({int lap, double takenFrom})> _manualStopsLeft(
    List<int> stopLaps, {
    required double position,
    required double lastStop,
    required double finishMeters,
    required double trackLength,
  }) {
    final left = <({int lap, double takenFrom})>[];
    var previous = 0;
    for (final lap in stopLaps) {
      final line = lap * trackLength;
      final takenFrom = (previous + lap) / 2 * trackLength;
      previous = lap;
      // Never on the last lap: the flag comes first.
      final beforeFlag = line < finishMeters - trackLength / 2;
      if (beforeFlag && line > position && lastStop < takenFrom) {
        left.add((lap: lap, takenFrom: takenFrom));
      }
    }
    return left;
  }

  /// Stops at the laps picked by the driver, kept within what the fuel allows.
  ///
  /// Each stop loads the fuel to the next one, plus the reserve. When the
  /// fuel cannot reach a planned lap, that stop is brought forward; if it
  /// would come before half way it is an extra stop and the planned one
  /// stays. After the last planned stop, fuel stops are added if the flag is
  /// still out of reach. Without fuel figures the laps are taken as they are.
  /// Until the consumption is measured ([fuelMeasured]) it moves a stop only
  /// with less than [_unmeasuredRangeLaps] in the tank.
  /// Empty when none of [stopLaps] is left: the fuel alone decides then.
  List<PlannedPitStop> _manualPitStops({
    required List<int> stopLaps,
    required double traveledMeters,
    required double finishMeters,
    required double lastStopMeters,
    required double trackLength,
    required double currentFuel,
    required double fuelPerMeter,
    required double tankCapacity,
    int? latestFirstStopLap,
    bool fuelMeasured = true,
    bool boxNow = false,
  }) {
    const maxStops = 50;
    final hasFuel = fuelPerMeter > 0 && tankCapacity > 0;
    final left = _manualStopsLeft(
      stopLaps,
      position: traveledMeters,
      lastStop: boxNow ? traveledMeters : lastStopMeters,
      finishMeters: finishMeters,
      trackLength: trackLength,
    );
    if (left.isEmpty && !boxNow) {
      return const <PlannedPitStop>[];
    }

    final stops = <PlannedPitStop>[];
    var position = traveledMeters;
    var fuel = currentFuel;

    void stopAt(int lap, double meters) {
      final target = left.isEmpty ? finishMeters : left.first.lap * trackLength;
      final litres = hasFuel
          ? _fuelAfterStop(
              metersAfter: target - meters,
              fuelPerMeter: fuelPerMeter,
              tankCapacity: tankCapacity,
              trackLength: trackLength,
            )
          : 0.0;
      stops.add(
        PlannedPitStop(
          stopNumber: stops.length + 1,
          lap: lap,
          raceMeters: meters,
          fuelAfterRefuelLitres: litres,
        ),
      );
      position = meters;
      fuel = litres;
    }

    if (boxNow) {
      stopAt((position / trackLength).floor(), position);
    }
    while (stops.length < maxStops) {
      final range = hasFuel ? fuel / fuelPerMeter : double.infinity;
      final planned = left.isEmpty ? null : left.first;
      if (planned == null && position + range >= finishMeters) {
        break;
      }
      final trustPlan =
          !fuelMeasured &&
          planned != null &&
          range > _unmeasuredRangeLaps * trackLength;
      if (!hasFuel || trustPlan) {
        left.removeAt(0);
        stopAt(planned!.lap, planned.lap * trackLength);
        continue;
      }
      final currentLap = (position / trackLength + 1e-6).floor() + 1;
      final reach = _stopLap(
        position: position,
        rangeMeters: range,
        currentLap: currentLap,
        trackLength: trackLength,
        latestLap: stops.isEmpty ? latestFirstStopLap : null,
        latestLapSlack: _fuelLapSlack,
      );
      if (planned != null && planned.lap <= reach) {
        left.removeAt(0);
        stopAt(planned.lap, planned.lap * trackLength);
        continue;
      }
      var lap = reach;
      var meters = reach * trackLength;
      if (meters > position + range) {
        if (stops.isNotEmpty) {
          // A full load does not cover a single lap: no sensible plan exists.
          break;
        }
        // The next lap line is out of reach: box right away.
        meters = position;
        lap = currentLap - 1;
      }
      if (planned != null && meters >= planned.takenFrom) {
        left.removeAt(0);
      }
      stopAt(lap, meters);
    }
    return stops;
  }

  /// Laps of range under which even a rough consumption figure moves a stop.
  static const double _unmeasuredRangeLaps = 2;

  /// Laps of fuel to spare before the last lap the fuel reaches moves later
  /// again: it follows the consumption both ways without flickering.
  static const double _fuelLapSlack = 0.1;

  /// Lap at the end of which to pit, for a car at [position] with
  /// [rangeMeters] of fuel.
  ///
  /// The last lap line reached with [pitLineReserveLaps] still in the tank;
  /// if even the current lap's line comes too close, the current lap; if that
  /// line is out of reach altogether, the last line the fuel reaches. Never
  /// later than [latestLap] when one is given and still ahead, unless
  /// [latestLapSlack] (in laps) is given too: with that much fuel to spare
  /// past the boundary the later lap is taken.
  int _stopLap({
    required double position,
    required double rangeMeters,
    required int currentLap,
    required double trackLength,
    int? latestLap,
    double? latestLapSlack,
  }) {
    // A hair of tolerance so a stint planned to end exactly on a line with the
    // reserve in hand is not pushed a lap earlier by rounding.
    final tolerance = trackLength * 1e-6;
    final reserve = pitLineReserveLaps * trackLength;
    final safe = ((position + rangeMeters - reserve + tolerance) / trackLength)
        .floor();
    // Too little fuel for the reserve at the next line: box on the lap in
    // progress. Even a car that cannot reach that line pits this lap, the
    // only stop still possible (a lap number already behind the car would
    // mean nothing to the driver).
    var lap = safe >= currentLap ? safe : currentLap;
    if (latestLap != null && latestLap >= currentLap && latestLap < lap) {
      if (latestLapSlack == null) return latestLap;
      final clear =
          ((position + rangeMeters - reserve) / trackLength - latestLapSlack)
              .floor();
      lap = max(latestLap, min(lap, clear));
    }
    return lap;
  }

  /// Litres to hold after a stop that leaves [metersAfter] to the flag.
  ///
  /// The distance is split evenly over the tanks it needs and each tank keeps
  /// [refuelReserveLaps] in hand, capped at the tank size.
  double _fuelAfterStop({
    required double metersAfter,
    required double fuelPerMeter,
    required double tankCapacity,
    required double trackLength,
  }) {
    final reserveMeters = refuelReserveLaps * trackLength;
    final metersPerTank = tankCapacity / fuelPerMeter;
    final usablePerTank = metersPerTank > reserveMeters
        ? metersPerTank - reserveMeters
        : metersPerTank;
    final tanksNeeded = max(1, (metersAfter / usablePerTank).ceil());
    return min(
      tankCapacity,
      (metersAfter / tanksNeeded + reserveMeters) * fuelPerMeter,
    );
  }

  /// Walks the race forward stop by stop.
  ///
  /// Each stop lands on the last lap line the fuel on board can reach. The
  /// load taken there splits the distance still to run evenly over the tanks
  /// it needs, so the car never carries fuel it will not burn before the next
  /// visit. Aligning every stop to a lap line, instead of to the point where
  /// the tank would run dry, is what makes the later stops land where the
  /// driver will really make them.
  List<PlannedPitStop> _planPitStops({
    required double traveledMeters,
    required double finishMeters,
    required double trackLength,
    required double currentFuel,
    required double fuelPerMeter,
    required double tankCapacity,
    required int firstStopLap,
    bool boxNow = false,
  }) {
    const maxStops = 50;
    final stops = <PlannedPitStop>[];
    var position = traveledMeters;
    var fuel = currentFuel;

    while (stops.length < maxStops) {
      final range = fuel / fuelPerMeter;
      if (position + range >= finishMeters) {
        break;
      }

      var lap = stops.isEmpty
          ? firstStopLap
          : _stopLap(
              position: position,
              rangeMeters: range,
              // The car leaves the box on the lap after the stop line.
              currentLap: (position / trackLength + 1e-6).floor() + 1,
              trackLength: trackLength,
            );
      var stopMeters = lap * trackLength;
      if (boxNow && stops.isEmpty) {
        // The car is in the pit lane: the first stop is the one under way,
        // and its load is the refuel total shown in the box.
        stopMeters = position;
        lap = (position / trackLength).floor();
      } else if (stopMeters <= position ||
          (stops.isEmpty && stopMeters > position + range)) {
        if (stops.isNotEmpty) {
          // A full load does not cover a single lap: no sensible plan exists.
          break;
        }
        // The next lap line is out of reach: the driver must box right away.
        stopMeters = position;
        lap = (position / trackLength).floor();
      }

      final litres = _fuelAfterStop(
        metersAfter: finishMeters - stopMeters,
        fuelPerMeter: fuelPerMeter,
        tankCapacity: tankCapacity,
        trackLength: trackLength,
      );

      stops.add(
        PlannedPitStop(
          stopNumber: stops.length + 1,
          lap: lap,
          raceMeters: stopMeters,
          fuelAfterRefuelLitres: litres,
        ),
      );
      position = stopMeters;
      fuel = litres;
    }

    return List<PlannedPitStop>.unmodifiable(stops);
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
    double? currentLapTimeMs,
    int? minFinalLap,
    bool minFinalLapHolds = true,
  }) {
    if (raceType == RaceType.timeRace) {
      if (avgLapTimeMs <= 0 || raceTimeMs <= 0) {
        return 0;
      }
      // A time race ends at the first line crossed after the clock runs out:
      // project where the car is when time expires, then go on to the next
      // line. Expiring within [flagMarginLaps] of a line counts the lap after
      // it, the safe side for fuel. Once time is up, the lap in progress is
      // the last.
      final remainingTimeMs = raceTimeMs - elapsedTimeMs;
      if (remainingTimeMs <= 0) {
        return trackLength - min(lapMeters, trackLength);
      }
      // How far round the lap the car is, in laps. By time when it is known:
      // a lap is not run at an even pace (Le Mans has long straights and slow
      // chicanes), so the share of metres drifts against the share of time
      // and the projection would wobble through the lap. By time the
      // projection only moves when the average does, at the line.
      final lapFraction = min(
        currentLapTimeMs != null
            ? currentLapTimeMs / avgLapTimeMs
            : lapMeters / trackLength,
        0.999,
      );
      final lapsAtExpiry = lapFraction + remainingTimeMs / avgLapTimeMs;
      var finalLap =
          completedLaps + (lapsAtExpiry + flagMarginLaps).floor() + 1;
      // Hysteresis (see Race): within a lap the flag may only move later;
      // across laps it moves earlier only once the expiry is clear of the
      // line by twice the margin. An estimate jittering around a boundary
      // must not change the plan back and forth.
      if (minFinalLap != null && minFinalLap > finalLap) {
        final sticky =
            completedLaps + (lapsAtExpiry + 2 * flagMarginLaps).floor() + 1;
        if (minFinalLapHolds || sticky >= minFinalLap) {
          finalLap = minFinalLap;
        }
      }
      return (finalLap - completedLaps) * trackLength - lapMeters;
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

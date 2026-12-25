import 'package:gt7_domain/gt7_domain.dart';

import '../../config/app_config.dart';

class RaceViewState {
  const RaceViewState({
    required this.config,
    required this.laps,
    required this.predictedStints,
    required this.currentLapNumber,
    required this.completedLapCount,
    required this.averageLapTimeMs,
    required this.averageConsumptionPerLap,
    required this.nextPitLap,
    required this.predictedPitWindowStart,
    required this.remainingStops,
    required this.estimatedFuelToEnd,
    required this.estimatedTotalTimeMs,
    required this.distanceFromTargetMs,
    required this.targetAvgLapTimeMs,
    required this.lastUpdatedAt,
    required this.isInPitLane,
    required this.suggestedFuel,
    this.elapsedTime = Duration.zero,
    this.totalDistanceMeters = 0,
    this.lapDistanceMeters = 0,
    this.trackLength = 0,
    this.rangeMeters = 0,
    this.remainingMeters = 0,
    this.finishesWithoutStopping = false,
    this.pitStops = const <PlannedPitStop>[],
    this.raceTraveledMeters = 0,
    this.raceFinishMeters = 0,
    this.raceLaps = 0,
    this.refuelTargetLitres = 0,
    this.plannedPitLap = -1,
    RaceType? raceType,
    this.isWet = false,
    this.averageLapDeltaMs = 0,
    this.currentLap,
    this.lastCompletedLap,
  }) : _raceType = raceType;

  factory RaceViewState.initial(AppConfig config) {
    return RaceViewState(
      config: config,
      laps: const <RaceLap>[],
      predictedStints: const <RaceStint>[],
      currentLapNumber: 0,
      completedLapCount: 0,
      averageLapTimeMs: 0,
      averageConsumptionPerLap: 0,
      nextPitLap: -1,
      predictedPitWindowStart: -1,
      remainingStops: 0,
      estimatedFuelToEnd: 0,
      estimatedTotalTimeMs: 0,
      distanceFromTargetMs: 0,
      targetAvgLapTimeMs: 0,
      totalDistanceMeters: 0,
      lapDistanceMeters: 0,
      trackLength: 0,
      lastUpdatedAt: DateTime.now(),
      elapsedTime: Duration.zero,
      isInPitLane: false,
      suggestedFuel: 0,
    );
  }

  factory RaceViewState.fromRace({
    required AppConfig config,
    required Race race,
    Duration elapsedTime = Duration.zero,
  }) {
    final plan = race.plan;
    final predictedStints = List<RaceStint>.unmodifiable(plan.stints);
    final pitStopAdjustmentMs =
        race.pitLaneTimeMs * (predictedStints.length - 1).clamp(0, 999);

    final effectiveTargetLaps = race.raceLaps > 0
        ? race.raceLaps
        : config.targetLaps;
    final dryTargetLapTimeMs = effectiveTargetLaps <= 0
        ? 0.0
        : (race.raceTimeMs - pitStopAdjustmentMs) / effectiveTargetLaps;
    // The reference for the lap being driven follows the driver's wet call.
    final targetAvgLapTimeMs = race.isWet
        ? dryTargetLapTimeMs * Race.wetTargetFactor
        : dryTargetLapTimeMs;

    final laps = List<RaceLap>.unmodifiable(
      race.laps.map(
        (lap) => RaceLap(
          lapNumber: lap.lapNumber,
          fuel: lap.fuel,
          lapTimeMs: lap.lapTimeMs,
          position: lap.position,
          complete: lap.complete,
          // Each lap is judged against the conditions it was run in.
          targetTimeMs: race.targetForLap(
            lap.lapNumber,
            lap.targetTimeMs > 0 ? lap.targetTimeMs : dryTargetLapTimeMs,
          ),
          distanceMeters: lap.distanceMeters,
        ),
      ),
    );
    final currentLap = laps.isEmpty ? null : laps.last;
    final completedLaps = laps
        .where((lap) => lap.complete && lap.lapNumber > 0)
        .toList(growable: false);
    final lastCompletedLap = completedLaps.isEmpty ? null : completedLaps.last;

    // The moving-window average tracks changing conditions; the whole-race
    // projection below deliberately uses it too so the delta reacts to weather.
    final averageLapTimeMs = race.avgLapTimeMs();
    // The averaged laps may mix dry and wet ones: compare with a target that
    // mixes them in the same proportion.
    final averageTargetMs =
        dryTargetLapTimeMs *
        (1 + (Race.wetTargetFactor - 1) * race.wetShareOfLapTimeWindow);
    final averageLapDeltaMs = averageLapTimeMs > 0 && dryTargetLapTimeMs > 0
        ? averageLapTimeMs - averageTargetMs
        : 0.0;

    final estimatedTotalTimeMs = averageLapTimeMs <= 0
        ? 0.0
        : averageLapTimeMs * effectiveTargetLaps;
    final distanceFromTargetMs =
        estimatedTotalTimeMs <= 0 || config.targetRaceTime.inMilliseconds <= 0
        ? 0.0
        : estimatedTotalTimeMs - config.targetRaceTime.inMilliseconds;

    return RaceViewState(
      config: config,
      laps: laps,
      predictedStints: predictedStints,
      currentLap: currentLap,
      lastCompletedLap: lastCompletedLap,
      currentLapNumber: race.currentLapNumber < 0 ? 0 : race.currentLapNumber,
      completedLapCount: completedLaps.length,
      averageLapTimeMs: averageLapTimeMs,
      averageConsumptionPerLap: race.avgConsumptionPerLap,
      nextPitLap: plan.nextPitLap,
      predictedPitWindowStart: plan.earliestPitLap,
      remainingStops: plan.remainingStops,
      estimatedFuelToEnd: race.estimatedTotalFuelToEnd(),
      estimatedTotalTimeMs: estimatedTotalTimeMs,
      distanceFromTargetMs: distanceFromTargetMs,
      targetAvgLapTimeMs: targetAvgLapTimeMs,
      totalDistanceMeters: race.odometer.totalMeters,
      lapDistanceMeters: race.odometer.lapMeters,
      trackLength: race.trackLength,
      rangeMeters: plan.rangeMeters,
      remainingMeters: plan.remainingMeters,
      finishesWithoutStopping: plan.finishesWithoutStopping,
      pitStops: plan.pitStops,
      raceTraveledMeters: plan.traveledMeters,
      raceFinishMeters: plan.finishMeters,
      raceLaps: effectiveTargetLaps,
      lastUpdatedAt: DateTime.now(),
      isInPitLane: race.isInPitLane,
      suggestedFuel: plan.suggestedRefuelLitres,
      refuelTargetLitres: plan.refuelTargetLitres,
      plannedPitLap: plan.plannedPitLap,
      raceType: race.raceType,
      isWet: race.isWet,
      averageLapDeltaMs: averageLapDeltaMs,
      elapsedTime: elapsedTime,
    );
  }

  final AppConfig config;

  /// Type of the race on track: what GT7 says, else the one in Settings.
  RaceType get raceType => _raceType ?? config.raceType;
  final RaceType? _raceType;

  final List<RaceLap> laps;
  final List<RaceStint> predictedStints;
  final RaceLap? currentLap;
  final RaceLap? lastCompletedLap;
  final int currentLapNumber;
  final int completedLapCount;
  final double averageLapTimeMs;

  /// Litres per lap, derived from the distance-based consumption rate.
  final double averageConsumptionPerLap;

  /// Target average lap time adjusted for predicted pit stops (ms), raised
  /// by [Race.wetTargetFactor] while the driver has the track set to wet.
  final double targetAvgLapTimeMs;

  /// True while the driver has the track set to wet.
  final bool isWet;

  /// Average lap over the moving window minus its target, each lap's target
  /// following the conditions it was run in. 0 while unknown.
  final double averageLapDeltaMs;

  /// Lap at the end of which the driver must pit, or -1 when unknown.
  final int nextPitLap;

  /// Next stop as the driver placed it in Settings, or -1.
  final int plannedPitLap;

  /// The fuel does not reach the driver's next stop: [nextPitLap] is then the
  /// last lap before running dry.
  bool get consumptionTooHigh => nextPitLap > 0 && plannedPitLap > nextPitLap;

  /// Earliest lap the driver can pit and still finish on the remaining stops.
  final int predictedPitWindowStart;

  /// Latest lap the driver can pit without running dry. Alias of [nextPitLap],
  /// kept because the dashboard shows the window as a start/end pair.
  int get predictedPitWindowEnd => nextPitLap;

  final int remainingStops;
  final double estimatedFuelToEnd;
  final double estimatedTotalTimeMs;
  final double distanceFromTargetMs;
  final double totalDistanceMeters;
  final double lapDistanceMeters;
  final double trackLength;

  /// Metres coverable on the fuel on board.
  final double rangeMeters;

  /// Metres left before the flag.
  final double remainingMeters;

  /// True when the current load already reaches the flag.
  final bool finishesWithoutStopping;

  /// Stops still to come, aligned to the lap line where the driver pits.
  final List<PlannedPitStop> pitStops;

  /// Car position from the lap 1 start line, on the same scale as
  /// [raceFinishMeters] and [PlannedPitStop.raceMeters].
  final double raceTraveledMeters;

  /// Total race distance from the lap 1 start line, 0 while unknown.
  final double raceFinishMeters;

  /// Laps in the race: the count GT7 reports, or the configured target when
  /// the game reports none. 0 means "use the configured target".
  final int raceLaps;

  /// True once the race length is known, i.e. after the first clean lap.
  bool get hasRaceDistance => trackLength > 0 && raceFinishMeters > 0;

  final DateTime lastUpdatedAt;
  final Duration elapsedTime;
  final bool isInPitLane;
  final double suggestedFuel;

  /// Litres the tank should hold after a refuel made now (see
  /// [StintPlan.refuelTargetLitres]); 0 while unknown.
  final double refuelTargetLitres;

  /// Whether there is a strategy to show. A stop lap picked by the driver is
  /// there before any fuel figure.
  bool get hasStrategyData =>
      nextPitLap > 0 || (trackLength > 0 && averageConsumptionPerLap > 0);

  Duration get remainingTime {
    final remaining = config.targetRaceTime - elapsedTime;
    return remaining.isNegative ? Duration.zero : remaining;
  }

  /// Laps still to start, the current one included.
  ///
  /// Uses the lap count GT7 reports (the same one the strategy uses), not the
  /// settings value: a stale setting made the lap-start banner count down from
  /// the wrong total.
  int get remainingLaps {
    final total = raceLaps > 0 ? raceLaps : config.targetLaps;
    if (total <= 0) return 0;
    if (currentLapNumber <= 0) return total;
    final remaining = total - currentLapNumber + 1;
    return remaining < 0 ? 0 : remaining;
  }
}

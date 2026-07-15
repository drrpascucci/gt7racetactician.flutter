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
    required this.predictedPitWindowStart,
    required this.predictedPitWindowEnd,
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
    this.currentLap,
    this.lastCompletedLap,

  });

  factory RaceViewState.initial(AppConfig config) {
    return RaceViewState(
      config: config,
      laps: const <RaceLap>[],
      predictedStints: const <RaceStint>[],
      currentLapNumber: 0,
      completedLapCount: 0,
      averageLapTimeMs: 0,
      averageConsumptionPerLap: 0,
      predictedPitWindowStart: -1,
      predictedPitWindowEnd: -1,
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
    double totalDistanceMeters = 0,
    Duration elapsedTime = Duration.zero,
  }) {
    final predictedStints = List<RaceStint>.unmodifiable(race.predictedStints);
    final pitStopAdjustmentMs =
        race.pitLaneTimeMs * (predictedStints.length - 1).clamp(0, 999);

    final effectiveTargetLaps = race.raceLaps > 0 ? race.raceLaps : config.targetLaps;
    final targetAvgLapTimeMs = effectiveTargetLaps <= 0
        ? 0.0
        : (race.raceTimeMs - pitStopAdjustmentMs) / effectiveTargetLaps;

    final laps = List<RaceLap>.unmodifiable(
      race.laps.map(
        (lap) => RaceLap(
          lapNumber: lap.lapNumber,
          fuel: lap.fuel,
          lapTimeMs: lap.lapTimeMs,
          position: lap.position,
          complete: lap.complete,
          targetTimeMs: lap.targetTimeMs > 0 ? lap.targetTimeMs : targetAvgLapTimeMs,
          distanceMeters: lap.distanceMeters,
        ),
      ),
    );
    final currentLap = laps.isEmpty ? null : laps.last;
    final completedLaps = laps
        .where((lap) => lap.complete && lap.lapNumber > 0)
        .toList(growable: false);
    final lastCompletedLap = completedLaps.isEmpty ? null : completedLaps.last;
    final lapNumberForEstimates = race.currentLapNumber <= 0
        ? completedLaps.length
        : race.currentLapNumber;
    final averageLapTimeMs = completedLaps.isEmpty
        ? 0.0
        : completedLaps.fold<double>(0, (total, lap) => total + lap.lapTimeMs) /
              completedLaps.length;

    final estimatedTotalTimeMs = averageLapTimeMs <= 0
        ? 0.0
        : averageLapTimeMs * effectiveTargetLaps;
    final distanceFromTargetMs = estimatedTotalTimeMs <= 0 || config.targetRaceTime.inMilliseconds <= 0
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
      predictedPitWindowStart: race.predictedPitWindowStart,
      predictedPitWindowEnd: race.predictedPitWindowEnd,
      estimatedFuelToEnd: lapNumberForEstimates <= 0
          ? 0
          : race.estimatedTotalFuelToEnd(lapNumberForEstimates),
      estimatedTotalTimeMs: estimatedTotalTimeMs,
      distanceFromTargetMs: distanceFromTargetMs,
      targetAvgLapTimeMs: targetAvgLapTimeMs,
      totalDistanceMeters: totalDistanceMeters,
      lapDistanceMeters: race.laps.isNotEmpty ? race.laps.last.distanceMeters : 0,
      trackLength: race.trackLength,
      lastUpdatedAt: DateTime.now(),
      isInPitLane: race.isInPitLane,
      suggestedFuel: race.suggestedFuel,
      elapsedTime: elapsedTime,

    );
  }

  final AppConfig config;
  final List<RaceLap> laps;
  final List<RaceStint> predictedStints;
  final RaceLap? currentLap;
  final RaceLap? lastCompletedLap;
  final int currentLapNumber;
  final int completedLapCount;
  final double averageLapTimeMs;
  final double averageConsumptionPerLap;
  /// Target average lap time adjusted for predicted pit stops (ms).
  final double targetAvgLapTimeMs;
  final int predictedPitWindowStart;
  final int predictedPitWindowEnd;
  final double estimatedFuelToEnd;
  final double estimatedTotalTimeMs;
  final double distanceFromTargetMs;
  final double totalDistanceMeters;
  final double lapDistanceMeters;
  final double trackLength;
  final DateTime lastUpdatedAt;
  final Duration elapsedTime;
  final bool isInPitLane;
  final double suggestedFuel;

  Duration get remainingTime {
    final remaining = config.targetRaceTime - elapsedTime;
    return remaining.isNegative ? Duration.zero : remaining;
  }

  int get remainingLaps {
    if (config.targetLaps <= 0) return 0;
    if (currentLapNumber <= 0) return config.targetLaps;
    final remaining = config.targetLaps - currentLapNumber + 1;
    return remaining < 0 ? 0 : remaining;
  }
}

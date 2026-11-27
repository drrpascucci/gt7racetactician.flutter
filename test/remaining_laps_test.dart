import 'package:flutter_test/flutter_test.dart';
import 'package:gt7_domain/gt7_domain.dart';
import 'package:gt7_race_tactitian/app/config/app_config.dart';
import 'package:gt7_race_tactitian/app/runtime/models/race_view_state.dart';

/// The lap-start banner ("N LAPS REMAINING") must count down from the race
/// length GT7 reports. In a real 7-lap race at Le Mans the settings still said
/// 10 laps and the banner read 8 at lap 3.
void main() {
  final config = const AppConfig.defaults().copyWith(targetLaps: 10);

  RaceViewState state({required int currentLap, required int raceLaps}) {
    return RaceViewState(
      config: config,
      laps: const <RaceLap>[],
      predictedStints: const <RaceStint>[],
      currentLapNumber: currentLap,
      completedLapCount: currentLap - 1,
      averageLapTimeMs: 0,
      averageConsumptionPerLap: 0,
      nextPitLap: -1,
      predictedPitWindowStart: -1,
      remainingStops: 0,
      estimatedFuelToEnd: 0,
      estimatedTotalTimeMs: 0,
      distanceFromTargetMs: 0,
      targetAvgLapTimeMs: 0,
      lastUpdatedAt: DateTime(2026),
      isInPitLane: false,
      suggestedFuel: 0,
      raceLaps: raceLaps,
    );
  }

  test('counts down from the lap count GT7 reports', () {
    expect(state(currentLap: 3, raceLaps: 7).remainingLaps, 5);
    expect(state(currentLap: 7, raceLaps: 7).remainingLaps, 1);
  });

  test('reaches zero after the flag', () {
    // GT7 reports lap 8 of 7 once the car crosses the line.
    expect(state(currentLap: 8, raceLaps: 7).remainingLaps, 0);
  });

  test('falls back to the settings when GT7 reports no lap count', () {
    expect(state(currentLap: 3, raceLaps: 0).remainingLaps, 8);
  });

  test('before the start the whole race is ahead', () {
    expect(state(currentLap: 0, raceLaps: 7).remainingLaps, 7);
  });
}

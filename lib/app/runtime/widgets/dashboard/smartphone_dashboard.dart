import 'package:flutter/material.dart';

import '../../app_runtime_models.dart';
import '../../../config/app_config.dart';
import 'current_lap_box.dart';
import 'delta_box.dart';
import 'fuel_level_box.dart';
import 'fuel_stop_box.dart';
import 'remaining_stops_box.dart';
import 'tyre_grid_smartphone.dart';

/// Landscape DELTA view. Fuel strategy reads first, top of the screen where
/// the eye lands: NEXT STOP | STOPS REMAINING, then CURRENT LAP | FUEL LEVEL,
/// then the two lap deltas, with the tyres down the right-hand side. The race
/// progress bar sits above all of it (see DashboardScreen).
class SmartphoneDashboard extends StatelessWidget {
  const SmartphoneDashboard({
    super.key,
    required this.race,
    required this.telemetry,
    required this.config,
  });

  final RaceViewState race;
  final TelemetryViewState telemetry;
  final AppConfig config;

  @override
  Widget build(BuildContext context) {
    final temps = telemetry.tireTemperatures;
    final targetLapMs = race.targetAvgLapTimeMs;
    final lastLapDelta = race.lastCompletedLap?.deltaFromTargetMs ?? -10000.0;
    //we can't have a delta if we haven't completed a lap
    final hasLastLap = race.lastCompletedLap != null && race.currentLapNumber > 1;
    final avgDelta = (race.averageLapTimeMs > 0 && targetLapMs > 0)
        ? race.averageLapDeltaMs
        : -10000.0;
    final hasAvgData = race.averageLapTimeMs > 0 && targetLapMs > 0;
    final remainingStops = race.remainingStops;
    final hasData = race.hasStrategyData;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Column(
            children: [
              Expanded(
                child: FuelStopBox(
                  plannedPitLap: race.plannedPitLap,
                  pitWindowStart: race.predictedPitWindowStart,
                  pitWindowEnd: race.predictedPitWindowEnd,
                  hasData: hasData,
                  currentLap: race.currentLapNumber,
                  isInPitLane: race.isInPitLane,
                  refuelTargetLitres: race.refuelTargetLitres,
                  finishesWithoutStopping: race.finishesWithoutStopping,
                ),
              ),
              const SizedBox(height: 5),
              Expanded(
                child: CurrentLapBox(
                  currentLap: race.currentLapNumber,
                  odometer: race.lapDistanceMeters,
                ),
              ),
              const SizedBox(height: 5),
              Expanded(
                child: DeltaBox(
                  label: 'LAST LAP DELTA',
                  deltaMs: lastLapDelta,
                  hasData: hasLastLap,
                  targetMs: targetLapMs,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 5),
        Expanded(
          child: Column(
            children: [
              Expanded(
                child: RemainingStopsBox(
                  stops: remainingStops,
                  hasData: hasData,
                ),
              ),
              const SizedBox(height: 5),
              Expanded(
                child: FuelLevelBox(fuelLevel: telemetry.fuelLevel),
              ),
              const SizedBox(height: 5),
              Expanded(
                child: DeltaBox(
                  label: 'AVERAGE LAP DELTA',
                  deltaMs: avgDelta,
                  hasData: hasAvgData,
                  targetMs: targetLapMs,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 5),
        Expanded(
          flex: 1,
          child: TyreGridSmartphone(
            tyreTemps: temps,
            config: config,
          ),
        ),
      ],
    );
  }
}

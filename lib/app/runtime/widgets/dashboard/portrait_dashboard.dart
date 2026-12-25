import 'package:flutter/material.dart';

import '../../app_runtime_models.dart';
import '../../../config/app_config.dart';
import 'current_lap_box.dart';
import 'delta_box.dart';
import 'fuel_level_box.dart';
import 'fuel_stop_box.dart';
import 'lap_section.dart';
import 'remaining_stops_box.dart';
import 'tyre_grid_smartphone.dart';
import 'tyre_grid_tablet.dart';

/// Portrait arrangement of the same boxes the landscape dashboards show.
///
/// Landscape lays the boxes out in three or more columns; at portrait width
/// that squeezes them until digits wrap. Here they go two per row, with the
/// tyre grid across the full width, so every box keeps a usable size. The
/// boxes themselves are the landscape ones, unchanged.
class PortraitDashboard extends StatelessWidget {
  const PortraitDashboard({
    super.key,
    required this.race,
    required this.telemetry,
    required this.config,
    required this.connection,
  });

  final RaceViewState race;
  final TelemetryViewState telemetry;
  final AppConfig config;
  final RuntimeConnectionState connection;

  static const double _gap = 5;

  Widget _pair(Widget left, Widget right) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: left),
        const SizedBox(width: _gap),
        Expanded(child: right),
      ],
    );
  }

  List<Widget> _spaced(List<(int, Widget)> rows) {
    final children = <Widget>[];
    for (final (flex, row) in rows) {
      if (children.isNotEmpty) children.add(const SizedBox(height: _gap));
      children.add(Expanded(flex: flex, child: row));
    }
    return children;
  }

  @override
  Widget build(BuildContext context) {
    final hasData = race.hasStrategyData;
    final lapAndFuel = _pair(
      CurrentLapBox(
        currentLap: race.currentLapNumber,
        odometer: race.lapDistanceMeters,
      ),
      FuelLevelBox(fuelLevel: telemetry.fuelLevel),
    );
    final stops = _pair(
      FuelStopBox(
        plannedPitLap: race.plannedPitLap,
        pitWindowStart: race.predictedPitWindowStart,
        pitWindowEnd: race.predictedPitWindowEnd,
        hasData: hasData,
        currentLap: race.currentLapNumber,
        isInPitLane: race.isInPitLane,
        refuelTargetLitres: race.refuelTargetLitres,
        finishesWithoutStopping: race.finishesWithoutStopping,
      ),
      RemainingStopsBox(stops: race.remainingStops, hasData: hasData),
    );

    if (config.viewMode == DashboardViewMode.tablet) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _spaced([
          (10, lapAndFuel),
          (10, stops),
          (14, TyreGridTablet(telemetry: telemetry, config: config)),
          (26, LapSection(race: race, connection: connection)),
        ]),
      );
    }

    final targetLapMs = race.targetAvgLapTimeMs;
    final hasLastLap =
        race.lastCompletedLap != null && race.currentLapNumber > 1;
    final hasAvgData = race.averageLapTimeMs > 0 && targetLapMs > 0;
    final deltas = _pair(
      DeltaBox(
        label: 'LAST LAP DELTA',
        deltaMs: race.lastCompletedLap?.deltaFromTargetMs ?? -10000.0,
        hasData: hasLastLap,
        targetMs: targetLapMs,
      ),
      DeltaBox(
        label: 'AVERAGE LAP DELTA',
        deltaMs: hasAvgData ? race.averageLapDeltaMs : -10000.0,
        hasData: hasAvgData,
        targetMs: targetLapMs,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _spaced([
        (10, lapAndFuel),
        (10, stops),
        (10, deltas),
        (
          14,
          TyreGridSmartphone(
            tyreTemps: telemetry.tireTemperatures,
            config: config,
          ),
        ),
      ]),
    );
  }
}

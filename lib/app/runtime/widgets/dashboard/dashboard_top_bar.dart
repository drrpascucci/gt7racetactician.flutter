import 'package:flutter/material.dart';
import 'package:gt7_design_system/gt7_design_system.dart';
import 'package:gt7_domain/gt7_domain.dart';

import '../../app_runtime_models.dart';
import '../../../config/app_config.dart';

class DashboardTopBar extends StatelessWidget {
  const DashboardTopBar({super.key, required this.config, required this.telemetry});

  final AppConfig config;
  final TelemetryViewState telemetry;

  @override
  Widget build(BuildContext context) {
    final rpm = telemetry.engineRpm;
    final gear = telemetry.currentGear;
    final packet = telemetry.packet;

    // Two separate readings: the LEDs follow the engine, filling up towards
    // the game's own shift light and flashing on it; a short-shift setting
    // (below 100%) only paints the fuel-saving zone orange behind them.
    final rpmLimit = ShiftPoint.targetRpm(
      revWarningRpm: packet?.minAlertRpm ?? 0,
      revLimiterRpm: packet?.maxAlertRpm ?? 0,
      shiftPercentage: 100,
    );
    final shortShiftRpm = config.shiftPercentage < 100
        ? ShiftPoint.targetRpm(
            revWarningRpm: packet?.minAlertRpm ?? 0,
            revLimiterRpm: packet?.maxAlertRpm ?? 0,
            shiftPercentage: config.shiftPercentage,
          )
        : null;

    final gearLabel = telemetry.currentGear == 15 ? 'N' : telemetry.currentGear == 0 ? 'R' : telemetry.currentGear.toString();

    return Container(
      color: const Color(0xFF111111),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Logo area
          Container(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(22) ,
                color: Colors.white),
            child: SizedBox(
              width: 44,
              height: 44,
              child: Image.asset('assets/images/gt7_tactician_icon.png'),
            ),
          ),
          const SizedBox(width: 6),
          //Selected Gear
          Container(
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: const Color(0xFF545454), width: 1),
            ),
            child: SizedBox(
              width: 30,
              child: Text(
               gearLabel,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFF00E676),
                  fontSize: 28,
                  fontWeight: FontWeight.bold,

                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          // RPM display: value text + thin progress bar
          Container(
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: const Color(0xFF545454), width: 1),
            ),
            padding: EdgeInsets.fromLTRB(0, 0, 5, 0),
            child: SizedBox(
              width: 120,
              child: Text(
                rpm.toStringAsFixed(0),
                textAlign: TextAlign.right,
                style: const TextStyle(
                  color: Color(0xFF00E676),
                  fontSize: 28,
                  fontWeight: FontWeight.bold,

                ),
              ),
            ),
          ),
          const SizedBox(width: 20),
          // Gear LED bar — fills remaining space
          Expanded(
            child: Gt7RpmLedBar(
              rpm: rpm,
              limit: rpmLimit,
              blinkAboveRpm: rpmLimit,
              shortShiftRpm: shortShiftRpm,
              shortShiftColor: Colors.orange,
              compact: true,
              totalLeds: config.viewMode == DashboardViewMode.smartphone ? 20 : 30,
              gear: gear,
            ),
          ),
        ],
      ),
    );
  }
}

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

    // Time to change up for the fuel-saving shift point: the gear box turns
    // orange, where the driver already looks for the gear.
    final changeUp = Gt7RpmLedBar.shortShiftReached(
      rpm: rpm,
      shortShiftRpm: shortShiftRpm,
      limit: rpmLimit,
    );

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
          // Selected gear. At the short shift it turns orange with an up
          // arrow: the call to change up, where the driver looks for the gear.
          // Fixed width, so the arrow does not push the LEDs aside.
          Container(
            key: const Key('gear-box'),
            decoration: BoxDecoration(
              color: changeUp ? Colors.orange : Colors.black,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: const Color(0xFF545454), width: 1),
            ),
            child: SizedBox(
              width: 78,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    gearLabel,
                    style: TextStyle(
                      color: changeUp ? Colors.black : const Color(0xFF00E676),
                      fontSize: 36,
                      height: 1.15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (changeUp)
                    const Icon(
                      Icons.arrow_upward,
                      key: Key('gear-change-up'),
                      color: Colors.black,
                      size: 30,
                    ),
                ],
              ),
            ),
          ),
          // No rev figure: the LEDs carry the engine speed.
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
              // 70–100% of the shift light; the extra 70–80% band is green.
              startThreshold: 0.70,
              // More LEDs in the room the rev figure left: same size,
              // finer steps.
              totalLeds: config.viewMode == DashboardViewMode.smartphone ? 24 : 36,
              gear: gear,
            ),
          ),
        ],
      ),
    );
  }
}

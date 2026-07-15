import 'package:flutter/material.dart';
import 'package:gt7_design_system/gt7_design_system.dart';
import 'package:gt7_race_tactitian/app/runtime/ui_constants.dart';
import 'package:gt7_telemetry/gt7_telemetry.dart';

import '../../../config/app_config.dart';
import 'tyre_tile.dart';

class TyreGridSmartphone extends StatelessWidget {
  const TyreGridSmartphone({
    super.key,
    required this.tyreTemps,
    required this.config,
    this.cellSpacing = 4,
  });

  final Gt7WheelValues tyreTemps;
  final AppConfig config;
  final double cellSpacing;

  @override
  Widget build(BuildContext context) {
    final bool isTablet  = UiConstants.isTablet(context);
    final tempFontSize = isTablet ? 24.0 : 10.0;
    //debugPrint("isTablet: $isTablet tempFontSize: $tempFontSize");

    return Container(
      decoration: BoxDecoration(
        color: Gt7Colors.panel,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color:  const Color(0xFF545454), width: 2),
      ),
      padding: const EdgeInsets.all(5),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Column(
            children: [
              SizedBox(
                height: 30,
                child: Text(
                  "TYRE TEMPS °",
                  style: TextStyle(
                    color: Gt7Colors.boxLabel,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    fontFamily: UiConstants.valueFontFamily,
                  ),
                ),
              ),
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      child: TyreTile(
                        label: 'FL',
                        temp: tyreTemps.isEmpty ? 80 : tyreTemps.frontLeft,
                        coldMax: config.tyreColdMax,
                        optimalMax: config.tyreOptimalMax,
                        hotMax: config.tyreHotMax,
                        viewMode: config.viewMode,
                        fontSize: tempFontSize,
                      ),
                    ),
                    SizedBox(width: cellSpacing),
                    Expanded(
                      child: TyreTile(
                        label: 'FR',
                        temp: tyreTemps.isEmpty ? 80 : tyreTemps.frontRight,
                        coldMax: config.tyreColdMax,
                        optimalMax: config.tyreOptimalMax,
                        hotMax: config.tyreHotMax,
                        viewMode: config.viewMode,
                        fontSize: tempFontSize,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: cellSpacing),
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      child: TyreTile(
                        label: 'RL',
                        temp: tyreTemps.isEmpty ? 100.0 : tyreTemps.rearLeft,
                        coldMax: config.tyreColdMax,
                        optimalMax: config.tyreOptimalMax,
                        hotMax: config.tyreHotMax,
                        viewMode: config.viewMode,
                        fontSize: tempFontSize,
                      ),
                    ),
                    SizedBox(width: cellSpacing),
                    Expanded(
                      child: TyreTile(
                        label: 'RR',
                        temp: tyreTemps.isEmpty ? 140.1 : tyreTemps.rearRight,
                        coldMax: config.tyreColdMax,
                        optimalMax: config.tyreOptimalMax,
                        hotMax: config.tyreHotMax,
                        viewMode: config.viewMode,
                        fontSize: tempFontSize,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

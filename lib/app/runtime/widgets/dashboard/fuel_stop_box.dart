import 'package:flutter/material.dart';
import 'package:gt7_design_system/gt7_design_system.dart';

import '../../ui_constants.dart';

class FuelStopBox extends StatelessWidget {
  const FuelStopBox({
    super.key,
    required this.pitWindowStart,
    required this.pitWindowEnd,
    required this.hasData,
    required this.currentLap,
    required this.isInPitLane,
    required this.refuelTargetLitres,
    required this.finishesWithoutStopping,
    this.plannedPitLap = -1,
  });

  final int pitWindowStart;
  final int pitWindowEnd;
  final bool hasData;
  final int currentLap;
  final bool isInPitLane;

  /// Litres the tank should hold once refuelling ends, for a stop made now.
  ///
  /// A total rather than an amount to add: it does not shrink while the fuel
  /// goes in, and it is right whichever lap the driver chose to stop on.
  final double refuelTargetLitres;

  /// True when the fuel on board already reaches the flag.
  ///
  /// Decided by the strategy model, which compares range against the distance
  /// left, instead of being re-derived here from lap counts and stint times.
  final bool finishesWithoutStopping;

  /// Next stop as the driver placed it, or -1. When the fuel does not reach
  /// it both laps show: this one in red, the last one before running dry in
  /// green.
  final int plannedPitLap;

  bool get _consumptionTooHigh =>
      !(isInPitLane && currentLap > 1) &&
      hasData &&
      !_isPitLap &&
      pitWindowEnd > 0 &&
      plannedPitLap > pitWindowEnd;

  static const plannedLapColor = Color(0xFFFF5252);
  static const fuelLapColor = Color(0xFF69F0AE);

  bool get _isPitLap =>
      hasData && pitWindowEnd > 0 && currentLap == pitWindowEnd;

  /// The text the driver reads in the box.
  ///
  /// Never shows a placeholder number: while a value is missing the box says
  /// UPDATING.
  String get label {
    if (isInPitLane && currentLap > 1) {
      return refuelTargetLitres > 0
          ? '${refuelTargetLitres.ceil()} L'
          : 'UPDATING';
    }
    if (hasData && finishesWithoutStopping) {
      return 'STAY OUT';
    }
    if (!hasData || pitWindowEnd <= 0) {
      return 'UPDATING';
    }
    if (_isPitLap) {
      return 'BOX';
    }
    // The planner reports start = -1 once the window has already opened: from
    // then on it runs from the lap being driven to the last reachable lap.
    final windowStart = pitWindowStart > currentLap ? pitWindowStart : currentLap;
    return pitWindowEnd > windowStart && windowStart > 0
        ? 'L $windowStart - $pitWindowEnd'
        : 'L $pitWindowEnd';
  }

  @override
  Widget build(BuildContext context) {
    final isPitLap = _isPitLap;
    final lapText = label;
    TextSpan lapSpan(String text, Color color) =>
        TextSpan(text: text, style: TextStyle(color: color));
    final double fontSize = hasData ? UiConstants.compactBigFontSize : UiConstants.smallFontSize;

    return Container(
      decoration: BoxDecoration(
        color: isPitLap ? Colors.orange : const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: isPitLap ? Colors.orangeAccent : const Color(0xFF545454),
          width: 1,
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            top: 4,
            left: 6,
            child: Text(
              'NEXT STOP',
              style: TextStyle(
                color: Gt7Colors.boxLabel,
                fontSize: 14.4,
                fontWeight: FontWeight.bold,
                fontFamily: UiConstants.labelFontFamily,
              ),
            ),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4.0),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text.rich(
                  _consumptionTooHigh
                      ? TextSpan(
                          children: [
                            lapSpan('L $plannedPitLap', plannedLapColor),
                            const TextSpan(text: '  '),
                            lapSpan('L $pitWindowEnd', fuelLapColor),
                          ],
                        )
                      : TextSpan(text: lapText),
                  style: TextStyle(
                    color: isPitLap ? Colors.black : Colors.white,
                    fontSize: fontSize,
                    fontWeight: FontWeight.bold,
                    fontFamily: UiConstants.valueFontFamily,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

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
    required this.suggestedFuel,
    required this.finishesWithoutStopping,
  });

  final int pitWindowStart;
  final int pitWindowEnd;
  final bool hasData;
  final int currentLap;
  final bool isInPitLane;
  final double suggestedFuel;

  /// True when the fuel on board already reaches the flag.
  ///
  /// Decided by the strategy model, which compares range against the distance
  /// left, instead of being re-derived here from lap counts and stint times.
  final bool finishesWithoutStopping;

  @override
  Widget build(BuildContext context) {
    final isPitLap = hasData && pitWindowEnd > 0 && currentLap == pitWindowEnd;
    final suggestedFuelString = suggestedFuel.ceil().toStringAsFixed(0);
    // The planner reports start = -1 once the window has already opened: from
    // then on it runs from the lap being driven to the last reachable lap.
    final windowStart = pitWindowStart > 0
        ? (pitWindowStart > currentLap ? pitWindowStart : currentLap)
        : currentLap;
    final pitWindow = pitWindowEnd > windowStart && windowStart > 0
        ? '$windowStart - $pitWindowEnd'
        : '$pitWindowEnd';
    final lapText =
        isInPitLane && currentLap > 1
        ? suggestedFuelString
        : hasData && finishesWithoutStopping
        ? 'STAY OUT'
        : !hasData || pitWindowEnd <= 0
        ? 'UPDATING'
        : isPitLap
        ? 'BOX'
        : 'L $pitWindow';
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
                child: Text(
                  lapText,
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

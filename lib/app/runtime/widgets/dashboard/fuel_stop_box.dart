import 'package:flutter/material.dart';
import 'package:gt7_design_system/gt7_design_system.dart';
import 'package:gt7_domain/gt7_domain.dart';


import '../../ui_constants.dart';

class FuelStopBox extends StatelessWidget {
  const FuelStopBox({
    super.key,
    required this.pitWindowStart,
    required this.pitWindowEnd,
    required this.hasData,
    required this.raceType,
    required this.targetLaps,
    required this.predictedStints,
    required this.targetRaceTimeMs,
    required this.currentLap,
    required this.isInPitLane,
    required this.suggestedFuel,
  });

  final int pitWindowStart;
  final int pitWindowEnd;
  final bool hasData;
  final RaceType raceType;
  final int targetLaps;
  final List<RaceStint> predictedStints;
  final double targetRaceTimeMs;
  final int currentLap;
  final bool isInPitLane;
  final double suggestedFuel;

  bool _isStopBeyondRaceEnd() {
    if (!hasData || pitWindowEnd <= 0) {
      return false;
    }

    if (raceType == RaceType.lapRace) {
      // For lap races: show * if stop lap >= total laps
      return pitWindowEnd >= targetLaps;
    } else {
      // For time races: check if first stint ends after race duration
      if (predictedStints.isEmpty) {
        return false;
      }
      return predictedStints.first.endTimeMs >= targetRaceTimeMs;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBeyondEnd = _isStopBeyondRaceEnd();
    final isPitLap = hasData && pitWindowEnd > 0 && currentLap == pitWindowEnd;
    final suggestedFuelString = suggestedFuel.ceil().toStringAsFixed(0);
    final pitWindow = pitWindowEnd  > pitWindowStart && pitWindowStart > 0 ? "$pitWindowStart - $pitWindowEnd" : "$pitWindowStart";
    final lapText =
        isInPitLane && currentLap > 1
        ? suggestedFuelString
        : !hasData || pitWindowEnd <= 0
        ? 'UPDATING'
        : isPitLap
        ? 'BOX'
        : isBeyondEnd
        ? 'STAY OUT'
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

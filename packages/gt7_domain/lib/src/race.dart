import 'dart:async';
import 'dart:math';

import 'package:gt7_domain/src/race_enums.dart';
import 'package:gt7_domain/src/race_event.dart';
import 'package:gt7_domain/src/race_lap.dart';
import 'package:gt7_domain/src/race_stint.dart';

class Race {
  Race(
    this.raceType,
    this.raceLaps,
    this.raceTimeMs, {
    this.pitLaneTimeMs = 0,
    this.raceStrategy = RaceStrategy.frontload,
  }) : targetLapTimeMs = raceLaps == 0 ? 0 : raceTimeMs / raceLaps {
    reset();
  }

  final _eventController = StreamController<RaceEvent>.broadcast();
  Stream<RaceEvent> get events => _eventController.stream;

  final List<RaceLap> laps = <RaceLap>[];

  int lastRefuelLap = 0;
  int _lastEventLap = -1;
  int _lastEventPosition = -1;
  double _lastEventFuel = -1;
  bool _raceStartedFired = false;
  double avgConsumptionPerLap = 0;
  double trackLength = 0;
  double currentFuelLevel = 100;
  double pitLaneTimeMs;
  double predictedRefuelQty = 100;
  double tankCapacity = 100;
  String trackName = '';
  bool debug = false;
  RaceType raceType;
  RaceStrategy raceStrategy;
  int targetLaps = 0;
  double targetLapTimeMs;
  double lastLapConsumption = 0;
  double currentRefuelQty = 100;
  int raceLaps;
  double raceTimeMs;
  bool isInPitLane = false;
  double suggestedFuel = 0;

  int get predictedPitWindowEnd =>
      predictedStints.isNotEmpty ? predictedStints.first.endLap : -1;

  RaceStint? shortestStint() {
    if (predictedStints.isEmpty) { return null; }

    return predictedStints.reduce((a, b) => a.predictedFuelUsed < b.predictedFuelUsed ? a : b);
  }

  int get predictedPitWindowStart {
    if (predictedStints.isEmpty) return -1;
    if (predictedStints.length > 3) return predictedPitWindowEnd;
    int maxLapsWithFull = (tankCapacity / avgConsumptionPerLap).floor().toInt();
    int start = raceLaps - (predictedStints.length * maxLapsWithFull) + 1;
    if (start > predictedPitWindowEnd) return -1;
    return start;

  }


  int get currentLapNumber => laps.isNotEmpty ? laps.last.lapNumber : -1;

  List<RaceStint> get predictedStints => computeStintPredictions();

  double get avgTargetTimeMs {
    if (raceLaps == 0) {
      return 0;
    }
    final pitStopAdjustmentMs = max(
      pitLaneTimeMs * (predictedStints.length - 1),
      0,
    );
    return (raceTimeMs - pitStopAdjustmentMs) / raceLaps;
  }



  double get liveConsumptionPerLap {
    if (laps.isEmpty || trackLength <= 0) return avgConsumptionPerLap;

    final currentLap = laps.last;
    if (currentLap.distanceMeters <= 100) return avgConsumptionPerLap;

    final startFuel = currentLap.fuelAtStart > 0
        ? currentLap.fuelAtStart
        : tankCapacity;

    final fuelUsed = startFuel - currentLap.fuel;
    if (fuelUsed <= 0) return avgConsumptionPerLap;

    return (fuelUsed / currentLap.distanceMeters) * trackLength;
  }

  double get effectiveConsumptionPerLap {
    final live = liveConsumptionPerLap;
    if (live > 0 && live < tankCapacity) {
      // Blend live with historical for stability if we have historical data
      if (avgConsumptionPerLap > 0) {
        return (avgConsumptionPerLap * 0.7) + (live * 0.3);
      }
      return live;
    }
    return avgConsumptionPerLap;
  }

  List<RaceStint> computeStintPredictions() {
    final stints = <RaceStint>[];
    var remainingLaps = -1;

    if (laps.isEmpty) {
      return stints;
    }

    if (raceType == RaceType.lapRace) {
      remainingLaps = raceLaps - currentLapNumber;
    } else {
      final remainingTimeMs = raceTimeMs - _timeToLapMs(currentLapNumber);
      final averageLapTime = avgLapTimeMs();
      if (averageLapTime > 0) {
        remainingLaps = (remainingTimeMs / averageLapTime).ceil();
      }
    }

    if (remainingLaps < 0 || effectiveConsumptionPerLap <= 0) {
      return stints;
    }

    // Defensive check: ensure effectiveConsumptionPerLap is positive before division
    assert(effectiveConsumptionPerLap > 0, 'effectiveConsumptionPerLap must be > 0');
    
    final lapsWithFullTank = (tankCapacity / effectiveConsumptionPerLap).floor();
    final lapsWithCurrentFuel = (laps.last.fuel / effectiveConsumptionPerLap).floor();

    var stintStart = max(lastRefuelLap, 1);
    var stintEnd = currentLapNumber + lapsWithCurrentFuel;

    while (stintStart <= raceLaps) {
      final startTimeMs = _timeToLapMs(stintStart);
      final averageLapTime = avgLapTimeMs();
      final endTimeMs =
          startTimeMs + (stintEnd - stintStart + 1) * averageLapTime;

      stints.add(
        RaceStint(
          stintNumber: stints.length + 1,
          startLap: stintStart,
          startTimeMs: startTimeMs,
          endLap: stintEnd,
          endTimeMs: endTimeMs,
          predictedFuelUsed: min(
            tankCapacity,
            (stintEnd - stintStart + 1 + 0.5) * effectiveConsumptionPerLap,
          ),
        ),
      );

      stintStart = stintEnd + 1;
      if (stintStart > raceLaps) {
        break;
      }

      if (raceType == RaceType.lapRace) {
        remainingLaps = raceLaps - stintEnd;
      } else {
        final remainingTimeMs = raceTimeMs - (stintEnd * averageLapTime);
        if (averageLapTime > 0) {
          remainingLaps = (remainingTimeMs / averageLapTime).ceil();
        } else {
          remainingLaps = 0;
        }
      }
      
      final lapsInStint = max(1, min<int>(lapsWithFullTank, remainingLaps));
      stintEnd = stintStart + lapsInStint - 1;

      // Safety break to prevent infinite loops if logic fails to advance
      if (stints.length > 500) {
        break;
      }
    }

    return stints;
  }

  void addOrUpdateLap(RaceLap lap) {
    if (lap.lapNumber < 0) {
      return;
    }
    //restart. reseet all
    if (lap.lapNumber == 1 && laps.length > 1) {
      this.reset();
    }

    if (lap.fuelAtStart == -1) {
      lap.fuelAtStart = lap.fuel;
    }

    RaceLap? existingLap;
    for (final l in laps) {
      if (l.lapNumber == lap.lapNumber) {
        existingLap = l;
        break;
      }
    }

    final bool wasComplete = existingLap?.complete ?? false;
    final lastLap = laps.isNotEmpty ? laps.last : null;
    final lastFuel = lastLap?.fuel ?? 100;

    if (existingLap != null) {

      final oldPosition = existingLap.position;
      existingLap.lapTimeMs = lap.lapTimeMs;
      existingLap.fuel = lap.fuel;
      existingLap.fuelAtStart = lap.fuelAtStart;
      existingLap.position = lap.position;
      existingLap.distanceMeters = lap.distanceMeters;
      existingLap.complete = lap.complete;
      existingLap.targetTimeMs = avgTargetTimeMs;

      if (oldPosition != 0 && oldPosition != lap.position) {
        _eventController.add(PositionChangedEvent(oldPosition, lap.position));
        _lastEventPosition = lap.position;
      }
    } else {
      lap.targetTimeMs = avgTargetTimeMs;
      laps.add(lap);
      existingLap = lap;
    }

    if (!_raceStartedFired && lap.lapNumber == 1) {
      _eventController.add(RaceStartedEvent(lap.position, lap.fuel));
      _raceStartedFired = true;
    }

    // Handle lap completion logic
    if (!wasComplete && lap.complete) {
      final isPitStop = lastLap != null && lap.fuel >= lastLap.fuel;
      if (isPitStop && lap.lapNumber > 1) {
        lastRefuelLap = lap.lapNumber;
      } else {
        final lapsSinceRefuel = lap.lapNumber - lastRefuelLap;
        if (lapsSinceRefuel > 0) {
          final refuelLap = _lapForNumber(lastRefuelLap);
          if (refuelLap != null) {
            final fuelUsedFromPitstop = refuelLap.fuelAtStart - lap.fuel;
            lastLapConsumption = lastFuel - lap.fuel;
            if (fuelUsedFromPitstop > 0) {
              avgConsumptionPerLap = fuelUsedFromPitstop / lapsSinceRefuel;
            }
          }
        }
      }

      if (lap.lapNumber > 0 && trackLength == 0) {
        trackLength = lap.distanceMeters;
      }
    }

    if (lap.lapNumber > _lastEventLap) {
      _eventController.add(NewLapStartedEvent(lap.lapNumber, previousLap: lastLap));
      _lastEventLap = lap.lapNumber;
    }

    if (lap.position != 0 && lap.position != _lastEventPosition) {
      if (_lastEventPosition != -1) {
        _eventController.add(PositionChangedEvent(_lastEventPosition, lap.position));
      }
      _lastEventPosition = lap.position;
    }

    if (avgConsumptionPerLap > 0) {
      final remainingLaps = lap.fuel / avgConsumptionPerLap;
      if (remainingLaps <= 2.0 &&
          (lap.lapNumber > _lastEventLap ||
              _lastEventFuel == -1 ||
              (lap.fuel < _lastEventFuel - 1))) {
        _eventController.add(LowFuelEvent(lap.fuel, remainingLaps));
        _lastEventFuel = lap.fuel;
      }
    }
  }

  double elapsedTimeMs([int lapNumber = -1,lapCount = -1]) {
    var totalTimeMs = 0.0;
    //computed avg on last lapCount laps.
    if (lapCount > 0 && lapCount < laps.length) {
      int lapsLen = laps.length;
      int count = 0;
      for(int i = lapsLen -1; count < lapCount && i > (lapsLen - lapCount);i--) {
        if (laps[i].complete) {
          totalTimeMs += laps[i].lapTimeMs;
          count++;
        }
      }
    } else {
      for (final lap in laps) {
        if (lap.complete && (lapNumber == -1 || lap.lapNumber <= lapNumber)) {
          totalTimeMs += lap.lapTimeMs;
        }
      }
    }
    return totalTimeMs;
  }


  double estimatedTotalTimeMs(int lapNumber) {
    final average = avgLapTimeMs(lapNumber);
    if (average == 0) {
      return 0;
    }
    return average * raceLaps;
  }

  double estimatedTotalFuelToEnd(int lapNumber) {
    if (avgConsumptionPerLap == 0) {
      return 0;
    }
    return avgConsumptionPerLap * (raceLaps - lapNumber + 1);
  }

  double avgRefuel() {
    if (predictedStints.isEmpty) {
      return 0;
    }
    var totalFuel = 0.0;
    for (final stint in predictedStints) {
      totalFuel += stint.predictedFuelUsed;
    }
    return totalFuel / predictedStints.length;
  }

  double maxRefuel() {
    var maxFuel = 0.0;
    for (final stint in predictedStints) {
      if (stint.predictedFuelUsed > maxFuel) {
        maxFuel = stint.predictedFuelUsed;
      }
    }
    return maxFuel;
  }

  double minRefuel() {
    if (predictedStints.isEmpty) {
      return 0;
    }
    var minFuel = predictedStints.first.predictedFuelUsed;
    for (final stint in predictedStints) {
      if (stint.predictedFuelUsed < minFuel) {
        minFuel = stint.predictedFuelUsed;
      }
    }
    return minFuel;
  }

  ///computes average lap time of first `lapNumber` laps
  ///of all laps if lapNumber equals -1
  double avgLapTimeMs([int lapNumber = -1,int lapCount = -1]) {
    if (laps.isEmpty || lapNumber == 0 || lapCount == 0) {
      return 0;
    }
    if (lapCount > 0) {
      final divisor = lapCount.clamp(1, laps.length);
    }
    final divisor = lapNumber == -1 ? laps.length : lapNumber.clamp(1, laps.length);
    return elapsedTimeMs(lapNumber,lapCount) / divisor;
  }


  double distanceFromTargetMs(int lapNumber,[int lapCount = 3]) {
    final average = avgLapTimeMs(lapNumber,lapCount);
    if (average == 0 || raceTimeMs == 0) {
      return 0;
    }
    return (average * raceLaps) - raceTimeMs;
  }

  void reset() {
    laps.clear();
    lastRefuelLap = 0;
    _lastEventLap = -1;
    _lastEventPosition = -1;
    _lastEventFuel = -1;
    _raceStartedFired = false;
    avgConsumptionPerLap = 0;
    trackLength = 0;
    tankCapacity = 100;
    predictedRefuelQty = -1;
    currentRefuelQty = 100;
    lastLapConsumption = 0;
  }

  void dispose() {
    _eventController.close();
  }

  void notifyPitLane(int lapNumber, double fuelLevel, bool isInPit) {
    _eventController.add(PitLaneEvent(lapNumber, fuelLevel, isInPit));
  }

  double _timeToLapMs(int lapNumber) {
    var totalTimeMs = 0.0;
    var lapCount = 0;
    for (final lap in laps) {
      if (lap.complete && lap.lapNumber <= lapNumber) {
        lapCount += 1;
        totalTimeMs += lap.lapTimeMs;
      }
    }
    if (lapCount < lapNumber) {
      totalTimeMs += avgLapTimeMs() * (lapNumber - lapCount);
    }
    return totalTimeMs;
  }

  double suggestedRefuel(int lapNumber) {
    final remainingLaps = raceLaps - lapNumber;
    final fuelToEnd = remainingLaps * avgConsumptionPerLap;
    return fuelToEnd / predictedStints.length;
  }

  RaceLap? _lapForNumber(int lapNumber) {
    if (lapNumber >= 0 &&
        lapNumber < laps.length &&
        laps[lapNumber].lapNumber == lapNumber) {
      return laps[lapNumber];
    }

    for (final lap in laps) {
      if (lap.lapNumber == lapNumber) {
        return lap;
      }
    }
    return null;
  }
}

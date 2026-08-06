import 'package:gt7_domain/src/race_lap.dart';

sealed class RaceEvent {}

class RaceStartedEvent extends RaceEvent {
  final int position;
  final double fuelLevel;
  RaceStartedEvent(this.position, this.fuelLevel);
}

class NewLapStartedEvent extends RaceEvent {
  final int lapNumber;
  final RaceLap? previousLap;

  NewLapStartedEvent(this.lapNumber, {this.previousLap});
}

class LowFuelEvent extends RaceEvent {
  final double fuelLevel;
  final double remainingLaps;

  LowFuelEvent(this.fuelLevel, this.remainingLaps);
}

class PositionChangedEvent extends RaceEvent {
  final int oldPosition;
  final int newPosition;

  PositionChangedEvent(this.oldPosition, this.newPosition);
}

class PitLaneEvent extends RaceEvent {
  final int lapNumber;
  final double fuelLevel;
  final bool isInPit;
  PitLaneEvent(this.lapNumber, this.fuelLevel,this.isInPit);
}

/// Raised the moment the fuel level starts rising, the only unambiguous
/// refuelling signal in GT7 telemetry.
class RefuelStartedEvent extends RaceEvent {
  final int lapNumber;
  final double fuelLevel;

  /// Session odometer reading when refuelling began.
  final double odometerMeters;

  RefuelStartedEvent(this.lapNumber, this.fuelLevel, this.odometerMeters);
}
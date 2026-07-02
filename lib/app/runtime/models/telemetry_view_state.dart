import 'dart:io';

import 'package:gt7_telemetry/gt7_telemetry.dart';

import 'runtime_connection_state.dart';

const _emptyWheelValues = Gt7WheelValues(
  frontLeft: 0,
  frontRight: 0,
  rearLeft: 0,
  rearRight: 0,
  isEmpty: true
);

class TelemetryViewState {
  const TelemetryViewState({
    required this.connectionPhase,
    required this.packetsReceived,
    this.packet,
    this.playstationAddress,
    this.usingManualAddress = false,
    this.minimumTireTemperatures = _emptyWheelValues,
    this.maximumTireTemperatures = _emptyWheelValues,
    this.totalDistanceMeters = 0,
    this.lastPacketAt,
    this.errorMessage,
    this.currentGear = 1,
  });

  factory TelemetryViewState.empty() {
    return const TelemetryViewState(
      connectionPhase: RuntimeConnectionPhase.idle,
      packetsReceived: 0,
      totalDistanceMeters: 0,
    );
  }

  final RuntimeConnectionPhase connectionPhase;
  final Gt7TelemetryPacket? packet;
  final InternetAddress? playstationAddress;
  final bool usingManualAddress;
  final int packetsReceived;
  final double totalDistanceMeters;
  final Gt7WheelValues minimumTireTemperatures;
  final Gt7WheelValues maximumTireTemperatures;
  final DateTime? lastPacketAt;
  final String? errorMessage;
  final int currentGear;

  bool get hasLivePacket => packet != null;
  double get speedKph => packet?.speedKph ?? 0;
  double get fuelLevel => packet?.fuelLevel ?? 0;
  double get fuelCapacity => packet?.fuelCapacity ?? 0;
  double get fuelPercent =>
      fuelCapacity <= 0 ? 0 : (fuelLevel / fuelCapacity) * 100;
  double get engineRpm => packet?.engineRpm ?? 0;
  int get currentLap => packet?.currentLap ?? 0;
  int get totalLaps => packet?.totalLaps ?? 0;
  int get position => packet?.racePosition ?? 0;
  Gt7WheelValues get tireTemperatures =>
      packet?.tireTemperatures ?? _emptyWheelValues;
}

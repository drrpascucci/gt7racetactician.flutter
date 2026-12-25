import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'dart:io';
import 'package:gt7_race_tactitian/app/config/app_config_service.dart';
import 'package:gt7_race_tactitian/app/runtime/app_runtime_controller.dart';
import 'package:gt7_race_tactitian/app/runtime/app_runtime_models.dart';
import 'package:gt7_telemetry/gt7_telemetry.dart';

import '../app_runtime_test.dart' show FakeDiscoveryGateway;
import 'test_packet.dart';

/// Hands packets over at once, and only between START and STOP, as the
/// socket does.
class SimulatedGateway implements TelemetryGateway {
  final _packets = StreamController<Gt7TelemetryPacket>.broadcast(sync: true);
  bool bound = false;

  void emit(Gt7TelemetryPacket packet) {
    if (bound) _packets.add(packet);
  }

  @override
  Stream<Gt7TelemetryPacket> get packets => _packets.stream;
  @override
  Stream<Uint8List>? get rawPackets => null;
  @override
  int? get localPort => 33740;
  @override
  Future<void> bind({
    InternetAddress? playstationAddress,
    InternetAddress? bindAddress,
    int receivePort = 0,
    int sendPort = 0,
    Duration heartbeatInterval = Duration.zero,
  }) async => bound = true;
  @override
  Future<void> close() async => bound = false;
  @override
  void dispose() => unawaited(_packets.close());
}

/// The app's runtime as launched on the phone: same settings store after a
/// relaunch, real controller, packets instead of the console.
class SimulatedPhone {
  SimulatedPhone._(this.controller, this.gateway, this.config);

  final AppRuntimeController controller;
  final SimulatedGateway gateway;
  final AppConfigService config;

  static Future<SimulatedPhone> launch(AppConfigStore store) async {
    final gateway = SimulatedGateway();
    final config = AppConfigService(store: store);
    final controller = AppRuntimeController(
      configService: config,
      discoveryGateway: FakeDiscoveryGateway(),
      telemetryGateway: gateway,
      slowRefreshInterval: const Duration(milliseconds: 1),
    );
    await controller.initialize();
    await controller.selectManualPlaystation('192.168.0.42');
    return SimulatedPhone._(controller, gateway, config);
  }

  Future<void> start() => controller.startTelemetry();
  Future<void> stop() => controller.stopTelemetry();

  /// What the dashboard shows now.
  Future<RaceViewState> get screen async {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    return controller.raceState.value;
  }

  void close() => controller.dispose();
}

/// GT7 driving a race at 60 packets a second round a circular track.
///
/// What it sends off track, on the grid and at the launch follows the real
/// logs: the engine burns about twice as much over the first metres
/// (high_speedring_2), and menus and replays send `lap 0/0` with the car not
/// on track (session_20261127_113920).
class SimulatedRace {
  SimulatedRace(
    this.phone, {
    required this.totalLaps,
    required this.litresPerLap,
    this.trackMeters = 4300,
    this.totalCars = 16,
  });

  final SimulatedPhone phone;
  int totalLaps;
  double litresPerLap;
  final double trackMeters;
  final int totalCars;

  int packetId = 1000;
  int lap = 0;
  double lapMeters = 0;
  double fuel = 100;
  double sinceLaunch = 0;
  int lapTicks = 0;
  int lastLapMs = -1;
  int bestLapMs = -1;
  static const double raceSpeed = 60;

  void _send({double speed = 0, int flags = 25}) {
    packetId++;
    final angle = lapMeters / trackMeters * 2 * pi;
    final radius = trackMeters / (2 * pi);
    phone.gateway.emit(
      testPacket(
        packetId: packetId,
        currentLap: lap,
        totalLaps: totalLaps,
        x: radius * cos(angle),
        z: radius * sin(angle),
        speedMps: speed,
        fuelLevel: fuel,
        lastLapTimeMs: lastLapMs,
        bestLapTimeMs: bestLapMs,
        totalCars: totalCars,
        flags: flags,
      ),
    );
  }

  /// Menus, race lobby, replay: `0/0`, car not on track.
  void menus({int packets = 300}) {
    for (var i = 0; i < packets; i++) {
      packetId++;
      phone.gateway.emit(
        testPacket(
          packetId: packetId,
          currentLap: i.isEven ? 0 : -1,
          totalLaps: i.isEven ? 0 : -1,
          x: i.toDouble(),
          speedMps: 22,
          fuelLevel: 100,
          lastLapTimeMs: -1,
          racePosition: -1,
          totalCars: -1,
          flags: 28,
        ),
      );
    }
  }

  /// A fresh race: grid, lights, lap 1 from the line.
  void newRace({double fuel = 100}) {
    this.fuel = fuel;
    lap = 0;
    lastLapMs = bestLapMs = -1;
    sinceLaunch = 0;
    lapMeters = trackMeters - 100;
    for (var i = 0; i < 120; i++) {
      _send();
    }
    while (lap == 0) {
      _tick(raceSpeed / 60);
    }
  }

  void _tick(double meters) {
    lapMeters += meters;
    sinceLaunch += meters;
    lapTicks++;
    final rate = litresPerLap / trackMeters;
    fuel = max(0, fuel - meters * rate * (1 + 1.2 * exp(-sinceLaunch / 250)));
    if (lapMeters >= trackMeters) {
      lapMeters -= trackMeters;
      if (lap > 0) {
        lastLapMs = lapTicks * 1000 ~/ 60;
        bestLapMs = bestLapMs < 0 ? lastLapMs : min(bestLapMs, lastLapMs);
      }
      lapTicks = 0;
      lap++;
    }
    _send(speed: meters * 60);
  }

  /// The online grid before the lap count comes: cars standing, laps `0/0`.
  void onlineGridWithoutLaps() {
    final laps = totalLaps;
    totalLaps = 0;
    lap = 0;
    lastLapMs = bestLapMs = -1;
    fuel = 100;
    for (var i = 0; i < 1100; i++) {
      _send(flags: 17);
    }
    totalLaps = laps;
  }

  /// Drives until [lap], [meters] into it.
  void driveTo(int lap, [double meters = 50]) {
    while (this.lap < lap || (this.lap == lap && lapMeters < meters)) {
      _tick(raceSpeed / 60);
    }
  }

  /// Paused: the car frozen, the packets still coming.
  void pause({int packets = 600}) {
    for (var i = 0; i < packets; i++) {
      _send(speed: 20, flags: 27);
    }
  }

  /// In at the end of lap [lap], refuelled to the litres shown in the box (or
  /// to [litres]), then out of the lane.
  Future<void> pitAtEndOf(int lap, {double? litres}) async {
    driveTo(lap, trackMeters - 250);
    void lane(double meters) {
      final until = sinceLaunch + meters;
      while (sinceLaunch < until) {
        _tick(20 / 60);
      }
    }

    lane(300);
    for (var i = 0; i < 240; i++) {
      lapTicks++;
      _send();
    }
    final screen = await phone.screen;
    if (!screen.isInPitLane) throw StateError('stop not seen');
    final target = min(100.0, litres ?? screen.refuelTargetLitres);
    while (fuel < target) {
      fuel += 3 / 60;
      lapTicks++;
      _send();
    }
    lane(200);
  }
}
